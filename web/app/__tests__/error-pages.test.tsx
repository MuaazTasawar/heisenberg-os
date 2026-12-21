import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { expect, it, vi } from "vitest";
import ErrorPage from "../error";
import NotFound from "../not-found";

it("the error page offers a retry and hides the details", async () => {
  const log = vi.spyOn(console, "error").mockImplementation(() => {});
  const retry = vi.fn();
  const error = new Error("secret stack detail");
  render(<ErrorPage error={error} retry={retry} />);

  expect(screen.getByRole("alert")).toHaveTextContent("The lab had an accident");
  expect(screen.queryByText(/secret stack detail/)).not.toBeInTheDocument();
  expect(log).toHaveBeenCalledWith(error);
  await userEvent.click(screen.getByRole("button", { name: "Try again" }));
  expect(retry).toHaveBeenCalledOnce();
});

it("the 404 page leads home", () => {
  render(<NotFound />);
  expect(screen.getByRole("heading", { level: 1, name: "No such place" })).toBeInTheDocument();
  expect(screen.getByRole("link", { name: "Back to safety" })).toHaveAttribute("href", "/");
});
