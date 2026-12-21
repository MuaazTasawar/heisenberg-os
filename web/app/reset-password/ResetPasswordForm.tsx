"use client";

import { useEffect, useState, type FormEvent } from "react";
import Link from "next/link";
import { useMutation } from "@tanstack/react-query";
import AuthShell from "../components/AuthShell";
import ErrorNotice from "../components/ErrorNotice";
import TextField from "../components/TextField";
import { api } from "../lib/api";
import { firstInvalid, LIMITS, validatePasswordReset, type FieldErrors, type ResetField } from "../lib/validation";

/**
 * The token arrives in the fragment (#token=...), which browsers never send to a server, so it
 * stays out of access logs and Referer headers. It is read once and then removed from the address.
 */
export function readResetToken(hash: string): string {
  return new URLSearchParams(hash.replace(/^#/, "")).get("token") ?? "";
}

export default function ResetPasswordForm() {
  const [token, setToken] = useState<string | null>(null);
  const [form, setForm] = useState({ next: "", confirm: "" });
  const [errors, setErrors] = useState<FieldErrors<ResetField>>({});
  const reset = useMutation({ mutationFn: (input: { token: string; new_password: string }) => api.auth.resetPassword(input) });

  useEffect(() => {
    const found = readResetToken(window.location.hash);
    // eslint-disable-next-line react-hooks/set-state-in-effect -- the address is only known in the browser
    setToken(found);
    if (found) window.history.replaceState(null, "", window.location.pathname);
  }, []);

  const set = (field: ResetField) => (value: string) => setForm((current) => ({ ...current, [field]: value }));

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const found = validatePasswordReset(form);
    setErrors(found);
    const first = firstInvalid(found, ["next", "confirm"] as const);
    if (first) {
      document.getElementById(`reset-${first}`)?.focus();
      return;
    }
    reset.mutate({ token: token ?? "", new_password: form.next });
  }

  const footer = (
    <>
      Link expired? <Link href="/forgot-password">Ask for a new one</Link>
    </>
  );

  if (token === null) return <AuthShell kicker="Account recovery" title={["New", "combination"]} footer={footer}>{null}</AuthShell>;

  if (!token) {
    return (
      <AuthShell kicker="Account recovery" title={["New", "combination"]} footer={footer}>
        <ErrorNotice title="This link is incomplete" message="Open the link from the email again, or ask for a new one." />
      </AuthShell>
    );
  }

  if (reset.isSuccess) {
    return (
      <AuthShell kicker="Account recovery" title={["New", "combination"]} footer={<>Welcome back.</>}>
        <div role="status">
          <p className="auth__status">Password changed.</p>
          <p className="muted lead">Every device was signed out. Sign in with the new password.</p>
          <Link href="/login" className="btn btn--block">
            Sign in
          </Link>
        </div>
      </AuthShell>
    );
  }

  const busy = reset.isPending;
  return (
    <AuthShell kicker="Account recovery" title={["New", "combination"]} footer={footer}>
      <form onSubmit={submit} noValidate>
        <ErrorNotice error={reset.error} title="The password was not changed" />
        <TextField
          id="reset-next"
          label="New password"
          type="password"
          value={form.next}
          onChange={set("next")}
          error={errors.next}
          hint={`${LIMITS.passwordMin} to ${LIMITS.passwordMaxBytes} characters.`}
          autoComplete="new-password"
          required
          disabled={busy}
        />
        <TextField id="reset-confirm" label="Repeat the new password" type="password" value={form.confirm} onChange={set("confirm")} error={errors.confirm} autoComplete="new-password" required disabled={busy} />
        <button type="submit" className="btn btn--block" disabled={busy}>
          {busy ? "Saving\u2026" : "Set the new password"}
        </button>
      </form>
    </AuthShell>
  );
}
