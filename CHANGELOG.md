# Changelog

All notable changes of version 1.0.0, compared with the project as it was at commit `03f4412`
(the original scaffold plus its README). Dates are left out on purpose: the version is released
as one piece. The tag `v1.0.0` carries the date.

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
