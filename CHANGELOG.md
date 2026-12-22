# Changelog

The section 1.0.0 lists all notable changes compared with the project as it was at commit `03f4412`
(the original scaffold plus its README). Dates are left out on purpose: the version is released
as one piece. The tag `v1.0.0` carries the date.

## 1.3.0

No breaking changes for players: existing accounts, tokens and clients keep working. Operators: the
API and the ML service have to be updated together (the evidence route changed), and the database is
upgraded at the first start. Back up before upgrading. In the production stack containers no longer
have fixed names such as `hos-backend`; use `docker compose logs backend`.

### Added

- **Two-factor sign-in** with any authenticator app, in both clients: `POST /auth/2fa/setup`,
  `/enable` and `/disable`, `POST /auth/login/2fa`, ten single-use recovery codes, encrypted secrets
  (`TWO_FACTOR_KEY`), and at most 5 tries per player in 15 minutes.
- **Email verification.** New players get a link that is valid for 48 hours; `POST /auth/verify-email`
  and `/resend`. `REQUIRE_VERIFIED_EMAIL=true` keeps unverified players away from Saul.
- **Several copies of the API.** Rate limits are counted in PostgreSQL. The production stack runs two
  copies behind Caddy (`HOS_API_REPLICAS`), and `scripts/deploy.sh` updates it without downtime and
  goes back when the new version is not healthy.
- **Alertmanager** in the `monitoring` profile sends alerts by email or Slack (`ALERT_EMAIL_TO`,
  `ALERT_SLACK_WEBHOOK`) and calls a dead man's switch (`ALERT_HEARTBEAT_URL`). The alert rules have tests.
- **Error tracking** with Sentry or a compatible service (`SENTRY_DSN`) in the API.
- **Load test** with k6 in `scripts/load-test.js`.

### Changed

- The ML service keeps no state: `POST /ml/evidence` takes all evidence and answers with the summary,
  and `GET /ml/evidence/{empire_id}` is gone. `GET /ml/ping` checks the API key.
- `DATABASE_MAX_CONNS` sets the size of the connection pool.
- On shutdown the API lets the proxy drop its connections first, so a deploy loses no requests.
- A long wait after too many tries is shown in minutes.

### Fixed

- The alert for undelivered emails could never fire: it looked for a label value the API does not use.

## 1.2.0

No breaking changes for players. Operators: the API now manages the schema with versioned SQL
migrations; a 1.1.0 database is upgraded in place at the first start. Back up before upgrading.

### Added

- **Password reset by email.** `POST /auth/password-reset` and `/confirm`, pages in the web client
  (`/forgot-password`, `/reset-password`) and a screen in the app. Links work once, for 30 minutes,
  carry the token after `#`, and end every session. The answer never reveals whether an account
  exists, and an address gets at most one email a minute. SMTP settings: `SMTP_*`, `MAIL_FROM`,
  `PUBLIC_WEB_URL`.
- **Account deletion and data export.** `DELETE /auth/account` (with the password) removes the
  player and every record for good; `GET /auth/account/export` returns everything stored as JSON.
  Both on the account page of the web client; deletion also in the mobile app, as the app stores require.
- **Leaderboard.** `GET /leaderboard` (public, top 25 by territory and clean money, aliases only) and
  `GET /leaderboard/me`. Players can hide themselves (`PATCH /auth/me`). New pages in both clients.
- **Versioned migrations** in `backend/internal/db/migrations`, applied in one transaction under an
  advisory lock, with checksums; `server migrate` runs them on their own.
- **Prometheus metrics** on `METRICS_PORT` (9090, private network only), and a `monitoring` Compose
  profile with Prometheus and alert rules in `deploy/prometheus`.
- **Mailpit** in a `mail` Compose profile for development.
- **Browser tests** with Playwright in `web/e2e`, run by CI against the full stack together with a
  check that Prometheus scrapes the API.

### Changed

- The API logs the schema version at start-up and warns when no mail server is configured.
- The release version is built into the API image (`heisenberg_build_info`).

## 1.1.0

