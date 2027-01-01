// Emails each member 24 hours after their free trial starts (about 2 days before the first
// payment): the amount, payment dates and how to cancel. Run every 10 minutes by pg_cron.
//
//   POST {}                           send the reminders that are due
//   POST {"mode":"test","to":"..."}   send a sample reminder to one address
//   POST {"mode":"monthly-test"}      sample to ALERT_EMAIL (keeps the Brevo key in use)
//
// Every call needs the x-cron-secret header (the CRON_SECRET Edge Function secret).
// A failed send is retried up to 5 times, and ALERT_EMAIL is told about each failure.
import { createClient } from 'jsr:@supabase/supabase-js@2'
import { reminderEmail, sendBrevo, type Trial } from '../_shared/reminder.ts'

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
})
const ALERT = () => Deno.env.get('ALERT_EMAIL') ?? ''
const MAX_ATTEMPTS = 5

const json = (v: unknown, status = 200) =>
  new Response(JSON.stringify(v), { status, headers: { 'content-type': 'application/json' } })

async function log(kind: string, to: string | null, ok: boolean, detail: string, trialId?: string) {
  await db.from('email_log').insert({ kind, to_email: to, ok, detail: detail.slice(0, 1000), trial_id: trialId ?? null })
}

async function alert(what: string) {
  const to = ALERT()
  console.error('ALERT', what)
  if (!to) return
  const text = `A Chassis Doctor trial reminder could not be sent.\n\n${what}\n\nIt will be tried again automatically (up to ${MAX_ATTEMPTS} times).`
  const r = await sendBrevo(to, 'Chassis Doctor: a trial reminder failed', `<pre style="font-family:inherit;white-space:pre-wrap">${text.replace(/</g, '&lt;')}</pre>`, text)
  await log('alert', to, r.ok, r.ok ? what : `${what} | alert failed: ${r.detail}`)
}

async function sample(to: string, kind: string) {
  const t: Trial = {
    store: null,
    productId: 'com.chassisdoctor.app.all_access.monthly',
    currency: 'GBP',
    amount: 7.99,
    period: 'month',
    trialEndsAt: new Date(Date.now() + 2 * 24 * 3600 * 1000),
  }
  const m = reminderEmail(t)
  const r = await sendBrevo(to, `[Test] ${m.subject}`, m.html, m.text)
  await log(kind, to, r.ok, r.ok ? `sent ${r.id ?? ''}` : `${r.status} ${r.detail}`)
  if (!r.ok) await alert(`Test email to ${to} failed: ${r.status} ${r.detail}`)
  return r
}

async function sendDue() {
  const now = new Date()
  const { data: due, error } = await db
    .from('subscription_trials')
    .select('*')
    .is('reminder_sent_at', null)
    .is('cancelled_at', null)
    .is('ended_at', null)
    .eq('environment', 'PRODUCTION')
    .lte('started_at', new Date(now.getTime() - 24 * 3600 * 1000).toISOString())
    .gt('trial_ends_at', now.toISOString())
    .lt('reminder_attempts', MAX_ATTEMPTS)
    .limit(50)
  if (error) {
    await alert(`Could not read the trials table: ${error.message}`)
    return { error: error.message }
  }
  const results: Record<string, string> = {}
  for (const row of due ?? []) {
    const fail = async (why: string) => {
      await db
        .from('subscription_trials')
        .update({ reminder_attempts: row.reminder_attempts + 1, reminder_error: why, updated_at: new Date().toISOString() })
        .eq('id', row.id)
      await log('reminder', null, false, why, row.id)
      await alert(`Trial ${row.id} (${row.store ?? 'unknown store'}, ${row.product_id}): ${why}`)
      results[row.id] = `failed: ${why}`
    }
    const currency = row.currency ?? (row.country_code === 'GB' ? 'GBP' : null)
    const { data: price } = await db
      .from('subscription_prices')
      .select('amount, period')
      .eq('store', row.store ?? '')
      // Google Play ids come as product:base-plan (…monthly:monthly).
      .eq('product_id', String(row.product_id).split(':')[0])
      .eq('currency', currency ?? '')
      .maybeSingle()
    if (!price) {
      await fail(`No price for ${row.store} ${row.product_id} in ${currency ?? 'unknown currency'}`)
      continue
    }
    const { data: user, error: userErr } = await db.auth.admin.getUserById(row.user_id)
    const email = user?.user?.email
    if (userErr || !email) {
      await fail(`No email for user ${row.user_id}`)
      continue
    }
    const m = reminderEmail({
      store: row.store,
      productId: row.product_id,
      currency: currency!,
      amount: Number(price.amount),
      period: price.period,
      trialEndsAt: new Date(row.trial_ends_at),
    })
    const r = await sendBrevo(email, m.subject, m.html, m.text)
    if (!r.ok) {
      await fail(`Brevo ${r.status}: ${r.detail}`)
      continue
    }
    await db
      .from('subscription_trials')
      .update({ reminder_sent_at: new Date().toISOString(), reminder_error: null, updated_at: new Date().toISOString() })
      .eq('id', row.id)
    await log('reminder', email, true, `sent ${r.id ?? ''}`, row.id)
    results[row.id] = 'sent'
  }
  return { checked: due?.length ?? 0, results }
}

Deno.serve(async (req) => {
  const secret = Deno.env.get('CRON_SECRET') ?? ''
  if (!secret || req.headers.get('x-cron-secret') !== secret) return new Response('unauthorised', { status: 401 })
  let body: { mode?: string; to?: string } = {}
  try {
    body = await req.json()
  } catch {
    // empty body: the normal run
  }
  if (body.mode === 'test') {
    if (!body.to) return json({ error: 'to is required' }, 400)
    return json(await sample(body.to, 'test'))
  }
  if (body.mode === 'monthly-test') {
    if (!ALERT()) return json({ error: 'ALERT_EMAIL is not set' }, 500)
    return json(await sample(ALERT(), 'monthly-test'))
  }
  return json(await sendDue())
})
