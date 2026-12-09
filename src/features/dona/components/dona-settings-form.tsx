'use client';

import Link from 'next/link';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { Badge } from '@/components/ui/badge';
import { buttonVariants } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { BrandImageInput } from '@/components/brand-image-input';
import { Field, FieldDescription, FieldGroup, FieldLabel } from '@/components/ui/field';
import { Icons } from '@/components/icons';
import { LoadingButton } from '@/components/ui/loading-button';
import { Progress } from '@/components/ui/progress';
import { useErrorMessage } from '@/hooks/use-error-message';
import { useAppForm } from '@/lib/form';
import { createClient } from '@/lib/supabase/client';
import { useFields } from '@/lib/validation/use-fields';
import { useMutation, useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import { useTranslations } from 'next-intl';
import { useMemo } from 'react';
import { toast } from 'sonner';
import * as z from 'zod';
import { useSiteScope } from '@/features/site/components/use-site-scope';
import { donaKeys, donaQueryOptions } from '../api/queries';
import { saveDonaSettings } from '../api/service';
import {
  DONA_ACCENTS,
  DONA_DEFAULTS,
  DONA_POSITIONS,
  donaAccentHex,
  type DonaAccent,
  type DonaSettings
} from '../api/types';
import { DONA_ICONS, type DonaIcon } from '../icons';
import { DonaAccentPicker, DonaBubble, DonaIconPicker } from './dona-look';

const empty = (s: string) => (s.trim() ? s.trim() : null);

/** Visitor Dona: on/off, look, welcome line and the owner's notes. */
export function DonaSettingsForm() {
  const scope = useSiteScope();
  const db = createClient();
  const { data: state } = useSuspenseQuery(donaQueryOptions(db, scope.websiteId));
  const t = useTranslations('dona');
  const f = useFields();
  const errorMessage = useErrorMessage();
  const queryClient = useQueryClient();
  const current = state.settings ?? DONA_DEFAULTS;
  const noPlan = state.limit <= 0;

  const save = useMutation({
    mutationFn: (s: DonaSettings) => saveDonaSettings(db, scope.websiteId, s),
    onSuccess: (next) => {
      queryClient.setQueryData(donaKeys.detail(scope.websiteId), next);
      toast.success(t('saved'));
    },
    onError: (error) => toast.error(errorMessage(error))
  });

  const schema = useMemo(
    () =>
      z.object({
        enabled: z.boolean(),
        name: f.text(40),
        accent: f.oneOf([...DONA_ACCENTS, 'custom']),
        accent_hex: f.hexColor(),
        icon: f.oneOf(DONA_ICONS as [DonaIcon, ...DonaIcon[]]),
        logo_url: z.string().nullable(),
        position: f.oneOf(DONA_POSITIONS),
        welcome_en: f.text(200),
        welcome_fr: f.text(200),
        notes: f.text(4000, { multiline: true }),
        web_search: z.boolean(),
        files: z.boolean(),
        booking: z.boolean()
      }),
    [f]
  );

  const form = useAppForm({
    defaultValues: {
      enabled: current.enabled,
      name: current.name,
      accent: current.accent as DonaAccent,
      accent_hex: current.accent_hex ?? '',
      icon: current.icon as DonaIcon,
      logo_url: current.logo_url,
      position: current.position,
      welcome_en: current.welcome_en ?? '',
      welcome_fr: current.welcome_fr ?? '',
      notes: current.notes ?? '',
      web_search: current.web_search ?? true,
      files: current.files ?? true,
      booking: current.booking ?? true
    },
    validators: { onSubmit: schema },
    onSubmit: async ({ value: raw }) => {
      const v = schema.parse(raw);
      try {
        await save.mutateAsync({
          enabled: v.enabled,
          name: v.name.trim() || 'Dona',
          accent: v.accent,
          accent_hex: v.accent === 'custom' ? v.accent_hex || null : null,
          icon: v.icon,
          logo_url: v.logo_url,
          position: v.position,
          welcome_en: empty(v.welcome_en),
          welcome_fr: empty(v.welcome_fr),
          notes: empty(v.notes),
          web_search: v.web_search,
          files: v.files,
          booking: v.booking
        });
      } catch {
        // toast shown by the mutation
      }
    }
  });

  const positions = DONA_POSITIONS.map((p) => ({ value: p, label: t(`positions.${p}`) }));
  const noWeb = (state.web_limit ?? 0) <= 0;
  const noFiles = (state.files_limit ?? 0) <= 0;
  const noBooking = !state.booking_plan;
  const percent = state.limit > 0 ? Math.min(100, (state.used / state.limit) * 100) : 0;

  return (
    <div className='grid grid-cols-1 gap-6 xl:grid-cols-[minmax(0,1fr)_380px]'>
      <Card>
        <CardHeader>
          <CardTitle>{t('form.title')}</CardTitle>
          <CardDescription>{t('form.description')}</CardDescription>
        </CardHeader>
        <CardContent>
          <form
            className='space-y-4'
            onSubmit={(e) => {
              e.preventDefault();
              form.handleSubmit();
            }}
          >
            <FieldGroup>
              <form.AppField
                name='enabled'
                children={(field) => (
                  <field.SwitchField
                    label={t('form.enabled')}
                    description={noPlan ? t('form.enabledNoPlan') : t('form.enabledHint')}
                  />
                )}
              />
              <form.AppField
                name='name'
                children={(field) => (
                  <field.TextField
                    label={t('form.name')}
                    maxLength={40}
                    placeholder='Dona'
                    description={t('form.nameHint')}
                  />
                )}
              />
              <form.Subscribe
                selector={(s) => ({
                  accent: s.values.accent,
                  hex: s.values.accent_hex,
                  icon: s.values.icon,
                  logo: s.values.logo_url
                })}
                children={(look) => {
                  const color = donaAccentHex(look.accent, look.hex);
                  return (
                    <>
                      <Field>
                        <FieldLabel>{t('form.accent')}</FieldLabel>
                        <DonaAccentPicker
                          accent={look.accent}
                          hex={look.hex}
                          disabled={!scope.canEdit}
                          onChange={(accent, hex) => {
                            form.setFieldValue('accent', accent);
                            form.setFieldValue('accent_hex', hex);
                          }}
                        />
                      </Field>
                      <Field>
                        <FieldLabel>{t('look.icon')}</FieldLabel>
                        <FieldDescription>
                          {look.logo ? t('look.iconWithLogo') : t('look.iconHint')}
                        </FieldDescription>
                        <DonaIconPicker
                          value={look.icon}
                          color={color}
                          disabled={!scope.canEdit}
                          onChange={(icon) => form.setFieldValue('icon', icon)}
                        />
                      </Field>
                      <Field>
                        {scope.canAdmin ? (
                          <BrandImageInput
                            value={look.logo}
                            onChange={(url) => form.setFieldValue('logo_url', url)}
                            folder={`orgs/${scope.organizationId}`}
                            label={t('look.logo')}
                            fallback={look.logo ? '' : 'D'}
                          />
                        ) : (
                          <>
                            <FieldLabel>{t('look.logo')}</FieldLabel>
                            <FieldDescription>{t('look.logoAdminOnly')}</FieldDescription>
                          </>
                        )}
                        <FieldDescription>{t('look.logoHint')}</FieldDescription>
                      </Field>
                    </>
                  );
                }}
              />
              <form.AppField
                name='position'
                children={(field) => (
                  <field.SelectField label={t('form.position')} options={positions} />
                )}
              />
              <form.AppField
                name='welcome_en'
                children={(field) => (
                  <field.TextField
                    label={t('form.welcomeEn')}
                    maxLength={200}
                    placeholder={t('form.welcomeEnPlaceholder')}
                  />
                )}
              />
              <form.AppField
                name='welcome_fr'
                children={(field) => (
                  <field.TextField
                    label={t('form.welcomeFr')}
                    maxLength={200}
                    placeholder={t('form.welcomeFrPlaceholder')}
                  />
                )}
              />
              <form.AppField
                name='notes'
                children={(field) => (
                  <field.TextareaField
                    label={t('form.notes')}
                    rows={7}
                    maxLength={4000}
                    placeholder={t('form.notesPlaceholder')}
                    description={t('form.notesHint')}
                  />
                )}
              />
              <form.AppField
                name='web_search'
                children={(field) => (
                  <field.SwitchField
                    label={t('web.label')}
                    description={noWeb ? t('web.noPlan') : t('web.hint')}
                  />
                )}
              />
              <form.AppField
                name='files'
                children={(field) => (
                  <field.SwitchField
                    label={t('files.label')}
                    description={
                      noFiles
                        ? t('files.noPlan')
                        : state.files_pdf
                          ? t('files.hintPdf')
                          : t('files.hintImages')
                    }
                  />
                )}
              />
              <form.AppField
                name='booking'
                children={(field) => (
                  <field.SwitchField
                    label={t('booking.label')}
                    description={
                      noBooking
                        ? t('booking.noPlan')
                        : state.booking_feature
                          ? t('booking.hint')
                          : t('booking.noFeature')
                    }
                  />
                )}
              />
            </FieldGroup>
            <form.Subscribe
              selector={(s) => s.isSubmitting}
              children={(submitting) => (
                <LoadingButton type='submit' loading={submitting} disabled={!scope.canEdit}>
                  {t('form.save')}
                </LoadingButton>
              )}
            />
          </form>
        </CardContent>
      </Card>

      <div className='space-y-6'>
        <Card>
          <CardHeader>
            <CardTitle className='flex items-center justify-between gap-2'>
              {t('status.title')}
              <Badge variant={state.live ? 'default' : 'secondary'}>
                {state.live ? t('status.live') : t('status.off')}
              </Badge>
            </CardTitle>
            <CardDescription>
              {state.paused
                ? t('status.paused')
                : state.live
                  ? t('status.liveHint')
                  : t('status.offHint')}
            </CardDescription>
          </CardHeader>
          <CardContent className='space-y-3'>
            <div className='flex items-baseline justify-between text-sm'>
              <span className='text-muted-foreground'>{t('status.month')}</span>
              <span className='font-medium tabular-nums'>
                {t('status.used', { used: state.used, limit: state.limit })}
              </span>
            </div>
            <Progress value={percent} aria-label={t('status.month')} />
            {noWeb ? null : (
              <div className='flex items-baseline justify-between text-sm'>
                <span className='text-muted-foreground'>{t('web.month')}</span>
                <span className='font-medium tabular-nums'>
                  {t('status.used', { used: state.web_used, limit: state.web_limit })}
                </span>
              </div>
            )}
            {noFiles ? null : (
              <div className='flex items-baseline justify-between text-sm'>
                <span className='text-muted-foreground'>{t('files.month')}</span>
                <span className='font-medium tabular-nums'>
                  {t('status.used', { used: state.files_used, limit: state.files_limit })}
                </span>
              </div>
            )}
            {noPlan ? (
              <Link
                href='/dashboard/billing'
                className={buttonVariants({ size: 'sm', className: 'w-full' })}
              >
                {t('status.upgrade')}
              </Link>
            ) : null}
          </CardContent>
        </Card>

        <Card>
          <CardHeader>
            <CardTitle>{t('preview.title')}</CardTitle>
            <CardDescription>{t('preview.description')}</CardDescription>
          </CardHeader>
          <CardContent>
            <form.Subscribe
              selector={(s) => s.values}
              children={(v) => (
                <div
                  className={`bg-muted/40 relative h-44 overflow-hidden rounded-xl border ${
                    v.position === 'left' ? 'text-left' : 'text-right'
                  }`}
                >
                  <div
                    className={`absolute bottom-16 max-w-[80%] rounded-2xl border bg-white px-3 py-2 text-sm text-neutral-800 shadow-sm ${
                      v.position === 'left' ? 'left-3' : 'right-3'
                    }`}
                  >
                    <span className='font-semibold'>{v.name.trim() || 'Dona'}</span>
                    <span className='block text-neutral-600'>
                      {v.welcome_en.trim() || t('form.welcomeEnPlaceholder')}
                    </span>
                  </div>
                  <DonaBubble
                    color={donaAccentHex(v.accent, v.accent_hex)}
                    icon={v.icon}
                    logo={v.logo_url}
                    className={`absolute bottom-3 ${v.position === 'left' ? 'left-3' : 'right-3'}`}
                  />
                </div>
              )}
            />
          </CardContent>
        </Card>

        <Alert>
          <Icons.info className='size-4' />
          <AlertDescription>{t('knows')}</AlertDescription>
        </Alert>
      </div>
    </div>
  );
}
