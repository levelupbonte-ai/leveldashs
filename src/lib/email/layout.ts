import 'server-only';
import { getTranslatorFor } from '@/i18n/messages';
import { escapeHtml, safeHttpUrl } from '@/lib/validation/sanitize';

/**
 * The one LevelUp e-mail look (auth e-mails and notices): plain white page,
 * no header or frame, purple button, footer with help, links and the
 * "LevelUp Ecosystem" signature.
 * Table layout and inline styles only, so it renders the same in Gmail,
 * Outlook, Apple Mail and on phones. Every value passed in is escaped here.
 */

const SITE = 'https://levelup-ecosystem.com';
const DASHBOARD = 'https://dashboard.levelup-ecosystem.com';
// The "LevelUp / Ecosystem" signature of our client sites' footers, as a PNG
// (mail apps don't show SVG): public/email/signature.png, 480 x 106.
const SIGNATURE = `${DASHBOARD}/email/signature.png`;
const SUPPORT = 'contact@levelup-ecosystem.com';

const C = {
  page: '#ffffff',
  text: '#18181b',
  muted: '#52525b',
  faint: '#a1a1aa',
  line: '#ece9f3',
  brand: '#7c3aed',
  brandSoft: '#f3eefe',
  brandText: '#5b21b6'
};
const FONT = `-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Helvetica,Arial,sans-serif`;

export type EmailBlock =
  | { type: 'text'; text: string }
  | { type: 'muted'; text: string }
  | { type: 'button'; label: string; url: string; fallback?: string }
  | { type: 'code'; code: string }
  | { type: 'details'; rows: { label: string; value: string }[] };

export interface EmailContent {
  locale?: unknown;
  /** Grey line shown next to the subject in the inbox. */
  preheader?: string;
  title: string;
  blocks: EmailBlock[];
}

function block(b: EmailBlock): string {
  switch (b.type) {
    case 'text':
      return `<p style="margin:0 0 14px;font-size:15px;line-height:1.65;color:${C.text}">${escapeHtml(b.text)}</p>`;
    case 'muted':
      return `<p style="margin:20px 0 0;font-size:13px;line-height:1.6;color:${C.muted}">${escapeHtml(b.text)}</p>`;
    case 'code':
      if (!/^\d{4,10}$/.test(b.code)) return '';
      return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:22px 0 8px"><tr><td align="center" style="background:${C.brandSoft};border-radius:12px;padding:20px 12px;font-family:'SF Mono',Menlo,Consolas,monospace;font-size:32px;font-weight:700;letter-spacing:10px;color:${C.brandText}">${b.code}</td></tr></table>`;
    case 'details':
      if (!b.rows.length) return '';
      return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:18px 0 6px;border-collapse:collapse">${b.rows
        .map(
          (r, i) =>
            `<tr><td style="padding:10px 0;font-size:13px;color:${C.muted};white-space:nowrap;vertical-align:top;${i ? `border-top:1px solid ${C.line};` : ''}">${escapeHtml(r.label)}</td><td style="padding:10px 0 10px 16px;font-size:14px;font-weight:600;color:${C.text};text-align:right;word-break:break-word;${i ? `border-top:1px solid ${C.line};` : ''}">${escapeHtml(r.value)}</td></tr>`
        )
        .join('')}</table>`;
    case 'button': {
      const url = safeHttpUrl(b.url, { httpsOnly: true });
      if (!url) return '';
      const href = escapeHtml(url);
      const fallback = b.fallback
        ? `<p style="margin:16px 0 0;font-size:12px;line-height:1.5;color:${C.faint}">${escapeHtml(b.fallback)}<br><a href="${href}" style="color:${C.brand};word-break:break-all">${href}</a></p>`
        : '';
      return `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:26px 0 6px"><tr><td style="border-radius:10px;background:${C.brand}" bgcolor="${C.brand}"><a href="${href}" style="display:inline-block;padding:14px 28px;font-size:15px;font-weight:600;color:#ffffff;text-decoration:none;border-radius:10px">${escapeHtml(b.label)}</a></td></tr></table>${fallback}`;
    }
  }
}

function blockText(b: EmailBlock): string {
  switch (b.type) {
    case 'text':
    case 'muted':
      return b.text;
    case 'code':
      return b.code;
    case 'details':
      return b.rows.map((r) => `${r.label}: ${r.value}`).join('\n');
    case 'button': {
      const url = safeHttpUrl(b.url, { httpsOnly: true });
      return url ? `${b.label}: ${url}` : '';
    }
  }
}

/** HTML and plain-text versions of a LevelUp e-mail, in the recipient's language. */
export async function renderEmail(content: EmailContent): Promise<{ html: string; text: string }> {
  const { locale, t } = await getTranslatorFor(content.locale);
  const year = new Date().getUTCFullYear();
  const help = t('emails.layout.help', { email: SUPPORT });
  const reason = t('emails.layout.reason');
  const pre = content.preheader
    ? `<div style="display:none;max-height:0;overflow:hidden;opacity:0;mso-hide:all">${escapeHtml(content.preheader)}${'&#847; &zwnj; '.repeat(30)}</div>`
    : '';

  const html = `<!doctype html>
<html lang="${locale}" xmlns="http://www.w3.org/1999/xhtml"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta name="color-scheme" content="light only"><meta name="supported-color-schemes" content="light"><title>${escapeHtml(content.title)}</title></head>
<body style="margin:0;padding:0;background:${C.page};font-family:${FONT};-webkit-font-smoothing:antialiased">${pre}
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" bgcolor="${C.page}" style="background:${C.page}"><tr><td align="center" style="padding:32px 16px">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:560px">
<tr><td style="padding:8px 8px 0">
<h1 style="margin:0 0 16px;font-size:24px;line-height:1.3;font-weight:700;letter-spacing:-0.3px;color:${C.text}">${escapeHtml(content.title)}</h1>
${content.blocks.map(block).join('\n')}
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:32px 0 32px"><tr><td style="font-size:14px;line-height:1.6;color:${C.muted}">${escapeHtml(t('emails.layout.signoff'))}<br><strong style="color:${C.text}">${escapeHtml(t('emails.layout.team'))}</strong></td></tr></table>
</td></tr>
<tr><td align="center" style="padding:28px 8px 0;border-top:1px solid ${C.line};font-size:12px;line-height:1.7;color:${C.faint}">
${escapeHtml(help).replace(escapeHtml(SUPPORT), `<a href="mailto:${SUPPORT}" style="color:${C.brand};text-decoration:none">${SUPPORT}</a>`)}<br>
<a href="${SITE}" style="color:${C.muted};text-decoration:none">${escapeHtml(t('emails.layout.website'))}</a> &nbsp;·&nbsp; <a href="${DASHBOARD}" style="color:${C.muted};text-decoration:none">${escapeHtml(t('emails.layout.dashboard'))}</a><br>
${escapeHtml(reason)}<br>© ${year} LevelUp Ecosystem
</td></tr>
<tr><td align="center" style="padding:22px 16px 8px"><a href="${SITE}" style="text-decoration:none"><img src="${SIGNATURE}" width="110" height="24" alt="LevelUp Ecosystem" style="display:block;border:0;margin:0 auto"></a></td></tr>
</table></td></tr></table></body></html>`;

  const text = [
    content.title,
    '',
    ...content.blocks.map(blockText).filter(Boolean),
    '',
    `${t('emails.layout.signoff')}\n${t('emails.layout.team')}`,
    '',
    '—',
    help,
    `${SITE} · ${DASHBOARD}`,
    reason,
    `© ${year} LevelUp Ecosystem`
  ].join('\n');

  return { html, text };
}
