'use client';

import Link from 'next/link';
import { Alert, AlertDescription } from '@/components/ui/alert';
import { Badge } from '@/components/ui/badge';
import { buttonVariants } from '@/components/ui/button';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Icons } from '@/components/icons';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { LoadingButton } from '@/components/ui/loading-button';
import { Switch } from '@/components/ui/switch';
import { useErrorMessage } from '@/hooks/use-error-message';
import { createClient } from '@/lib/supabase/client';
import { useMutation, useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import { useTranslations } from 'next-intl';
import { useState } from 'react';
import { toast } from 'sonner';
import { metaPixelQueryOptions, siteKeys } from '../api/queries';
import { saveMetaPixel } from '../api/service';
import { useSiteScope } from './use-site-scope';

/** Same rule as the database (site_meta_pixels_pixel_id_check). */
const PIXEL_ID = /^[0-9]{10,20}$/;

/**
 * Meta Pixel (Pro and Premium): the owner pastes the Pixel ID from Meta Events
 * Manager. The LevelUp tag loads it on the site only after the visitor accepts.
 */
export function MetaPixelCard() {
  const scope = useSiteScope();
  const db = createClient();
  const t = useTranslations('site.metaPixel');
  const errorMessage = useErrorMessage();
  const queryClient = useQueryClient();
  const { data } = useSuspenseQuery(metaPixelQueryOptions(db, scope.websiteId));
  const [pixelId, setPixelId] = useState(data.pixel?.pixel_id ?? '');
  const [enabled, setEnabled] = useState(data.pixel?.enabled ?? true);

  const save = useMutation({
    mutationFn: (v: { pixelId: string; enabled: boolean }) =>
      saveMetaPixel(db, scope.websiteId, v.pixelId, v.enabled),
    onSuccess: (_r, v) => {
      toast.success(v.pixelId ? t('saved') : t('removed'));
      void queryClient.invalidateQueries({ queryKey: siteKeys.metaPixel(scope.websiteId) });
    },
    onError: (e) => toast.error(errorMessage(e))
  });

  const value = pixelId.trim();
  const invalid = value !== '' && !PIXEL_ID.test(value);
  const live = data.allowed && data.pixel?.enabled === true;
  const disabled = !scope.canAdmin || !data.allowed;

  return (
    <Card>
      <CardHeader>
        <div className='flex flex-wrap items-center gap-2'>
          <CardTitle>{t('title')}</CardTitle>
          {!data.allowed ? (
            <Badge variant='secondary'>
              <Icons.pro className='mr-1 size-3' aria-hidden /> {t('proBadge')}
            </Badge>
          ) : (
            <Badge variant={live ? 'default' : 'secondary'}>{live ? t('on') : t('off')}</Badge>
          )}
        </div>
        <CardDescription>{t('description')}</CardDescription>
      </CardHeader>
      <CardContent className='space-y-4'>
        {!data.allowed ? (
          <div className='flex flex-col gap-3 rounded-lg border border-amber-500/30 bg-amber-500/5 p-4 sm:flex-row sm:items-center'>
            <p className='text-sm flex-1'>{data.pixel ? t('lockedSaved') : t('locked')}</p>
            <Link
              href='/dashboard/billing#plans'
              className={buttonVariants({ size: 'sm', className: 'shrink-0' })}
            >
              {t('upgrade')}
            </Link>
          </div>
        ) : null}

        <ul className='text-muted-foreground space-y-1 text-sm'>
          <li>• {t('what.ads')}</li>
          <li>• {t('what.retarget')}</li>
          <li>• {t('what.events')}</li>
          <li>• {t('what.consent')}</li>
        </ul>

        <form
          className='space-y-4'
          onSubmit={(e) => {
            e.preventDefault();
            if (invalid || disabled) return;
            save.mutate({ pixelId: value, enabled });
          }}
        >
          <div className='space-y-2'>
            <Label htmlFor='meta-pixel-id'>{t('idLabel')}</Label>
            <Input
              id='meta-pixel-id'
              inputMode='numeric'
              autoComplete='off'
              placeholder='123456789012345'
              maxLength={20}
              value={pixelId}
              onChange={(e) => setPixelId(e.target.value.replace(/[^0-9 ]/g, ''))}
              disabled={disabled}
              aria-invalid={invalid}
              aria-describedby='meta-pixel-help'
            />
            <p
              id='meta-pixel-help'
              className={invalid ? 'text-destructive text-sm' : 'text-muted-foreground text-sm'}
            >
              {invalid ? t('invalid') : t('idHelp')}
            </p>
          </div>

          <div className='flex items-center gap-3'>
            <Switch
              id='meta-pixel-on'
              checked={enabled}
              onCheckedChange={setEnabled}
              disabled={disabled}
            />
            <Label htmlFor='meta-pixel-on'>{t('enabled')}</Label>
          </div>

          <Alert>
            <Icons.info className='size-4' />
            <AlertDescription>{t('privacy')}</AlertDescription>
          </Alert>

          {!scope.canAdmin ? (
            <p className='text-muted-foreground text-sm'>{t('adminOnly')}</p>
          ) : null}

          <div className='flex flex-wrap gap-2'>
            <LoadingButton
              type='submit'
              loading={save.isPending}
              disabled={disabled || invalid || value === ''}
            >
              {t('save')}
            </LoadingButton>
            {data.pixel && scope.canAdmin ? (
              <LoadingButton
                type='button'
                variant='outline'
                loading={false}
                disabled={save.isPending}
                onClick={() => {
                  setPixelId('');
                  save.mutate({ pixelId: '', enabled: true });
                }}
              >
                {t('remove')}
              </LoadingButton>
            ) : null}
          </div>
        </form>
      </CardContent>
    </Card>
  );
}
