import { expect, test, type APIRequestContext } from "@playwright/test";
import { newPlayer, register, signIn } from "./helpers";

const MAILPIT = (process.env.E2E_MAILPIT || "http://localhost:8025").replace(/\/+$/, "");

async function mailpitUp(request: APIRequestContext): Promise<boolean> {
  try {
    return (await request.get(`${MAILPIT}/api/v1/info`, { timeout: 3_000 })).ok();
  } catch {
    return false;
  }
}

/** Waits for the newest email to `to` and returns its text. */
async function latestEmail(request: APIRequestContext, to: string): Promise<string> {
  let text = "";
  await expect
    .poll(
      async () => {
        const search = await request.get(`${MAILPIT}/api/v1/search`, { params: { query: `to:"${to}"`, limit: "1" } });
        const id = (await search.json()).messages?.[0]?.ID;
        if (!id) return "";
        text = (await (await request.get(`${MAILPIT}/api/v1/message/${id}`)).json()).Text ?? "";
        return text;
      },
      { timeout: 20_000, message: `no email reached ${to}` },
    )
    .toContain("reset-password#token=");
  return text;
}

test("a player who forgot the password resets it from the emailed link", async ({ page, request }) => {
  test.skip(!(await mailpitUp(request)), `Mailpit is not running at ${MAILPIT} (docker compose --profile mail up)`);
  const player = newPlayer("jesse");
  await register(page, player);
  await page.context().clearCookies();

  await page.goto("/login");
  await page.getByRole("link", { name: "Forgot your password?" }).click();
  await expect(page.getByRole("heading", { name: /Lost the/ })).toBeVisible();
  await page.getByLabel("Email").fill(player.email);
  await page.getByRole("button", { name: "Send the reset link" }).click();
  await expect(page.getByText("Check your inbox.")).toBeVisible();

  const link = (await latestEmail(request, player.email)).match(/https?:\/\/\S+\/reset-password#token=[\w-]+/)?.[0];
  expect(link, "the email holds a reset link").toBeTruthy();
  const path = new URL(link!);
  await page.goto(`${path.pathname}${path.hash}`);
  await expect(page).toHaveURL(/\/reset-password$/); // the token leaves the address bar

  await page.getByLabel("New password", { exact: true }).fill("a-brand-new-secret");
  await page.getByLabel("Repeat the new password").fill("a-brand-new-secret");
  await page.getByRole("button", { name: "Set the new password" }).click();
  await expect(page.getByText("Password changed.")).toBeVisible();

  await signIn(page, player.email, "a-brand-new-secret");
  await expect(page).toHaveURL(/\/dashboard/);

  // the link works once
  await page.context().clearCookies();
  await page.goto(`${path.pathname}${path.hash}`);
  await page.getByLabel("New password", { exact: true }).fill("yet-another-secret");
  await page.getByLabel("Repeat the new password").fill("yet-another-secret");
  await page.getByRole("button", { name: "Set the new password" }).click();
  await expect(page.locator(".notice")).toContainText("already used");
});
