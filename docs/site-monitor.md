# LevelUp Bot: site monitoring

The LevelUp Bot visits every active client site every 10 minutes and tells
LevelUp (HQ) and the client (dashboard) whether the site is up.

## How it runs

1. `pg_cron` job `site-monitor` (every 10 min) calls
   `GET https://dashboard.levelup-ecosystem.com/api/monitor/run` with `pg_net`.
2. The route (`src/app/api/monitor/run`) calls `site_monitor_begin` with the
   LevelUp server key (`LEVELUP_BILLING_KEY`). The database refuses a new round
   within 8 minutes, so the route needs no secret and calling it often costs
   nothing.
3. The bot (`src/features/monitor/server/check.ts`) visits each site's home page:
   plain `GET`, User-Agent `Mozilla/5.0 (compatible; LevelUpBot/1.0; +https://levelup-ecosystem.com/bot)`,
   15 s timeout, redirects followed only to public https hosts, body never read.
   It also reads the certificate's expiry date.
4. `site_monitor_save` stores the checks (`private.site_monitor_checks`, kept 90
   days) and the incidents (`private.site_monitor_incidents`).

## States

| State | Meaning |
|---|---|
| `up` | answered (2xx/3xx/401) within 8 s |
| `slow` | answered after 8 s |
| `down` | no answer, DNS/TLS error, 5xx, 400/404/410 |
| `blocked` | 403/429: a bot protection refused the LevelUp Bot (not counted in uptime) |

Two `down` checks in a row open an incident; the next `up`/`slow` closes it.

## Alerts

Recorded in `private.security_alerts` (HQ > Security), e-mailed to the HQ owners
by the security watch (needs the Vault secret `resend_alerts_key`):
`site_down` (high), `site_up` (medium), `ssl_expiring` (< 14 days, once a day),
`bot_blocked` (once a day). Nothing is sent to clients.

## Where to see it

- Client dashboard: **Site health** (`/dashboard/site/health`, any member,
  `site_monitor_status`).
- HQ: **Site monitor** (`/dashboard/hq-monitor`, `clients.read`, `hq_site_monitor`).

## Next (parts 2 and 3)

- Anti-bot on client sites (rate limits, firewall, invisible form checks).
- Signed bot requests (HTTP Message Signatures, Ed25519; public key published on
  levelup-ecosystem.com) so client sites can let the real LevelUp Bot through and
  refuse impostors. The private key stays a Vercel Sensitive variable.
