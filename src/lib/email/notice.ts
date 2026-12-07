import 'server-only';
import { cleanHeader, isEmail, safeFileName } from '@/lib/validation/sanitize';
import { renderEmail, type EmailBlock } from './layout';

/**
 * Plain LevelUp notices (access requests and decisions), same look as the auth
 * e-mails, sent through Resend from the LevelUp domain. Every dynamic value is
 * escaped, the subject is one header-safe line, the recipient must be a valid
 * address and the button an https link. Never throws: returns whether Resend
 * accepted the e-mail.
 */

export const TEAM_INBOX = 'teams@levelup-ecosystem.com';
const FROM = process.env.AUTH_EMAIL_FROM || 'LevelUp Ecosystem <account@levelup-ecosystem.com>';

export interface NoticeInput {
  to: string;
  /** Language of the e-mail (`lang` attribute); the caller translates the text. */
  locale?: string;
  subject: string;
  title: string;
  lines: string[];
  /** Label / value rows shown in a small box (who invited you, role, …). */
  details?: { label: string; value: string }[];
  cta?: { label: string; url: string };
  /** Small print under the button (link expiry, "ignore this e-mail if…"). */
  footnote?: string;
  /** Files attached to the e-mail (e.g. a signed contract PDF). */
  attachments?: { filename: string; content: Uint8Array }[];
}

/** HTML and text of a notice (every value escaped, https button only). */
export function renderNotice(input: Omit<NoticeInput, 'to' | 'attachments'>) {
  const blocks: EmailBlock[] = input.lines.map((text) => ({ type: 'text', text }));
  if (input.details?.length) blocks.push({ type: 'details', rows: input.details });
  if (input.cta) blocks.push({ type: 'button', label: input.cta.label, url: input.cta.url });
  if (input.footnote) blocks.push({ type: 'muted', text: input.footnote });
  return renderEmail({
    locale: input.locale === 'fr' ? 'fr' : 'en',
    preheader: input.lines[0],
    title: input.title,
    blocks
  });
}

export async function sendNotice(input: NoticeInput): Promise<boolean> {
  const key = process.env.RESEND_API_KEY;
  if (!key) {
    console.warn('sendNotice skipped: RESEND_API_KEY is not set');
    return false;
  }
  const to = input.to.trim().toLowerCase();
  if (!isEmail(to)) {
    console.warn('sendNotice skipped: invalid recipient');
    return false;
  }
  const { html, text } = await renderNotice(input);
  try {
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        from: FROM,
        to: [to],
        subject: cleanHeader(input.subject),
        html,
        text,
        ...(input.attachments?.length
          ? {
              attachments: input.attachments.map((a) => ({
                filename: safeFileName(a.filename, 'attachment.pdf'),
                content: Buffer.from(a.content).toString('base64')
              }))
            }
          : {})
      }),
      signal: AbortSignal.timeout(input.attachments?.length ? 15000 : 8000)
    });
    // Status only: never the key, the recipient or Resend's message.
    if (!res.ok) console.warn('sendNotice: Resend refused the e-mail', res.status);
    return res.ok;
  } catch {
    console.warn('sendNotice: Resend unreachable');
    return false;
  }
}
