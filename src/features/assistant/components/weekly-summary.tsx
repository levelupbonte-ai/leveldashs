'use client';
import { useMutation } from '@tanstack/react-query';
import { useTranslations } from 'next-intl';
import { Fragment } from 'react';
import { DonaFace } from '@/components/dona-face';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { PlanLimitNotice } from '@/features/billing/components/plan-limit-notice';
import { PlanLimitError, parsePlanLimit } from '@/lib/plan-limit';

/** **bold** only: the summary is short Markdown from our own prompt. */
function inline(text: string) {
  return text
    .split(/(\*\*[^*]+\*\*)/g)
    .map((part, i) =>
      part.startsWith('**') && part.endsWith('**') ? (
        <strong key={i}>{part.slice(2, -2)}</strong>
      ) : (
        <Fragment key={i}>{part}</Fragment>
      )
    );
}

function SummaryText({ text }: { text: string }) {
  const lines = text
    .split('\n')
    .map((l) => l.trim())
    .filter(Boolean);
  const bullets = lines.filter((l) => /^[-*•]\s/.test(l));
  return (
    <div className='space-y-2 text-sm leading-relaxed'>
      {lines
        .filter((l) => !/^[-*•]\s/.test(l))
        .slice(0, 1)
        .map((l, i) => (
          <p key={i}>{inline(l.replace(/^#+\s*/, ''))}</p>
        ))}
      {bullets.length > 0 && (
        <ul className='list-disc space-y-1 pl-5'>
          {bullets.map((b, i) => (
            <li key={i}>{inline(b.replace(/^[-*•]\s/, ''))}</li>
          ))}
        </ul>
      )}
      {lines
        .filter((l) => !/^[-*•]\s/.test(l))
        .slice(1)
        .map((l, i) => (
          <p key={i}>{inline(l.replace(/^#+\s*/, ''))}</p>
        ))}
    </div>
  );
}

export function WeeklySummaryCard() {
  const t = useTranslations('assistant.weekly');
  const summary = useMutation({
    mutationFn: async () => {
      const res = await fetch('/api/assistant/weekly', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}'
      });
      const body = (await res.json().catch(() => ({}))) as {
        summary?: string;
        error?: string;
        limit?: unknown;
      };
      const limit = body.error === 'plan_limit' ? parsePlanLimit(body.limit) : null;
      if (limit) throw new PlanLimitError(limit);
      if (!res.ok || !body.summary) throw new Error(body.error ?? 'unavailable');
      return body.summary;
    }
  });

  return (
    <Card>
      <CardHeader className='flex flex-row items-start justify-between gap-4'>
        <div className='space-y-1'>
          <CardTitle className='text-base'>{t('title')}</CardTitle>
          <CardDescription>{t('description')}</CardDescription>
        </div>
        <Button
          size='sm'
          variant='outline'
          disabled={summary.isPending}
          onClick={() => summary.mutate()}
        >
          {summary.isPending ? (
            <Icons.spinner className='size-4 animate-spin' aria-hidden />
          ) : (
            <DonaFace className='size-4' />
          )}
          {summary.data ? t('refresh') : t('generate')}
        </Button>
      </CardHeader>
      {(summary.data || summary.isError) && (
        <CardContent aria-live='polite'>
          {summary.data ? (
            <SummaryText text={summary.data} />
          ) : summary.error instanceof PlanLimitError ? (
            <PlanLimitNotice info={summary.error.info} />
          ) : (
            <p className='text-muted-foreground text-sm'>
              {summary.error?.message === 'limit' ? t('limit') : t('unavailable')}
            </p>
          )}
        </CardContent>
      )}
    </Card>
  );
}
