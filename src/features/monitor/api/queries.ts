import type { SupabaseClient } from '@supabase/supabase-js';
import { queryOptions } from '@tanstack/react-query';
import { siteKeys } from '@/features/site/api/queries';
import { getSiteHealth } from './service';

export const monitorKeys = {
  all: (websiteId: string) => [...siteKeys.website(websiteId), 'monitor'] as const,
  health: (websiteId: string) => [...monitorKeys.all(websiteId), 'health'] as const
};

export const siteHealthQueryOptions = (db: SupabaseClient, websiteId: string) =>
  queryOptions({
    queryKey: monitorKeys.health(websiteId),
    queryFn: () => getSiteHealth(db, websiteId),
    staleTime: 60 * 1000,
    refetchInterval: 2 * 60 * 1000
  });
