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

## What we sell: three products (owner decision, 2026-12-18)

Three different products, shown as such everywhere. Display rule: **one price
visible at a time, always tied to one product and one visitor path**, never a
shop-like grid of prices, no toggles inside plans.

| # | Product | Price | For whom |
| --- | --- | --- | --- |
| 1 | **Dona alone** (plan key `dona`) | 29 USD / month | a business that has its own site and only wants Dona: a quota of conversations, messages by e-mail, a simple list of conversations. No bookings, no statistics, no reviews, no full dashboard |
| 2 | **The platform**: Dashboard alone (`dashboard`, no AI) · **Essential** (`starter`: dashboard + Dona + bookings) · **Pro** (`pro`: team, client e-mails, higher limits) · **Custom** (on quote: large AI volume, special needs) · **Free** (`free`: see your messages, nothing else; the fallback after a rental or a cancellation) | 29 · 49 · 99 USD / month · quote · 0 | sites we built and existing sites |
| 3 | **The website**, bought or rented until it is yours | Simple from 750 USD, or 149 setup + 45 / month x 15 · Business from 1,300 USD, or 149 setup + 85 / month x 15 · Custom / e-commerce on quote | no site yet, or a site to redo |

- Website and dashboard are two products billed apart: Dona and the dashboard
  are optional with a site, never forced. A site we built gets **one month of
  the dashboard free** as a trial; after that the client pays a plan or stays on Free.
- **Hosting is included in every plan** (Free and Dona alone too) for a site we
  built, and in the rent while renting. A site is only switched off by the
  rental pause. Dona alone on a site hosted elsewhere does not host that site.
- **Rental**: no commitment; a payment 15 days late pauses the site (reminders
  on days 1, 7 and 14), paying again reactivates it; the site is the client's
  (domain, content, design) only after the 15th payment; paying the balance
  early makes it theirs at once, without penalty.
- The source code of Dona and the dashboard is never included; a buy-out is
  possible on request, paid, with a written contract.
- **Premium** (key `business`, 199 USD) is no longer offered: `listed = false`
  keeps it at its price for the organizations already on it. Existing clients
  keep their price and features (never changed without their agreement).
- Names: Essential / Pro / Custom only for the platform; Simple / Business /
  Custom only for website sizes. "Starter" and "Premium" are not shown.

Not products (owner decision, 2026-12-03):

- **LevelStudio** is Dona's free workspace (chat + canvas, see Direction above), not a second
  business. Credits (5 USD / 50) are a convenience.
- **Dona** is the name and face of our AI everywhere (LevelStudio, the dashboard,
  client portals). Since 2026-12-18 she is also sold alone (product 1).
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

Every page of the main site and the sales Dona read them from
`public.levelup_offer()` (migration `20261226100000_three_products_offer.sql`);
nothing else may write a price.

| What | Price | Where it lives |
| --- | --- | --- |
| Dona alone (key `dona`) | 29 USD / month | `public.plans` (listed = false until the dashboard limits it; set up by the team) |
| Dashboard alone (key `dashboard`) | 29 USD / month | `public.plans` (same) |
| **Essential** (key `starter`) | 49 USD / month, bookings included | `public.plans` |
| **Pro** (key `pro`) | 99 USD / month | `public.plans` |
| Custom plan | on quote | `levelup_offer().custom_plan` |
| **Free** (key `free`) | 0 | `public.plans` |
| Premium (key `business`) | 199 USD / month, existing clients only | `public.plans` (listed = false) |
| Website, buy | Simple from 750 USD, Business from 1,300 USD, Custom on quote | `private.rental_size_prices` (`buy_from`) |
| Website, rent | 149 USD setup + 45 (Simple) or 85 (Business) USD / month, 15 months to own; Custom on quote | `private.rental_size_prices`, `levelup_offer().rental` |
| Rental rules | pause after 15 days late, reminders days 1 / 7 / 14, no early-payoff penalty, 1 month dashboard trial | `levelup_offer().rules` |
| Dona conversations per month | Dona alone 100, Essential 100, Pro 500 (to confirm after measuring the real cost per conversation) | `public.plans.limits.dona_visitor_conversations_month`; a per-site allowance in `private.dona_allowance` wins |
| AI draft in LevelStudio | free (60 credits once per account) | LevelStudio |
| LevelStudio credits | 5 USD for 50 credits | `private.studio_credit_pack` |
| Price of a portfolio project + recommended plan | per project | `public.showcase_projects` (price_mode, price_from, recommended_plan) |

- `plans.listed = false` keeps a plan for the organizations already on it
  (renewals keep working) without offering it.
- Retired: the "from 500 USD" build, the 24-month rental with a 12-month
  commitment, Premium for new clients, the paid human demo (19 USD), the 11 USD
  team improvement, "Secure + Care" and "Premium Care".

## The client journey

1. Free draft in LevelStudio (or "Start a project" on the website).
2. "I want this site for real": the project request reaches the team.
3. The studio shows the estimate (base + each chosen feature, from the website
   prices above), an AI explanation and the recommended plan; the team confirms
   the quote. The client buys the site or rents it (15 months to own).
4. A built site comes with **1 month of the dashboard free** as a trial. After
   that the client picks Dona alone, Dashboard, Essential or Pro, or stays on
   Free, billed in the dashboard.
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
