'use client';
import { useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { useMemo, useState } from 'react';
import { toast } from 'sonner';
import * as z from 'zod';
import { BrandImageInput } from '@/components/brand-image-input';
import { Icons } from '@/components/icons';
import { FieldGroup } from '@/components/ui/field';
import Link from 'next/link';
import { isAccessFlowPath } from '@/lib/access/codes';
import { isExternalNext } from '@/lib/auth/redirect';
import type { DashboardUser } from '@/lib/auth/types';
import { useAppForm } from '@/lib/form';
import { LEGAL_VERSION } from '@/lib/legal';
import { createClient } from '@/lib/supabase/client';
import { useFields } from '@/lib/validation/use-fields';
import { AuthSteps } from './auth-steps';
import { LegalConsentLabel } from './legal-consent-label';
import { goTo as navigateTo } from '@/lib/auth/hosts';

// No site connected yet: a free one in LevelStudio, or one built by the team.
const STUDIO_URL = 'https://studio.levelup-ecosystem.com';
const BUILD_URL = 'https://levelup-ecosystem.com/start-project';

export default function OnboardingFlow({
  user,
  destination,
  hasAccess,
  needsLegalAcceptance = false,
  initialStep = 'profile'
}: {
  user: DashboardUser;
  destination: string;
  hasAccess: boolean;
  /** No acceptance of the current legal documents on record yet. */
  needsLegalAcceptance?: boolean;
  /** `choose` when the profile is already done (how to get a site in the dashboard). */
  initialStep?: 'profile' | 'choose';
}) {
  const router = useRouter();
  const t = useTranslations('auth.onboarding');
  const tv = useTranslations('validation');
  const tl = useTranslations('legal');
  const locale = useLocale();
  const f = useFields();
  const profileSchema = useMemo(
    () =>
      z.object({
        fullName: f.text(120).refine((v) => v.length >= 2, { message: tv('fullName') }),
        acceptTerms: z.boolean().refine((v) => v, { message: tl('acceptRequired') })
      }),
    [f, tv, tl]
  );
  const forOtherApp = isExternalNext(destination);
  const [step, setStep] = useState<'profile' | 'choose'>(initialStep);
  const [avatar, setAvatar] = useState<string | null>(user.avatarUrl);

  function goTo(target: string) {
    if (isExternalNext(target)) window.location.assign(target);
    else {
      navigateTo(router, target);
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
      else setStep('choose');
    }
  });

  if (step === 'choose') {
    const option =
      'hover:bg-muted/60 flex items-start gap-3 rounded-lg border p-4 text-sm transition-colors';
    return (
      <div className='space-y-3'>
        <AuthSteps current={3} />
        <p className='text-muted-foreground text-sm'>{t('chooseIntro')}</p>
        <Link href='/auth/connect' className={`${option} border-primary/30 bg-primary/5`}>
          <Icons.plug className='text-primary mt-0.5 size-4 shrink-0' aria-hidden />
          <span className='flex-1'>
            <span className='block font-medium'>{t('connectSelf')}</span>
            <span className='text-muted-foreground block text-xs'>{t('connectSelfHint')}</span>
          </span>
          <Icons.chevronRight className='mt-0.5 size-4' aria-hidden />
        </Link>
        <Link href='/auth/activate' className={option}>
          <Icons.key className='mt-0.5 size-4 shrink-0' aria-hidden />
          <span className='flex-1'>
            <span className='block font-medium'>{t('builtByLevelUp')}</span>
            <span className='text-muted-foreground block text-xs'>{t('builtByLevelUpHint')}</span>
          </span>
          <Icons.chevronRight className='mt-0.5 size-4' aria-hidden />
        </Link>
        <div className={`${option} hover:bg-transparent`}>
          <Icons.world className='mt-0.5 size-4 shrink-0' aria-hidden />
          <span className='flex-1 space-y-2'>
            <span className='block font-medium'>{t('noSite')}</span>
            <a
              href={STUDIO_URL}
              className='text-primary block text-xs font-medium underline underline-offset-4'
            >
              {t('noSiteStudio')}
            </a>
            <a
              href={BUILD_URL}
              className='text-primary block text-xs font-medium underline underline-offset-4'
            >
              {t('noSiteTeam')}
            </a>
          </span>
        </div>
      </div>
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
