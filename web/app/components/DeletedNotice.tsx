"use client";

import { useSearchParams } from "next/navigation";

/** Confirms, on the landing page, that the account was deleted. */
export default function DeletedNotice() {
  if (useSearchParams()?.get("deleted") !== "1") return null;
  return (
    <p className="auth__status landing__notice" role="status">
      Your account and everything in it was deleted. Like you were never here.
    </p>
  );
}
