# The LevelUp offer

One sentence (owner decision, 2026-12-08): **LevelUp gives a business that
already has a website Dona and one dashboard to run it: Dona answers its
visitors, takes bookings and brings back every message, without rebuilding the
site.** We can also build or redo the site, but that is the second product.

## Direction (owner decision, 2026-12-08)

- **Priority customer: businesses that already have a website** (Wix,
  WordPress, Shopify, Webflow, HTML). The main product is the dashboard
  subscription with Dona, self-serve: sign up, paste one line, pay the plan.
  No team time needed to start.
- **Dona is the reason to pay.** A connected site alone gets statistics, SEO
  tags and hosted forms, which Wix or Shopify already give. What they don't
  give: an assistant on the site that knows the business, answers visitors 24/7,
  books appointments and passes messages to the owner. So the visitor Dona
  (`docs/dona-plan.md`) is part of the launch product, not a later extra.
- **LevelStudio is Dona's workspace, and she builds there again** (owner
  decision, 2026-12-10, after testing: "Dona construit tellement bien, on le
  laisse aussi pour les constructions"). The chat + preview interface stays.
  A visitor describes the business or picks an example; Dona builds a preview,
  an idea of the future site, and edits it on request. The team builds the real
  site (product 2). The showcase links to it (menu, footer, the home prompt box
  that opens LevelStudio with the brief). Say "Dona shows you an idea of your
  future site", never "the AI builds your final site".
- **The portfolio and templates** (all made by the owner) stay as proof of
  quality for the second product, website builds.
- **One story on the showcase**: existing site + Dona + dashboard first, website
  builds second, developers in the footer. No security claims (see below).

## What we sell: two things, nothing else

| # | Product | Price | For whom |
| --- | --- | --- | --- |
| 1 | **The dashboard subscription, with Dona** | Free · 39 · 99 · 199 USD / month | **existing sites first** (Wix, WordPress, Shopify, Webflow, HTML) connected with the LevelUp tag, and the sites we build |
| 2 | **A website built by the team** | from 500 USD, once | no site yet, or a site to redo |

Not products (owner decision, 2026-12-03):

- **LevelStudio** is Dona's free workspace (chat + canvas, see Direction above), not a second
  business. Credits (5 USD / 50) are a convenience.
- **Dona** is the name and face of our AI everywhere (LevelStudio, the dashboard,
  client portals). It is part of the products, never sold on its own.
- **Black Pater, Final Stop…** are clients and showcases.
- **Website security checks** are not offered (owner decision, 2026-12-07): no
  review or audit of a client's site is sold or promised.
- **Templates and portfolio projects** (Aurelia, House of Vahn, ELIKIA…) show what
  we can build.

### Existing sites (product 2 without product 1)

- The owner of an existing site pastes **one line** (the LevelUp tag, `docs/ecosystem-api.md`)
  in their site builder's custom-code field. The `ws_…` id in it is public, never a
  secret; it only works on the site's own domain.
- At installation the team marks the zones the client should be able to change
  (logo, hero image, hours, contact…) with `data-lu` attributes. After that the
  client edits them from the dashboard. Everything else stays in their own tool:
  we run the site, we don't replace it.
- Selling it needs: a self-serve "Connect your site" page, the free-plan limits,
  and per-site statistics.

### Connections page (dashboard)

One card per service, the client connects their own accounts:

- **Square**: "Connect Square" (OAuth). We never see their password.
- **Stripe**: an API key for now (restricted key), stored server-side, encrypted,
  never shown again.
- **GitHub**: "Connect GitHub", for sites we build or host.
- **Their website**: the tag line with a "Connected" light.
- Later: Google Business Profile, Instagram.

Everything else serves that:

- **LevelStudio** (studio.levelup-ecosystem.com) is how people discover us: a
  free AI draft of their site in minutes. It is not a second business.
- **The dashboard** is the client's space, included in their monthly plan.
- Client sites (Black Pater, Final Stop…) are clients and showcases, not products.

## Prices (the only ones)

