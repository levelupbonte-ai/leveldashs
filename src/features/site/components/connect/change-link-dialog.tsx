'use client';

import { useQueryClient } from '@tanstack/react-query';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { useState } from 'react';
import { toast } from 'sonner';
import { Button } from '@/components/ui/button';
import {
  Dialog,
  DialogContent,
  DialogDescription,
  DialogFooter,
  DialogHeader,
  DialogTitle
} from '@/components/ui/dialog';
import { Input } from '@/components/ui/input';
import { Label } from '@/components/ui/label';
import { LoadingButton } from '@/components/ui/loading-button';
import { useErrorMessage } from '@/hooks/use-error-message';
import { createClient } from '@/lib/supabase/client';
import { siteKeys } from '../../api/queries';
import { changeSiteLink } from '../../api/service';
import { SITE_ADDRESS } from '../../lib/link-proof';

/** The owner moves their site to another address, as often as they need. */
export function ChangeLinkDialog({
  websiteId,
  domain,
  open,
  onOpenChange
}: {
  websiteId: string;
  domain: string;
  open: boolean;
  onOpenChange: (open: boolean) => void;
}) {
  const t = useTranslations('site.connect.change');
  const tf = useTranslations('site.connect.form');
  const errorMessage = useErrorMessage();
  const qc = useQueryClient();
  const router = useRouter();
  const [value, setValue] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const close = (next: boolean) => {
    if (saving) return;
    setValue('');
    setError(null);
    onOpenChange(next);
  };

  const save = async () => {
    if (!SITE_ADDRESS.test(value.trim())) {
      setError(tf('domainInvalid'));
      return;
    }
    setSaving(true);
    setError(null);
    try {
      const result = await changeSiteLink(createClient(), websiteId, value.trim());
      await qc.invalidateQueries({ queryKey: siteKeys.website(websiteId) });
      // The address also shows in the header and the website switcher.
      router.refresh();
      toast.success(
        result.changed
          ? t('saved', { domain: result.domain })
          : t('same', { domain: result.domain })
      );
      setValue('');
      onOpenChange(false);
    } catch (cause) {
      setError(errorMessage(cause));
    } finally {
      setSaving(false);
    }
  };

  return (
    <Dialog open={open} onOpenChange={close}>
      <DialogContent>
        <form
          className='grid gap-4'
          onSubmit={(event) => {
            event.preventDefault();
            void save();
          }}
        >
          <DialogHeader>
            <DialogTitle>{t('title')}</DialogTitle>
            <DialogDescription>{t('body', { domain })}</DialogDescription>
          </DialogHeader>
          <div className='grid gap-2'>
            <Label htmlFor='new-site-link'>{t('label')}</Label>
            <Input
              id='new-site-link'
              value={value}
              onChange={(event) => {
                setValue(event.target.value);
                setError(null);
              }}
              placeholder='monsite.com'
              inputMode='url'
              autoComplete='url'
              autoCapitalize='none'
              spellCheck={false}
              maxLength={200}
              aria-invalid={!!error}
              aria-describedby={error ? 'new-site-link-error' : undefined}
            />
            {error && (
              <p id='new-site-link-error' role='alert' className='text-destructive text-sm'>
                {error}
              </p>
            )}
          </div>
          <DialogFooter>
            <Button type='button' variant='outline' disabled={saving} onClick={() => close(false)}>
              {t('cancel')}
            </Button>
            <LoadingButton type='submit' loading={saving}>
              {t('save')}
            </LoadingButton>
          </DialogFooter>
        </form>
      </DialogContent>
    </Dialog>
  );
}
