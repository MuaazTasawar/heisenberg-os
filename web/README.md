# Heisenberg OS - Web

The browser client of Heisenberg OS: cook, launder through front businesses, watch the DEA and
ask Saul. Next.js 16 (App Router, Turbopack), React 19, TypeScript, TanStack Query, zustand,
axios, recharts and lucide-react. Tests use Vitest with happy-dom and Testing Library.

> Next.js 16 differs from older versions in APIs and conventions. `AGENTS.md` points to the
> guides that ship inside `node_modules/next/dist/docs/`; read the relevant one before changing
> framework-level code.

## Requirements

- Node.js 22.12 or newer (`engines` in `package.json`)
- The API from `../backend` running (see the root `README.md`, or start everything with
  `docker compose up -d --build --wait` in the repository root)

## Run it

```bash
npm ci
npm run dev        # http://localhost:3000
```

| Command             | What it does                                         |
| ------------------- | ---------------------------------------------------- |
| `npm run dev`       | development server with hot reload                   |
| `npm run build`     | production build (`output: "standalone"`)            |
| `npm start`         | serves a finished build                              |
| `npm run lint`      | ESLint over the whole project                        |
| `npm run typecheck` | `tsc --noEmit`                                       |
| `npm test`          | every test once (`npm run test:watch` to keep going) |

The suite starts slowly on a slow machine (every test file spins up its own environment). That is
normal, not a failure.

## Configuration

One variable, read when the app is **built**: `NEXT_PUBLIC_API_URL`, the address the browser uses
for the API. The default is `http://localhost:8080/api/v1`. A path such as `/api/v1` means "the same
domain as this app", which is what `docker-compose.prod.yml` uses. The content security policy in
`next.config.ts` allows exactly this address and nothing else.

```bash
cp .env.example .env.local
```

Next.js writes `NEXT_PUBLIC_*` values into the JavaScript at build time. Changing it later means
building again; in Docker it is a build argument (`docker-compose.yml` passes it from
`HOS_API_PORT`).

The API only accepts browser requests from the origins in its `CORS_ALLOWED_ORIGINS` setting, so
the address of this app has to be listed there (`http://localhost:3000` is the default).

## How it talks to the API

- All calls go through the typed `api` object in `app/lib/api.ts`. Every response is unwrapped from
  the `{success, message, data, error}` envelope, and failures become an `ApiError` whose message is
  safe to show to the player.
- Sign-in is a **httpOnly cookie** set by the API. The browser sends it by itself
  (`withCredentials`); no token is ever readable from JavaScript or stored in `localStorage`.
- A `401` anywhere clears the session and sends the player to the sign-in page with a message, and
  returns them to the page they were on afterwards (`?next=`).
- The game rules (`rules` in `GET /game/state`) are read from the server and never hard-coded.

## Layout

```
app/
  page.tsx, login/, register/     landing page and the two auth pages
  dashboard/                      dashboard and the empire, fronts, launder, dea, legal pages
                                  (a thin server page.tsx + a client XView.tsx each)
  components/                     DashboardShell, Panel, StatTile, RiskBadge, SuspicionBar,
                                  Pagination, ErrorNotice, ...
  lib/                            api, types, queries (TanStack Query keys and hooks), store,
                                  session, validation, format, risk, rules, dea (chart series)
  test-utils.tsx                  builders for test data
```

## Writing tests

- Put tests in a `__tests__` folder next to the code. Mock `app/lib/api` with
  `vi.mock(..., async (importOriginal) => ...)` and keep the real exports.
- Wrap API functions in arrow functions in `queryFn`: `queryFn: () => api.x.get()`.
- Do not write `beforeEach(() => mock.mockReset())` (it returns the mock); use braces.
- Pages that read `?next=` need a Suspense boundary.
- Keep logic that charts need in a pure function (see `lib/dea.ts`) so tests do not depend on
  recharts' layout.
- `formatNumber` prints no trailing zeros (`7.5`, `20`) and `pluralize()` already includes the count.

## Docker

```bash
docker build --build-arg NEXT_PUBLIC_API_URL=http://localhost:8180/api/v1 -t heisenberg-os/web .
docker run --rm -p 3100:3000 heisenberg-os/web
```

The image is a three-stage build that runs the standalone server as a non-root user and has a
health check on `/`.
