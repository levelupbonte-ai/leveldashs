import { NextResponse, type NextRequest } from 'next/server';
import { z } from 'zod';
import { getTranslatorFor } from '@/i18n/messages';
import { DASHBOARD_URL } from '@/lib/email/access-emails';
import { sendNotice, TEAM_INBOX } from '@/lib/email/notice';
import { createClient } from '@/lib/supabase/server';
import { readJsonBody } from '@/lib/validation/http';

// "Je veux ce site": a signed-in account sends its request (submit_site_request
// checks the account, the values and the rate limit). The client gets a recap
// with the offer terms (their written copy), the team gets a notice; LevelUp
// answers from HQ.

const HQ_URL = 'https://hq.levelup-ecosystem.com/dashboard/exclusive';

const Body = z.strictObject({
  site: z.string().regex(/^[a-z0-9][a-z0-9-]{0,59}$/),
  siteName: z.string().trim().min(1).max(120),
  size: z.enum(['showcase', 'business', 'custom']),
  mode: z.enum(['rent', 'buy']),
  businessName: z.string().trim().min(2).max(120),
  phone: z.string().trim().max(40).optional(),
  message: z.string().trim().max(1000).optional(),
  locale: z.enum(['fr', 'en'])
});

export async function POST(request: NextRequest) {
  const parsed = await readJsonBody(request, Body, { maxBytes: 8 * 1024 });
  if (!parsed.ok) return parsed.response;
  const b = parsed.data;
  const db = await createClient();
  const {
    data: { user }
  } = await db.auth.getUser();
  if (!user?.email) return NextResponse.json({ error: 'sessionExpired' }, { status: 401 });

  const { data: id, error } = await db.rpc('submit_site_request', {
    p_site_slug: b.site,
    p_site_name: b.siteName,
    p_size: b.size,
    p_mode: b.mode,
    p_business_name: b.businessName,
    p_phone: b.phone || null,
    p_message: b.message || null,
    p_locale: b.locale
  });
  if (error) {
    const code =
      error.code === 'PT429'
        ? 'rateLimited'
        : error.code === 'PT403' || error.code === 'PT401'
          ? 'forbidden'
          : error.message === 'Invalid phone number'
            ? 'invalidValues'
            : 'saveFailed';
    console.error('submit_site_request failed', error.code, code);
    return NextResponse.json(
      { error: code },
      { status: code === 'forbidden' ? 403 : code === 'rateLimited' ? 429 : 400 }
    );
  }

  // The client's written copy of what they asked for and the terms.
  const { locale, t } = await getTranslatorFor(b.locale);
  const how = t(`emails.siteRequestSent.mode.${b.mode}`);
  const size = t(`emails.siteRequestSent.sizes.${b.size}`);
  const terms =
    b.mode === 'rent'
      ? [
          t('emails.siteRequestSent.rent1'),
          t('emails.siteRequestSent.rent2'),
          t('emails.siteRequestSent.rent3'),
          t('emails.siteRequestSent.rent4')
        ]
      : [t('emails.siteRequestSent.buy1'), t('emails.siteRequestSent.buy2')];
  await sendNotice({
    to: user.email,
    locale,
    subject: t('emails.siteRequestSent.subject', { site: b.siteName }),
    title: t('emails.siteRequestSent.title'),
    lines: [
      t('emails.siteRequestSent.line1', { site: b.siteName }),
      ...terms,
      t('emails.siteRequestSent.nothingToPay')
    ],
    details: [
      { label: t('emails.siteRequestSent.site'), value: b.siteName },
      { label: t('emails.siteRequestSent.how'), value: how },
      { label: t('emails.siteRequestSent.size'), value: size }
    ],
    cta: { label: t('emails.siteRequestSent.cta'), url: `${DASHBOARD_URL}/auth/site-request` },
    footnote: t('emails.siteRequestSent.terms')
  }).catch(() => false);

  // Internal notice: always in English, the ecosystem's official language.
  const en = (await getTranslatorFor('en')).t;
  await sendNotice({
    to: TEAM_INBOX,
    locale: 'en',
    subject: en('emails.siteRequestTeam.subject', { site: b.siteName, business: b.businessName }),
    title: en('emails.siteRequestTeam.title'),
    lines: [
      en('emails.siteRequestTeam.line', { business: b.businessName, email: user.email }),
      ...(b.message ? [b.message] : [])
    ],
    details: [
      { label: 'Site', value: `${b.siteName} (${b.site})` },
      { label: 'How', value: en(`emails.siteRequestSent.mode.${b.mode}`) },
      { label: 'Size', value: en(`emails.siteRequestSent.sizes.${b.size}`) },
      ...(b.phone ? [{ label: 'Phone', value: b.phone }] : [])
    ],
    cta: { label: en('emails.siteRequestTeam.cta'), url: HQ_URL }
  }).catch(() => false);

  return NextResponse.json({ id }, { headers: { 'Cache-Control': 'no-store' } });
}
