import { NextResponse } from 'next/server';
import { runSiteMonitor } from '@/features/monitor/server/run';
import { readBillingKey } from '@/lib/payments/config';

// LevelUp Bot: checks every client site (called every 10 minutes by the
// database scheduler, see migration site_monitor). Anyone may call it: the
// database refuses a new round within 8 minutes and only saves what the bot
// itself measured. Database calls use the LevelUp server key.

export const maxDuration = 60;
export const dynamic = 'force-dynamic';

export async function GET() {
  const key = readBillingKey(process.env);
  if (!key) return NextResponse.json({ error: 'not_configured' }, { status: 404 });
  const result = await runSiteMonitor(key);
  return 'error' in result ? NextResponse.json(result, { status: 500 }) : NextResponse.json(result);
}
