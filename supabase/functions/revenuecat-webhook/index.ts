// RevenueCat → Supabase: records each free trial so trial-reminders can email the member.
// RevenueCat sends the Authorization header set in its dashboard; it must match the
// REVENUECAT_WEBHOOK_SECRET Edge Function secret. Deployed with verify_jwt off, as
// RevenueCat sends no Supabase token.
import { createClient } from 'jsr:@supabase/supabase-js@2'

const db = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false },
})

const ms = (v: unknown) => (typeof v === 'number' ? new Date(v).toISOString() : null)
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i

/** The Supabase user: the app logs in to RevenueCat with the Supabase user id. */
const userIdOf = (e: Record<string, unknown>) => {
  const ids = [e.app_user_id, e.original_app_user_id, ...((e.aliases as unknown[]) ?? [])]
  return ids.find((v): v is string => typeof v === 'string' && UUID.test(v)) ?? null
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return new Response('ok')
  const secret = Deno.env.get('REVENUECAT_WEBHOOK_SECRET') ?? ''
  const auth = (req.headers.get('authorization') ?? '').replace(/^Bearer\s+/i, '').trim()
  if (!secret || auth !== secret) return new Response('unauthorised', { status: 401 })

  let body: { event?: Record<string, unknown> }
  try {
    body = await req.json()
  } catch {
    return new Response('bad json', { status: 400 })
  }
  const e = body.event ?? {}
  const id = String(e.id ?? '')
  const type = String(e.type ?? '')
  if (!id) return new Response('no event id', { status: 400 })

  // RevenueCat may send an event more than once; keep the first.
  const { error: seenErr } = await db
    .from('revenuecat_events')
    .insert({ id, type, app_user_id: e.app_user_id ?? null, payload: body })
  if (seenErr?.code === '23505') return new Response('duplicate')
  if (seenErr) console.error('event log failed', seenErr.message)

  const userId = userIdOf(e)
  const txn = typeof e.original_transaction_id === 'string' ? e.original_transaction_id : null
  if (!userId || !txn) return new Response('ignored')
  const now = new Date().toISOString()

  if (type === 'INITIAL_PURCHASE' && e.period_type === 'TRIAL') {
    const started = ms(e.purchased_at_ms)
    const ends = ms(e.expiration_at_ms)
    if (!started || !ends) return new Response('no dates')
    const { error } = await db.from('subscription_trials').upsert(
      {
        user_id: userId,
        original_transaction_id: txn,
        store: e.store ?? null,
        product_id: String(e.product_id ?? ''),
        environment: String(e.environment ?? 'PRODUCTION'),
        country_code: e.country_code ?? null,
        currency: e.currency ?? null,
        started_at: started,
        trial_ends_at: ends,
        updated_at: now,
      },
      { onConflict: 'user_id,original_transaction_id', ignoreDuplicates: true },
    )
    if (error) {
      console.error('trial insert failed', error.message)
      return new Response('db error', { status: 500 }) // RevenueCat retries
    }
    return new Response('trial recorded')
  }

  const update: Record<string, unknown> | null =
    type === 'CANCELLATION'
      ? { cancelled_at: ms(e.event_timestamp_ms) ?? now }
      : type === 'UNCANCELLATION'
        ? { cancelled_at: null }
        : type === 'EXPIRATION' || type === 'RENEWAL' || type === 'PRODUCT_CHANGE'
          ? { ended_at: ms(e.event_timestamp_ms) ?? now }
          : null
  if (update) {
    const { error } = await db
      .from('subscription_trials')
      .update({ ...update, updated_at: now })
      .eq('user_id', userId)
      .eq('original_transaction_id', txn)
    if (error) {
      console.error('trial update failed', error.message)
      return new Response('db error', { status: 500 })
    }
  }
  return new Response('ok')
})
