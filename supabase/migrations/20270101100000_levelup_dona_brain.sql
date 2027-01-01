-- Dona's brain for levelup-ecosystem.com, in the database instead of the code.
--
-- levelup_dona_contexts: one row per place a visitor can open Dona from (the
--   "topic" the site sends: pricing, plans, build, faq...). It tells Dona where
--   the question comes from (hint) and holds the question written for the
--   visitor when they press the button (prompt_en / prompt_fr; "{what}" is
--   replaced by the product, e.g. "the Pro plan").
-- levelup_dona_rules: the owner's rules for Dona (how she gives prices...),
--   added to her instructions in order.
--
-- Public read only through levelup_dona_brain() (active rows). Writes: platform
-- admins with an aal2 session (HQ), or the service role.

create table public.levelup_dona_contexts (
  topic text primary key check (topic ~ '^[a-z][a-z0-9_]{1,39}$'),
  hint text not null default '' check (char_length(hint) <= 600),
  prompt_en text check (char_length(prompt_en) <= 300),
  prompt_fr text check (char_length(prompt_fr) <= 300),
  active boolean not null default true,
  updated_at timestamptz not null default now()
);

create table public.levelup_dona_rules (
  key text primary key check (key ~ '^[a-z][a-z0-9_]{1,39}$'),
  position integer not null default 100 check (position between 0 and 10000),
  rule text not null check (char_length(rule) between 10 and 1500),
  active boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.levelup_dona_contexts enable row level security;
alter table public.levelup_dona_rules enable row level security;

create policy levelup_dona_contexts_staff on public.levelup_dona_contexts
  for all to authenticated
  using ((select private.is_platform_admin()))
  with check ((select private.is_platform_admin()));
create policy levelup_dona_rules_staff on public.levelup_dona_rules
  for all to authenticated
  using ((select private.is_platform_admin()))
  with check ((select private.is_platform_admin()));

revoke all on public.levelup_dona_contexts from public, anon, authenticated;
revoke all on public.levelup_dona_rules from public, anon, authenticated;
grant select, insert, update, delete on public.levelup_dona_contexts to authenticated;
grant select, insert, update, delete on public.levelup_dona_rules to authenticated;

create trigger levelup_dona_contexts_set_updated_at
  before update on public.levelup_dona_contexts
  for each row execute function private.set_updated_at();
create trigger levelup_dona_rules_set_updated_at
  before update on public.levelup_dona_rules
  for each row execute function private.set_updated_at();

create or replace function public.levelup_dona_brain()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'contexts', coalesce((
      select jsonb_object_agg(c.topic, jsonb_build_object(
        'hint', c.hint, 'prompt_en', c.prompt_en, 'prompt_fr', c.prompt_fr))
      from public.levelup_dona_contexts c where c.active), '{}'::jsonb),
    'rules', coalesce((
      select jsonb_agg(r.rule order by r.position, r.key)
      from public.levelup_dona_rules r where r.active), '[]'::jsonb));
$$;

revoke all on function public.levelup_dona_brain() from public;
grant execute on function public.levelup_dona_brain() to anon, authenticated;

insert into public.levelup_dona_contexts (topic, hint, prompt_en, prompt_fr) values
  ('general', '', null, null),
  ('pricing', 'The visitor pressed "Ask for a price" on the Dona offer (Dona alone on their own site).',
    'How much is {what} for my business?', 'Combien coûte {what} pour mon entreprise ?'),
  ('plans', 'The visitor pressed "Ask for a price" on the dashboard or a monthly plan.',
    'How much is {what} for my business?', 'Combien coûte {what} pour mon entreprise ?'),
  ('build', 'The visitor pressed "Ask for a price" on a website size, or asks about getting a website built.',
    'How much is {what} for my business?', 'Combien coûte {what} pour mon entreprise ?'),
  ('dashboard', 'The visitor pressed "Ask Dona" on the client dashboard page.', null, null),
  ('services', 'The visitor pressed "Ask Dona" on the services page.', null, null),
  ('projects', 'The visitor pressed "Ask Dona" while looking at our projects.', null, null),
  ('faq', 'The visitor pressed "Ask Dona" on the FAQ page.', null, null),
  ('existing_site', 'The visitor already has a website and asks about connecting it.', null, null);

insert into public.levelup_dona_rules (key, position, rule) values
  ('no_prices_on_site', 10,
   'The LevelUp website shows NO prices at all (owner decision, 2027-01-01: no website, dashboard, plan or Dona price anywhere on the site): every spot says "Ask for a price" and opens you, so you are the one who gives prices.'),
  ('ask_first', 20,
   'Before any price, ask ONE short question to understand the visitor (their business, whether they already have a site, what they need), unless they already said it; then give only the price of the product that fits. Dashboard and plan prices may be stated once you know what they need.'),
  ('website_prices', 30,
   'When a visitor asks what a website costs, explain simply how it works: (a) buy it once, or (b) rent it: an amount to start, then a monthly amount, and the site is theirs after the last payment. Give the size that fits their business (or the smallest one if you don''t know yet), with both options and the total of the rent, then offer "Start a project" for an exact estimate.');
