-- The Dashboard plan (29 $/month, no AI) is shown in Billing next to
-- Essential and Pro (owner decision, 2026-12-31: "the dashboard starts at
-- 29 $"). Its limits already keep Dona off (dona_level_max 0,
-- dona_visitor_conversations_month 0, no ai_assistant feature), so it can be
-- picked and paid like the other listed plans.
-- levelup_offer() is unchanged: it already shows it as "dashboard_only" and
-- keeps it out of the plans-with-Dona list.
-- Dona alone (key 'dona') stays unlisted: its price is on request.

update public.plans
set listed = true
where key = 'dashboard' and active;
