import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError } from "../../lib/api";
import { renderWithClient } from "../../test-utils";
import ResetPasswordForm, { readResetToken } from "../ResetPasswordForm";

const mocks = vi.hoisted(() => ({ reset: vi.fn() }));

vi.mock("../../lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../lib/api")>();
  return { ...actual, api: { auth: { resetPassword: mocks.reset } } };
});

const TOKEN = "k3yFromTheEmail-abcdefghijklmnopqrstuvwxyz";

beforeEach(() => {
  mocks.reset.mockReset().mockResolvedValue(undefined);
  window.history.replaceState(null, "", `/reset-password#token=${TOKEN}`);
});

afterEach(() => window.history.replaceState(null, "", "/"));

async function choose(next: string, confirm = next) {
  await userEvent.type(await screen.findByLabelText("New password"), next);
  await userEvent.type(screen.getByLabelText("Repeat the new password"), confirm);
  await userEvent.click(screen.getByRole("button", { name: "Set the new password" }));
}

describe("readResetToken", () => {
  it("reads the token from the fragment", () => {
    expect(readResetToken("#token=abc")).toBe("abc");
    expect(readResetToken("")).toBe("");
    expect(readResetToken("#other=1")).toBe("");
  });
});

describe("ResetPasswordForm", () => {
  it("takes the token out of the address and sets the new password", async () => {
    renderWithClient(<ResetPasswordForm />);
    await screen.findByLabelText("New password");
    expect(window.location.hash).toBe("");
    await choose("better-call-saul");
    expect(await screen.findByText("Password changed.")).toBeInTheDocument();
    expect(mocks.reset).toHaveBeenCalledWith({ token: TOKEN, new_password: "better-call-saul" });
    expect(screen.getByRole("link", { name: "Sign in" })).toHaveAttribute("href", "/login");
  });

  it("checks the password before asking the server", async () => {
    renderWithClient(<ResetPasswordForm />);
    await choose("short", "other");
    expect(screen.getByText("The new password must be at least 8 characters.")).toBeInTheDocument();
    expect(screen.getByText("The passwords do not match.")).toBeInTheDocument();
    expect(mocks.reset).not.toHaveBeenCalled();
  });

  it("shows the server's answer to a used or expired link", async () => {
    mocks.reset.mockRejectedValue(new ApiError("this reset link is invalid, expired or already used - ask for a new one", 400));
    renderWithClient(<ResetPasswordForm />);
    await choose("better-call-saul");
    expect(await screen.findByRole("alert")).toHaveTextContent("expired or already used");
    expect(screen.getByRole("link", { name: "Ask for a new one" })).toHaveAttribute("href", "/forgot-password");
  });

  it("explains a link without a token", async () => {
    window.history.replaceState(null, "", "/reset-password");
    renderWithClient(<ResetPasswordForm />);
    expect(await screen.findByRole("alert")).toHaveTextContent("This link is incomplete");
    expect(screen.queryByLabelText("New password")).not.toBeInTheDocument();
  });
});
