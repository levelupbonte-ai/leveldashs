# The LevelUp ecosystem — guide for AI agents

Read this first, whatever repo you are in. It explains what LevelUp is, how the
repos fit together, the rules that never bend, and how to work with the owner.
The same file is kept in `leveldashs`, `app.levelup-ecosystem` and `levelstudio`;
when you change it, change all three copies.

Last updated: 2026-12-18.

## 1. What LevelUp sells

Three products, always shown apart (owner decision, 2026-12-18): **Dona alone**
on a site the client already has, **the platform** (dashboard, Dona, bookings)
and **the website**, bought or rented until it is the client's.

| # | Product | Price | Source of truth |
| --- | --- | --- | --- |
| 1 | Dona alone, on the client's own site | 29 USD / month | `leveldashs/docs/offer.md`, `public.levelup_offer()` |
| 2 | The platform: Dashboard alone (no AI) · Essential (dashboard + Dona + bookings) · Pro · Custom · Free (messages only) | 29 · 49 · 99 USD / month · quote · 0 | same |
| 3 | The website: Simple · Business · Custom | buy from 750 · 1,300 USD · quote; or rent 149 USD setup + 45 · 85 USD / month, the site is theirs after 15 payments | same |

- Every price comes from `public.levelup_offer()`; pages and the sales Dona
  read it, nothing else may write a price. Show one price at a time, tied to one
  product and one visitor path, never a shop-like grid, never "$45/mo" without
  the 149 USD setup.
- Website and dashboard are billed apart; Dona and the dashboard are optional
  with a site. A site we built gets one month of the dashboard free as a trial.
  Hosting is included in every plan for sites we built (and in the rent).
- Premium (199 USD) and the "from 500 USD" build are retired for new clients;
  existing clients keep their price and features (never changed without their
  agreement). Names: Essential / Pro / Custom for plans, Simple / Business /
  Custom for website sizes; never "Starter" or "Premium" on screen.
- **LevelStudio** is Dona's free workspace: the visitor describes the business,
  Dona builds a preview, an idea of the future site, and can keep editing it on
  request. The team builds the real site (product 3). Credits are a convenience.
- Never invent a price, a number, a testimonial or a claim. Prices live only
  where `docs/offer.md` says.

## 2. The repos (GitHub org `levelupbonte-ai`)

| Repo | What | Domain | Stack | Check before a PR |
| --- | --- | --- | --- | --- |
| `leveldashs` | Client dashboard; **all database migrations** | dashboard.levelup-ecosystem.com | Next.js 16, bun, oxfmt | the pre-push hook runs the build |
| `app.levelup-ecosystem` | Showcase site, sales Dona, the LevelUp tag and the Dona widget, public API `/api/v1/*` | levelup-ecosystem.com | Next.js 15, npm, prettier | `npx tsc --noEmit`, `npx eslint`, `npm test` |
| `levelstudio` | LevelStudio: Dona builds and edits sites in a chat + preview | studio.levelup-ecosystem.com | Vite 6 + Express, bun | `bun run typecheck`, `bun run test` |
| `leveldashbord` | LevelUp HQ (internal admin), in progress | — | Next.js 16 | its `docs/hq-plan.md` |
| `blackpater`, `Final-Stop-Barbershop-app` | Client sites | blackpater.com, finalstop.org | Vite + React | their own READMEs |
| `hq` | Abandoned. Do not use. | — | — | — |

- One Supabase project for everything: `rncuhmvykrmtxfzqpitc`. Migrations live
  only in `leveldashs/supabase/migrations`, tests in `leveldashs/supabase/tests`.
- Vercel team `team_6BzdQw0xheYTY4SuO8yGV7eY` (Hobby: runtime logs last 1 hour).
  Projects: showcase `prj_yLJ8cianUcKegyQRDoZ2dczA86TR`, dashboard
  `prj_fNH3V3gYtbZJ4twQQynCM88pFa7K`, levelstudio `prj_b6FjBw3ow1xeWy0dg6my5nGgjpBh`,
  blackpater `prj_JFqGcAajmK6hD1jGc8YjPsspP7lf`, final-stop `prj_zdV5CWkm4Mh8YOJbCaY8zUbcas37`.
