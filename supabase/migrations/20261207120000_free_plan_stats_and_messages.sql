-- Free plan = statistics and messages (owner decision, 2026-12-07): hosting
-- stays (free LevelStudio sites), the AI assistant is for paid plans, and
-- storage drops to 100 MB. A per-client allowance (private.org_storage_allowance)
-- still wins over the plan, as before.
update public.plans
set features = array['website_hosting', 'analytics', 'forms_inbox'],
    limits = limits || '{"media_mb": 100, "assistant_requests_month": 0}'::jsonb
where key = 'free';
