"use client";

import { useState, type FormEvent } from "react";
import Link from "next/link";
import { useMutation } from "@tanstack/react-query";
import AuthShell from "../components/AuthShell";
import ErrorNotice from "../components/ErrorNotice";
import TextField from "../components/TextField";
import { api } from "../lib/api";
import { validateEmail } from "../lib/validation";

export default function ForgotPasswordForm() {
  const [email, setEmail] = useState("");
  const [error, setError] = useState("");
  const request = useMutation({ mutationFn: (address: string) => api.auth.requestPasswordReset(address) });

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const problem = validateEmail(email);
    setError(problem);
    if (problem) {
      document.getElementById("forgot-email")?.focus();
      return;
    }
    request.mutate(email.trim().toLowerCase());
  }

  return (
    <AuthShell
      kicker="Account recovery"
      title={["Lost the", "combination?"]}
      footer={
        <>
          Remembered it? <Link href="/login">Sign in</Link>
        </>
      }
    >
      {request.isSuccess ? (
        <div role="status">
          <p className="auth__status">Check your inbox.</p>
          <p className="muted">
            If <strong>{email.trim()}</strong> has an account, a reset link is on its way. It works once, for 30 minutes. Nothing
            arrived? Look in the spam folder, or ask again in a minute.
          </p>
        </div>
      ) : (
        <form onSubmit={submit} noValidate>
          <ErrorNotice error={request.error} title="No link was sent" />
          <p className="muted lead">Enter the email of your account and we will send you a link to choose a new password.</p>
          <TextField id="forgot-email" label="Email" type="email" value={email} onChange={setEmail} error={error} autoComplete="email" required disabled={request.isPending} />
          <button type="submit" className="btn btn--block" disabled={request.isPending}>
            {request.isPending ? "Sending\u2026" : "Send the reset link"}
          </button>
        </form>
      )}
    </AuthShell>
  );
}
