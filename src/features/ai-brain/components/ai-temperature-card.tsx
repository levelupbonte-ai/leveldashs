'use client';

import { useQueryClient, useSuspenseQuery } from '@tanstack/react-query';
import { useTranslations } from 'next-intl';
import { useState } from 'react';
import { toast } from 'sonner';
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from '@/components/ui/card';
import { Slider } from '@/components/ui/slider';
import { useErrorMessage } from '@/hooks/use-error-message';
import { createClient } from '@/lib/supabase/client';
import { aiBrainKeys, aiTemperaturesQueryOptions } from '../api/queries';
import { saveTemperature } from '../api/service';
import { AI_TEMPERATURE_KEYS, AI_TEMPERATURE_MAX, type AiTemperatureKey } from '../api/types';

const first = (v: number | readonly number[]) => (typeof v === 'number' ? v : (v[0] ?? 0));
const level = (v: number) => (v <= 0.3 ? 'steady' : v <= 0.7 ? 'balanced' : 'creative');

/**
 * How free each AI is in its answers: low gives steady, predictable answers;
 * high gives more varied, creative ones. Saved when the slider is released;
 * the AIs use it from their next answer (within a minute).
 */
export function AiTemperatureCard() {
  const t = useTranslations('aiBrain.temperature');
  const errorMessage = useErrorMessage();
  const queryClient = useQueryClient();
  const { data } = useSuspenseQuery(aiTemperaturesQueryOptions(createClient()));
  const [draft, setDraft] = useState<Partial<Record<AiTemperatureKey, number>>>({});
  const saved = Object.fromEntries(data.map((r) => [r.key, r.temperature])) as Partial<
    Record<AiTemperatureKey, number>
  >;

  const save = async (key: AiTemperatureKey, value: number) => {
    try {
      await saveTemperature(createClient(), key, value);
      toast.success(t('saved'));
      await queryClient.invalidateQueries({ queryKey: aiBrainKeys.temperatures() });
    } catch (error) {
      toast.error(errorMessage(error));
    } finally {
      setDraft((d) => {
        const next = { ...d };
        delete next[key];
        return next;
      });
    }
  };

  return (
    <Card>
      <CardHeader>
        <CardTitle>{t('title')}</CardTitle>
        <CardDescription>{t('description')}</CardDescription>
      </CardHeader>
      <CardContent className='grid gap-6 md:grid-cols-2'>
        {AI_TEMPERATURE_KEYS.filter((key) => saved[key] !== undefined).map((key) => {
          const value = draft[key] ?? saved[key] ?? 0;
          return (
            <div key={key} className='space-y-2'>
              <div className='flex items-baseline justify-between gap-3'>
                <p id={`temp-${key}`} className='text-sm font-medium'>
                  {t(`keys.${key}`)}
                </p>
                <span className='text-muted-foreground text-xs tabular-nums'>
                  {value.toFixed(1)} · {t(`levels.${level(value)}`)}
                </span>
              </div>
              <Slider
                aria-labelledby={`temp-${key}`}
                min={0}
                max={AI_TEMPERATURE_MAX}
                step={0.1}
                value={[value]}
                onValueChange={(v) => setDraft((d) => ({ ...d, [key]: first(v) }))}
                onValueCommitted={(v) => void save(key, Math.round(first(v) * 10) / 10)}
              />
              <p className='text-muted-foreground text-xs'>{t(`hints.${key}`)}</p>
            </div>
          );
        })}
      </CardContent>
    </Card>
  );
}
