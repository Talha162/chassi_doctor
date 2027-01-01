// Shared by the Chassis Doctor trial reminder functions: the email itself and sending it
// through Brevo. The Brevo key lives only in the Edge Function secrets (BREVO_API_KEY).

export type Trial = {
  store: string | null // APP_STORE or PLAY_STORE
  productId: string
  currency: string
  amount: number
  period: 'month' | 'year'
  trialEndsAt: Date // first payment
}

const UK = 'Europe/London'

const day = (d: Date) =>
  d.toLocaleDateString('en-GB', { timeZone: UK, weekday: 'long', day: 'numeric', month: 'long', year: 'numeric' })
const time = (d: Date) =>
  d.toLocaleTimeString('en-GB', { timeZone: UK, hour: '2-digit', minute: '2-digit', timeZoneName: 'short' })
const when = (d: Date) => `${day(d)} at ${time(d)}`

export const money = (amount: number, currency: string) =>
  new Intl.NumberFormat('en-GB', { style: 'currency', currency }).format(amount)

/** The payment after the first: one month or one year later. */
export const secondPayment = (first: Date, period: 'month' | 'year') => {
  const d = new Date(first)
  if (period === 'month') d.setUTCMonth(d.getUTCMonth() + 1)
  else d.setUTCFullYear(d.getUTCFullYear() + 1)
  return d
}

const esc = (s: string) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;')

export function reminderEmail(t: Trial) {
  const price = money(t.amount, t.currency)
  const first = t.trialEndsAt
  const next = secondPayment(first, t.period)
  const every = t.period === 'month' ? 'every month' : 'every year'
  const plan = t.period === 'month' ? 'All Access Monthly' : 'All Access Yearly'
  // Apple asks for at least 24 hours' notice; Google Play until the trial ends.
  const appleDeadline = new Date(first.getTime() - 24 * 3600 * 1000)
  const bought = t.store === 'APP_STORE' ? 'iPhone' : t.store === 'PLAY_STORE' ? 'Android' : null

  const subject = `Your Chassis Doctor free trial ends on ${day(first)}`

  const lines = [
    `Your free trial of Chassis Doctor (${plan}) ends on ${when(first)}.`,
    ``,
    `You will be charged unless you cancel.`,
    `- First payment: ${price} on ${day(first)}`,
    `- After that: ${price} ${every}, until you cancel`,
    `- Next payment after the first: ${price} on ${day(next)}`,
    `- If you don't cancel, the least you will pay is ${price}`,
    ``,
    `How to cancel${bought ? ` (you signed up on ${bought})` : ''}:`,
    `- iPhone: open Settings, tap your name, then Subscriptions, Chassis Doctor, Cancel Subscription. Cancel by ${when(appleDeadline)}, at least 24 hours before your trial ends.`,
    `- Android: open the Google Play Store, tap your profile picture, then Payments & subscriptions, Subscriptions, Chassis Doctor, Cancel subscription. Cancel before ${when(first)}.`,
    ``,
    `If you keep your subscription, you don't need to do anything.`,
    ``,
    `Chassis Doctor`,
  ]
  const text = lines.join('\n')

  const li = (s: string) => `<li style="margin:4px 0">${esc(s)}</li>`
  const html = `<!DOCTYPE html><html><body style="font-family:Arial,Helvetica,sans-serif;color:#05174D;line-height:1.5;max-width:560px;margin:0 auto;padding:16px">
<p>Your free trial of Chassis Doctor (${esc(plan)}) ends on <b>${esc(when(first))}</b>.</p>
<p><b>You will be charged unless you cancel.</b></p>
<ul style="padding-left:20px">
${li(`First payment: ${price} on ${day(first)}`)}
${li(`After that: ${price} ${every}, until you cancel`)}
${li(`Next payment after the first: ${price} on ${day(next)}`)}
${li(`If you don't cancel, the least you will pay is ${price}`)}
</ul>
<p><b>How to cancel${bought ? ` (you signed up on ${bought})` : ''}</b></p>
<ul style="padding-left:20px">
${li(`iPhone: open Settings, tap your name, then Subscriptions, Chassis Doctor, Cancel Subscription. Cancel by ${when(appleDeadline)}, at least 24 hours before your trial ends.`)}
${li(`Android: open the Google Play Store, tap your profile picture, then Payments & subscriptions, Subscriptions, Chassis Doctor, Cancel subscription. Cancel before ${when(first)}.`)}
</ul>
<p>If you keep your subscription, you don't need to do anything.</p>
<p>Chassis Doctor</p>
</body></html>`
  return { subject, text, html }
}

export type SendResult = { ok: true; id?: string } | { ok: false; status: number; detail: string }

export async function sendBrevo(to: string, subject: string, html: string, text: string): Promise<SendResult> {
  const key = Deno.env.get('BREVO_API_KEY')
  if (!key) return { ok: false, status: 0, detail: 'BREVO_API_KEY is not set' }
  const from = Deno.env.get('REMINDER_FROM_EMAIL') ?? 'hello@chassis-doctor.com'
  try {
    const res = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: { 'api-key': key, 'content-type': 'application/json', accept: 'application/json' },
      body: JSON.stringify({
        sender: { name: 'Chassis Doctor', email: from },
        to: [{ email: to }],
        subject,
        htmlContent: html,
        textContent: text,
        tags: ['trial-reminder'],
      }),
    })
    const body = await res.text()
    if (!res.ok) return { ok: false, status: res.status, detail: body.slice(0, 500) }
    try {
      return { ok: true, id: JSON.parse(body).messageId }
    } catch {
      return { ok: true }
    }
  } catch (e) {
    return { ok: false, status: 0, detail: String(e).slice(0, 500) }
  }
}
