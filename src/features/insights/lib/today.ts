import type { TodayMoney } from '../api/types';

function biggest(rows: TodayMoney[]): string | null {
  return rows.length ? rows.toSorted((a, b) => b.amount - a.amount)[0].currency : null;
}

/** The currency with the most paid today (or, if none, last week). */
export function mainCurrency(today: TodayMoney[], lastWeek: TodayMoney[]): string | null {
  return biggest(today) ?? biggest(lastWeek);
}
