<div align="center">

# Heisenberg OS

### *"Say my name."*

[![CI](https://github.com/MuaazTasawar/heisenberg-os/actions/workflows/ci.yml/badge.svg)](https://github.com/MuaazTasawar/heisenberg-os/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/MuaazTasawar/heisenberg-os)](https://github.com/MuaazTasawar/heisenberg-os/releases)
[![License: MIT](https://img.shields.io/github/license/MuaazTasawar/heisenberg-os)](LICENSE)

![Go](https://img.shields.io/badge/Go-Gin%20%2B%20GORM-00ADD8?logo=go&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-scikit--learn%20%2B%20scipy-009688?logo=fastapi&logoColor=white)
![Next.js](https://img.shields.io/badge/Next.js-16%20%2F%20React%2019-000000?logo=nextdotjs&logoColor=white)
![Flutter](https://img.shields.io/badge/Flutter-3.47%20%2B%20Provider-02569B?logo=flutter&logoColor=white)
![Claude](https://img.shields.io/badge/AI-Anthropic%20Claude-D97757)
![Auth](https://img.shields.io/badge/Auth-JWT%20HS256%20%2B%20bcrypt-C8A84B)
![Purpose](https://img.shields.io/badge/purpose-educational%20%2F%20portfolio-8A6F2E)

</div>

A full-stack crime-empire simulation inspired by *Breaking Bad* and *Better Call Saul*. You cook,
you launder, you try to stay one step ahead of Hank Schrader, and when it goes wrong you call
Saul. It is built as a monorepo of **five cooperating parts**:

| Part | Technology | Folder |
| --- | --- | --- |
| REST API and game engine | Go 1.26, Gin, GORM | [`backend/`](backend) |
| Machine-learning service | Python 3.12, FastAPI, scikit-learn, SciPy, NetworkX | [`ml-service/`](ml-service) |
| Web client | Next.js 16, React 19, TypeScript, Tailwind 4 | [`web/`](web) |
| Mobile client | Flutter 3.47, Dart 3.13, Provider | [`mobile/`](mobile) |
| Database | PostgreSQL 16 | (container) |

The whole stack starts with one command (`docker compose up -d --build --wait`), and a single
script (`scripts/verify-all.ps1`) runs every test suite of every part.

---

## Table of contents

1. [Highlights](#highlights)
2. [Screenshots](#screenshots)
3. [The game](#the-game)
4. [Architecture](#architecture)
5. [Technology stack](#technology-stack)
6. [Repository layout](#repository-layout)
7. [Getting started](#getting-started)
8. [Configuration reference](#configuration-reference)
9. [API reference](#api-reference)
10. [ML service reference](#ml-service-reference)
11. [The web client](#the-web-client)
12. [The mobile client](#the-mobile-client)
13. [Security model](#security-model)
14. [Testing and quality](#testing-and-quality)
15. [Continuous integration](#continuous-integration)
16. [Deployment notes](#deployment-notes)
17. [Troubleshooting](#troubleshooting)
18. [Design decisions and known limits](#design-decisions-and-known-limits)
19. [Project history](#project-history)
20. [Roadmap](#roadmap)
21. [Contributing and license](#contributing-and-license)

---

## Highlights

- **The server owns the rules.** Every number that matters (effort limits, laundering rate, fee,
  front limits, costs) lives in the Go API and is sent to the clients in `rules` with the game
  state. The web and mobile clients never hard-code a game rule.
- **Machine learning that is allowed to fail.** Threat scoring, yield advice, laundering analysis
  and the evidence summary run in a separate Python service. When it is off, slow, wrong or
  returns nonsense, the API silently falls back to built-in rules and every answer says which one
  produced it (`source`). A circuit breaker stops the API from waiting on a dead service.
- **Safe by default.** Secrets have no defaults and weak ones are rejected at start-up; sign-in uses
  an httpOnly cookie (web) or a Bearer token (mobile); passwords are hashed with bcrypt; logins do
  not reveal whether an account exists; every route is rate limited; requests are size limited;
  foreign browser origins are refused; sessions can be
  revoked; the database and the ML service sit on internal Docker
  networks that cannot reach the internet.
- **Consistent under concurrency.** Anything that moves money runs in a database transaction with
  the player's empire row locked, so two simultaneous requests can never overdraw an account or
  lose an update (there are tests that fire them at the same time).
- **Tested end to end.** Go integration tests run against a real PostgreSQL schema; the ML service
  has 117 tests; the web client has 353; the mobile client has 234; a browser suite runs against the stack; and a smoke test plays a short
  game against the running Docker stack. All of it runs in CI on every push.
- **Operable.** Versioned SQL migrations that refuse an edited or unknown schema; Prometheus metrics
  for requests, game events, the ML service, Claude and email, with ready-made alert rules; password
  reset by email; account deletion and data export, as app stores and the GDPR ask for. Alertmanager
  passes alerts on by email or Slack.
- **More than one copy.** Production runs two copies of the API behind Caddy, which share their rate
  limits through PostgreSQL, and `scripts/deploy.sh` replaces them one after the other without downtime.
- **Accounts worth protecting.** Two-factor sign-in with any authenticator app, single-use recovery
  codes, and verified email addresses.
- **Readable errors.** Every failure is a short sentence the player can act on, never a stack
  trace, never a provider's raw message.

---

## Screenshots

Taken from the running project: the web client from the production stack (`docker-compose.prod.yml`,
over HTTPS), after a short demo game played through the real API.

### Web client

| Landing page with live statistics | Command center |
| --- | --- |
| ![Landing page](docs/screenshots/web-landing.png) | ![Dashboard](docs/screenshots/web-dashboard.png) |

| Cook lab and territories | Front businesses |
| --- | --- |
| ![Empire page](docs/screenshots/web-empire.png) | ![Fronts page](docs/screenshots/web-fronts.png) |

| Laundering and the ledger | The DEA file |
| --- | --- |
| ![Launder page](docs/screenshots/web-launder.png) | ![DEA page](docs/screenshots/web-dea.png) |

| Saul and the case files | Account, privacy and deletion |
| --- | --- |
| ![Legal page](docs/screenshots/web-legal.png) | ![Account page](docs/screenshots/web-account.png) |

| The leaderboard | Choosing a new password from the emailed link |
| --- | --- |
| ![Leaderboard page](docs/screenshots/web-leaderboard.png) | ![Reset password page](docs/screenshots/web-reset-password.png) |

| Setting up two-factor sign-in | The second step of signing in |
| --- | --- |
| ![Two-factor setup](docs/screenshots/web-two-factor.png) | ![Code page](docs/screenshots/web-login-code.png) |

| Verifying an email address | |
| --- | --- |
| ![Verify email page](docs/screenshots/web-verify-email.png) | |

| Sign in | Register |
| --- | --- |
| ![Sign-in page](docs/screenshots/web-login.png) | ![Registration page](docs/screenshots/web-register.png) |

Saul's answer in these pictures comes from a local stand-in for the Claude API, so that taking them
needs no API key. With `ANTHROPIC_API_KEY` set, Claude writes it. The leaderboard and the reset page
were taken from the development stack; the rival empires on the leaderboard are demo players whose
standings were set directly in the database, and the reset page was opened from a real email that
Mailpit caught.

### Mobile client

The Flutter app at phone size. These pictures were taken from its web build, so on a real phone the
system bars and fonts look slightly different.

| Sign in | Register | Command center | Cook lab |
| --- | --- | --- | --- |
| <img src="docs/screenshots/mobile-login.png" alt="Mobile: Sign in" width="200"> | <img src="docs/screenshots/mobile-register.png" alt="Mobile: Register" width="200"> | <img src="docs/screenshots/mobile-dashboard.png" alt="Mobile: Command center" width="200"> | <img src="docs/screenshots/mobile-empire.png" alt="Mobile: Cook lab" width="200"> |

| Front businesses | Launder money | DEA file | Call Saul |
| --- | --- | --- | --- |
| <img src="docs/screenshots/mobile-fronts.png" alt="Mobile: Front businesses" width="200"> | <img src="docs/screenshots/mobile-launder.png" alt="Mobile: Launder money" width="200"> | <img src="docs/screenshots/mobile-dea.png" alt="Mobile: DEA file" width="200"> | <img src="docs/screenshots/mobile-legal.png" alt="Mobile: Call Saul" width="200"> |

| Leaderboard | Account | Forgot password | Two-factor code |
| --- | --- | --- | --- |
| <img src="docs/screenshots/mobile-leaderboard.png" alt="Mobile: Leaderboard" width="200"> | <img src="docs/screenshots/mobile-account.png" alt="Mobile: Account" width="200"> | <img src="docs/screenshots/mobile-forgot-password.png" alt="Mobile: Forgot password" width="200"> | <img src="docs/screenshots/mobile-login-code.png" alt="Mobile: Two-factor code" width="200"> |

---

## The game

### The loop

```mermaid
flowchart LR
    Cook["Cook a batch<br/>effort 1 to 10"] -->|"dirty money<br/>and heat"| Dirty[("Dirty money")]
    Dirty --> Launder["Launder through a front<br/>75 percent comes out clean"]
    Launder -->|"clean money"| Clean[("Clean money")]
    Clean -->|"25,000 x next number"| Terr["Claim a territory<br/>5 percent more yield each"]
    Terr --> Cook
    Cook -->|"heat"| Threat{{"DEA threat score"}}
    Launder -->|"heat, flagged transfers"| Threat
    Terr -->|"heat"| Threat
    Launder -->|"front suspicion reaches 100"| Raid["Front raided<br/>and closed for good"]
    Threat -->|"high or critical"| Saul["Consult Saul Goodman"]
```

There is no win screen: it is a sandbox where every choice has a price. Cooking harder earns more
but heats you up; laundering big amounts is fast but flags transfers as evidence; and the DEA
file only ever grows when you are careless.

### Where the ideas come from

Every mechanic is a nod to the shows and is backed by a real piece of engineering.

| Game mechanic | Show reference | What powers it |
| --- | --- | --- |
| Cook lab | Walt and Jesse's superlab | effort curve and heat in the Go API; yield optimiser in the ML service (SciPy) |
| Money laundering | Los Pollos Hermanos, the car wash | 75 percent conversion, ledger and flagging in Go; anomaly detector in the ML service (Isolation Forest) |
| DEA threat | Hank Schrader's investigation | weighted logistic threat score; evidence graph (NetworkX) |
| Legal consultation | Saul Goodman | the Anthropic Claude API, prompted to answer in character |
| Empire state | The whole operation | PostgreSQL through GORM; one empire per player, created on first use |

### The five systems

**Cook lab.** Each cook takes an *effort* from 1 to 10 (decimals allowed). More effort is not
always better: rushing wastes product, so the best yield is at an effort of about **8.33**. A
cook produces kilograms, worth $1,500 each in dirty money, adds heat, and nudges the purity of
your product. Careful cooking (effort up to 7) improves purity; rushing lowers it.

**Territories.** Clean money buys territories (up to 10). Each one adds 5 percent to your lab
capacity, but costs more than the last ($25,000, then $50,000, then $75,000 and so on) and adds
5 heat.

**Front businesses.** Dirty money can only be laundered through a front: a bar, laundromat,
restaurant, auto shop, car wash or nail salon. You can run up to five at a time. Each type has a
*suspicion factor* (a bar is the safest at 0.8, a nail salon the riskiest at 1.3). Every transfer
raises the front's suspicion; at 100 the DEA raids it, it is closed for good and your heat jumps.

**Money laundering.** A transfer turns dirty money into clean money at a 75 percent rate (the
other 25 percent is the fee). Each transfer is analysed, by the ML service when it is available
and by the same rules built into the API otherwise, for patterns the DEA would notice: a very
large single transfer, identical amounts (structuring), transfers in rapid succession, a volume
that does not fit the type of business, or one that is a big share of the front's declared
revenue. Suspicious transfers are *flagged* and become evidence against you.

**The DEA and Saul.** Hank Schrader builds a case from five signals: your heat, your flagged
transfers, the size of your last batch, your territories and how long you have been operating.
The result is a threat score from 0 to 100 in four bands, kept as a history so you can watch it
move. When the score is high you can *consult Saul Goodman*: a Claude-powered character who gives
legal advice and a defence strategy, and every consultation is saved as a case file.

### Rules at a glance

| Rule | Value |
| --- | --- |
| Effort range | 1 to 10 (decimals allowed) |
| Best effort for yield | 8.33 (`10 / (2 x 0.6)`) |
| Lab capacity | 25 kg per cook at purity 50, before bonuses |
| Dirty money per kg | $1,500 |
| Heat added per cook | effort x 2.5 |
| Heat range and cooling | 0 to 100, cools by 6 points per hour |
| Purity | starts at 50, kept between 20 and 99.1 |
| Territory | up to 10; +5 percent yield and +5 heat each; costs $25,000 x (number owned + 1) |
| Front businesses | up to 5 active; name 2 to 40 characters, no `<`, `>` or control characters |
| Laundering amount | $100 to $100,000,000 per transfer |
| Laundering rate | 75 percent clean, 25 percent fee |
| Heat per transfer | 1 point per $100,000 laundered |
| Large-transfer flag | any single transfer over $50,000 |
| Risk flag | analysis risk of 60 or more, or an anomaly |
| Front suspicion | raid at 100: the front closes for good and heat rises by 10 |
| DEA history | a new row only on a real change (see below), newest 200 kept |

### Formulas

These are the actual formulas in `backend/internal/empire/rules.go`,
`backend/internal/laundering/rules.go` and `backend/internal/dea/agent.go`.

```text
x            = effort / 10
effortFactor = x * (1 - 0.6 * x)                      (peaks at effort 8.33)
purityFactor = 1 + (purity - 50) / 200
capacity     = 25 * (1 + 0.05 * territories)
yield (kg)   = capacity * purityFactor * effortFactor
dirty money  = yield * 1500
heat added   = effort * 2.5

purity change = +0.6                        when effort <= 7
              = 0.6 - (effort - 7) * 1.4/3  when effort  > 7   (-0.8 at effort 10)

clean money  = amount * 0.75
heat added   = amount / 100,000

suspicion gain = min(amount / max(front revenue, 20,000) * 10 * typeFactor, 30)
                 + 0.1 * analysis risk score

pressure     = 0.35 * min(heat / 100, 1)
             + 0.30 * min(flagged transfers / 20, 1)
             + 0.15 * min(last batch yield / 1000, 1)
             + 0.10 * min(territories / 10, 1)
             + 0.10 * min(days active / 365, 1)
threat score = 100 / (1 + e^(-8 * (pressure - 0.5)))
```

A **worked example.** A brand-new player cooks at effort 8: yield 10.4 kg, so $15,600 dirty
money, heat +20, purity +0.13. The DEA threat is only 3.1 (low). Laundering all $15,600 through a
fresh restaurant gives $11,700 clean ($3,900 fee), adds 7.8 suspicion to the restaurant and
0.16 heat. The same player at maximum on every signal (heat 100, 20 flagged transfers, a
1,000 kg batch, 10 territories, a year of play) scores 98.2, which is as close to certain
conviction as the model gets.

### Risk bands

The same four bands are used by the API, the ML service and every client.

| Threat score | Level | What Hank thinks |
| --- | --- | --- |
| below 25 | `low` | Hank suspects nothing. Stay clean. |
| 25 to below 50 | `medium` | Hank is sniffing around. Reduce activity. |
| 50 to below 75 | `high` | A case is being built. Lawyer up. |
| 75 and above | `critical` | They know. It's over, unless you talk to Saul. |

A new row is added to the threat history only when the picture changed: a different risk level,
a score move of at least 0.5, new evidence, or five minutes have passed. Without that rule,
refreshing the dashboard would fill the table with identical rows.

---

## Architecture

### System context

```mermaid
flowchart LR
    subgraph Clients
        Web["Web client<br/>Next.js 16"]
        Mobile["Mobile client<br/>Flutter"]
    end
    API["Go API<br/>Gin and GORM<br/>port 8080"]
    DB[("PostgreSQL 16")]
    ML["ML service<br/>FastAPI<br/>port 8000"]
    Claude["Anthropic API<br/>Saul Goodman"]
    Web -->|"JSON over HTTPS<br/>httpOnly cookie"| API
    Mobile -->|"JSON over HTTPS<br/>Bearer token"| API
    API -->|"GORM, pgx"| DB
    API -->|"shared API key<br/>1.5 s timeout<br/>circuit breaker"| ML
    API -->|"25 s timeout<br/>optional"| Claude
```

The browser and the phone only ever talk to the Go API. The ML service is never exposed to
clients, and the API works without it.

### Runtime topology in Docker

`docker-compose.yml` runs four containers. (In production `docker-compose.prod.yml` adds Caddy and a
second copy of the API; the `monitoring` profile adds Prometheus and Alertmanager on a network of
their own.) The two *internal* networks have no
route to the internet or to the host, so a compromised web container could not reach the
database or the ML service, and the database cannot call out.

```mermaid
flowchart TB
    User["Browser or phone"]
    subgraph host["Docker host"]
        subgraph pub["network: public"]
            web["hos-web<br/>Next.js standalone<br/>3000 inside, 3100 on the host"]
            api["hos-backend<br/>Go API, non-root<br/>8080 inside, 8180 on the host"]
        end
        subgraph dat["network: data - internal"]
            pg[("hos-postgres<br/>postgres 16 alpine<br/>volume hos-pgdata")]
        end
        subgraph mln["network: ml - internal"]
            ml["hos-ml<br/>FastAPI, non-root<br/>8000, never published"]
        end
    end
    Claude["api.anthropic.com"]
    User --> web
    User --> api
    api --- pg
    api --- ml
    api --> Claude
```

Start-up order is enforced with health checks: PostgreSQL and the ML service must be healthy
before the API starts, and the API must be healthy before the web client starts.

### Backend packages

```mermaid
flowchart TB
    main["cmd/server"] --> server
    main --> config
    main --> db
    server["server<br/>router and middleware wiring"] --> auth
    server --> game
    server --> empire
    server --> dea
    server --> laundering
    server --> legal
    server --> middleware
    game --> dea
    game --> empire
    game --> laundering
    dea --> empire
    laundering --> empire
    legal --> empire
    dea --> mlclient
    laundering --> mlclient
    empire --> mlclient
    auth --> models
    empire --> models
    dea --> models
    laundering --> models
    legal --> models
    db --> models
    middleware --> auth
    mlclient --> config
```

| Package | Responsibility |
| --- | --- |
| `cmd/server` | start-up: load and validate config, connect to the database, migrate, serve, shut down gracefully |
| `internal/config` | reads every environment variable, validates them all and reports all problems at once |
| `internal/server` | builds the Gin engine: middleware order, route groups, `/healthz`, `/livez` |
| `internal/auth` | register, login, logout, `me`, password change and reset, email verification, two-factor sign-in, export and deletion; bcrypt; JWT issue and verification |
| `internal/empire` | cook lab, territories, front businesses, advice, and the row-locking helper `WithEmpire` |
| `internal/laundering` | the launder transaction, the analysis, the ledger |
| `internal/dea` | threat evaluation, history and evidence |
| `internal/legal` | Saul: the Claude request, case storage and paging |
| `internal/game` | the combined game state and the public statistics |
| `internal/mlclient` | HTTP client for the ML service with timeout, response cap and circuit breaker |
| `internal/logging` | structured logs (`log/slog`), text or JSON, with the id of the request; errors also go to Sentry when configured |
| `internal/ratelimit` | request counters in PostgreSQL, shared by every copy of the API, with an in-memory fallback |
| `internal/middleware` | request ids, access log, panic recovery, JWT auth, rate limiting, body limits, JSON-only, origin check, security headers |
| `internal/models` | the GORM models |
| `internal/db` | connection with retries, pool settings, versioned SQL migrations |
| `pkg/response` | the JSON envelope and the translation of validation errors into sentences |

### How a request travels

```mermaid
flowchart TD
    In["Incoming request"] --> Rec["Recovery: a panic becomes a 500"]
    Rec --> Log["Logger<br/>skips /healthz"]
    Log --> Sec["Security headers"]
    Sec --> Cors["CORS<br/>exact origins only"]
    Cors --> Health{"Path is /healthz?"}
    Health -->|"yes"| HC["Health check: database and ML"]
    Health -->|"no, /api/v1"| Body["Body limit 1 MiB"]
    Body --> Json["JSON only: 415 otherwise"]
    Json --> Origin["Origin check: 403 for a foreign origin"]
    Origin --> RLApi["Rate limit: 240 per minute per IP"]
    RLApi --> Pub{"Which route?"}
    Pub -->|"register, login"| RLAuth["Auth limit: 10 per minute"]
    Pub -->|"stats"| Stats["Public, cached 30 seconds"]
    Pub -->|"everything else"| Jwt["JWT: cookie or Bearer header"]
    Jwt --> Legal{"Saul?"}
    Legal -->|"yes"| RLLegal["Legal limit: 5 per minute"]
    Legal -->|"no"| Handler["Handler"]
    RLLegal --> Handler
    RLAuth --> Handler
    Stats --> Handler
    Handler --> Out["Envelope: success, message, data or error"]
```

### Signing in

```mermaid
sequenceDiagram
    participant B as Browser
    participant A as Go API
    participant D as PostgreSQL
    B->>A: POST /api/v1/auth/login (email, password)
    A->>D: find the user by email
    A->>A: bcrypt compare (an unknown email is compared against a dummy hash, same timing)
    alt wrong email or wrong password
        A-->>B: 401 "invalid email or password" (the same sentence for both)
    else correct
        A-->>B: 200 token, expires_at, user and Set-Cookie heisenberg_token (httpOnly, SameSite Lax)
    end
    B->>A: GET /api/v1/game/state (the browser sends the cookie by itself)
    A->>A: verify HS256 signature, issuer and expiry
    A->>D: does the account still have the token version in the token?
    A-->>B: 200 game state
```

For a player with **two-factor sign-in** the password only earns a `challenge`, valid for five
minutes. `POST /auth/login/2fa` exchanges it, together with a code from the authenticator app or a
recovery code, for the session.

The mobile app does the same login but keeps the returned `token` and sends it as
`Authorization: Bearer ...`, because a phone has no cookie jar to rely on.

Every token carries the **version** of the account it was issued for. Changing the password or
choosing "Sign out everywhere" raises the version, so all older tokens stop working at once. The
price is one primary-key lookup per request.

### Cooking a batch

```mermaid
sequenceDiagram
    participant C as Client
    participant A as Go API
    participant D as PostgreSQL
    C->>A: POST /empire/cook {effort}
    A->>A: validate effort (1 to 10)
    A->>D: BEGIN, SELECT empire FOR UPDATE
    A->>A: cool the heat for the time since the last change
    A->>A: yield, dirty money, heat, purity from the formulas
    A->>D: UPDATE empire, COMMIT
    A-->>C: empire, effort, yield_gained, dirty_gained, heat_added, purity_delta
```

### Laundering a transfer

The slow part (the ML call) happens *before* the database lock is taken, and everything is
re-checked inside the lock, so a slow ML service can never keep a player's empire locked.

```mermaid
sequenceDiagram
    participant C as Client
    participant A as Go API
    participant M as ML service
    participant D as PostgreSQL
    C->>A: POST /launder {amount, business_id}
    A->>A: validate the amount ($100 to $100,000,000)
    A->>D: read the front and its last 19 transfers (no lock)
    A->>M: POST /ml/laundering/analyze
    alt ML answers sensibly
        M-->>A: risk score, anomaly, patterns
    else off, slow, down, or nonsense
        A->>A: built-in analysis, source local
    end
    A->>D: BEGIN, lock the empire row
    A->>D: re-check that the front is yours and open and there is enough dirty money
    A->>D: move money, add heat, raise suspicion, maybe close the front, write the transaction
    A->>D: COMMIT
    A-->>C: transaction, cleaned_amount, fee, suspicion_gain, front_closed, front, empire, analysis
    opt the transfer was flagged
        A->>M: POST /ml/evidence (best effort, after the commit)
    end
```

### The DEA's assessment

```mermaid
sequenceDiagram
    participant C as Client
    participant A as Go API
    participant M as ML service
    participant D as PostgreSQL
    C->>A: GET /game/state or GET /dea/threat
    A->>D: read heat, flagged count, batch yield, territories, age
    A->>M: POST /ml/threat/analyze
    alt valid answer (score 0 to 100, known level)
        M-->>A: threat_score, risk_level, prediction, recommendation
    else anything else
        A->>A: heuristic model, source heuristic
    end
    A->>D: lock, compare with the latest row
    alt changed (level, 0.5 points, new evidence or 5 minutes)
        A->>D: insert a new row, keep only the newest 200
    else unchanged
        A->>D: reuse the latest row
    end
    A-->>C: the current threat
```

### Consulting Saul

```mermaid
sequenceDiagram
    participant C as Client
    participant A as Go API
    participant L as Anthropic API
    participant D as PostgreSQL
    C->>A: POST /legal/consult {charge, evidence, player_context}
    A->>A: validate lengths (200 and 2000 characters)
    alt no ANTHROPIC_API_KEY
        A-->>C: 503 Saul is not available (no API key configured)
    else key present
        A->>L: messages request, 25 s timeout, reply capped at 1 MiB
        alt Claude fails, is slow or answers badly
            A-->>C: 502 Saul is not answering right now (details only logged)
        else usable answer
            L-->>A: advice, risk level, defence
            A->>D: store the case (status open, severity 1 to 4)
            A-->>C: the saved case
        end
    end
```

### How the API survives a bad ML service

```mermaid
stateDiagram-v2
    [*] --> Closed
    Closed --> Closed: success resets the failure count
    Closed --> Open: 3 failures in a row
    Open --> HalfOpen: after 15 seconds
    HalfOpen --> Closed: the one trial request succeeds
    HalfOpen --> Open: the trial fails
    note right of Open
        No request is sent to the ML service.
        The API answers from its built-in rules.
    end note
```

On top of the breaker, every ML answer is *validated* before it is trusted: a score outside 0 to
100, an unknown risk level or a missing field is treated as a failure and the built-in rules
answer instead.

### Data model

```mermaid
erDiagram
    User ||--o| Empire : owns
    User ||--o{ RecoveryCode : "keeps, stored as hashes"
    Empire ||--o{ FrontBusiness : runs
    Empire ||--o{ Transaction : records
    Empire ||--o{ LegalCase : faces
    Empire ||--o{ DEAThreat : "is assessed in"
    FrontBusiness ||--o{ Transaction : "is used by"

    User {
        uint id PK
        string username UK
        string email UK
        string password_hash "bcrypt, never serialised"
        string alias
        int token_version "raised to end every session"
        time email_verified_at
        bytes totp_secret "encrypted, never serialised"
        time two_factor_enabled_at
    }
    Empire {
        uint id PK
        uint user_id UK
        string name
        float purity_rating
        float batch_yield
        float dirty_money
        float clean_money
        float heat_level
        time heat_updated_at
        int territory_count
    }
    FrontBusiness {
        uint id PK
        uint empire_id
        string name
        string type
        float revenue
        float suspicion
        bool is_active
        string shutdown_reason
    }
    Transaction {
        uint id PK
        uint empire_id
        float amount
        string type "dirty, clean or laundered"
        uint business_id
        bool flagged
        string flag_reason
        float risk_score
    }
    LegalCase {
        uint id PK
        uint empire_id
        string charge
        string evidence
        string status "open, dismissed or convicted"
        int severity "1 to 4"
        string risk
        string advice
        string defense
    }
    DEAThreat {
        uint id PK
        uint empire_id
        float threat_score
        int evidence_count
        string lead_agent
        bool is_active
        string risk_level
        string source "ml or heuristic"
    }
```

The game models also carry `created_at`, `updated_at` and a soft-delete column. The schema is
managed by versioned SQL files (see the deployment notes).

### Consistency under concurrency

- **One lock per player.** `empire.WithEmpire` opens a transaction and reads the player's empire
  row `FOR UPDATE`. Cooking, laundering, claiming territories and opening fronts all go through
  it, so concurrent requests queue up instead of overwriting each other.
- **No double empires.** The empire is created on first use under a unique index on `user_id`
  with `ON CONFLICT DO NOTHING`, so simultaneous first requests still create exactly one.
- **No long locks.** Network calls (ML, Claude) are made before a lock is taken or after it is
  released, never while holding it.
- **One active DEA row.** The history is updated under a lock on the empire so concurrent
  evaluations create one row, not several, and exactly one row is marked active.
- **Tests that prove it.** The test suite fires concurrent cooks, transfers, front openings and
  evaluations and checks that no update is lost, money cannot be overdrawn and limits hold.

### Web client architecture

```mermaid
flowchart TB
    subgraph Pages["Next.js App Router pages"]
        P1["/ landing"]
        P2["/login, /register"]
        P3["/dashboard and its six pages"]
    end
    Views["Client views<br/>EmpireView, FrontsView, LaunderView, DeaView, LegalView"]
    Shell["DashboardShell and GameStateGate"]
    Q["TanStack Query<br/>queries.ts: keys, hooks, invalidation"]
    S["zustand store<br/>who is signed in"]
    Api["api.ts<br/>typed axios client, cookie credentials"]
    V["Pure helpers<br/>validation, format, rules, risk, dea"]
    Server["Go API"]
    P1 --> Views
    P2 --> S
    P3 --> Shell --> Views
    Views --> Q --> Api --> Server
    Views --> V
    Api -->|"401"| S
```

### Mobile client architecture

```mermaid
flowchart TB
    main["main.dart"] --> Root["HeisenbergApp"]
    Root --> ApiS["ApiService<br/>typed errors, Bearer token"]
    Root --> Auth["AuthProvider<br/>signed in or not"]
    Auth -->|"status changes rebuild everything below"| Scope["SessionScope<br/>keyed by auth status"]
    Scope --> G["GameProvider"]
    Scope --> L["LedgerProvider"]
    Scope --> De["DeaProvider"]
    Scope --> Le["LegalProvider"]
    Scope --> App["MaterialApp and AuthGate"]
    App --> Screens["Dashboard, Cook lab, Fronts,<br/>Launder, DEA file, Saul"]
    Screens --> G
    Screens --> L
    Screens --> De
    Screens --> Le
    G --> ApiS
    L --> ApiS
    De --> ApiS
    Le --> ApiS
```

---

## Technology stack

| Layer | Technology | Notes |
| --- | --- | --- |
| API | Go 1.26, Gin 1.12 | `gin-contrib/cors` for CORS, `go-playground/validator` for input |
| Persistence | GORM 1.31, pgx driver, PostgreSQL 16 | additive `AutoMigrate`, pool of 25 connections |
| Auth | bcrypt, JWT (HS256, `golang-jwt/jwt/v5`) | httpOnly cookie for the web, Bearer for mobile |
| ML service | FastAPI 0.136, Uvicorn, Pydantic 2 | Python 3.12, all dependencies pinned |
| ML libraries | scikit-learn 1.8, SciPy 1.17, NetworkX 3.6, NumPy 2.4 | logistic regression, Isolation Forest, scalar minimisation, evidence graph |
| Legal | Anthropic Messages API | model from `ANTHROPIC_MODEL`, optional |
| Web | Next.js 16.2 (App Router, Turbopack), React 19.2, TypeScript 5 | `output: "standalone"` |
| Web state and data | TanStack Query 5, zustand 5, axios | recharts 3 for the threat chart, lucide icons |
| Web styling | Tailwind CSS 4 plus a small global stylesheet | fonts: Bebas Neue, Barlow, Share Tech Mono |
| Web tests | Vitest 5, Testing Library, happy-dom | 26 files, 325 tests |
| Mobile | Flutter 3.47.5, Dart 3.13 | Provider 6, `material_ui` (the standalone Material library), `http`, `shared_preferences` |
| Containers | Docker Compose, multi-stage non-root images | three networks, health checks, one named volume |
| CI | GitHub Actions | five jobs including the whole stack |

---

## Repository layout

```text
heisenberg-os/
|-- docker-compose.yml          the whole stack: postgres, ml-service, backend, web
|-- docker-compose.prod.yml     what changes on a real server: Caddy with HTTPS, one domain
|-- deploy/                     Caddyfile and the template for the production .env
|-- docs/screenshots/           the pictures in this README
|-- .env.example                variables read by docker-compose.yml
|-- CHANGELOG.md                what changed, including every breaking API change
|-- .github/workflows/          ci.yml (backend, ml, web, mobile, docker stack), security.yml
|-- .github/dependabot.yml      weekly dependency updates
|-- scripts/
|   |-- verify-all.ps1          runs every suite and prints a summary table
|   |-- smoke-test.ps1          plays a short game against a running stack
|   |-- backup-db.sh            saves the database of the running stack
|   `-- restore-db.sh           puts a backup back
|
|-- backend/                    Go API
|   |-- cmd/server/             main(): config, database, migrate, serve, graceful stop
|   |-- internal/
|   |   |-- auth/               sign-in, sessions, password change, bcrypt, JWT
|   |   |-- config/             environment variables and their validation
|   |   |-- db/                 connection with retries, pool, migrations
|   |   |-- dea/                threat evaluation, history, evidence
|   |   |-- empire/             cook lab, territories, fronts, advice, WithEmpire
|   |   |-- game/               combined game state, public statistics
|   |   |-- laundering/         launder transaction, analysis, ledger
|   |   |-- legal/              Saul and the case files
|   |   |-- logging/            structured logs with request ids
|   |   |-- ratelimit/          counters shared by every copy of the API
|   |   |-- middleware/         access log, JWT, rate limit, body limit, JSON only, origin, headers
|   |   |-- mlclient/           ML service client with circuit breaker
|   |   |-- models/             GORM models
|   |   `-- server/             router and integration tests of the whole API
|   |-- pkg/response/           response envelope and validation error sentences
|   |-- Dockerfile              multi-stage, static binary, non-root
|   `-- .env.example
|
|-- ml-service/                 FastAPI service
|   |-- app/
|   |   |-- main.py             app, routers, /health
|   |   |-- security.py         shared API key check (constant-time compare)
|   |   |-- models/schemas.py   Pydantic request and response models with limits
|   |   |-- routers/            threat, evidence, yield_optimizer, laundering
|   |   `-- services/           dea_agent, yield_model, laundering_detector
|   |-- tests/                  117 tests
|   |-- requirements.txt        pinned runtime dependencies
|   |-- requirements-dev.txt    plus pytest and httpx
|   `-- Dockerfile              python:3.12-slim, non-root
|
|-- web/                        Next.js client (see web/README.md)
|   |-- app/                    pages, components, lib (api, queries, store, validation, ...)
|   `-- Dockerfile              three-stage build, standalone server, non-root
|
`-- mobile/                     Flutter client (see mobile/README.md)
    |-- lib/                    models, services, providers, screens, widgets, utils
    `-- test/                   unit and widget tests, support/fixtures.dart
```

---

## Getting started

### Prerequisites

| To run | You need |
| --- | --- |
| the whole stack | Docker with Compose v2 |
| the backend alone | Go 1.26, a PostgreSQL 16 database |
| the ML service alone | Python 3.12 |
| the web client alone | Node.js 22.12 or newer |
| the mobile client | Flutter 3.47.5 and an emulator or an Android phone |

### Option A: everything in Docker (recommended)

```bash
git clone https://github.com/MuaazTasawar/heisenberg-os.git
cd heisenberg-os
cp .env.example .env
```

Edit `.env` and set two secrets (everything else has a working default):

```bash
# JWT_SECRET: at least 32 characters
openssl rand -hex 32
# ML_API_KEY: shared between the API and the ML service (or leave empty for local use)
openssl rand -hex 16
```

On Windows PowerShell, `[guid]::NewGuid().ToString('N') + [guid]::NewGuid().ToString('N')` makes
a 64-character secret. Keep `POSTGRES_PASSWORD` to letters and digits: it becomes part of a URL.

```bash
docker compose up -d --build --wait     # first build takes several minutes
```

| What | Address |
| --- | --- |
| Web client | <http://localhost:3100> |
| API | <http://localhost:8180/api/v1> |
| Health check | <http://localhost:8180/healthz> |

The host ports (3100 and 8180) are deliberately different from the development servers (3000
and 8080) so both can run at once. They can be changed with `HOS_WEB_PORT` and `HOS_API_PORT` in
`.env`.

Check that it works by playing a short game against it:

```powershell
./scripts/smoke-test.ps1 -RequireMl
```

```bash
docker compose logs -f backend      # follow the API log
docker compose down                 # stop (add -v to also delete the database)
```

### Option B: develop each part on its own

**1. PostgreSQL**

```bash
docker run -d --name heisenberg-postgres -p 5432:5432 \
  -e POSTGRES_PASSWORD=choose-a-password -e POSTGRES_DB=heisenberg_os \
  postgres:16-alpine
```

**2. ML service** (optional: the API works without it)

```bash
cd ml-service
python -m venv .venv && source .venv/bin/activate      # Windows: .venv\Scripts\activate
pip install -r requirements-dev.txt
uvicorn app.main:app --port 8000
# interactive docs: http://localhost:8000/docs
```

**3. Backend**

```bash
cd backend
cp .env.example .env        # then set DATABASE_URL and JWT_SECRET (openssl rand -hex 32)
go run ./cmd/server         # http://localhost:8080
```

The API reports every configuration problem at once at start-up, so a missing secret is easy to
fix. Tables are created and migrated automatically.

**4. Web client**

```bash
cd web
npm ci
cp .env.example .env.local  # NEXT_PUBLIC_API_URL, default http://localhost:8080/api/v1
npm run dev                 # http://localhost:3000
```

**5. Mobile client**

```bash
cd mobile
flutter pub get
flutter run                                   # Android emulator: API at 10.0.2.2:8080
# a real phone: use your computer's address on the Wi-Fi
flutter run --dart-define=API_BASE_URL=http://192.168.1.5:8080/api/v1
```

Against the Docker stack, use port 8180 instead. More detail is in
[`mobile/README.md`](mobile/README.md).

### Try the API with curl

```bash
API=http://localhost:8180/api/v1

# register and sign in (the token is also set as a cookie)
curl -s $API/auth/register -H 'Content-Type: application/json' \
  -d '{"username":"walter","email":"walter@example.com","password":"Say-my-name-1","alias":"Heisenberg"}'
TOKEN=$(curl -s $API/auth/login -H 'Content-Type: application/json' \
  -d '{"email":"walter@example.com","password":"Say-my-name-1"}' | jq -r .data.token)

# the whole game in one call
curl -s $API/game/state -H "Authorization: Bearer $TOKEN" | jq

# cook at the best effort
curl -s $API/empire/cook -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"effort": 8.33}' | jq

# open a front and launder through it
curl -s $API/empire/front -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"name":"Los Pollos","type":"restaurant"}' | jq
curl -s $API/launder -H "Authorization: Bearer $TOKEN" \
  -H 'Content-Type: application/json' -d '{"amount": 10000, "business_id": 1}' | jq
```

---

## Configuration reference

### Backend (`backend/.env`, or the container environment)

| Variable | Default | Meaning |
| --- | --- | --- |
| `APP_ENV` | `development` | `development` or `production`. Production uses Gin's release mode and requires `COOKIE_SECURE=true`. |
| `PORT` | `8080` | listen port |
| `LISTEN_HOST` | all interfaces | an IP address or `localhost` |
| `DATABASE_URL` | **required** | PostgreSQL connection URL |
| `DATABASE_MAX_CONNS` | `25` (Compose: `20`) | connection pool of this copy; all copies together, twice as many during a deploy, must stay below PostgreSQL's `max_connections` (100) |
| `DATABASE_SCHEMA` | none | keeps the tables in their own schema (the integration tests use this) |
| `JWT_SECRET` | **required** | at least 32 characters; placeholders such as `change-me` are rejected |
| `TWO_FACTOR_KEY` | `JWT_SECRET` | encrypts the two-factor secrets. Before changing `JWT_SECRET`, put its old value here, or nobody's authenticator app works any more |
| `JWT_TTL_HOURS` | `72` | token and cookie lifetime, 1 to 720 |
| `COOKIE_SECURE` | `false` | mark the session cookie `Secure` (needs HTTPS) |
| `CORS_ALLOWED_ORIGINS` | `http://localhost:3000` | comma-separated exact origins; no wildcards |
| `TRUSTED_PROXIES` | none | reverse-proxy IPs whose `X-Forwarded-For` is trusted |
| `ML_SERVICE_URL` | `http://localhost:8000` | empty disables the ML service completely |
| `ML_API_KEY` | empty | sent as `X-API-Key`; must equal the ML service's key |
| `ML_TIMEOUT_MS` | `1500` | 50 to 30000 |
| `ANTHROPIC_API_KEY` | empty | without it `/legal/consult` answers 503 |
| `ANTHROPIC_MODEL` | `claude-sonnet-5-5` | model used for Saul |
| `ANTHROPIC_BASE_URL` | `https://api.anthropic.com` | useful for tests or a proxy |
| `ANTHROPIC_TIMEOUT_SEC` | `25` | 1 to 120 |
| `LOG_LEVEL` | `info` | `debug`, `info`, `warn` or `error` |
| `LOG_FORMAT` | `text`, in production `json` | `json` writes one object per line for a log collector |
| `RATE_LIMIT_AUTH_PER_MIN` | `10` | register, login and password change, per client IP; `0` turns it off |
| `RATE_LIMIT_LEGAL_PER_MIN` | `5` | Saul, per client IP |
| `RATE_LIMIT_API_PER_MIN` | `240` | everything under `/api/v1`, per client IP |
| `METRICS_PORT` | `9090` | Prometheus metrics at `/metrics` on their own port; `off` disables them. Never publish this port. |
| `SMTP_HOST` | empty | the mail server for password reset and verification emails; empty turns both off (`503`) |
| `SMTP_PORT`, `SMTP_TLS` | `587`, `starttls` | `starttls`, `tls` (usually port 465) or `none` (local test servers only; refused in production with a password) |
| `SMTP_USERNAME`, `SMTP_PASSWORD` | empty | the mail server account |
| `MAIL_FROM` | **required with `SMTP_HOST`** | the sender, for example `Heisenberg OS <no-reply@example.com>` |
| `PUBLIC_WEB_URL` | the first `CORS_ALLOWED_ORIGINS` entry | where reset links point; must be `https` in production when mail is on |
| `REQUIRE_VERIFIED_EMAIL` | `false` | `true` lets only players with a verified address consult Saul; needs `SMTP_HOST` |
| `SENTRY_DSN` | empty | reports every logged error and panic to a Sentry or GlitchTip project |

### ML service

| Variable | Default | Meaning |
| --- | --- | --- |
| `ML_API_KEY` | empty | when set, every `/ml/...` request must send it as `X-API-Key` (constant-time compare). Empty disables the check, for local development only. |
| `ALLOWED_ORIGINS` | none | only if a web page must call the service directly; the API never needs it |

### Docker Compose (`.env` in the repository root)

| Variable | Default | Meaning |
| --- | --- | --- |
| `POSTGRES_USER`, `POSTGRES_DB` | `postgres`, `heisenberg_os` | database account and name |
| `POSTGRES_PASSWORD` | **required** | letters and digits only (it is embedded in a URL) |
| `JWT_SECRET` | **required** | as above |
| `ML_API_KEY` | empty | shared with the ML service |
| `ANTHROPIC_API_KEY`, `ANTHROPIC_MODEL` | empty, `claude-sonnet-5-5` | enable Saul |
| `HOS_WEB_PORT`, `HOS_API_PORT` | `3100`, `8180` | ports on the host |
| `APP_ENV`, `COOKIE_SECURE` | `development`, `false` | see the deployment notes |
| `LOG_LEVEL` | `info` | passed through to the API |
| `HOS_DOMAIN` | **required in production** | the public domain; only read by `docker-compose.prod.yml` |
| `HOS_HTTP_PORT`, `HOS_HTTPS_PORT` | `80`, `443` | production only: Caddy's ports on the host |
| `HOS_PUBLIC_ORIGIN` | `https://HOS_DOMAIN` | production only: needed when the site is not on port 443 |
| `HOS_SUBNET` | `10.213.77.0/24` | production only: the network whose proxy the API trusts |
| `RATE_LIMIT_*` | as above | passed through to the API |
| `SMTP_*`, `MAIL_FROM`, `PUBLIC_WEB_URL` | as above | email; with the `mail` profile use `SMTP_HOST=mailpit`, `SMTP_PORT=1025`, `SMTP_TLS=none` |
| `HOS_MAILPIT_PORT`, `HOS_PROMETHEUS_PORT` | `8025`, `9091` | Mailpit and Prometheus on `127.0.0.1` (profiles `mail` and `monitoring`) |
| `HOS_ALERTMANAGER_PORT` | `9093` | Alertmanager on `127.0.0.1` (profile `monitoring`) |
| `ALERT_EMAIL_TO`, `ALERT_SLACK_WEBHOOK` | empty | who receives alerts; email uses the `SMTP_*` server |
| `ALERT_HEARTBEAT_URL` | empty | called every 5 minutes; an outside service warns you when the calls stop |
| `HOS_API_REPLICAS` | `2` | production only: copies of the API |
| `DATABASE_MAX_CONNS`, `TWO_FACTOR_KEY`, `REQUIRE_VERIFIED_EMAIL`, `SENTRY_DSN` | as above | passed through to the API |
| `PROMETHEUS_RETENTION` | `15d` | how long Prometheus keeps metrics |

The web build argument `NEXT_PUBLIC_API_URL` and the API's `CORS_ALLOWED_ORIGINS` are derived by
the compose file from `HOS_API_PORT` and `HOS_WEB_PORT`.

### Web and mobile

| Where | Setting | Default |
| --- | --- | --- |
| `web/.env.local` or the Docker build argument | `NEXT_PUBLIC_API_URL` (read at **build** time) | `http://localhost:8080/api/v1` |
| `flutter run` | `--dart-define=API_BASE_URL=...` | `http://10.0.2.2:8080/api/v1` |

---

## API reference

### Conventions

- **Base URL:** `/api/v1`. The health checks `/healthz` and `/livez` are outside the prefix.
- **Request id:** every answer has an `X-Request-ID` header. The same id is in every log line of that
  request, so quote it when something went wrong.
- **Content type:** requests with a body must be `application/json` (otherwise `415`). Bodies are
  limited to 1 MiB (otherwise `413`).
- **Authentication:** an httpOnly cookie `heisenberg_token`, or `Authorization: Bearer <token>`.
  Public routes are marked below.
- **Envelope:** every response, success or failure, has the same shape.

```json
{ "success": true,  "message": "Batch cooked", "data": { } }
{ "success": false, "message": "", "error": "effort must be a number from 1 to 10" }
```

Several validation problems in one request are joined into one sentence with `; `.

| Status | Meaning |
| --- | --- |
| `200`, `201` | success (201 for register and for opening a front) |
| `400` | the request is invalid; `error` says exactly what to fix |
| `401` | not signed in, or the token is invalid, expired or revoked |
| `403` | the request carries a browser origin that is not allowed, or the current password or a two-factor code is wrong |
| `404` | no such route, or no such record **of yours** |
| `405` | the route exists but not with that method |
| `409` | a conflict: a taken username or email, a duplicate front name |
| `413` | body larger than 1 MiB |
| `415` | body is not JSON |
| `429` | rate limit hit; the `Retry-After` header says how many seconds to wait |
| `502`, `503` | Saul (the Claude API) could not answer |
| `500` | something unexpected; the message is generic and the details are only logged |

Records belong to a player: asking for another player's front, transaction or case answers `404`
exactly as if it did not exist.

### Endpoints

| Method and path | Auth | What it does |
| --- | --- | --- |
| `POST /auth/register` | public, auth limit | create an account (201) |
| `POST /auth/login` | public, auth limit | sign in; returns `token`, `expires_at`, `user` and sets the cookie, or `two_factor_required` and a `challenge` |
| `POST /auth/login/2fa` | public, auth limit | `challenge`, `code` (from the app, or a recovery code); completes the sign-in |
| `POST /auth/verify-email` | public, auth limit | `token` from the emailed link, valid for 48 hours |
| `POST /auth/verify-email/resend` | yes, auth limit | sends the link again, at most 3 times an hour |
| `POST /auth/2fa/setup` | yes, auth limit | `password`; returns a new `secret` and `otpauth_url` for the QR code |
| `POST /auth/2fa/enable` | yes, auth limit | `code`; turns it on and returns ten `recovery_codes`, once |
| `POST /auth/2fa/disable` | yes, auth limit | `password`, `code`; turns it off |
| `POST /auth/logout` | public | clears the cookie |
| `POST /auth/logout-all` | yes | ends every session of the player, this one included |
| `POST /auth/password` | yes, auth limit | `current_password`, `new_password`; ends every other session and answers like a sign-in |
| `GET /auth/me` | yes | the signed-in player |
| `PATCH /auth/me` | yes | `leaderboard_hidden`: show or hide the player on the leaderboard |
| `POST /auth/password-reset` | public, auth limit | `email`; emails a reset link (`202` whether or not the account exists; at most one a minute per account; `503` without a mail server) |
| `POST /auth/password-reset/confirm` | public, auth limit | `token`, `new_password`; the link works once, for 30 minutes, and ends every session |
| `GET /auth/account/export` | yes | everything stored about the player, as JSON (GDPR access and portability) |
| `DELETE /auth/account` | yes, auth limit | `password`; deletes the account and all its records for good |
| `GET /stats` | public | numbers of the whole game, cached for 30 seconds |
| `GET /leaderboard` | public | the top 25 empires by territory, then clean money: aliases only, cached for 30 seconds |
| `GET /leaderboard/me` | yes | the player's own rank (`null` while hidden) and the number of ranked empires |
| `GET /game/state` | yes | empire, DEA threat, latest legal cases and the game `rules` in one call |
| `GET /empire` | yes | the player's empire (created on first use) |
| `POST /empire/cook` | yes | cook a batch |
| `GET /empire/advice?effort=5` | yes | what a planned effort would yield compared with the best one |
| `POST /empire/territory` | yes | buy the next territory with clean money |
| `GET /empire/front-types` | yes | the six kinds of front business |
| `GET /empire/fronts` | yes | the player's fronts |
| `POST /empire/front` | yes | open a front (201) |
| `DELETE /empire/front/:id` | yes | close a front |
| `POST /launder` | yes | launder dirty money through a front |
| `GET /transactions` | yes | the ledger: `limit` (1 to 200, default 50), `offset`, `flagged` |
| `GET /dea/threat` | yes | the current threat, evaluated now |
| `GET /dea/history?limit=` | yes | the threat history, newest first (1 to 200) |
| `GET /dea/evidence` | yes | what the DEA holds against the player |
| `POST /legal/consult` | yes, legal limit | ask Saul; stores and returns the case |
| `GET /legal/cases` | yes | the player's case files, newest first, paged |
| `GET /legal/cases/:id` | yes | one case file |
| `GET /healthz` | public | database and ML status (`ok`, `degraded` or `down`) |
| `GET /livez` | public | the process answers; checks nothing else |

### Examples

**Register and sign in**

```http
POST /api/v1/auth/register
{ "username": "walter", "email": "walter@example.com", "password": "Say-my-name-1", "alias": "Heisenberg" }
```

Username: 3 to 32 characters from `a-z 0-9 _ . -` (stored in lower case). Password: 8 to 72 bytes.
Email: at most 254 characters. Alias: at most 64 characters, optional (defaults to the username).

```http
POST /api/v1/auth/login
{ "email": "walter@example.com", "password": "Say-my-name-1" }
```
```json
{
  "success": true,
  "message": "I am the one who knocks",
  "data": { "token": "eyJhbGciOi...", "expires_at": "2026-12-04T10:00:00Z",
            "user": { "id": 1, "username": "walter", "email": "walter@example.com", "alias": "Heisenberg" } }
}
```

**Cook**

```http
POST /api/v1/empire/cook
{ "effort": 8 }
```
```json
{
  "success": true, "message": "Batch cooked",
  "data": {
    "empire": { "id": 1, "name": "Heisenberg's Empire", "dirty_money": 15600, "heat_level": 20, "purity_rating": 50.13, "...": "..." },
    "effort": 8, "yield_gained": 10.4, "dirty_gained": 15600, "heat_added": 20, "purity_delta": 0.13
  }
}
```

**Launder**

```http
POST /api/v1/launder
{ "amount": 15600, "business_id": 1 }
```
```json
{
  "success": true, "message": "Money's clean, Mr. White",
  "data": {
    "transaction": { "id": 1, "amount": 15600, "type": "laundered", "flagged": false, "risk_score": 0 },
    "cleaned_amount": 11700, "fee": 3900, "suspicion_gain": 7.8, "front_closed": false,
    "front": { "id": 1, "name": "Los Pollos", "type": "restaurant", "revenue": 11700, "suspicion": 7.8, "is_active": true },
    "empire": { "...": "..." },
    "analysis": { "source": "ml", "risk_score": 0, "anomaly": false, "patterns": [], "recommendation": "Patterns look normal" }
  }
}
```

**The game state** returns `{ empire, dea_threat, legal_cases, rules }`. `rules` is what the
clients read instead of hard-coding anything:

```json
{ "min_effort": 1, "max_effort": 10, "optimal_effort": 8.33, "dirty_per_kg": 1500,
  "heat_per_effort": 2.5, "heat_decay_per_hour": 6, "launder_rate": 0.75, "launder_min": 100,
  "large_transfer": 50000, "territory_bonus": 0.05, "next_territory_cost": 25000,
  "max_territories": 10, "max_active_fronts": 5 }
```

**Consult Saul**

```http
POST /api/v1/legal/consult
{ "charge": "Possession with intent", "evidence": "A fingerprint on a barrel", "player_context": "No prior record" }
```

`evidence` and `player_context` are optional (up to 2,000 characters each; the charge up to 200).
The answer is the saved case: `{ id, charge, evidence, status, severity, risk, advice, defense,
created_at }`. `severity` is 1 to 4 for `low`, `medium`, `high`, `critical`.

---

## ML service reference

The ML service is internal: only the Go API calls it. All routes except `/health` require the
`X-API-Key` header when `ML_API_KEY` is set, and all inputs are validated with hard limits (finite
numbers, bounded lists, bounded lengths) so a malformed request is a `422`, never a crash.

| Route | Model | Input | Output |
| --- | --- | --- | --- |
| `GET /health` | none | none | `status`, `message`, `version`, `auth_required` |
| `POST /ml/threat/analyze` | logistic regression | heat, flagged transactions, batch yield, territories, days active | `threat_score` (0 to 100), `risk_level`, `prediction`, `recommendation` |
| `POST /ml/yield/optimize` | bounded scalar minimisation (SciPy) | purity, effort, supply quality, lab capacity | `predicted_yield`, `optimal_effort`, `optimal_yield`, `purity_projection`, `efficiency_score` |
| `POST /ml/laundering/analyze` | Isolation Forest plus rules | amounts, time gaps, business revenues, business type | `risk_score`, `anomaly_detected`, `suspicious_patterns`, `recommendation`, `revenue_ratio` |
| `GET /ml/ping` | none | none | `ok`; the API checks here that the service is up and the key is right |
| `POST /ml/evidence` | NetworkX directed graph | empire id and up to 500 items (source, weight, kind) | `node_count`, `total_weight`, `top_sources` |

How each model works:

- **Threat.** A logistic regression trained **at start-up** on synthetic data with a fixed seed,
  so the same input always gives the same score. The labels follow a smooth curve, not a
  threshold, so scores are graded. All learned weights are positive, which means more heat, more
  flagged transfers, a bigger batch, more territory or more time can never lower the threat. The
  Go API has the same curve as its heuristic, so the two agree to within a couple of points.
- **Yield.** The yield curve `x * (1 - 0.6 * x)` is maximised with `scipy.optimize.minimize_scalar`
  to find the best effort and compare it with the planned one.
- **Laundering.** An Isolation Forest (contamination 0.05, fixed seed) gives a statistical baseline
  and readable rules add the reasons: a transfer over $50,000, near-identical amounts (standard
  deviation under $100), transfers less than an hour apart, a small business moving more than
  $20,000, or a volume above half of the declared revenue.
- **Evidence.** The API sends the empire's evidence with the request, and the service builds a
  directed graph with one edge per source pointing at the empire; more evidence from one source adds
  to its weight. Nothing is kept between requests, so any number of copies can answer.

In the Go API, each flagged transfer counts with a weight of `min(10, max(0.1, amount / 50,000))`. If
the ML service is unavailable, the API summarises the same ledger rows itself (`source: "local"`).

---

## The web client

The web client lives in [`web/`](web) (its own [README](web/README.md) has the commands and the
testing conventions).

| Route | What it shows |
| --- | --- |
| `/` | landing page with live game statistics from `GET /stats` |
| `/login`, `/register` | sign-in and registration with the same validation rules as the server |
| `/dashboard` | the empire at a glance, the threat, the latest cases and navigation |
| `/dashboard/empire` | the cook lab: an effort slider that asks for advice once it settles, territories |
| `/dashboard/fronts` | open and close fronts, with each type's suspicion factor |
| `/dashboard/launder` | the transfer form with a live preview of the fee, the last result and the paged ledger |
| `/dashboard/dea` | the threat gauge, the history chart with a text alternative, the evidence file |
| `/dashboard/legal` | the consult form with character counters and the case files |
| `/dashboard/leaderboard` | the top 25 and the player's own rank |
| `/dashboard/account` | who is signed in, two-factor sign-in, password, sign out everywhere, privacy, export, deletion |
| `/forgot-password`, `/reset-password`, `/verify-email` | the pages behind the emails |

Design notes:

- **No token in JavaScript.** The browser keeps the session in an httpOnly cookie; the app only
  remembers *who* is signed in. A `401` anywhere clears that and returns the player to the
  sign-in page, and back to the page they were on afterwards. A `next` target that leaves the
  site is never followed.
- **Server state is a cache.** All game data goes through TanStack Query with explicit keys, so a
  cook invalidates exactly what it changed.
- **Accessible by default.** Forms have labels and error text, the chart has a table alternative,
  and risk is shown as a text label, not only as a colour.

---

## The mobile client

The mobile client lives in [`mobile/`](mobile) (see its [README](mobile/README.md)). It has the same
features as the web client in screens built for a phone.

- **Provider architecture.** `GameProvider`, `LedgerProvider`, `DeaProvider` and `LegalProvider`
  hold the state; all of them extend a small `SafeNotifier` that ignores updates after disposal.
  They are created again every time the player signs in or out, so one player's numbers can never
  show up for the next.
- **Loads never throw.** A failed refresh keeps the last numbers and shows an error with a retry
  button; actions throw an `ApiException` whose message is safe to show.
- **Validation mirrors the server.** The laundering and consult forms apply the same rules, and
  the laundering limits come from the server's `rules`.
- **Debug builds only may use plain HTTP.** Cleartext traffic is allowed in the debug manifest and
  nowhere else, so a release build requires HTTPS.
- **The standalone Material library.** Screens import `package:material_ui/material_ui.dart`, not
  `package:flutter/material.dart`, which newer Flutter releases deprecate.

---

## Security model

| Concern | What is done |
| --- | --- |
| Secrets | none have defaults; `JWT_SECRET` must be 32 or more characters and not a known placeholder; `.env` files are git-ignored and only `*.example` templates are tracked |
| Passwords | bcrypt, limited to 72 bytes (what bcrypt can use); never returned (`json:"-"`) |
| Account enumeration | wrong email and wrong password give the same error, and an unknown email still pays for a bcrypt comparison so the timing is the same |
| Tokens | HS256 only, issuer and expiry checked; other algorithms are refused; every token can be revoked through the account's token version; web tokens are httpOnly, SameSite Lax and `Secure` when HTTPS is configured |
| Two-factor sign-in | TOTP (RFC 6238); secrets are encrypted with AES-GCM and recovery codes stored as hashes; each code works once; at most 5 tries per player in 15 minutes, however many addresses they come from |
| CORS and CSRF | exact origins only (wildcards are rejected at start-up); any request with a foreign `Origin` header is refused with 403, even for simple requests; SameSite Lax cookies |
| Abuse | per-IP rate limits (auth 10, Saul 5, API 240 per minute), counted across every copy of the API, 1 MiB body limit, JSON only |
| Proxies | client IPs come straight from the connection unless `TRUSTED_PROXIES` lists the proxy, so `X-Forwarded-For` cannot be spoofed to dodge rate limits |
| Input | every field is validated with explicit limits; names reject `<`, `>` and control characters; the ML service has hard bounds on every number and list |
| Output | JSON only with `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`, a locked-down CSP and `Cache-Control: no-store`; the web server adds its own security headers and a CSP that only allows itself and the API; fonts are self-hosted, so pages contact no third party |
| Errors and logs | internal errors are logged and answered with a generic sentence; logs never contain query strings or the values of SQL parameters; provider (Claude) errors are never forwarded |
| Authorisation | every query is scoped to the signed-in player's empire; another player's record is a plain 404 |
| Containers | non-root users in all three images, read-only file systems, no Linux capabilities, memory limits, internal networks for the database and the ML service, the database is not published to the host |
| ML service | a shared secret compared in constant time; never exposed to clients |

What is **not** covered (see the limits section): there are no refresh tokens and no passkeys, and
two-factor sign-in is the player's choice. A plain "Sign out" only clears the cookie of that browser;
"Sign out everywhere" and a password change also make copied tokens worthless. The web CSP has to
allow inline scripts, because Next.js puts them into prerendered pages.

---

## Testing and quality

| Suite | Tool | Count | What it covers |
| --- | --- | --- | --- |
| Backend | `go test` against a real PostgreSQL schema | 16 packages | rules, handlers, middleware, sessions, logging, concurrency, migrations, email, metrics, password reset, deletion, the leaderboard, a whole player journey through the router |
| ML service | pytest | 117 tests | models, validation limits, API key, evidence summary |
| Web | Vitest, Testing Library | 353 tests in 32 files | forms, every page, the API client, helpers, the chart series |
| Mobile | `flutter test` | 234 tests | models, providers, validators, API client, widget smoke tests |
| Smoke test | `scripts/smoke-test.ps1` | 23 checks | a short game against the running Docker stack, including that the API really uses the ML service |
| Browser | Playwright (`web/e2e`) | 9 tests, 12 runs (3 again at phone size) | in a real browser against the running stack: registration and every page (also at phone size), the leaderboard, data export, account deletion, two-factor sign-in, and the password reset and verification emails Mailpit caught |

The browser tests need the stack and, for the emails, the `mail` profile:

```powershell
docker compose --profile mail up -d --build --wait      # with SMTP_HOST=mailpit, SMTP_PORT=1025, SMTP_TLS=none and a higher RATE_LIMIT_AUTH_PER_MIN in .env
cd web; npx playwright install chromium; $env:E2E_BASE_URL = "http://localhost:3100"; npm run e2e
```

Run everything with one command:

```powershell
./scripts/verify-all.ps1                  # backend, ML, web, mobile
./scripts/verify-all.ps1 -WithStack       # ...and the Docker stack with the smoke test
./scripts/verify-all.ps1 -Only web,mobile -SkipBuild
```

A suite whose tool is not installed is skipped with the reason instead of failing, and the
exit code is 1 only when something failed. The backend database tests need `TEST_DATABASE_URL`
(the script falls back to `DATABASE_URL` from `backend/.env`); they work in a private schema and
never touch your real tables.

The code is also held to: `go vet`, ESLint with `eslint-config-next`, `tsc --noEmit`, and
`flutter analyze` with zero findings (information-level ones fail the build too).

---

## Continuous integration

`.github/workflows/ci.yml` runs on every push and pull request.

```mermaid
flowchart LR
    Push["push or pull request"] --> B["Backend<br/>gofmt, go vet, go test -race<br/>PostgreSQL 16 service"]
    Push --> M["ML service<br/>pytest"]
    Push --> W["Web<br/>lint, typecheck, test, build"]
    Push --> Mo["Mobile<br/>Flutter 3.47.5 required<br/>and latest stable informational<br/>analyze, test"]
    B --> S
    M --> S
    W --> S
    S["Docker stack<br/>build all images with Mailpit and Prometheus,<br/>smoke test with ML required, Playwright browser tests,<br/>alert rules tested, an alert email arrives,<br/>back up and restore the database, always stop"]
```

`security.yml` checks the dependencies for known vulnerabilities (`govulncheck`, `npm audit`,
`pip-audit`) every Monday and whenever a lock file changes, and Dependabot opens grouped update pull
requests once a week.

The final job only runs when the first three pass. The mobile job runs twice: on the pinned
Flutter 3.47.5, which must pass, and on the latest stable release, which is informational (a
failure there does not block a merge, but it shows early that a new Flutter release needs
attention). The app uses the standalone `package:material_ui`, so it does not trip the
deprecation of `package:flutter/material.dart` in newer Flutter releases.

---

## Deployment notes

`docker-compose.yml` alone is for local use over plain HTTP. On a server, add
`docker-compose.prod.yml`: it puts [Caddy](https://caddyserver.com) in front, which obtains and renews
the HTTPS certificate by itself, and switches the API to production mode. The web client and the API
share one domain, and nothing but Caddy is reachable from outside.

**You need** a Linux server with Docker Compose 2.24 or newer, a domain whose DNS points at it, and
ports 80 and 443 open.

```bash
git clone https://github.com/MuaazTasawar/heisenberg-os.git
cd heisenberg-os
cp deploy/production.env.example .env      # then fill in the domain and the three secrets
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build --wait
```

**Updates** need no downtime:

```bash
./scripts/backup-db.sh && git pull && ./scripts/deploy.sh
```

The script builds the images, starts new copies next to the old ones, waits until they are healthy and
only then stops the old ones. When a new version does not become healthy it is removed and the old one
keeps serving. Old and new code share the database for a moment, so a migration may add things, while
dropping or renaming what the old code uses belongs in the release after.

**Copies.** `HOS_API_REPLICAS` (2) copies of the API run behind Caddy, which skips one that does not
accept connections. Rate limits are counted in PostgreSQL, so they hold across all copies; if the
database cannot answer, each copy counts for itself. All of this still runs on **one server** with one
PostgreSQL: a dead server means downtime until you restore a backup elsewhere.

**Database migrations** are SQL files in `backend/internal/db/migrations`, built into the API and
applied at start-up, in order, in one transaction, under a PostgreSQL lock (so two starting
instances cannot both apply them). `schema_migrations` records each one with a checksum. The API
refuses to start when an applied migration was edited afterwards or when the database is newer than
the code (a rollback to an older image). To migrate as a separate deploy step:
`docker compose run --rm backend server migrate`. Databases from 1.1.0 and older are upgraded in
place. Back up before every upgrade.

**Email.** Password reset and email verification need an SMTP server: set `SMTP_HOST`, `SMTP_USERNAME`, `SMTP_PASSWORD`
and `MAIL_FROM` in `.env` (any provider works; use `SMTP_TLS=tls` for port 465). Without it the API
starts, logs a warning and answers those requests with `503`. Links point to
`PUBLIC_WEB_URL` (by default `https://HOS_DOMAIN`) and carry the token after `#`, so it never
reaches a server log. For development, `docker compose --profile mail up -d` starts
[Mailpit](https://mailpit.axllent.org) at http://localhost:8025, which catches every email.

**Monitoring.** The API serves Prometheus metrics on port 9090 of a private Docker network:
requests by route and status, latencies, game events (cooks, laundering, raids, sign-ups, deletions),
calls to the ML service and to Claude, emails, and the database pool. `--profile monitoring` starts
Prometheus with the rules in `deploy/prometheus/alerts.yml` (API down, error rate, latency,
database pool, ML service, Claude, email) on `127.0.0.1:9091`, and Alertmanager on `127.0.0.1:9093`;
reach them from your computer with `ssh -L 9091:localhost:9091 -L 9093:localhost:9093 your-server`.
`deploy/production.env.example` turns the profile on.

**Being told.** Set `ALERT_EMAIL_TO`, `ALERT_SLACK_WEBHOOK` or both; without them Alertmanager warns
in its log that alerts reach nobody. Alerting on the server itself cannot report that the server is
gone, so also set `ALERT_HEARTBEAT_URL` to a check at a service such as healthchecks.io, which warns
you when the calls stop. Errors go to Sentry (or a compatible service) when `SENTRY_DSN` is set.

**Accounts.** Players can download everything stored about them and delete their account from the
account page or the app. Deletion removes every row of the player in one transaction. The ML
service stores nothing.

A player who lost both the phone and the recovery codes can sign in again after you turn two-factor
sign-in off for them. Make sure first that the request really comes from that player:

```bash
docker compose exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -v ON_ERROR_STOP=1' <<'SQL'
BEGIN;
DELETE FROM recovery_codes WHERE user_id = (SELECT id FROM users WHERE email = 'player@example.com');
UPDATE users SET totp_secret = NULL, two_factor_enabled_at = NULL WHERE email = 'player@example.com';
COMMIT;
SQL
```

To rehearse on your own computer, set `HOS_DOMAIN=localhost`. Caddy then uses a certificate the
browser warns about. If ports 80 and 443 are taken, also set for example `HOS_HTTP_PORT=8088`,
`HOS_HTTPS_PORT=8443` and `HOS_PUBLIC_ORIGIN=https://localhost:8443`.

**Backups.** `scripts/backup-db.sh` saves the running database to `backups/`, checks that the file is
readable and, with `KEEP=14`, deletes all but the newest 14. Run it every night with cron and copy the
files to another machine. `scripts/restore-db.sh <file> --yes` replaces the database with a backup, in
one transaction.

```bash
KEEP=14 ./scripts/backup-db.sh
./scripts/restore-db.sh backups/heisenberg-20261220T030000Z.dump --yes
```

**Health.** `GET /healthz` is for monitoring: `ok` is healthy, `degraded` means the ML service is down
but the game works, `down` means the database is unreachable (HTTP 503). `GET /livez` only says that the
process answers, which is the right question for "should this container be restarted?". Caddy forwards
neither of them to the internet.

**Logs** are JSON in production, one object per line, and rotated by Docker
(`docker compose logs backend`). Search for a `request_id` to see everything one request did.

**Another reverse proxy?** Use only `docker-compose.yml` with `APP_ENV=production`,
`COOKIE_SECURE=true`, and give the API your public address in `CORS_ALLOWED_ORIGINS`, your proxy's
address in `TRUSTED_PROXIES`, and build the web image with the matching `NEXT_PUBLIC_API_URL`.

**How much can it take?** `scripts/load-test.js` ([k6](https://k6.io)) plays the game with many signed-in
players at once: state, threat, cooking, ledger and leaderboard, with a pause of about two seconds a round.
Measured through Caddy with two API copies, rate limits off, on one laptop (Core i7-7500U, 2 cores)
that also ran the load generator, the database and everything else:

| Active players | Requests per second | Median | 95th percentile | Failed |
| --- | --- | --- | --- | --- |
| 25 | 48 | 14 ms | 188 ms | 0 |
| 50 | 77 | 25 ms | 572 ms | 0 |
| 100 | 107 | 61 ms | 1.4 s | 0 |

Repeated runs differed by a factor of two in the 95th percentile, so read these as an order of
magnitude and measure again on your own server. The script fails above 500 ms.
Replacing every service with `deploy.sh`, and trying to deploy a version that does not start, each lost
0 of 5,202 requests.

---

## Troubleshooting

| Symptom | Cause and fix |
| --- | --- |
| The API exits at start with a list of problems | by design: it reports every configuration problem at once. Fix each line (usually `JWT_SECRET` or `DATABASE_URL`). |
| `failed to connect to the docker API` | Docker Desktop is not running. Start it and run the command again. |
| Browser calls fail with a CORS error or 403 | the web address is not in `CORS_ALLOWED_ORIGINS`. With Compose it is derived from `HOS_WEB_PORT`; for local development it must include `http://localhost:3000`. |
| The web client talks to the wrong API | `NEXT_PUBLIC_API_URL` is baked in at build time. Rebuild (`docker compose up -d --build`) after changing it. |
| Sign-in works but the next request is a 401 in production | `COOKIE_SECURE=true` needs HTTPS end to end; over plain HTTP the browser drops the cookie. |
| The phone cannot reach the API | use the computer's Wi-Fi address (not `localhost`), allow the port in the firewall, and remember plain HTTP only works in debug builds. The emulator reaches the host as `10.0.2.2`. |
| Answers say `source: "local"` or `"heuristic"` | the ML service is off, down or has a different `ML_API_KEY`. The game still works; check `GET /healthz` (`ml` field) and the `hos-ml` log. |
| Saul answers 503 | no `ANTHROPIC_API_KEY` is set. 502 means the Claude API did not answer; the details are in the API log. |
| 429 while testing | the per-IP limits (10 auth requests a minute, 5 Saul consultations). Set the matching `RATE_LIMIT_*` to `0` for local load tests. |
| `go test` skips or fails the database tests | set `TEST_DATABASE_URL` to a reachable PostgreSQL. The tests use their own schema. |
| `flutter pub get` cannot resolve `material_ui` | your Flutter is older than 3.47, the first release that has the standalone Material package. Upgrade Flutter (`flutter upgrade`) or use 3.47.5. |
| `flutter analyze` says `package:flutter/material.dart` is deprecated | a file imports it directly. Import `package:material_ui/material_ui.dart` instead. |

---

## Design decisions and known limits

**Decisions**

- *Why a separate ML service?* The models need a Python scientific stack, and keeping them behind
  a narrow HTTP interface means the game does not depend on it: the API has the same maths built
  in and treats the service as an optional upgrade.
- *Why lock one row per player?* It is simple, correct, and cheap at this scale. Every money
  movement is serialised per player without any global lock.
- *Why is the server the only owner of the rules?* So three clients can never disagree, and a
  rule change needs no client release.
- *Why a logistic regression for the threat model?* The training labels follow a logistic curve,
  and a linear model stays accurate at the corners of the input space (maximum heat, no
  territory, a brand-new empire) where real players live. A tree ensemble was less accurate
  there. Positive weights also guarantee monotonic behaviour.
- *Why count rate limits in PostgreSQL and not in Redis?* It is already there. One small write per
  request to a table that skips the write-ahead log is cheap at this scale, and a blocked client costs
  no write at all. Redis would be one more thing to run, secure and watch.
- *Why one ML copy?* The game works without it, so a second one buys little.

**Known limits**

- Everything runs on one server with one PostgreSQL: no failover to a second machine.
- Logs stay on the server (rotated by Docker); there is no central log store. Sentry covers the API
  only, not the browser, the app or the ML service.
- ML models are trained on synthetic data at start-up, not on real player behaviour.
- There are no refresh tokens, so a session lasts at most `JWT_TTL_HOURS`.
- The mobile app cannot change the password; use the web client.
- The game is single-player: players do not interact with each other.
- The web and mobile clients are not translated; all text is English.
- Money is stored as `float64` and rounded to cents; fine for a game, not for a bank.

---

## Project history

The project began as a feature-by-feature build (the original README listed every commit). The
`fix/resolve-all-issues` branch then rebuilt it phase by phase, each one tested before it was
committed. [`CHANGELOG.md`](CHANGELOG.md) lists every breaking API change.

| Phase | Result |
| --- | --- |
| 1 | Safety net and project init |
| 2 | ML service overhaul: models, validation, API key, 117 tests |
| 3 | Backend foundation: config, database, middleware, response envelope |
| 4 | Empire engine: cook lab, territories, fronts, advice |
| 5 | Laundering: transfers, analysis, ledger |
| 6 | DEA threat, game state and public statistics |
| 7 | Legal: Saul and the case files |
| 8 | Integration tests of the whole API |
| 9 | Web foundation: API client, queries, store, shared components |
| 10 | Web: sign-in, registration, dashboard |
| 11 | Web: Empire, Fronts, Launder, DEA and Legal pages |
| 12 | Mobile foundation: API client, sign-in, helpers |
| 13 | Mobile features: providers, dashboard, cook lab, fronts, launder, DEA, Saul |
| 14 | Docker Compose stack, web image, CI workflow, smoke test |
| 15 | Changelog, READMEs, the verify-all script and cleanups |
| 1.0.0 | The mobile client moves to the standalone `material_ui` package, an MIT license, the first tagged release |
| 16 | Backend hardening: revocable sessions, password change, structured logs with request ids, `/livez`, paging indexes |
| 17 | Web hardening: account page, content security policy, self-hosted fonts, error pages, patched dependencies |
| 18 | Mobile release readiness: signing, app name, no token in backups, patience with Saul |
| 19 | Production deployment: Caddy with automatic HTTPS, hardened containers, backup and restore |
| 20 | CI: formatting, production configuration, restore test, vulnerability scans, Dependabot |
| 21 | Screenshots, documentation and the 1.1.0 changelog |
| 22 | Accounts and operations: versioned migrations, metrics, password reset, deletion and export, leaderboard |
| 23 | Web: reset pages, privacy, export and deletion, leaderboard, Playwright |
| 24 | Mobile: forgot password, account deletion, leaderboard |
| 25 | Prometheus with alert rules, Mailpit, browser tests in CI |
| 26 | Documentation, screenshots and the 1.2.0 changelog |
| 27 | Several copies of the API: shared rate limits; two-factor sign-in, email verification, Sentry |
| 28 | The ML service keeps no state |
| 29 | Web: two-factor sign-in, email verification |
| 30 | Mobile: two-factor sign-in, email verification |
| 31 | Two API copies behind Caddy, deploys without downtime, Alertmanager, load test |
| 32 | Documentation, screenshots and the 1.3.0 changelog |

---

## Roadmap

Ideas that fit the current design, roughly in order of value:

- **Multiplayer.** Rival empires that can compete for territory, on top of the leaderboard.
- **A second server.** A managed or replicated PostgreSQL, then copies of the API on two machines.
- **Real training data.** Log anonymised game states and retrain the threat model on them.
- **Sign-in.** Refresh tokens and passkeys.
- **Game depth.** Random events, distribution routes, an item and upgrade tree, and a
  Saul-assisted way to dismiss open cases.
- **Flutter upgrades.** The mobile job already runs on the latest stable Flutter; when that stays
  green for a while, raise the pinned version.
- **Observability.** A central log store, tracing, and error tracking in the browser and the app.

---

## Contributing and license

- Work on a branch and keep each change small. Commit messages in this repository start with a
  short summary (`Phase 14: Docker Compose stack ...`, `CI: pin Flutter to ...`); older commits
  used Conventional Commits (`feat(scope): ...`, `fix(scope): ...`).
- Before opening a pull request run `./scripts/verify-all.ps1` (add `-WithStack` if you touched
  anything that runs in Docker). CI runs the same checks.
- Keep the rules on the server, keep error messages readable, and add a test for every bug fixed.
- A breaking API change needs an entry in [`CHANGELOG.md`](CHANGELOG.md).
- Releases are tagged `vMAJOR.MINOR.PATCH` and listed on the
  [GitHub Releases](https://github.com/MuaazTasawar/heisenberg-os/releases) page, with the notes
  taken from the changelog.

### Disclaimer

This project is for **educational and portfolio purposes only**. No real criminal activity is
endorsed, facilitated, or simulated in a harmful way. All game mechanics are fictional
abstractions of real-world systems, and all numbers, formulas and "detection" models are toy
implementations: they are **not** real financial-crime or law-enforcement tooling.

*Breaking Bad* and *Better Call Saul* are properties of their respective owners; this project is
an unaffiliated fan-inspired homage.

### License

Released under the [MIT License](LICENSE). You may use, copy, modify and distribute the code,
including commercially, as long as the copyright notice and the license text are kept. The
software comes without warranty. The disclaimer above still applies: this is an educational
project, not real tooling.

---

<div align="center">

*"I am not in danger, Skyler. I am the danger."*

</div>
