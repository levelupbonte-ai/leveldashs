import 'server-only';
import { getTranslatorFor } from '@/i18n/messages';
import { renderEmail, type EmailBlock } from './layout';

/**
 * LevelUp-branded authentication e-mails (sign-up, magic link, password reset,
 * invitations, e-mail change). Sent by our own Resend domain through the
 * Supabase "Send Email Hook" (/api/auth/email-hook), never by Supabase defaults.
 */

export type AuthEmail = { subject: string; html: string; text: string };

const TYPES = [
  'signup',
  'magiclink',
  'recovery',
  'invite',
  'email_change',
  'reauthentication',
  'password_changed_notification',
  'email_changed_notification'
] as const;
type AuthEmailType = (typeof TYPES)[number];
const WITH_CTA = new Set<AuthEmailType>([
  'signup',
  'magiclink',
  'recovery',
  'invite',
  'email_change'
]);

export function isSupportedAuthEmail(type: string): type is AuthEmailType {
  return (TYPES as readonly string[]).includes(type);
}

/**
 * Builds the e-mail in the recipient's language (`user_metadata.locale`, English
 * when unknown). Texts live in the `emails.auth` messages.
 */
export async function buildAuthEmail(
  type: string,
  opts: { link?: string; code?: string; locale?: unknown }
): Promise<AuthEmail> {
  const kind: AuthEmailType = isSupportedAuthEmail(type) ? type : 'magiclink';
  const { locale, t } = await getTranslatorFor(opts.locale);
  const intro = t(`emails.auth.${kind}.intro`);
  const blocks: EmailBlock[] = [{ type: 'text', text: intro }];
  if (WITH_CTA.has(kind) && opts.link)
    blocks.push({
      type: 'button',
      label: t(`emails.auth.${kind}.cta` as 'emails.auth.signup.cta'),
      url: opts.link,
      fallback: t('emails.buttonFallback')
    });
  if (opts.code && /^\d{6,10}$/.test(opts.code)) blocks.push({ type: 'code', code: opts.code });
  blocks.push({ type: 'muted', text: t(`emails.auth.${kind}.outro`) });
  const { html, text } = await renderEmail({
    locale,
    preheader: intro,
    title: t(`emails.auth.${kind}.title`),
    blocks
  });
  return { subject: t(`emails.auth.${kind}.subject`), html, text };
}