| What | Price | Where it lives |
| --- | --- | --- |
| AI draft in LevelStudio | free (60 credits once per account) | LevelStudio |
| LevelStudio credits | 5 USD for 50 credits | `private.studio_credit_pack` |
| Website build | **from 500 USD** (event pages from 250 USD), estimated from what the client picks in "Start a project" | showcase `src/lib/site-pricing.ts` |
| Custom systems / anything bigger | quote confirmed by the team | — |
| Price of a portfolio project ("a site like this: from X USD", or on quote) + recommended plan | per project, set by the team | `public.showcase_projects` (price_mode, price_from, recommended_plan), edited in Case studies (dashboard and HQ) |
| **Pro included with a website build** | the first **month** of Pro free, then the client picks a plan (or stays on Free) | showcase `src/lib/site-pricing.ts` (`PRO_MONTHS_INCLUDED`); applied as a 100 % Pro discount for 1 month in HQ > Billing > Discounts |
| **Free** plan (key `free`) | 0: every new site starts here. Statistics and messages only (hosting kept for free LevelStudio sites), no AI assistant, 100 MB storage (owner decision, 2026-12-07; migration `20261207120000`) | `public.plans` |
| **Essential** plan (key `starter`) | 39 USD / month | `public.plans` |
| **Pro** plan (key `pro`) | 99 USD / month | `public.plans` |
| **Premium** plan (key `business`) | 199 USD / month | `public.plans` |
| **Dona on the client's site** (visitor conversations per month, included, never an add-on) | Free 0, Essential 100, Pro 500, Premium 2,000 (starting amounts, to confirm after the lot 2 test) | `public.plans.limits.dona_visitor_conversations_month` (migration `20261209100000`); a per-site allowance in `private.dona_allowance` wins |

- Monthly plans are read from `public.plans` everywhere: the dashboard billing
  page, invoices and the public pricing page (`public.levelup_offer()`, which
  returns the active, listed, paid plans). The three paid plans are the same on
  the website and in the dashboard; change them only here and in `public.plans`.
- `plans.listed = false` keeps a plan for the organizations already on it
  (renewals keep working) without offering it.
- Retired: the paid human demo (19 USD, see `human-demo.md`), the 11 USD team
  improvement (never built), the "Secure + Care" bundle and "Premium Care".

## The client journey

1. Free draft in LevelStudio (or "Start a project" on the website).
2. "I want this site for real": the project request reaches the team.
3. The studio shows the estimate (from 500 USD: base + each chosen feature),
   an AI explanation and the recommended plan; the team confirms the quote.
4. A built site comes with **1 month of Pro free** (owner decision, 2026-12-07,
   replacing the 3 months decided on 2026-12-06: no build price plus a subscription
   from day one). After that the client picks
   Essential, Pro or Premium, or stays on Free, billed in the dashboard.
5. Portfolio projects show their price (or "on quote") and the plan we recommend,
   so a visitor knows what a site like this costs. Projects already bought by a
   client (Final Stop) and bespoke ones (Aurelia, Black Pater, LevelMovie) are on quote.

## Picking a plan (owner decision, 2026-12-07)

Account first, payment when the client needs it; nobody waits for the team.

1. Every "Start with this plan" button on levelup-ecosystem.com (Free included)
   goes to `dashboard.levelup-ecosystem.com/start?plan=<key>`. It remembers a paid
   plan for a week (cookie `lu_plan`, only a wish) and sends the visitor to sign-up,
   onboarding or Billing.
2. After sign-up and the profile, onboarding asks how they get a site in: connect
   an existing site (`/auth/connect`, instant), a LevelUp code for a site the team
   built (`/auth/activate`), or no site yet (LevelStudio, or Start a project).
   The old access request reviewed by the team is gone; only a rejected request
   keeps its page.
3. In the dashboard a banner offers "Activate Pro"; Billing `?plan=pro` opens its
   payment at once. Until they pay, the organization is on Free.

## Rules

- A new price is added here first, then in the one place listed above. Never
  hard-code a plan price in a page.
- The goal for now: 5 paying clients (build + plan). New features must serve
  that journey.
