import { screen, waitFor } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError } from "../../../lib/api";
import { resetAuthStore, useAuthStore } from "../../../lib/store";
import { aUser, renderWithClient } from "../../../test-utils";
import AccountView from "../AccountView";

const mocks = vi.hoisted(() => ({ replace: vi.fn(), me: vi.fn(), changePassword: vi.fn(), logoutAll: vi.fn() }));

vi.mock("next/navigation", () => ({
  useRouter: () => ({ replace: mocks.replace, push: vi.fn() }),
  usePathname: () => "/dashboard/account",
}));

vi.mock("../../../lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../../lib/api")>();
  return { ...actual, api: { auth: { me: mocks.me, changePassword: mocks.changePassword, logoutAll: mocks.logoutAll } } };
});

const user = aUser();

beforeEach(() => {
  resetAuthStore();
  mocks.replace.mockReset();
  mocks.me.mockReset().mockResolvedValue(user);
  mocks.changePassword.mockReset().mockResolvedValue({ token: "ignored", expires_at: "", user });
  mocks.logoutAll.mockReset().mockResolvedValue(undefined);
});

async function fill(current: string, next: string, confirm = next) {
  if (current) await userEvent.type(await screen.findByLabelText("Current password"), current);
  if (next) await userEvent.type(await screen.findByLabelText("New password"), next);
  if (confirm) await userEvent.type(await screen.findByLabelText("Repeat the new password"), confirm);
  await userEvent.click(await screen.findByRole("button", { name: "Change password" }));
}

describe("AccountView", () => {
  it("shows who is signed in", async () => {
    renderWithClient(<AccountView />);
    expect(await screen.findByText("walter@example.com")).toBeInTheDocument();
    expect(screen.getByText("walter")).toBeInTheDocument();
  });

  it("changes the password, says so and empties the form", async () => {
    renderWithClient(<AccountView />);
    await fill("iamthedanger", "better-call-saul");

    expect(await screen.findByText(/Password changed/)).toBeInTheDocument();
    expect(mocks.changePassword).toHaveBeenCalledWith({ current_password: "iamthedanger", new_password: "better-call-saul" });
    expect(screen.getByLabelText("Current password")).toHaveValue("");
    expect(screen.getByLabelText("New password")).toHaveValue("");
    expect(mocks.replace).not.toHaveBeenCalled();
  });

  it("finds mistakes before asking the server", async () => {
    renderWithClient(<AccountView />);
    await fill("", "short", "other");
    expect(screen.getByText("Enter your current password.")).toBeInTheDocument();
    expect(screen.getByText("The new password must be at least 8 characters.")).toBeInTheDocument();
    expect(screen.getByText("The passwords do not match.")).toBeInTheDocument();
    expect(screen.getByLabelText("Current password")).toHaveFocus();
    expect(mocks.changePassword).not.toHaveBeenCalled();
  });

  it("shows the server's answer to a wrong password and keeps the session", async () => {
    mocks.changePassword.mockRejectedValue(new ApiError("the current password is wrong", 403));
    renderWithClient(<AccountView />);
    await fill("not-the-password", "better-call-saul");
    expect(await screen.findByRole("alert")).toHaveTextContent("the current password is wrong");
    expect(useAuthStore.getState().status).toBe("authenticated");
  });

  it("signs out everywhere and goes to the sign-in page", async () => {
    mocks.logoutAll.mockImplementation(async () => {
      mocks.me.mockRejectedValue(new ApiError("authentication required", 401)); // as the server does from now on
    });
    renderWithClient(<AccountView />);
    await userEvent.click(await screen.findByRole("button", { name: "Sign out everywhere" }));
    await waitFor(() => expect(mocks.replace).toHaveBeenCalledWith("/login"));
    expect(useAuthStore.getState()).toMatchObject({ user: null, status: "anonymous" });
  });

  it("does not pretend to have signed out when that failed", async () => {
    mocks.logoutAll.mockRejectedValue(new ApiError("could not sign out everywhere", 500));
    renderWithClient(<AccountView />);
    await userEvent.click(await screen.findByRole("button", { name: "Sign out everywhere" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("You are still signed in");
    expect(useAuthStore.getState().status).toBe("authenticated");
    expect(mocks.replace).not.toHaveBeenCalled();
  });
});
