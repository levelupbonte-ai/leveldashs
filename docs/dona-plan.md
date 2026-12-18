# Dona: one assistant for the whole ecosystem (plan)

Owner request, 2026-12-08. Status: **lot 2 built and live on 2026-12-09** (Final Stop on, Black Pater waits for its content) (visitor
Dona: migration `20261209100000_dona_visitor`, dashboard page
`/dashboard/site/dona`, showcase `public/sdk/v1/dona.js` + `/api/v1/dona`;
see *Lot 2 as built* at the end). Lots 1, 3, 4, 5 not started. Owner decision
the same day (`docs/offer.md`, Direction): the priority customer is a business
that already has a website, and **Dona is the reason to pay**, so the visitor
Dona is part of the launch product. The public launch waits for lot 2.

Dona is the name and face of LevelUp's AI. Today she exists in three separate
places that don't look alike:

| Where | Today | Code |
| --- | --- | --- |
| LevelStudio | Dona's chat (orb, chat shell, composer), builds site drafts | `levelstudio/src/dona/*` |
| Client dashboard | "Assistant" page: reads the site, proposes actions as Authorize / Decline cards, opens support tickets | `src/features/assistant`, `/dashboard/site/assistant`, `/api/assistant` |
| Black Pater portal | Member assistant with Google Search grounding, member dossier, owner notes | `/api/portal/assistant` |

Shared already: the LevelUp brain (`ai_brain`, `src/lib/ai/brain.ts`, scopes
`all / studio / dashboard / portal`), the AI router and key rotation
(`src/lib/ai/router.ts`, `src/lib/ai/gemini.ts`), prompt-injection and secret
filters (`src/lib/validation/prompt.ts`), usage counting (`ai_usage`,
`assistant_consume`, plan limit `assistant_requests_month`).

The goal: **one Dona, one look, everywhere**, including a floating Dona on our
clients' own websites that answers their visitors.

## 1. Rules (decided before anything is built)

1. **No new subscription, no add-on.** Dona is included in the plans that
   already exist (`docs/offer.md`: Free, Dona alone 29, Dashboard 29, Essential 49, Pro 99). Each
   plan gives a monthly amount of Dona; a bigger plan gives more. Nothing is
   sold "on the side". The offer stays: a site built by the team + the dashboard
   subscription.
2. **When the monthly amount runs out, the site never breaks.** The visitor
   Dona becomes a plain "leave us a message" form (the message still reaches
   Messages) and the owner sees "Dona is resting until <date>, or switch to Pro".
3. **One Dona, not a catalog of assistants.** A client can adjust her (shown
   name, color, welcome line, tone, what she knows), inside fixed limits so she
   always looks like LevelUp quality. A small "by LevelUp" mark stays.
4. **She only says what is true.** Visitor answers come only from the site's
   data in the dashboard (services, prices, hours, FAQ, announcements, team,
   reviews) and from the client's brain notes. When she doesn't know, she says
   so and offers to pass the question to the team. Never invented prices, hours
   or promises.
5. **Visitor actions are small and safe**: book an appointment, join the
   waitlist, leave a message. Nothing that changes the site, moves money, or
   shows another customer's data. Owner-side actions keep the existing
   Authorize / Decline cards.
6. **Security as for every public write** (`docs/handoff.md` §2): allowed
   origins only, rate limits, no secret in the browser, the lockdown switches
   also stop Dona.

## 2. The two faces

### Dona for the owner (dashboard)

- The current Assistant becomes **Dona**, with the LevelStudio look (orb,
  chat shell, composer, streaming text) ported to the dashboard's shadcn
  components.
- A **floating Dona button on every dashboard page** (not only
  `/dashboard/site/assistant`), opening a side panel. She knows which page the
  owner is on ("how do I add a service?" → she explains and proposes the card).
- Same tools and guards as today: RLS as the signed-in user, no customer
  personal data sent to the AI, changes only after Authorize.
- Free plan: the button shows what Dona does and "Available from Essential".
- Counts against `assistant_requests_month` (Essential 200, Pro 600, Premium
  1,500 today).

### Dona for visitors (the client's website)

- Loaded by the **LevelUp tag** (`levelup.js`), off by default; the owner turns
  her on in the dashboard. No second script to paste.
