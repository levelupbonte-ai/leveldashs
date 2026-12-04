'use client';

import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { useMemo, useState } from 'react';
import * as z from 'zod';
import { Icons } from '@/components/icons';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { buttonVariants } from '@/components/ui/button';
import { FieldGroup } from '@/components/ui/field';
import { useErrorMessage } from '@/hooks/use-error-message';
import { setActiveWebsite } from '@/lib/auth/actions';
import { useAppForm } from '@/lib/form';
import { createClient } from '@/lib/supabase/client';
import { connectMySite } from '../../api/service';

/** Plain check before the database's own (it also cleans "https://www.…/page"). */
const DOMAIN =
  /^(https?:\/\/)?(www\.)?([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}(:\d+)?(\/.*)?$/i;

/**
 * "Connect your site": the name and address of a website the person already has.
 * It becomes a LevelUp website in their organization, then the Connect page shows
 * the line to paste in it.
 */
export function ConnectSiteForm({ email, backHref }: { email: string; backHref: string }) {
  const t = useTranslations('site.connect.form');
  const errorMessage = useErrorMessage();
  const router = useRouter();
  const [failure, setFailure] = useState<string | null>(null);
  const schema = useMemo(
    () =>
      z.object({
        name: z
          .string()
          .trim()
          .min(2, { message: t('nameRequired') })
          .max(80, { message: t('nameRequired') }),
        domain: z
          .string()
          .trim()
          .max(200, { message: t('domainInvalid') })
          .refine((v) => DOMAIN.test(v), { message: t('domainInvalid') })
      }),
    [t]
  );

  const form = useAppForm({
    defaultValues: { name: '', domain: '' },
    validators: { onSubmit: schema },
    onSubmit: async ({ value }) => {
      setFailure(null);
      const clean = schema.parse(value);
      try {
        const site = await connectMySite(createClient(), clean);
        await setActiveWebsite(site.website_id).catch(() => undefined);
        router.replace('/dashboard/site/connect');
        router.refresh();
      } catch (error) {
        setFailure(errorMessage(error));
      }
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
      <FieldGroup>
        <form.AppField
          name='name'
          children={(field) => (
            <field.TextField
              label={t('name')}
              placeholder={t('namePlaceholder')}
              autoComplete='organization'
              maxLength={80}
              showCount={false}
            />
          )}
        />
        <form.AppField
          name='domain'
          children={(field) => (
            <field.TextField
              label={t('domain')}
              placeholder='monsite.com'
              inputMode='url'
              autoComplete='url'
              autoCapitalize='none'
              spellCheck={false}
              maxLength={200}
              showCount={false}
              description={t('domainHint')}
            />
          )}
        />
      </FieldGroup>
      <form.AppForm>
        <form.SubmitButton className='w-full'>{t('submit')}</form.SubmitButton>
      </form.AppForm>
      <p className='text-muted-foreground text-center text-xs'>{t('free')}</p>
      <p className='text-muted-foreground text-center text-xs break-all'>
        {t('signedInAs', { email })}
      </p>
      <Link
        href={backHref}
        className={buttonVariants({ variant: 'ghost', className: 'text-muted-foreground w-full' })}
      >
        {t('back')}
      </Link>
    </form>
  );
}
