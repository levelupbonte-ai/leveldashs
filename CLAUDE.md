# CLAUDE.md

This is the LevelUp Ecosystem client dashboard (Next.js 16 + shadcn/ui).

## Key References

- **[ECOSYSTEM.md](./ECOSYSTEM.md)** — READ FIRST: what LevelUp sells, the repos and how they talk, the four Donas, rules that never bend, how to work with the owner (same file in every repo)
- **[docs/handoff.md](./docs/handoff.md)** — history and details (billing, portal, forms, lockdown, older open items)
- **[AGENTS.md](./AGENTS.md)** — Full project overview, tech stack, structure, conventions, data fetching patterns, deployment
- **[docs/forms.md](./docs/forms.md)** — Form system: TanStack Form + Zod, composable fields, validation, multi-step, sheet/dialog forms
- **[docs/themes.md](./docs/themes.md)** — Theme system: OKLCH colors, adding themes, font config
- **[docs/nav-rbac.md](./docs/nav-rbac.md)** — Navigation RBAC: roles, website features, platform admins
- **[docs/auth.md](./docs/auth.md)** — Supabase Auth: sign-in/up, Google, callback, sessions, organizations & roles
- **[docs/deployment.md](./docs/deployment.md)** — Deployment: Vercel, production environment variables, Docker
- **[docs/ecosystem-api.md](./docs/ecosystem-api.md)** — LevelUp tag (`levelup.js`), public API, client onboarding, security model
- **[docs/i18n.md](./docs/i18n.md)** — i18n with next-intl: English default, French translation, `messages/*.json`, how to add strings
- **[docs/chat.md](./docs/chat.md)** — Messages: team / direct / visitor conversations, RPC-only writes, encryption status, Realtime
- **[docs/offer.md](./docs/offer.md)** — THE offer: what LevelUp sells, the only prices and where each lives
- **[docs/human-demo.md](./docs/human-demo.md)** — Retired paid human demo (19 USD): how existing demos are tracked
- **[docs/studio-credits.md](./docs/studio-credits.md)** — LevelStudio credits: welcome credits once, Square top-ups
- **[docs/news.md](./docs/news.md)** — Official news for client portals (Black Pater): sources, daily refresh, AI cost, member access
- **[docs/free-sites.md](./docs/free-sites.md)** — Free sites: publish from LevelStudio on a subdomain, connected to the dashboard (phase 1)
- **[docs/dona-plan.md](./docs/dona-plan.md)** — PLAN (not built): one Dona everywhere, dashboard + floating visitor assistant via the tag, included in plans (no add-on)
- **[docs/site-monitor.md](./docs/site-monitor.md)** — LevelUp Bot: checks every client site every 10 min, incidents, HQ alerts, Site health page
- **[docs/database.md](./docs/database.md)** — Supabase schema, tenant model, RLS, migrations (`supabase/migrations`)

## Critical Conventions

- **React Query** for all data fetching — `void prefetchQuery()` on server + `useSuspenseQuery` on client (standard TanStack pattern), `useMutation` for forms, `HydrationBoundary` + `dehydrate` for hydration, `<Suspense fallback>` for streaming
- **API layer** per feature — `api/types.ts` → `api/service.ts` → `api/queries.ts`; queries use key factories (`entityKeys.all/list/detail`); components import from service and queries, never from mock APIs directly
- **Supabase** — Supabase Auth + RLS as the signed-in user: `@/lib/supabase/client` (browser) / `@/lib/supabase/server` (server), publishable key only, never the secret key; session via `getDashboardSession()` / `requireDashboardSession()` (server) and `useDashboardSession()` (client)
- **nuqs** for URL search params — `searchParamsCache` on server, `useQueryStates` on client, use `getSortingStateParser` for sort (same parser as `useDataTable`)
- **Icons** — only import from `@/components/icons`, never from `@tabler/icons-react` directly
- **Forms** — `useAppForm` from `@/lib/form` (TanStack `createFormHook`) + `form.AppField` rendering the field components in `@/components/forms/fields` (`field.TextField`, `field.SelectField`, …); each component is the shadcn TanStack Form doc anatomy; raw `form.Field` for one-off custom fields; form-level Zod `onSubmit` validators
- **Page headers** — use `PageContainer` props (`pageTitle`, `pageDescription`, `pageHeaderAction`), never import `<Heading>` manually
- **i18n** — no hard-coded user-facing text: `useTranslations` / `getTranslations` with keys in `messages/en.json` + `messages/fr.json` (English is the official language); service errors are `AppError` codes shown with `useErrorMessage()`, never raw database/provider messages
- **Formatting** — single quotes, JSX single quotes, no trailing comma, 2-space indent
