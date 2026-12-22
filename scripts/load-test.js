// Load test (k6): signed-in players who look at their empire, check on the DEA, read the ledger and
// cook. It fails when more than 1% of the requests fail or the 95th percentile is above 500 ms.
//
// Run it against a stack of its own, never against real players: it creates accounts, and it needs
// the rate limits off (RATE_LIMIT_API_PER_MIN=0 and RATE_LIMIT_AUTH_PER_MIN=0), because all its
// players share one address.
//
//   docker run --rm -i --network host -e BASE=http://localhost:8180 grafana/k6:1.4.0 run - < scripts/load-test.js
//
// VUS (players at the same time, default 50) and DURATION (default 2m) change the load.
import http from "k6/http";
import { check, sleep } from "k6";

const API = `${__ENV.BASE || "http://localhost:8180"}/api/v1`;
const VUS = Number(__ENV.VUS || 50);
const PLAYERS = VUS; // one each: requests of the same player wait for each other

export const options = {
  insecureSkipTLSVerify: true, // for a rehearsal with HOS_DOMAIN=localhost
  setupTimeout: "3m",
  scenarios: {
    players: {
      executor: "ramping-vus",
      stages: [
        { duration: "15s", target: VUS },
        { duration: __ENV.DURATION || "2m", target: VUS },
        { duration: "5s", target: 0 },
      ],
    },
  },
  thresholds: {
    http_req_failed: ["rate<0.01"],
    http_req_duration: ["p(95)<500"],
    checks: ["rate>0.99"],
  },
};

const json = { headers: { "Content-Type": "application/json" } };

export function setup() {
  const run = Date.now().toString(36);
  const tokens = [];
  for (let i = 0; i < PLAYERS; i++) {
    const player = { username: `load${run}${i}`, email: `load${run}${i}@example.com`, password: "load-test-password" };
    const registered = http.post(`${API}/auth/register`, JSON.stringify(player), json);
    if (registered.status !== 201) throw new Error(`could not register: ${registered.status} ${registered.body}`);
    const login = http.post(`${API}/auth/login`, JSON.stringify({ email: player.email, password: player.password }), json);
    tokens.push(login.json("data.token"));
  }
  return tokens;
}

export default function (tokens) {
  const params = { headers: { ...json.headers, Authorization: `Bearer ${tokens[(__VU - 1) % tokens.length]}` } };
  const get = (path) => check(http.get(`${API}${path}`, { ...params, tags: { name: path } }), { "GET answered 200": (r) => r.status === 200 });

  get("/game/state");
  sleep(Math.random());
  get("/dea/threat");
  sleep(Math.random());
  check(http.post(`${API}/empire/cook`, JSON.stringify({ effort: 5 }), { ...params, tags: { name: "/empire/cook" } }), {
    "POST answered 200": (r) => r.status === 200,
  });
  sleep(Math.random());
  get("/transactions?limit=20");
  get("/leaderboard");
  sleep(Math.random());
}
