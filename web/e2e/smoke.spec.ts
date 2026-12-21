import { expect, test } from "@playwright/test";
import { newPlayer, register } from "./helpers";

test("a new player registers, cooks a batch and reaches every page", async ({ page }) => {
  await page.goto("/");
  await expect(page.getByRole("heading", { name: "Heisenberg" })).toBeVisible();

  await register(page, newPlayer());
  await expect(page.getByRole("heading", { level: 1, name: "Command center" })).toBeVisible();

  await page.goto("/dashboard/empire");
  await page.getByRole("button", { name: "Cook batch" }).click();
  await expect(page.getByRole("status").first()).toBeVisible();

  for (const [path, heading] of [
    ["/dashboard/fronts", "Front businesses"],
    ["/dashboard/launder", "Launder money"],
    ["/dashboard/dea", "DEA file"],
    ["/dashboard/legal", "Legal"],
    ["/dashboard/leaderboard", "Leaderboard"],
    ["/dashboard/account", "Account"],
  ] as const) {
    await page.goto(path);
    await expect(page.getByRole("heading", { level: 1, name: heading })).toBeVisible();
  }
});

test("pages that need a login send visitors to the sign-in page and back", async ({ page }) => {
  await page.goto("/dashboard/leaderboard");
  await expect(page).toHaveURL(/\/login\?next=%2Fdashboard%2Fleaderboard/);
});

test("an unknown page shows the not-found page", async ({ page }) => {
  const response = await page.goto("/no-such-page");
  expect(response?.status()).toBe(404);
});
