import type { TodayMoney } from '../api/types';

function biggest(rows: TodayMoney[]): string | null {
  return rows.length ? rows.toSorted((a, b) => b.amount - a.amount)[0].currency : null;
}

/** The currency with the most paid today (or, if none, last week). */
export function mainCurrency(today: TodayMoney[], lastWeek: TodayMoney[]): string | null {
  return biggest(today) ?? biggest(lastWeek);
}

/** "HH:MM" (24 h) at `at` in the site's time zone, to compare with agenda times. */
export function siteClock(at: number, timeZone: string): string {
  const parts = new Intl.DateTimeFormat('en-GB', {
    timeZone,
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23'
  }).formatToParts(at);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '00';
  return `${get('hour')}:${get('minute')}`;
}
