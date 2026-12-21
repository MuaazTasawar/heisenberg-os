import { defineConfig, devices } from "@playwright/test";

/**
 * Browser tests against a running stack (docker compose up, or the CI job). They are not part of
 * `npm test`: start the stack, then `npm run e2e`.
 *
 *   E2E_BASE_URL   the web app (default http://localhost:3000)
 *   E2E_MAILPIT    Mailpit's web address, for the password reset test (default http://localhost:8025;
 *                  the test is skipped when Mailpit does not answer)
 *   E2E_CHANNEL    a browser installed on the machine (msedge, chrome) instead of Playwright's Chromium
 */
export default defineConfig({
  testDir: "./e2e",
  timeout: 60_000,
  expect: { timeout: 10_000 },
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  retries: process.env.CI ? 1 : 0,
  workers: process.env.CI ? 2 : undefined,
  reporter: process.env.CI ? [["list"], ["html", { open: "never" }]] : "list",
  use: {
    baseURL: process.env.E2E_BASE_URL || "http://localhost:3000",
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
  projects: [
    { name: "desktop", use: { ...devices["Desktop Chrome"], channel: process.env.E2E_CHANNEL || undefined } },
    { name: "phone", use: { ...devices["Pixel 7"], channel: process.env.E2E_CHANNEL || undefined }, testMatch: /smoke/ },
  ],
});
