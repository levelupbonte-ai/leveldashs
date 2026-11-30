import type { SupabaseClient } from '@supabase/supabase-js';
import { queryOptions } from '@tanstack/react-query';
import { listBrain } from './service';

export const aiBrainKeys = {
  all: ['ai-brain'] as const,
  list: () => [...aiBrainKeys.all, 'list'] as const
};

export const aiBrainQueryOptions = (db: SupabaseClient) =>
  queryOptions({
    queryKey: aiBrainKeys.list(),
    queryFn: () => listBrain(db)
  });
