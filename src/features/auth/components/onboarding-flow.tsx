'use client';
import { useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { useMemo, useState } from 'react';
import { toast } from 'sonner';
import * as z from 'zod';
import { BrandImageInput } from '@/components/brand-image-input';
import { Icons } from '@/components/icons';
import { Button } from '@/components/ui/button';
import { FieldGroup } from '@/components/ui/field';
import Link from 'next/link';
import { isAccessFlowPath } from '@/lib/access/codes';
import { isExternalNext } from '@/lib/auth/redirect';
import type { DashboardUser } from '@/lib/auth/types';
import { useAppForm } from '@/lib/form';
import { LEGAL_VERSION } from '@/lib/legal';
import { createClient } from '@/lib/supabase/client';
import { useFieldMessages, useFields } from '@/lib/validation/use-fields';
import { accessRequestSchema } from '../lib/access-request-schema';
import { AuthSteps } from './auth-steps';
import { LegalConsentLabel } from './legal-consent-label';

type Request = {
  status: 'pending' | 'approved' | 'rejected';
  businessName: string;
  website: string;
  phone: string;
  message: string;
};

export default function OnboardingFlow({
  user,
  destination,
  hasAccess,
  request,
  needsLegalAcceptance = false,
  initialStep = 'profile'
}: {
  user: DashboardUser;
  destination: string;
  hasAccess: boolean;
  /** No acceptance of the current legal documents on record yet. */
  needsLegalAcceptance?: boolean;
  request: Request | null;
  /** `access` to edit a pending request straight away ("Edit request"). */
  initialStep?: 'profile' | 'access';
}) {
  const router = useRouter();
  const t = useTranslations('auth.onboarding');
  const tv = useTranslations('validation');
  const tl = useTranslations('legal');
  const locale = useLocale();
  const fieldMessages = useFieldMessages();
  const f = useFields();
  const profileSchema = useMemo(
    () =>
      z.object({
        fullName: f.text(120).refine((v) => v.length >= 2, { message: tv('fullName') }),
        acceptTerms: z.boolean().refine((v) => v, { message: tl('acceptRequired') })
      }),
    [f, tv, tl]
  );
  const accessSchema = useMemo(
    () => accessRequestSchema({ ...fieldMessages, business: t('businessRequired') }),
    [fieldMessages, t]
  );
  const forOtherApp = isExternalNext(destination);
  const [step, setStep] = useState<'profile' | 'access'>(initialStep);
  const [avatar, setAvatar] = useState<string | null>(user.avatarUrl);

  function goTo(target: string) {
    if (isExternalNext(target)) window.location.assign(target);
    else {
      router.replace(target);
      router.refresh();
    }
  }

  async function saveAvatar(url: string | null) {
    const { error } = await createClient()
      .from('profiles')
      .update({ avatar_url: url })
      .eq('id', user.id);
    if (error) toast.error(t('saveFailed'));
    else setAvatar(url);
  }

  const profileForm = useAppForm({
    defaultValues: {
      fullName: user.fullName === user.email.split('@')[0] ? '' : user.fullName,
      acceptTerms: !needsLegalAcceptance
    },
    validators: { onSubmit: profileSchema },
    onSubmit: async ({ value }) => {
      const db = createClient();
      if (needsLegalAcceptance) {
        const { error: legalError } = await db.rpc('accept_legal_terms', {
          p_version: LEGAL_VERSION,
          p_source: 'onboarding'
        });
        if (legalError) {
          toast.error(t('saveFailed'));
          return;
        }
      }
      const { fullName } = profileSchema.parse(value);
      const { error } = await db.from('profiles').update({ full_name: fullName }).eq('id', user.id);
      if (error) {
        toast.error(t('saveFailed'));
        return;
      }
      // The language in use is kept on the account for LevelUp's e-mails.
      await db.auth.updateUser({ data: { full_name: fullName, locale } });
      if (hasAccess) goTo(forOtherApp ? destination : destination || '/dashboard/site');
      // Invitation link or activation code: that page finishes the access.
      else if (forOtherApp || isAccessFlowPath(destination)) goTo(destination);
      else setStep('access');
    }
  });

  const accessForm = useAppForm({
    defaultValues: {
      businessName: request?.businessName ?? '',
      website: request?.website ?? '',
      phone: request?.phone ?? '',
      message: request?.message ?? '',
      companyUrl: ''
    },
    validators: { onSubmit: accessSchema },
    onSubmit: async ({ value }) => {
      const res = await fetch('/api/access/request', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        // The cleaned values (hidden characters removed, whitespace tidied).
        body: JSON.stringify(accessSchema.parse(value))
      });
      const body = (await res.json().catch(() => ({}))) as {
        status?: string;
        error?: string;
      };
      if (!res.ok) {
        toast.error(
          body.error === 'unverified'
            ? t('unverified')
            : body.error === 'rate_limited'
              ? t('tooMany')
              : t('sendFailed')
        );
        return;
      }
      if (body.status === 'member') return goTo('/dashboard/site');
      // Submitted: the dedicated "being reviewed" page takes over.
      goTo('/auth/pending');
    }
  });

  if (step === 'access') {
    return (
      <form
        className='space-y-4'
        onSubmit={(e) => {
          e.preventDefault();
          accessForm.handleSubmit();
        }}
      >
        <AuthSteps current={3} />
        {request?.status === 'pending' && (
          <p className='bg-muted/50 text-muted-foreground rounded-lg border p-3 text-xs'>
            {t('alreadyPending')}
          </p>
        )}
        <Link
          href='/auth/connect'
          className='border-primary/30 bg-primary/5 hover:bg-primary/10 flex items-start gap-3 rounded-lg border p-3 text-sm'
        >
          <Icons.plug className='text-primary mt-0.5 size-4 shrink-0' aria-hidden />
          <span className='flex-1'>
            <span className='block font-medium'>{t('connectSelf')}</span>
            <span className='text-muted-foreground block text-xs'>{t('connectSelfHint')}</span>
          </span>
          <Icons.chevronRight className='mt-0.5 size-4' aria-hidden />
        </Link>
        <p className='text-muted-foreground text-sm'>{t('accessIntro')}</p>
        <Link
          href='/auth/activate'
          className='bg-muted/40 hover:bg-muted flex items-center gap-2 rounded-lg border p-3 text-sm'
        >
          <Icons.lock className='size-4 shrink-0' aria-hidden />
          <span className='flex-1'>{t('haveCode')}</span>
          <Icons.chevronRight className='size-4' aria-hidden />
        </Link>
        <FieldGroup>
          <accessForm.AppField
            name='businessName'
            children={(field) => (
              <field.TextField label={t('business')} autoComplete='organization' maxLength={120} />
            )}
          />
          <accessForm.AppField
            name='website'
            children={(field) => (
              <field.TextField
                label={t('website')}
                inputMode='url'
                placeholder='https://'
                autoComplete='url'
                maxLength={200}
                showCount={false}
              />
            )}
          />
          <accessForm.AppField
            name='phone'
            children={(field) => (
              <field.TextField label={t('phone')} type='tel' autoComplete='tel' maxLength={40} />
            )}
          />
          <accessForm.AppField
            name='message'
            children={(field) => <field.TextareaField label={t('project')} maxLength={1000} />}
          />
        </FieldGroup>
        {/* Honeypot: off-screen and hidden from assistive tech; people leave it
            empty, form-filling bots do not (the server then ignores the request). */}
        <div
          aria-hidden
          className='pointer-events-none absolute -left-[9999px] h-px w-px overflow-hidden'
        >
          <accessForm.Field
            name='companyUrl'
            children={(field) => (
              <input
                type='text'
                name='company_url'
                tabIndex={-1}
                autoComplete='off'
                value={field.state.value}
                onChange={(e) => field.handleChange(e.target.value)}
              />
            )}
          />
        </div>
        <accessForm.AppForm>
          <accessForm.SubmitButton className='w-full'>
            {request?.status === 'pending' ? t('update') : t('requestAccess')}
          </accessForm.SubmitButton>
        </accessForm.AppForm>
        {request?.status === 'pending' && (
          <Button
            type='button'
            variant='ghost'
            className='w-full'
            onClick={() => goTo('/auth/pending')}
          >
            {t('cancel')}
          </Button>
        )}
      </form>
    );
  }

  return (
    <form
      className='space-y-5'
      onSubmit={(e) => {
        e.preventDefault();
        profileForm.handleSubmit();
      }}
    >
      {!hasAccess && !forOtherApp && <AuthSteps current={2} />}
      <BrandImageInput
        value={avatar}
        onChange={saveAvatar}
        folder={`avatars/${user.id}`}
        label={t('photo')}
        fallback={user.fullName || user.email}
      />
      <FieldGroup>
        <profileForm.AppField
          name='fullName'
          children={(field) => (
            <field.TextField label={t('fullName')} autoComplete='name' maxLength={120} />
          )}
        />
        {needsLegalAcceptance && (
          <profileForm.AppField
            name='acceptTerms'
            children={(field) => <field.CheckboxField label={<LegalConsentLabel />} />}
          />
        )}
      </FieldGroup>
      <profileForm.AppForm>
        <profileForm.SubmitButton className='w-full'>
          {hasAccess || forOtherApp ? t('finish') : t('continue')}
        </profileForm.SubmitButton>
      </profileForm.AppForm>
      <p className='text-muted-foreground text-center text-xs'>
        {t('signedInAs', { email: user.email })}{' '}
        <button
          type='button'
          className='underline underline-offset-4'
          onClick={async () => {
            await createClient().auth.signOut();
            goTo('/auth/sign-in');
          }}
        >
          {t('switchAccount')}
        </button>
      </p>
    </form>
  );
}