No breaking changes: existing accounts, tokens and databases keep working.

### Added

- **Sessions that can be ended.** `POST /auth/password` changes the password and ends every other
  session; `POST /auth/logout-all` ends all of them. Tokens carry the version of the account, and a
  token of a deleted account is now refused on every route.
- **Account page** in the web client for both, plus error and "not found" pages.
- **Production stack:** `docker-compose.prod.yml` with Caddy (automatic HTTPS, one domain for the web
  client and the API), `deploy/`, and `scripts/backup-db.sh` and `scripts/restore-db.sh`.
- **Logs you can search:** structured (`LOG_LEVEL`, `LOG_FORMAT`, JSON in production), with an
  `X-Request-ID` on every answer and every log line. `GET /livez` next to `GET /healthz`.
- **CI:** gofmt, a check of the production configuration, a backup and restore test, weekly
  vulnerability scans and Dependabot.
- **Mobile releases** can be signed with a key described in `android/key.properties`.
- Screenshots in the README.

### Fixed

- The web and mobile clients gave up on Saul after 15 seconds although the API waits 25 (and up to
  120), so a consultation could be stored while the player saw an error.
- The API closed the connection after 60 seconds even when `ANTHROPIC_TIMEOUT_SEC` allowed more.
- Browsers could not see `Retry-After`, so the web client never said how long to wait after a `429`.
- The production steps in the README could not be followed with the Compose file, which always used
  `localhost` addresses.
- The web client called the total of all batches "Last batch"; it now says "Total yield". The DEA chart
  shows times instead of the same date on every tick while a game is less than a day old, and texts
  no longer touch the cards and buttons below them.

### Security

- Dependencies with known vulnerabilities are updated everywhere. Web: 23 reported by `npm audit`
  (Next.js 16.2.6 to 16.5.3). API: 35 reachable ones reported by `govulncheck` (Go 1.26.1 to 1.26.12,
  pgx 5.6 to 5.9). ML service: `starlette` and `anyio`.
- The web client sends a content security policy and no longer loads fonts from Google.
- SQL values such as emails and password hashes are no longer written to the log with slow or failed
  queries.
- Containers run with read-only file systems, without Linux capabilities and with memory limits.
- The Android app no longer lets its sign-in token into cloud backups.

### Changed

- Lists of transactions, cases and threats have indexes for "newest first".

## 1.0.0

### Breaking changes to the API

Anything written against the original API has to be updated. The web and mobile clients in this
repository already are.

**Sign-in and accounts**

- `POST /auth/login` now answers `data: {token, expires_at, user}` (it was `{token}`) and also sets
  the httpOnly cookie `heisenberg_token` (SameSite=Lax, lifetime `JWT_TTL_HOURS`, default 72).
  `Authorization: Bearer <token>` still works and is what the mobile app uses.
- A failed sign-in is always `401 invalid email or password`. It used to say `user not found` or
  `invalid credentials`, which revealed whether an email address was registered.
- Registration rules are stricter: password 8 to 72 bytes (it was 6 or more), username 3 to 32
  characters from `a-z 0-9 _ . -` (stored in lower case), email at most 254 characters with a dot in
  the domain, alias at most 64 characters. A taken username or email is `409`.
- Every `401` uses the normal envelope with `authentication required` or `invalid or expired
  token` (it was a bare `{"error": "missing token"}` or `invalid token`).
- New routes: `POST /auth/logout`, `GET /auth/me`.

**Responses that changed shape**

- `POST /empire/cook` answers `{empire, effort, yield_gained, dirty_gained, heat_added,
  purity_delta}` (it was the empire itself). The effort must be inside the limits from `rules`.
- `POST /launder` answers `{transaction, cleaned_amount, fee, suspicion_gain, front_closed, front,
  empire, analysis}` (it was the transaction alone). Amounts below `launder_min` are refused.
- `GET /transactions` answers a page `{items, total, limit, offset}` and accepts `limit`, `offset`
  and `flagged` (it was a bare array).
