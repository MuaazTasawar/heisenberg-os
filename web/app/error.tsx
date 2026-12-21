"use client";

import { useEffect } from "react";
import Link from "next/link";
import ErrorNotice from "./components/ErrorNotice";

/** Shown instead of a page that crashed. The details go to the console, never to the player. */
export default function ErrorPage({ error, retry }: { error: unknown; retry: () => void }) {
  useEffect(() => {
    console.error(error);
  }, [error]);

  return (
    <main className="shell-message shell-message--stack">
      <ErrorNotice title="The lab had an accident" message="This page stopped working. Your empire is safe on the server." onRetry={retry} />
      <Link href="/dashboard">Back to the dashboard</Link>
    </main>
  );
}
