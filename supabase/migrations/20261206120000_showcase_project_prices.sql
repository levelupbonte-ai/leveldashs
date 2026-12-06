-- Showcase: a price on each portfolio project ("a site like this: from X USD"),
-- or "on quote", plus the plan we recommend for that kind of site.
-- Edited from the Case studies collection (dashboard and HQ). docs/offer.md.

ALTER TABLE public.showcase_projects
  ADD COLUMN IF NOT EXISTS price_mode text NOT NULL DEFAULT 'none'
    CHECK (price_mode IN ('none', 'fixed', 'quote')),
  ADD COLUMN IF NOT EXISTS price_from integer
    CHECK (price_from IS NULL OR (price_from >= 50 AND price_from <= 100000)),
  ADD COLUMN IF NOT EXISTS recommended_plan text NOT NULL DEFAULT 'none'
    CHECK (recommended_plan IN ('none', 'starter', 'pro', 'business')),
  ADD COLUMN IF NOT EXISTS price_note_en text CHECK (char_length(price_note_en) <= 300),
  ADD COLUMN IF NOT EXISTS price_note_fr text CHECK (char_length(price_note_fr) <= 300);

-- A fixed price needs an amount.
ALTER TABLE public.showcase_projects
  DROP CONSTRAINT IF EXISTS showcase_projects_price_fixed_amount,
  ADD CONSTRAINT showcase_projects_price_fixed_amount
    CHECK (price_mode <> 'fixed' OR price_from IS NOT NULL);

-- Owner decision 2026-12-06: Final Stop (already bought) and Aurelia on quote,
-- the others at their usual build price (docs/offer.md, site-pricing.ts).
UPDATE public.showcase_projects p SET
  price_mode = v.mode, price_from = v.amount, recommended_plan = v.plan
FROM (VALUES
  ('final-stop', 'quote', NULL::integer, 'pro'),
  ('aurelia', 'quote', NULL, 'pro'),
  ('blackpater', 'quote', NULL, 'business'),
  ('levelmovie', 'quote', NULL, 'business'),
  ('essntl', 'fixed', 875, 'pro'),
  ('houseofvahn', 'fixed', 1000, 'pro'),
  ('antojoslocos', 'fixed', 900, 'starter'),
  ('mdsj', 'fixed', 750, 'starter'),
  ('elikia', 'fixed', 750, 'starter'),
  ('jenna', 'fixed', 550, 'starter')
) AS v(slug, mode, amount, plan)
WHERE p.slug = v.slug
  AND p.website_id = 'ws_6e797257f5b32b86';
