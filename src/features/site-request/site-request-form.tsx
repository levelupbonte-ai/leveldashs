'use client';

import { useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { useMemo, useState } from 'react';
import * as z from 'zod';
import { Icons } from '@/components/icons';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { FieldGroup } from '@/components/ui/field';
import { useErrorMessage } from '@/hooks/use-error-message';
import { useAppForm } from '@/lib/form';
import { AppError, type ErrorCode } from '@/lib/errors';
import type { SiteRequestMode, SiteRequestSize } from './types';

const KNOWN = new Set([
  'rateLimited',
  'forbidden',
  'invalidValues',
  'saveFailed',
  'sessionExpired'
]);
const errorCode = (v: unknown): ErrorCode =>
  (typeof v === 'string' && KNOWN.has(v) ? v : 'saveFailed') as ErrorCode;

/**
 * "Je veux ce site": the signed-in account sends its request for one site.
 * The site comes from levelup-ecosystem.com (slug + name); size and rent / buy
 * are prefilled from there and can still be changed. Stored by
 * submit_site_request; the team answers from HQ.
 */
export function SiteRequestForm({
  site,
  siteName,
  size,
  mode,
  defaultBusinessName
}: {
  site: string;
  siteName: string;
  size: SiteRequestSize;
  mode: SiteRequestMode;
  defaultBusinessName: string;
}) {
  const t = useTranslations('auth.siteRequest');
  const locale = useLocale();
  const errorMessage = useErrorMessage();
  const router = useRouter();
  const [failure, setFailure] = useState<string | null>(null);
  const schema = useMemo(
    () =>
      z.object({
        size: z.enum(['showcase', 'business', 'custom']),
        mode: z.enum(['rent', 'buy']),
        businessName: z
          .string()
          .trim()
          .min(2, { message: t('businessRequired') })
          .max(120, { message: t('businessRequired') }),
        phone: z.string().trim().max(40),
        message: z.string().trim().max(1000)
      }),
    [t]
  );

  const form = useAppForm({
    defaultValues: {
      size: size as string,
      mode: mode as string,
      businessName: defaultBusinessName,
      phone: '',
      message: ''
    },
    validators: { onSubmit: schema },
    onSubmit: async ({ value }) => {
      setFailure(null);
      const clean = schema.parse(value);
      const res = await fetch('/api/site-request', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
          site,
          siteName,
          size: clean.size,
          mode: clean.mode,
          businessName: clean.businessName,
          phone: clean.phone || undefined,
          message: clean.message || undefined,
          locale: locale === 'en' ? 'en' : 'fr'
        })
      }).catch(() => null);
      if (!res?.ok) {
        const body = (await res?.json().catch(() => ({}))) as { error?: string } | undefined;
        setFailure(errorMessage(new AppError(errorCode(body?.error))));
        return;
      }
      router.replace('/auth/site-request?sent=1');
      router.refresh();
    }
  });

  return (
    <form
      className='space-y-4'
      onSubmit={(e) => {
        e.preventDefault();
        void form.handleSubmit();
      }}
    >
      {failure && (
        <Alert variant='destructive' role='alert'>
          <Icons.alertCircle />
          <AlertDescription>{failure}</AlertDescription>
        </Alert>
      )}
      <div className='bg-muted/50 rounded-lg border p-3 text-sm'>
        <p className='text-muted-foreground text-xs'>{t('siteLabel')}</p>
        <p className='font-semibold'>{siteName}</p>
      </div>
      <FieldGroup>
        <form.AppField
          name='mode'
          children={(field) => (
            <field.RadioGroupField
              label={t('modeLabel')}
              required
              options={[
                { value: 'rent', label: t('modeRent') },
                { value: 'buy', label: t('modeBuy') }
              ]}
            />
          )}
        />
        <form.Subscribe
          selector={(s) => s.values.mode}
          children={(m) => (
            <p className='text-muted-foreground -mt-2 text-xs'>
              {m === 'buy' ? t('modeBuyHint') : t('modeRentHint')}
            </p>
          )}
        />
        <form.AppField
          name='size'
          children={(field) => (
            <field.RadioGroupField
              label={t('sizeLabel')}
              required
              options={[
                { value: 'showcase', label: t('sizeShowcase') },
                { value: 'business', label: t('sizeBusiness') },
                { value: 'custom', label: t('sizeCustom') }
              ]}
            />
          )}
        />
        <form.AppField
          name='businessName'
          children={(field) => (
            <field.TextField
              label={t('businessName')}
              autoComplete='organization'
              maxLength={120}
              showCount={false}
              required
            />
          )}
        />
        <form.AppField
          name='phone'
          children={(field) => (
            <field.TextField
              label={t('phone')}
              type='tel'
              autoComplete='tel'
              maxLength={40}
              showCount={false}
            />
          )}
        />
        <form.AppField
          name='message'
          children={(field) => (
            <field.TextareaField
              label={t('message')}
              placeholder={t('messagePlaceholder')}
              maxLength={1000}
              rows={4}
            />
          )}
        />
      </FieldGroup>
      <form.AppForm>
        <form.SubmitButton className='w-full'>{t('submit')}</form.SubmitButton>
      </form.AppForm>
      <p className='text-muted-foreground text-center text-xs'>{t('nothingToPay')}</p>
    </form>
  );
}
