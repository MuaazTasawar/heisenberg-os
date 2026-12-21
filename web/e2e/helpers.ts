import { expect, type Page } from "@playwright/test";

export const PASSWORD = "say-my-name-2026";

export interface Player {
  username: string;
  email: string;
  alias: string;
}

export function newPlayer(prefix = "walter"): Player {
  const id = `${Date.now().toString(36)}${Math.random().toString(36).slice(2, 6)}`;
  return { username: `${prefix}${id}`, email: `${prefix}${id}@example.com`, alias: `Heisenberg ${id.slice(-4)}` };
}

/** Registers through the form and lands on the dashboard. */
export async function register(page: Page, player: Player): Promise<void> {
  await page.goto("/register");
  await page.getByLabel("Username").fill(player.username);
  await page.getByLabel("Email").fill(player.email);
  await page.getByLabel("Alias (optional)").fill(player.alias);
  await page.getByLabel("Password", { exact: true }).fill(PASSWORD);
  await page.getByLabel("Repeat the password").fill(PASSWORD);
  await page.getByRole("button", { name: "Say my name" }).click();
  await expect(page).toHaveURL(/\/dashboard/);
}

export async function signIn(page: Page, email: string, password = PASSWORD): Promise<void> {
  await page.goto("/login");
  await expect(page.getByRole("heading", { name: /Identify/ })).toBeVisible();
  await page.getByLabel("Email").fill(email);
  await page.getByLabel("Password").fill(password);
  await page.getByRole("button", { name: "I am the one who knocks" }).click();
}