- `GET /game/state` keeps `empire`, `dea_threat` and `legal_cases` and adds `rules`. The legal cases
  are the latest 10, newest first (it was every case, unordered), and the DEA threat is evaluated
  fresh on every call.
- `POST /legal/consult` stores the answer and returns the saved case `{id, charge, evidence, status,
  severity, risk, advice, defense, created_at}` (it was `{advice, risk, defense}` and nothing was
  kept). The charge is limited to 200 characters, `evidence` and `player_context` to 2000. Failures
  are `503 Saul is not available (no API key configured)` or `502 Saul is not answering right now`
  (it was always `500`), and the route has its own rate limit.
- `POST /empire/front` answers `201` and validates the name (2 to 40 characters, no `<`, `>` or
  control characters) and the type (one of `GET /empire/front-types`). At most `max_active_fronts`
  fronts can be open at once and a duplicate name is `409`. Before, nothing was validated and every
  failure was a `500`.
- Errors are readable sentences in `error`; several problems are joined with `; `.

**Behaviour of the server**

- The server refuses to start without `DATABASE_URL` and a `JWT_SECRET` of at least 32 characters
  that is not a known placeholder. `APP_ENV=production` also requires `COOKIE_SECURE=true`.
- CORS origins come from `CORS_ALLOWED_ORIGINS` (they were fixed to `http://localhost:3000`). Any
  request that carries a foreign `Origin` header gets a bare `403`. Native apps send no `Origin`.
- New limits: `429` with `Retry-After` (separate limiters for sign-in, the general API and Saul;
  `0` turns one off), `413` for a body above 1 MiB, `415` for a body that is not JSON. `404` and
  `405` are JSON envelopes.

### Added

- **API:** `GET /healthz` and a public, cached `GET /stats`; the empire routes `GET /empire/advice`,
  `GET /empire/front-types`, `GET /empire/fronts`, `DELETE /empire/front/:id` and `POST
  /empire/territory`; `GET /dea/history` and `GET /dea/evidence`; `GET /legal/cases` and
  `GET /legal/cases/:id`. The game rules are sent to the clients in `rules` and are never
  hard-coded there.
- **ML service:** rebuilt with threat, laundering, cooking and evidence models behind a shared
  `ML_API_KEY`, pinned requirements and 117 tests. The API falls back to its own rules when the
  service is off or slow, and every answer says which one it used in `source`.
- **Web client:** landing page, sign-in and registration, dashboard and the Empire, Fronts, Launder,
  DEA and Legal pages (24 test files, 315 tests). The token lives in an httpOnly cookie, never in
  JavaScript.
- **Mobile client:** API client with typed errors, sign-in with session-loss handling, and the
  dashboard, cook lab, fronts, launder, DEA file and Saul screens (217 tests). Signing out or in
  rebuilds every game provider, so one player's numbers never show up for the next one.
- **Operations:** `docker-compose.yml` (PostgreSQL, ML service, API and web; the database and the ML
  service sit on internal networks), a web `Dockerfile`, a GitHub Actions workflow that runs every
  suite and starts the whole stack, `scripts/smoke-test.ps1` and `scripts/verify-all.ps1`.

### Changed

- The mobile client uses the standalone `material_ui` package instead of
  `package:flutter/material.dart`, which newer Flutter releases deprecate. CI runs the mobile
  suite on the pinned Flutter 3.47.5 (required) and on the latest stable release (informational).
- New backend packages: `config` (every setting is read and checked in one place), `mlclient` (the
  ML service client) and `server` (the router). The integration tests run against a real PostgreSQL
  schema of their own.
- The compatibility functions `empire.GetOrCreate` and `empire.GetEmpireID` are gone; nothing used
  them.
- The web client no longer exports the old default axios instance; everything goes through `api`.

### Licensing

- The project is released under the MIT License (see `LICENSE`). This is the first tagged release.

### Security

- No secret has a default value, and weak or short ones are rejected at start-up.
- Containers run as a non-root user; the database is never published to the host.
- The web server sends `X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy` and
  `Permissions-Policy` headers.
- `.env` files are ignored by git; only the `*.example` templates are tracked.