- Websites (`public.websites.id`): LevelUp `ws_6e797257f5b32b86`, LevelStudio
  `ws_871c0924a6afc646`, Final Stop `ws_d5e600b7dc2ec9a9`, Black Pater `ws_ab9493c5857ed460`.

## 3. Four Donas — same name, different jobs

Do not mix them up. Each has its own code, rules and limits.

| Dona | Where | Job | Code |
| --- | --- | --- | --- |
| **Sales Dona** | the showcase bubble | explains LevelUp, prices, sends a brief to LevelStudio, "write to the team"; keeps nothing | showcase `src/components/dona/*`, `src/app/api/dona/route.ts`, `src/lib/dona-site.ts` |
| **Visitor Dona** | a client's website (widget `public/sdk/v1/dona.js`) | answers that business's visitors from the dashboard data; bookings, forms, waitlist in secure cards; photos and PDFs on Pro+ | showcase `src/app/api/v1/dona/route.ts`, `src/lib/dona-visitor.ts`; database functions `dona_*`; plan `leveldashs/docs/dona-plan.md` |
| **Studio Dona** (the agent) | LevelStudio | builds and edits sites; modes Auto / Plan / Direct; reads short orders and carries them out by code | levelstudio `server/pipeline.ts`, `server/routes/architect.ts`, `server/lib/commands.ts`, `server/lib/intent.ts`; doc `levelstudio/docs/dona-interface.md` |
| **Owner Dona** | the dashboard assistant, and the Black Pater member portal assistant | helps the owner run the site; actions only after "Authorize" | dashboard `/dashboard/site/assistant`, `/api/portal/assistant` |

Rules shared by every Dona:
- She says she is an AI assistant. She never invents facts about a business: no
  data, she says so and offers to pass the message on.
- Business facts (prices, hours, services) come from the dashboard, never from
  the web. Web search is retired.
- A refusal for safety is final; rewording does not change it.
- Personal details typed in a secure card (name, e-mail, phone) go straight to
  the database; the AI never sees them.
- Logs keep actions and counts, never the visitor's words.

## 4. How the pieces talk

```
client site ──levelup.js / dona.js──▶ showcase /api/v1/* ──▶ Supabase (public RPCs, origin-checked)
                                           │
                                           └──Bearer DONA_RELAY_KEY──▶ LevelStudio /api/dona/gemini ──▶ Gemini
showcase sales Dona ──▶ /api/dona ──▶ AI router (Groq, Cerebras, DeepSeek…) or the Gemini relay
LevelStudio ──▶ its own Express API ──▶ Supabase (studio_* tables) + AI router + Gemini pools
dashboard ──▶ Supabase as the signed-in user (RLS)
```

- **Gemini keys** (`GEMINI_API_KEYS`) exist only in the LevelStudio project,
  split in pools by `GEMINI_POOL_SPLIT` (`studio`, `agents`, `site`). Visitor
  Dona uses the `site` pool and borrows others only when all of hers rest, so
  visitors can never empty LevelStudio's keys.
- **AI temperatures** are set by staff in dashboard › AI brain (table
  `ai_settings`: `studio_chat`, `studio_build`, `dona_site`, `dona_visitor`);
  apps read them through functions, cached 60 s.
- **The LevelUp tag** (`levelup.js`) does SEO, forms, `data-lu` content,
  bookings, waitlist and page views. Writes are accepted only from the
  website's `allowed_origins`. Details: `leveldashs/docs/ecosystem-api.md`.

## 5. Rules that never bend

- Security first. When safety and convenience conflict, choose safety and say
  why in plain words.
- No secret in frontend code, in `NEXT_PUBLIC_*` or `VITE_*`. The Supabase
  publishable key is the only key a browser ever sees.
- Apps never use the Supabase secret key, except LevelStudio's server for its
  own `studio_*` tables. Every privileged action is a `SECURITY DEFINER`
  function with `set search_path = ''` that checks the caller itself.
- Every new table has RLS and a line in `supabase/tests/tenant_isolation.sql`.
  Dry-run a migration (run it plus checks in a `DO` block that ends with
  `raise exception`, so it rolls back) before applying it.
