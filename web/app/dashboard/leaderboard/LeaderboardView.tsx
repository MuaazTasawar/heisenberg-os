"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { Crown } from "lucide-react";
import DashboardShell from "../../components/DashboardShell";
import ErrorNotice from "../../components/ErrorNotice";
import Panel from "../../components/Panel";
import { api } from "../../lib/api";
import { formatMoney, formatNumber } from "../../lib/format";
import { useAuthStore } from "../../lib/store";

export const LEADERBOARD_KEY = ["leaderboard"] as const;

export default function LeaderboardView() {
  return (
    <DashboardShell title="Leaderboard">
      <StandingPanel />
      <BoardPanel />
    </DashboardShell>
  );
}

function StandingPanel() {
  const standing = useQuery({ queryKey: [...LEADERBOARD_KEY, "me"], queryFn: () => api.leaderboard.me(), staleTime: 15_000 });
  if (standing.error) return <ErrorNotice error={standing.error} title="Your standing is unavailable" onRetry={() => void standing.refetch()} />;
  const data = standing.data;
  return (
    <Panel title="Your standing">
      {!data ? (
        <p className="muted">Checking the books&hellip;</p>
      ) : data.hidden || data.rank === null ? (
        <p className="muted">
          You are hidden from the leaderboard. <Link href="/dashboard/account">Change it on the account page.</Link>
        </p>
      ) : (
        <p className="standing">
          <span className="standing__rank">#{formatNumber(data.rank)}</span>
          <span className="muted"> of {formatNumber(data.players)} empires</span>
        </p>
      )}
    </Panel>
  );
}

function BoardPanel() {
  const alias = useAuthStore((state) => state.user?.alias);
  const board = useQuery({ queryKey: LEADERBOARD_KEY, queryFn: () => api.leaderboard.get(), staleTime: 30_000, refetchInterval: 60_000 });

  return (
    <Panel title="The kingpins" subtitle="Ranked by territory, then clean money. Updated every 30 seconds.">
      <ErrorNotice error={board.error} title="The leaderboard is unavailable" onRetry={() => void board.refetch()} />
      {board.data && board.data.entries.length === 0 && <p className="muted">No empires yet. Be the first.</p>}
      {board.data && board.data.entries.length > 0 && (
        <div className="table-wrap">
          <table className="table">
            <caption className="sr-only">Top {board.data.entries.length} empires</caption>
            <thead>
              <tr>
                <th scope="col" className="num">
                  Rank
                </th>
                <th scope="col">Alias</th>
                <th scope="col">Empire</th>
                <th scope="col" className="num">
                  Territories
                </th>
                <th scope="col" className="num">
                  Clean money
                </th>
              </tr>
            </thead>
            <tbody>
              {board.data.entries.map((entry) => (
                <tr key={entry.rank} data-me={entry.alias === alias ? "true" : undefined}>
                  <td className="num">{entry.rank}</td>
                  <td>
                    {entry.alias}
                    {entry.kingpin && (
                      <span className="kingpin" title="Holds every territory">
                        <Crown aria-hidden="true" size={14} /> Kingpin
                      </span>
                    )}
                  </td>
                  <td>{entry.empire}</td>
                  <td className="num">
                    {entry.territories} / {board.data.max_territories}
                  </td>
                  <td className="num">{formatMoney(entry.clean_money)}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
    </Panel>
  );
}
