import { getFormatter, getTranslations } from 'next-intl/server';
import { Badge } from '@/components/ui/badge';
import type { SiteRequestRow } from './types';

/** The account's own requests and LevelUp's answers (RLS: own rows only). */
export async function SiteRequestList({ rows }: { rows: SiteRequestRow[] }) {
  if (rows.length === 0) return null;
  const t = await getTranslations('auth.siteRequest');
  const format = await getFormatter();
  return (
    <section className='space-y-3'>
      <h2 className='text-sm font-semibold'>{t('listTitle')}</h2>
      <ul className='space-y-2'>
        {rows.map((r) => (
          <li key={r.id} className='rounded-lg border p-3 text-sm'>
            <div className='flex items-center justify-between gap-2'>
              <span className='font-semibold'>{r.site_name}</span>
              <Badge
                variant={
                  r.status === 'accepted'
                    ? 'default'
                    : r.status === 'declined'
                      ? 'destructive'
                      : 'secondary'
                }
              >
                {t(`status.${r.status}`)}
              </Badge>
            </div>
            <p className='text-muted-foreground mt-1 text-xs'>
              {t(`modeShort.${r.mode}`)} · {t(`sizeShort.${r.size}`)} ·{' '}
              {format.dateTime(new Date(r.created_at), { dateStyle: 'medium' })}
            </p>
            {r.status === 'pending' && (
              <p className='text-muted-foreground mt-2 text-xs'>{t('pendingHint')}</p>
            )}
            {r.reply && (
              <p className='bg-muted/50 mt-2 rounded-md p-2 text-sm whitespace-pre-line'>
                {r.reply}
              </p>
            )}
          </li>
        ))}
      </ul>
    </section>
  );
}
