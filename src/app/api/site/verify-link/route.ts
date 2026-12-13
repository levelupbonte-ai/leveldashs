import { NextResponse, type NextRequest } from 'next/server';
import { z } from 'zod';
import { findLinkProof } from '@/features/site/server/verify-link';
import { linkErrorCode } from '@/features/site/lib/link-errors';
import { readBillingKey } from '@/lib/payments/config';
import { createAnonClient } from '@/lib/supabase/anon';
import { createClient } from '@/lib/supabase/server';
import { errorResponse, readJsonBody } from '@/lib/validation/http';

// "Verify my site" on the Connect page. The database decides who may ask and
// which address is checked (never the request), this server looks for the proof
// on that address, and only the LevelUp server key can record it.

export const maxDuration = 30;

const Body = z.strictObject({ websiteId: z.string().regex(/^ws_[a-z0-9]{8,32}$/) });

const STATUS: Record<string, number> = { forbidden: 403, sessionExpired: 401, rateLimited: 429 };

export async function POST(request: NextRequest) {
  const parsed = await readJsonBody(request, Body, { maxBytes: 1024 });
  if (!parsed.ok) return parsed.response;
  const { websiteId } = parsed.data;

  const db = await createClient();
  const begin = await db.rpc('site_link_check_begin', { p_website_id: websiteId });
  if (begin.error) {
    const code = linkErrorCode(begin.error);
    return errorResponse(STATUS[code] ?? 400, code);
  }
  const site = begin.data as { verified: boolean; domain: string };
  const reply = (body: object) =>
    NextResponse.json(body, { headers: { 'Cache-Control': 'no-store' } });
  if (site.verified) return reply({ verified: true });

  const key = readBillingKey(process.env);
  if (!key) {
    console.error('verify-link: server key missing');
    return errorResponse(503, 'notReady');
  }
  const result = await findLinkProof(websiteId, site.domain);
  if (!result.proof) return reply({ verified: false, reason: result.reason });

  const saved = await createAnonClient().rpc('site_link_verified', {
    p_key: key,
    p_website_id: websiteId,
    p_domain: site.domain,
    p_method: result.proof
  });
  if (saved.error) {
    console.error('verify-link: save failed', saved.error.code ?? '');
    return errorResponse(400, linkErrorCode(saved.error));
  }
  // false: the address was changed (or proven) while we were looking.
  return reply(saved.data ? { verified: true } : { verified: false, reason: 'missing' });
}
