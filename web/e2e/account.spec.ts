import { expect, test } from "@playwright/test";
import { newPlayer, PASSWORD, register, signIn } from "./helpers";

test("the leaderboard shows the player, who can hide from it", async ({ page }) => {
  const player = newPlayer();
  await register(page, player);

  await page.goto("/dashboard/leaderboard");
  await expect(page.getByText(/^#\d+$/)).toBeVisible();

  await page.goto("/dashboard/account");
  const hide = page.getByRole("checkbox", { name: "Hide me from the public leaderboard" });
  await hide.check();
  await expect(hide).toBeChecked();

  await page.goto("/dashboard/leaderboard");
  await expect(page.getByText("You are hidden from the leaderboard.")).toBeVisible();
  // the public list itself is cached by the server for up to 30 seconds, so it is not checked here
});

test("the player downloads their data", async ({ page }) => {
  const player = newPlayer();
  await register(page, player);
  await page.goto("/dashboard/account");
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: "Download my data" }).click();
  const file = await download;
  expect(file.suggestedFilename()).toMatch(/^heisenberg-os-export-\d{4}-\d{2}-\d{2}\.json$/);
  const data = JSON.parse(await (await file.createReadStream()).toArray().then((chunks) => Buffer.concat(chunks).toString()));
  expect(data.account.email).toBe(player.email);
  expect(JSON.stringify(data)).not.toContain("password");
});

test("the player deletes the account and cannot sign in again", async ({ page }) => {
  const player = newPlayer();
  await register(page, player);
  await page.goto("/dashboard/account");
  await page.getByRole("button", { name: "Delete my account" }).click();
  await page.getByLabel("Password", { exact: true }).fill(PASSWORD);
  await page.getByLabel("Type DELETE to confirm").fill("DELETE");
  await page.getByRole("button", { name: "Delete everything" }).click();

  await expect(page).toHaveURL(/\/\?deleted=1$/);
  await expect(page.getByText(/Your account and everything in it was deleted/)).toBeVisible();

  await signIn(page, player.email);
  await expect(page.locator(".notice")).toContainText("invalid email or password");
});
