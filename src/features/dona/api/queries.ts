import { queryOptions } from '@tanstack/react-query';
import type { SupabaseClient } from '@supabase/supabase-js';
import { getDonaState } from './service';

export const donaKeys = {
  all: ['dona'] as const,
  detail: (websiteId: string) => [...donaKeys.all, 'detail', websiteId] as const
};

export const donaQueryOptions = (db: SupabaseClient, websiteId: string) =>
  queryOptions({
    queryKey: donaKeys.detail(websiteId),
    queryFn: () => getDonaState(db, websiteId),
    staleTime: 15 * 1000
  });
