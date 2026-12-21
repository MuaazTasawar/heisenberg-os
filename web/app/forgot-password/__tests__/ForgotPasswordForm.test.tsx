import { screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError } from "../../lib/api";
import { renderWithClient } from "../../test-utils";
import ForgotPasswordForm from "../ForgotPasswordForm";

const mocks = vi.hoisted(() => ({ request: vi.fn() }));

vi.mock("../../lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../lib/api")>();
  return { ...actual, api: { auth: { requestPasswordReset: mocks.request } } };
});

beforeEach(() => {
  mocks.request.mockReset().mockResolvedValue(undefined);
});

describe("ForgotPasswordForm", () => {
  it("asks for a link and says to check the inbox, whether or not the account exists", async () => {
    renderWithClient(<ForgotPasswordForm />);
    await userEvent.type(screen.getByLabelText("Email"), "  Walter@Example.com ");
    await userEvent.click(screen.getByRole("button", { name: "Send the reset link" }));
    expect(await screen.findByText("Check your inbox.")).toBeInTheDocument();
    expect(mocks.request).toHaveBeenCalledWith("walter@example.com");
  });

  it("checks the address before asking the server", async () => {
    renderWithClient(<ForgotPasswordForm />);
    await userEvent.type(screen.getByLabelText("Email"), "walter");
    await userEvent.click(screen.getByRole("button", { name: "Send the reset link" }));
    expect(screen.getByText("Enter a valid email address.")).toBeInTheDocument();
    expect(screen.getByLabelText("Email")).toHaveFocus();
    expect(mocks.request).not.toHaveBeenCalled();
  });

  it("says so when the server has no mail set up", async () => {
    mocks.request.mockRejectedValue(new ApiError("password reset by email is not available on this server", 503));
    renderWithClient(<ForgotPasswordForm />);
    await userEvent.type(screen.getByLabelText("Email"), "walter@example.com");
    await userEvent.click(screen.getByRole("button", { name: "Send the reset link" }));
    expect(await screen.findByRole("alert")).toHaveTextContent("not available on this server");
  });
});
