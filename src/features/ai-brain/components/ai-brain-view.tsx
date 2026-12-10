'use client';

import { useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import { useFormatter, useTranslations } from 'next-intl';
import { useMemo, useState } from 'react';
import { toast } from 'sonner';
import * as z from 'zod';
import { Icons } from '@/components/icons';
import { Badge } from '@/components/ui/badge';
import { Button } from '@/components/ui/button';
import { Card, CardContent } from '@/components/ui/card';
import {
  Empty,
  EmptyDescription,
  EmptyHeader,
  EmptyMedia,
  EmptyTitle
} from '@/components/ui/empty';
import { FieldGroup } from '@/components/ui/field';
import {
  Sheet,
  SheetContent,
  SheetDescription,
  SheetFooter,
  SheetHeader,
  SheetTitle
} from '@/components/ui/sheet';
import { Switch } from '@/components/ui/switch';
import { useErrorMessage } from '@/hooks/use-error-message';
import { useAppForm } from '@/lib/form';
import { createClient } from '@/lib/supabase/client';
import { useFields } from '@/lib/validation/use-fields';
import { aiBrainKeys, aiBrainQueryOptions } from '../api/queries';
import { AiTemperatureCard } from './ai-temperature-card';
import { deleteBrain, saveBrain, setBrainEnabled } from '../api/service';
import {
  BRAIN_PRIORITIES,
  BRAIN_SCOPES,
  type BrainInstruction,
  type BrainScope
} from '../api/types';

const priorityKey = (p: number) => (p >= 100 ? 'max' : p >= 50 ? 'high' : 'normal');

/**
 * The AI brain: instructions the LevelUp team gives its AIs (Dona in
 * LevelStudio, the dashboard assistant, the client-portal assistant). They
 * follow them first, from their next message.
 */
export function AiBrainView() {
  const t = useTranslations('aiBrain');
  const format = useFormatter();
  const errorMessage = useErrorMessage();
  const queryClient = useQueryClient();
  const { data } = useSuspenseQuery(aiBrainQueryOptions(createClient()));
  const [editing, setEditing] = useState<BrainInstruction | null | undefined>(undefined);
  const [confirmDelete, setConfirmDelete] = useState<string | null>(null);
  const refresh = () => queryClient.invalidateQueries({ queryKey: aiBrainKeys.all });

  const toggle = async (item: BrainInstruction, enabled: boolean) => {
    try {
      await setBrainEnabled(createClient(), item.id, enabled);
      toast.success(enabled ? t('turnedOn') : t('turnedOff'));
      void refresh();
    } catch (error) {
      toast.error(errorMessage(error));
    }
  };

  const remove = async (id: string) => {
    try {
      await deleteBrain(createClient(), id);
      toast.success(t('deleted'));
      setConfirmDelete(null);
      void refresh();
    } catch (error) {
      toast.error(errorMessage(error));
    }
  };

  return (
    <div className='space-y-4'>
      <div className='flex flex-wrap items-start justify-between gap-3'>
        <div className='max-w-2xl space-y-1'>
          <p className='text-muted-foreground text-sm'>{t('intro')}</p>
          <p className='text-muted-foreground text-xs'>{t('noSecrets')}</p>
        </div>
        <Button onClick={() => setEditing(null)}>
          <Icons.add aria-hidden />
          {t('new')}
        </Button>
      </div>

      <AiTemperatureCard />

      {data.length === 0 ? (
        <Empty className='border'>
          <EmptyHeader>
            <EmptyMedia variant='icon'>
              <Icons.brain />
            </EmptyMedia>
            <EmptyTitle>{t('emptyTitle')}</EmptyTitle>
            <EmptyDescription>{t('emptyDescription')}</EmptyDescription>
          </EmptyHeader>
        </Empty>
      ) : (
        <ul className='grid gap-3 lg:grid-cols-2'>
          {data.map((item) => (
            <li key={item.id}>
              <Card className={`h-full gap-2 py-4 ${item.enabled ? '' : 'opacity-60'}`}>
                <CardContent className='space-y-3 px-4 text-sm'>
                  <div className='flex items-start justify-between gap-3'>
                    <div className='min-w-0 space-y-1'>
                      <p className='font-medium'>{item.title}</p>
                      <div className='flex flex-wrap items-center gap-1.5'>
                        <Badge variant='secondary'>{t(`scopes.${item.scope}`)}</Badge>
                        {item.priority > 0 && (
                          <Badge variant={item.priority >= 100 ? 'default' : 'outline'}>
                            {t(`priorities.${priorityKey(item.priority)}`)}
                          </Badge>
                        )}
                      </div>
                    </div>
                    <Switch
                      checked={item.enabled}
                      onCheckedChange={(v) => void toggle(item, v)}
                      aria-label={t('enabled')}
                    />
                  </div>
                  <p className='text-muted-foreground line-clamp-5 whitespace-pre-wrap'>
                    {item.body}
                  </p>
                  <div className='flex flex-wrap items-center justify-between gap-2'>
                    <span className='text-muted-foreground text-xs'>
                      {t('updated', {
                        date: format.dateTime(new Date(item.updated_at), {
                          dateStyle: 'medium',
                          timeStyle: 'short'
                        })
                      })}
                    </span>
                    <div className='flex items-center gap-2'>
                      {confirmDelete === item.id ? (
                        <>
                          <Button size='sm' variant='ghost' onClick={() => setConfirmDelete(null)}>
                            {t('cancel')}
                          </Button>
                          <Button
                            size='sm'
                            variant='destructive'
                            onClick={() => void remove(item.id)}
                          >
                            {t('confirmDelete')}
                          </Button>
                        </>
                      ) : (
                        <>
                          <Button
                            size='sm'
                            variant='ghost'
                            onClick={() => setConfirmDelete(item.id)}
                          >
                            <Icons.trash aria-hidden />
                            {t('delete')}
                          </Button>
                          <Button size='sm' variant='outline' onClick={() => setEditing(item)}>
                            <Icons.edit aria-hidden />
                            {t('edit')}
                          </Button>
                        </>
                      )}
                    </div>
                  </div>
                </CardContent>
              </Card>
            </li>
          ))}
        </ul>
      )}

      <Sheet open={editing !== undefined} onOpenChange={(open) => !open && setEditing(undefined)}>
        <SheetContent className='w-full overflow-y-auto sm:max-w-xl'>
          <SheetHeader>
            <SheetTitle>{editing ? t('editTitle') : t('newTitle')}</SheetTitle>
            <SheetDescription>{t('sheetDescription')}</SheetDescription>
          </SheetHeader>
          {editing !== undefined && (
            <BrainForm
              item={editing}
              onDone={() => {
                setEditing(undefined);
                void refresh();
              }}
              onCancel={() => setEditing(undefined)}
            />
          )}
        </SheetContent>
      </Sheet>
    </div>
  );
}

function BrainForm({
  item,
  onDone,
  onCancel
}: {
  item: BrainInstruction | null;
  onDone: () => void;
  onCancel: () => void;
}) {
  const t = useTranslations('aiBrain');
  const f = useFields();
  const errorMessage = useErrorMessage();

  const schema = useMemo(
    () =>
      z.object({
        title: f.text(120, { min: 1 }),
        body: f.text(4000, { min: 1, multiline: true }),
        scope: z.enum(BRAIN_SCOPES),
        priority: z.enum(['0', '50', '100']),
        enabled: z.boolean()
      }),
    [f]
  );

  const form = useAppForm({
    defaultValues: {
      title: item?.title ?? '',
      body: item?.body ?? '',
      scope: (item?.scope ?? 'all') as BrainScope,
      priority: String(item ? (item.priority >= 100 ? 100 : item.priority >= 50 ? 50 : 0) : 0) as
        | '0'
        | '50'
        | '100',
      enabled: item?.enabled ?? true
    },
    validators: { onSubmit: schema },
    onSubmit: async ({ value }) => {
      const v = schema.parse(value);
      try {
        await saveBrain(createClient(), item?.id ?? null, {
          title: v.title,
          body: v.body,
          scope: v.scope,
          priority: Number(v.priority),
          enabled: v.enabled
        });
        toast.success(t('saved'));
        onDone();
      } catch (error) {
        toast.error(errorMessage(error));
      }
    }
  });

  return (
    <form
      onSubmit={(e) => {
        e.preventDefault();
        void form.handleSubmit();
      }}
      className='flex flex-col gap-4 px-4 pb-4'
    >
      <FieldGroup>
        <form.AppField
          name='title'
          children={(field) => (
            <field.TextField
              label={t('title')}
              placeholder={t('titlePlaceholder')}
              maxLength={120}
              required
            />
          )}
        />
        <form.AppField
          name='body'
          children={(field) => (
            <field.TextareaField
              label={t('body')}
              description={t('bodyHint')}
              placeholder={t('bodyPlaceholder')}
              rows={10}
              maxLength={4000}
              required
            />
          )}
        />
        <div className='grid gap-4 sm:grid-cols-2'>
          <form.AppField
            name='scope'
            children={(field) => (
              <field.SelectField
                label={t('scope')}
                options={BRAIN_SCOPES.map((s) => ({ value: s, label: t(`scopes.${s}`) }))}
              />
            )}
          />
          <form.AppField
            name='priority'
            children={(field) => (
              <field.SelectField
                label={t('priority')}
                options={BRAIN_PRIORITIES.map((p) => ({
                  value: String(p),
                  label: t(`priorities.${priorityKey(p)}`)
                }))}
              />
            )}
          />
        </div>
        <form.AppField
          name='enabled'
          children={(field) => (
            <field.SwitchField label={t('enabled')} description={t('enabledHint')} />
          )}
        />
      </FieldGroup>
      <SheetFooter className='flex-row justify-end gap-2 px-0'>
        <Button type='button' variant='outline' onClick={onCancel}>
          {t('cancel')}
        </Button>
        <form.AppForm>
          <form.SubmitButton>{t('save')}</form.SubmitButton>
        </form.AppForm>
      </SheetFooter>
    </form>
  );
}
