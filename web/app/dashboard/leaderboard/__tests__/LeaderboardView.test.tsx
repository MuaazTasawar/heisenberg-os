import { screen, within } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { ApiError } from "../../../lib/api";
import { resetAuthStore, useAuthStore } from "../../../lib/store";
import type { Leaderboard, Standing } from "../../../lib/types";
import { aUser, renderWithClient } from "../../../test-utils";
import LeaderboardView from "../LeaderboardView";

const mocks = vi.hoisted(() => ({ me: vi.fn(), board: vi.fn(), standing: vi.fn() }));

vi.mock("next/navigation", () => ({
  useRouter: () => ({ replace: vi.fn(), push: vi.fn() }),
  usePathname: () => "/dashboard/leaderboard",
}));

vi.mock("../../../lib/api", async (importOriginal) => {
  const actual = await importOriginal<typeof import("../../../lib/api")>();
  return { ...actual, api: { auth: { me: mocks.me, logout: vi.fn() }, leaderboard: { get: mocks.board, me: mocks.standing } } };
});

const board: Leaderboard = {
  players: 3,
  max_territories: 10,
  entries: [
    { rank: 1, alias: "Gus", empire: "Los Pollos", territories: 10, clean_money: 900000, kingpin: true },
    { rank: 2, alias: "Heisenberg", empire: "Blue Sky", territories: 4, clean_money: 52000.5, kingpin: false },
  ],
};

beforeEach(() => {
  resetAuthStore();
  useAuthStore.getState().setUser(aUser());
  mocks.me.mockReset().mockResolvedValue(aUser());
  mocks.board.mockReset().mockResolvedValue(board);
  mocks.standing.mockReset().mockResolvedValue({ rank: 2, players: 3, hidden: false } satisfies Standing);
});

describe("LeaderboardView", () => {
  it("lists the top empires and marks the player's row", async () => {
    renderWithClient(<LeaderboardView />);
    const table = await screen.findByRole("table");
    const rows = within(table).getAllByRole("row").slice(1);
    expect(rows).toHaveLength(2);
    expect(rows[0]).toHaveTextContent("Gus");
    expect(rows[0]).toHaveTextContent("Kingpin");
    expect(rows[0]).toHaveTextContent("10 / 10");
    expect(rows[1]).toHaveAttribute("data-me", "true");
    expect(await screen.findByText("#2")).toBeInTheDocument();
    expect(screen.getByText(/of 3 empires/)).toBeInTheDocument();
  });

  it("tells a hidden player where to change it", async () => {
    mocks.standing.mockResolvedValue({ rank: null, players: 2, hidden: true } satisfies Standing);
    renderWithClient(<LeaderboardView />);
    expect(await screen.findByText(/You are hidden from the leaderboard/)).toBeInTheDocument();
    expect(screen.getByRole("link", { name: /account page/ })).toHaveAttribute("href", "/dashboard/account");
  });

  it("says so when there are no empires yet, and when the board fails", async () => {
    mocks.board.mockResolvedValueOnce({ ...board, entries: [] });
    const { unmount } = renderWithClient(<LeaderboardView />);
    expect(await screen.findByText("No empires yet. Be the first.")).toBeInTheDocument();
    unmount();
    mocks.board.mockRejectedValue(new ApiError("the leaderboard is unavailable", 500));
    renderWithClient(<LeaderboardView />);
    expect(await screen.findByText("The leaderboard is unavailable")).toBeInTheDocument();
  });
});