- Shown as the same floating orb in a corner, in a **Shadow DOM** so the site's
  CSS can't break her and she can't break the site. Light (target under 40 KB,
  no React in the visitor's page), loaded only after the page is ready, so the
  site stays fast.
- English and French at first (visitor's browser language).
- Each conversation is saved as a **visitor conversation in Messages**
  (`chat_conversations.kind = 'visitor'`), with Dona's replies marked as Dona, so
  the owner reads what was asked and can take over.

## 3. Dona's brain (two levels)

| Level | Written by | Where | Exists? |
| --- | --- | --- | --- |
| LevelUp brain | the LevelUp team | dashboard AI brain page (HQ later) | yes (`ai_brain`) |
| Site brain | the client | new **Dona** page in the client dashboard | to build |

The site brain:

- **What she knows on her own**, shown read-only so the owner can check it:
  services and prices, hours, FAQ, announcements, team, address and contact,
  pulled live from the dashboard data. Fix the data, and Dona is fixed.
- **Notes**: things to know ("parking behind the shop", "no walk-ins on
  Sunday"), things never to say, when to pass to a human. Same safety text as
  the AI brain page: never put a password or private information here.
- **Look**: shown name (default "Dona"), accent color (from a set of
  palettes), welcome line, position (left / right), pages where she is hidden.
- **Test her**: a preview chat in the dashboard before turning her on.
- Order in the prompt: safety rules → LevelUp brain → site brain → site data →
  conversation. The site brain can never override safety or the LevelUp brain.

## 4. Visitor endpoint and protections

- `POST https://dashboard.levelup-ecosystem.com/api/dona/visitor` (the AI keys
  already live on the dashboard project). CORS only for the website's
  `allowed_origins`.
- Database function `dona_visitor_turn(p_website_id, p_visitor, …)`
  (`SECURITY DEFINER`, `search_path = ''`): live website, plan allows Dona,
  Dona turned on, origin allowed, monthly amount left, lockdown not active;
  returns only the public site data she may use.
- Limits: per visitor (hashed IP + random visitor id in `sessionStorage`, no
  cookie): 20 messages per conversation, 3 conversations per hour; per site per
  hour; message length 1,000 characters. Cloudflare Turnstile once a visitor
  looks automated (`TURNSTILE_SECRET_KEY` exists already).
- Existing filters on every turn: `looksLikeInjection`, `leaksInstructions`,
  `redactSecrets`, no HTML in or out.
- A global "pause visitor Dona" switch for HQ (cost or abuse), plus the
  security watch counting Dona floods like other visitor writes.
- `ai_usage` gets a `dona_visitor` feature; HQ > AI usage shows calls and cost
  per client.

## 5. Amounts per plan (to confirm after the test)

Counted in **conversations** per month (easier for a client than messages).
Starting guess, to replace with real costs measured in lot 2:

| Plan | Dona for the owner | Dona for visitors |
| --- | --- | --- |
| Free | no (preview only) | no |
| Essential | 200 requests | 100 conversations |
| Pro | 600 requests | 500 conversations |
| Premium | 1,500 requests | 2,000 conversations |

Stored as plan limits (`dona_visitor_conversations_month`) in `public.plans`,
written in `docs/offer.md`, shown on the pricing page from `levelup_offer()`.
Never hard-coded in a page.

## 6. Lots

| Lot | What | Where | Done when |
| --- | --- | --- | --- |
| 0 | **One story everywhere**: showcase, pricing and onboarding say the Direction of `docs/offer.md` (existing site + Dona + dashboard first, builds second, no AI-site-builder or security claims) | app.levelup-ecosystem, leveldashs | the owner can explain LevelUp in one sentence, and every page says the same |
| 1 | **Shared Dona look**: orb, colors, chat bubble, composer as a small design kit usable by the dashboard (React) and the widget (no React) | leveldashs + levelstudio | the orb and chat look the same in both |
| 2 | **Visitor Dona, tested on our own sites** (levelup-ecosystem.com, Black Pater, Final Stop): widget in the tag, endpoint, protections, conversations in Messages, minimal site brain (notes + look). The Black Pater member assistant takes Dona's name and look | leveldashs, app.levelup-ecosystem, blackpater, Final-Stop | 2 weeks of real questions; cost per conversation measured; wrong answers fixed. **Public launch after this lot** |
| 3 | **Dona in the dashboard**: Assistant renamed Dona, new look, floating button on every page, page-aware help; full Dona page (site brain, look, test chat, history, stats) | leveldashs (HQ view in leveldashbord) | a client sets Dona up alone in 5 minutes |
| 4 | **Open to every paid plan**: amounts in `public.plans`, offer and pricing page, onboarding step "Turn on Dona", tag docs | all | a new paying client gets Dona without the team |
| 5 | **LevelStudio = Dona's workspace**: chat + canvas kept; Dona explains LevelUp, shows visuals and action plans, creates the LevelUp account, connects the site, creates public forms with a share link; site drafts stay possible but are no longer the center | levelstudio | a visitor goes from "what is this?" to a connected site with Dona, inside LevelStudio |

Each lot ships alone, behind a feature flag, with tests (tenant isolation for
any new table) and screenshots shown to the owner before merging.

## 7. Open questions for the owner

1. The amounts in §5, once lot 2 gives the real cost.
2. Can a client change the shown name ("Sofia from Final Stop") or only the
   look? Recommended: yes to the name, with "by LevelUp" kept small.
3. Does the Free plan get a taste (for example 20 visitor conversations) to
   make people upgrade, or nothing?

## 8. Lot 2 as built (2026-12-09)

- **Database** (`20261209100000_dona_visitor.sql`): `public.dona_settings`
  (one row per website: on/off, name, color, corner, welcome lines, owner
  notes; members read with RLS, editors write with `dona_save_settings`),
  `dona_get_settings`; plan limit `dona_visitor_conversations_month`;
  `private.dona_allowance` (LevelUp's per-site amount, wins over the plan),
  `private.dona_switch` (pause every visitor Dona), `private.dona_relay_keys`,
  `private.dona_conversations` (quota, 20 turns per conversation, 3 new
  conversations per visitor per hour). `chat_messages.kind` gains `dona`.
- **Public**: `get_dona_public(site)` returns the look only when Dona may
  talk (site live, owner switch on, amount > 0, no pause, no lockdown).
- **Relay RPCs** (`dona_visitor_open`, `dona_visitor_record`,
  `dona_visitor_contact`) require the relay key: only the showcase server
  (`DONA_RELAY_KEY`, Vercel, Sensitive) can write Dona's answers or spend a
  site's amount. Without the key, the tag never shows Dona.
- **Showcase**: `/api/v1/dona` (IP and site windows, bundle cached 60 s, AI
  task `assistant`), `src/lib/dona-visitor.ts` (rules, knowledge, parsing;
  tests in `scripts/tests/dona-visitor.test.mjs`), `public/sdk/v1/dona.js`
  (22 KB, no dependency), tag 1.6.0 loads it.
- **Dashboard**: page *Dona on your site* (settings, preview, monthly usage);
  Messages shows Dona's answers with an "AI assistant" badge. Staff still
  answer visitors by e-mail (the visitor leaves it through "Leave a message").
- **Not in lot 2**: booking from the chat (Dona explains how to book), HQ
  view of the pause and allowances (SQL for now), Turnstile, Black Pater
  member assistant renamed.

### Turning it on (owner, once)

1. Supabase SQL editor: `select private.dona_relay_key_new();` → copy the key.
2. Vercel, project of levelup-ecosystem.com: add `DONA_RELAY_KEY` (Sensitive,
   Production) with that key, then redeploy.
3. For a test site on the Free plan (Final Stop):
   `insert into private.dona_allowance (website_id, conversations_month, note)
   values ('ws_d5e600b7dc2ec9a9', 100, 'lot 2 test');`
4. Dashboard → Dona on your site → turn her on.

### Live (2026-12-09)

- Relay key created by the owner (one active key) and set in Vercel; showcase
  live with tag 1.6.0, `dona.js` and `/api/v1/dona` (showcase PRs #57, #58).
- **Final Stop: on** (allowance 100/month). Live test: "how much is a skin
  fade, open Sunday?" → "$35 … closed on Sunday", correct, and the
  conversation is in Messages (`visitor` + `dona` rows).
- **Black Pater: off on purpose.** The widget works there, but the site has
  no services or FAQ in the dashboard (its prices live in its own code), so
  Dona could only say "I don't have that information". Turn her on after the
  formulas and an FAQ are in the dashboard, or written in Dona's notes.
- **Sites with a strict CSP (`script-src 'self'`)** do not load the LevelUp
  tag; they self-host a **copy** of the widget and a small loader that calls
  `get_dona_public`: Black Pater `public/js/dona.js` + `public/js/levelup-dona.js`
  (hidden on `/portal`), Final Stop `public/js/dona.js` + `src/lib/site/dona.ts`
  (`liftMobile: 76` above its call/book bar). Their `connect-src` allows
  `https://levelup-ecosystem.com`. **When `sdk/v1/dona.js` changes, copy it
  to these two repos too.**

### Look (2026-12-10)

Every plan: 6 preset colours or the client's own colour (`accent = 'custom'`,
`accent_hex`), one of 21 icons (`dona` = LevelUp's default, plus 20 generic
Tabler icons, MIT: no third-party brand logos such as WhatsApp or Messenger),
or the client's logo (organization admins upload it to the `brand` bucket,
`orgs/<org id>/<ms>.webp`; `dona_save_settings` and the widget accept only
that URL shape). Text and icons on the colour turn white or near-black for
contrast (`donaOnAccent`, same rule in the widget). Migration
`20261210100000_dona_look`. The icon table lives in
`src/features/dona/icons.ts` **and** `public/sdk/v1/dona.js` (showcase), plus
the database check: change all three together.

Black Pater and Final Stop are **off** until they pay for Dona (owner,
2026-12-09); Black Pater's amount is held at 0 by `private.dona_allowance`
(delete that row when it pays).

## Web search (2026-12-11) — RETIRED

**Retired (owner, 2026-12-10).** Google refused Search grounding (429) on every
Gemini key. Both relays now pass `web = false`; the dashboard no longer shows
the switch or the count. The database parts (plan limit, `dona_settings.web_search`,
`dona_visitor_web_used`) stay unused. Gemini (photos, PDFs) is reached through
LevelStudio, which holds the keys: `POST studio.levelup-ecosystem.com/api/dona/gemini`
(relay key, `public.dona_relay_ok`); the dashboard's own endpoint was removed.

What was built:


Dona may search the web (Gemini + Google Search grounding) for **general** questions (rules and procedures, news, weather, places). The business's own facts always win: the prompt forbids searching for its prices, hours, services or policies, and a web result never changes them.

- **Plan limit** `dona_web_searches_month`: Free 0, Essential 0, Pro 300, Premium 1,500. One count per answer that actually cited web sources (Google bills per search). Migration `20261211100000_dona_web.sql`.
- **Owner switch**: `dona_settings.web_search` (on by default; "Recherche sur Internet" on the Dona page, with this month's count when the plan includes it).
- **Relay** (`app.levelup-ecosystem`, `src/app/api/v1/dona/route.ts`): `dona_visitor_open` returns `web`; when true it tries `DONA_WEB_MODELS` (default `gemini-3.5-flash,gemini-3.1-flash-lite`) with the `googleSearch` tool, falls back to the usual route without the web, then calls `dona_visitor_web_used` (relay key) when sources were cited.
- **Sources**: at most 3 https links under the answer in the widget (`.src`), titles only in the owner's Messages.
- The self-hosted widget copies on Black Pater / Final Stop predate this too: recopy `public/sdk/v1/dona.js` when they pay.

## Files from visitors (2026-12-12)

Visitors attach a photo or a PDF to a question; Gemini reads it for that one answer. **LevelUp never stores the file**: it travels with the question to the relay and to Gemini, then is gone. The owner's Messages show only `[Image jointe : name]` / `[PDF joint : name]`. Nothing to scan, serve or delete.

- **Plan limits**: `dona_files_month` Free 0, Essential 0, Pro 100, Premium 500; `dona_files_pdf` 1 on Premium only (Pro = photos only). Migration `20261212100000_dona_files.sql`.
- **Owner switch**: `dona_settings.files` (on by default; "Fichiers des visiteurs" on the Dona page, with this month's count).
- **Widget**: paperclip only when `get_dona_public` says `files: image|all`. Photos are re-encoded to JPEG (≤1600 px, ≤1.5 MB) with `createImageBitmap` + canvas (no blob:/data: URLs, so strict-CSP sites work); PDFs ≤2.5 MB. The file is never kept in sessionStorage, only its name. The privacy line adds "don't attach ID documents".
- **Relay**: body up to 3.6 MB only with a file; `parseVisitorFile` checks size and the file's own first bytes (JPEG/PNG/WebP/PDF; a PDF announced as an image is refused); 10 files per IP per hour; `dona_visitor_open` returns `files` (amount left included); only Gemini reads files (`DONA_WEB_MODELS`), otherwise `file_unread`; `dona_visitor_file_used` counts after the answer is saved.
- **Privacy note**: the file goes to Google's Gemini API. If the Gemini keys are on the free tier, Google may use the content to improve its products: use paid-tier keys before turning this on for a client whose visitors may send personal documents (Black Pater).

## Booking in the chat (2026-12-13)

Migration `20261213100000_dona_booking.sql`; relay and widget in app.levelup-ecosystem.

- Plan limit `dona_booking` (1 = on): Pro and Premium. Owner switch `dona_settings.booking`
  (on by default). The website must also have the `bookings` feature.
- Dona gets today's date (business time), the bookable services (slug = name) and the next 7 days
  of slots (`settings.booking.time_slots` inside `settings.hours.weekly`, else every 30 min of the
  hours), plus `lead_time_hours`. Time zone: `settings.timezone`, else `America/Los_Angeles`.
- She may add `"booking": {service, date, time}` to her JSON. The relay checks it against the
  bundle (`checkBooking`: published service, real date, today to 60 days, one of the day's slots,
  lead time) and only then returns a card.
- The visitor types a name and an e-mail or phone **on the card** (never sent to the AI) and
  confirms: `op: "book"` → relay checks again → `dona_visitor_book` (relay key only, Dona on,
  booking allowed, 3 per visitor a day) → the usual `book_appointment`, then `source = 'dona'`.
  Status stays `pending`: the business confirms. A taken slot returns `slot_taken`.
- The owner sees it in Bookings and a short line in Messages ("[Booking requested: …]", no
  contact details).
- Black Pater and Final Stop keep their old self-hosted copy of `dona.js` until they pay: recopy
  the current file before turning Dona on.

## Site preview from the sales Dona (2026-12-10)

On levelup-ecosystem.com, once a visitor has described their business, Dona
may add the button "See my site preview" with a short `brief` (≤500 chars, the
visitor's own facts). It opens `studio.levelup-ecosystem.com/studio?prompt=<brief>&send=1`:
LevelStudio (Dona's workspace) makes a preview there. It is an idea, not the
final site: the LevelUp team builds the real one ("Start a project").

## Secure cards: forms and waitlist (2026-12-10)

Like the booking card, Dona only proposes; what the visitor types in a card
never goes to the AI. Migration `20261215100000_dona_cards.sql`.

- **Forms**: `dona_visitor_open` returns `forms` (the website's published forms,
  name and type, at most 8). Dona may answer with `"form": "<public_id>"`
  (kept only if it is one of them). The widget shows a card, then a secure view
  with the hosted form `dashboard…/f/<id>/embed` in an iframe (allowed by the
  form's `frame-ancestors`): answers go straight to Forms. The widget only
  listens to `height` and `sent` from the dashboard origin and never follows
  the form's redirect.
- **Waitlist**: `waitlist` is true when the website has the waitlist feature and
  it is open. The card takes a name and an e-mail or phone; the relay calls
  `dona_visitor_waitlist` (relay key, 2 per visitor a day, then the usual
  `join_waitlist`) and adds a note to Messages.
- No new plan limit or switch: they follow the owner's own forms (published or
  not) and waitlist (open or closed).
- Client sites with a strict CSP (Black Pater, Final Stop) must allow
  `frame-src https://dashboard.levelup-ecosystem.com` when Dona is turned on.

## AI temperature (2026-12-10)

The LevelUp team sets each AI's temperature in **AI brain** (staff, two-step
verified): `public.ai_settings` (keys `studio_chat`, `studio_build`, `dona_site`,
`dona_visitor`, 0 to 1.2). LevelStudio reads `ai_temperatures()` (service role),
the showcase reads `dona_ai_temperatures(relay key)`; both cache it one minute
and keep their defaults (0.6 / 0.7 / 0.4 / 0.3) on any failure. The LevelStudio
planner uses the conversation value minus 0.1 (its answer is JSON).

## Gemini keys for Dona (2026-12-10)

Every Gemini key is in the LevelStudio project (`GEMINI_API_KEYS`), split in
pools by `GEMINI_POOL_SPLIT` (studio 60, agents 25, site 15). Dona's relay
(`/api/dona/gemini`) uses the `site` pool, so visitors never drain the studio's
keys; a pool borrows the others only when all of its own keys rest.
