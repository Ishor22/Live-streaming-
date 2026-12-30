import { optional } from './env';
import { HttpError } from './http';

export const emailConfigured = () => Boolean(optional('RESEND_API_KEY') && optional('EMAIL_FROM'));

export async function sendEmail(to: string, subject: string, text: string) {
  if (!emailConfigured()) throw new HttpError(503, 'email_unavailable', 'Password reset email is not set up yet');
  const res = await fetch(`${optional('RESEND_API_URL') ?? 'https://api.resend.com'}/emails`, {
    method: 'POST',
    headers: { Authorization: `Bearer ${optional('RESEND_API_KEY')}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ from: optional('EMAIL_FROM'), to: [to], subject, text }),
  });
  if (!res.ok) {
    console.error('email send failed', res.status, await res.text());
    throw new HttpError(502, 'email_failed', 'We could not send the email. Please try again.');
  }
}