- Secrets go to Vercel as **Sensitive** variables, set by the owner. Never ask
  for a secret in chat, never print one, never decrypt an env value.
- The client dashboard never shows internal details: AI providers, keys,
  costs, database or hosting names.
- Do not touch the showcase intro animation (`src/components/preloader/*`,
  `preloader.tsx`, the `lu-intro` cover in `layout.tsx`, `video/`).
- Some showcase texts are stored in the database and override the code
  (`app.levelup-ecosystem/docs/showcase-cms.md`): update both.
- If a permission prompt is refused or times out, do not work around it.
- Never claim something works without checking it. Say what was not tested.
- Design (owner decision, 2026-12-10), on every LevelUp site and screen:
  - **No sparkle star for AI.** Never use the "sparkles" / magic-star / wand
    icon (lucide `Sparkles`, `WandSparkles`, Tabler `IconSparkles`, the
    characters ✨ ✦ ✧ ⭐) to mean AI or "magic", not even on an "Inspire me"
    button. Pick a plain icon that says what the button does (lightbulb, eye,
    bot, arrow, file). LevelStudio already strips these from generated sites
    (`server/lib/aesthetics.ts`). The LevelUp logo star is the brand, not this.
  - **No section numbers.** No "01 / 02 / 03", "T01", "Service 01" or I/II/III
    in front of titles. A real step counter (1, 2, 3 in a "how it works" list)
    is fine.
  - Plans: no toggles, no grid of every price; the visitor picks a path
    first. The highlighted plan is labelled "Recommended", never "Most chosen".
- Black Pater and Final Stop do not get Dona until they pay (Black Pater's
  Dona allowance is set to 0). Their sites carry a copy of the old widget: when
  they pay, copy the new `dona.js` and allow the secure-card frame in their CSP.

## 6. Working with the owner

- The owner writes casual French. Answer in **simple French**, no jargon, short
  sentences; explain what changed for the user, not the code.
- English is the official language of every product; French is a translation.
  Code, comments, commits and docs are in English.
- "go" means: do the work, open the PR and merge it (squash), then check the
  production deploy. Otherwise push a branch only.
- One branch per change (`claude/<topic>`), from an up-to-date `main`. Other
  sessions work on the same repos: fetch and rebase before pushing.
- Show screenshots before merging a visual change (headless Edge over CDP
  works; LevelStudio pages behind sign-in cannot be captured, say so).
- When the owner says "fini" after testing LevelStudio, read their latest
  `studio_projects.messages` in Supabase and the Vercel logs to see what really
  happened, instead of asking them to describe it.
- End commit messages with the attribution line the session asks for.

## 7. Where to read more

| Topic | File |
| --- | --- |
| The offer, prices | `leveldashs/docs/offer.md` |
| Dona everywhere: plan, limits, what is built | `leveldashs/docs/dona-plan.md` |
| Dashboard conventions | `leveldashs/CLAUDE.md`, `leveldashs/AGENTS.md` |
| Older history (billing, portal, forms, lockdown…) | `leveldashs/docs/handoff.md` |
| Database and tenant model | `leveldashs/docs/database.md` |
| Tag and public API | `leveldashs/docs/ecosystem-api.md` |
| Site monitor (LevelUp Bot) | `leveldashs/docs/site-monitor.md` |
| Studio Dona: how she understands and acts | `levelstudio/docs/dona-interface.md` |
| Free sites (publish from LevelStudio) | `leveldashs/docs/free-sites.md`, `levelstudio/docs/free-sites.md` |
| Sales Dona | `app.levelup-ecosystem/docs/dona-assistant.md` |
| Showcase texts in the database | `app.levelup-ecosystem/docs/showcase-cms.md` |

## 8. Open items (2026-12-10)

- Owner tasks pending: Cloudflare cleanup, Vercel projects to delete, the
  test-account cleanup SQL, leaked-password protection in Supabase Auth, paid
  Gemini keys before visitor files are turned on for Black Pater, the Cerebras
  account (402 "payment required").
- Ideas for later, not started: Dona answering phone calls and booking
  (telephony platform + voice), and a team of specialised agents (researcher,
  strategist, developer, security, intern).
