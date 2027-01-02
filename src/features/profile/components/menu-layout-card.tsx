'use client';

import { useTranslations } from 'next-intl';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { cn } from '@/lib/utils';
import { useNavLayout, type NavLayout } from '@/hooks/use-nav-layout';

/** Lets each person go back to the previous flat menu (saved on this browser). */
export function MenuLayoutCard() {
  const t = useTranslations('profile.menuLayout');
  const [layout, setLayout] = useNavLayout();
  const options: NavLayout[] = ['grouped', 'classic'];
  return (
    <Card>
      <CardHeader>
        <CardTitle>{t('title')}</CardTitle>
        <CardDescription>{t('description')}</CardDescription>
      </CardHeader>
      <CardContent>
        <div role='radiogroup' aria-label={t('title')} className='grid gap-3 sm:grid-cols-2'>
          {options.map((option) => (
            <button
              key={option}
              type='button'
              role='radio'
              aria-checked={layout === option}
              onClick={() => setLayout(option)}
              className={cn(
                'rounded-lg border p-4 text-left transition-colors',
                layout === option
                  ? 'border-primary bg-primary/5 ring-primary/30 ring-1'
                  : 'hover:bg-muted/50'
              )}
            >
              <span className='block text-sm font-medium'>{t(option)}</span>
              <span className='text-muted-foreground mt-1 block text-xs'>{t(`${option}Hint`)}</span>
            </button>
          ))}
        </div>
      </CardContent>
    </Card>
  );
}
