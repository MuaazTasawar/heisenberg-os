"use client";

import { useState, type FormEvent } from "react";
import { LogOut } from "lucide-react";
import DashboardShell from "../../components/DashboardShell";
import ErrorNotice from "../../components/ErrorNotice";
import Panel from "../../components/Panel";
import TextField from "../../components/TextField";
import { useChangePassword, useLogoutEverywhere } from "../../lib/session";
import { useAuthStore } from "../../lib/store";
import { firstInvalid, LIMITS, validatePasswordChange, type FieldErrors, type PasswordField } from "../../lib/validation";

const FIELD_ORDER = ["current", "next", "confirm"] as const;
const EMPTY = { current: "", next: "", confirm: "" };

export default function AccountView() {
  return (
    <DashboardShell title="Account">
      <IdentityPanel />
      <PasswordPanel />
      <SessionsPanel />
    </DashboardShell>
  );
}

function IdentityPanel() {
  const user = useAuthStore((state) => state.user);
  if (!user) return null;
  return (
    <Panel title="Your identity">
      <dl className="facts">
        <dt>Alias</dt>
        <dd>{user.alias}</dd>
        <dt>Username</dt>
        <dd>{user.username}</dd>
        <dt>Email</dt>
        <dd>{user.email}</dd>
      </dl>
    </Panel>
  );
}

function PasswordPanel() {
  const change = useChangePassword();
  const [form, setForm] = useState(EMPTY);
  const [errors, setErrors] = useState<FieldErrors<PasswordField>>({});

  const set = (field: PasswordField) => (value: string) => setForm((current) => ({ ...current, [field]: value }));

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    change.reset();
    const found = validatePasswordChange(form);
    setErrors(found);
    const first = firstInvalid(found, FIELD_ORDER);
    if (first) {
      document.getElementById(`password-${first}`)?.focus();
      return;
    }
    change.mutate({ current_password: form.current, new_password: form.next }, { onSuccess: () => setForm(EMPTY) });
  }

  const busy = change.isPending;
  return (
    <Panel title="Change the password" subtitle="Every other device is signed out. This one stays signed in.">
      <form onSubmit={submit} noValidate className="form-narrow">
        <ErrorNotice error={change.error} title="The password was not changed" />
        {change.isSuccess && (
          <p className="auth__status" role="status">
            Password changed. Your other devices have been signed out.
          </p>
        )}
        <TextField id="password-current" label="Current password" type="password" value={form.current} onChange={set("current")} error={errors.current} autoComplete="current-password" required disabled={busy} />
        <TextField
          id="password-next"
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
        <TextField id="password-confirm" label="Repeat the new password" type="password" value={form.confirm} onChange={set("confirm")} error={errors.confirm} autoComplete="new-password" required disabled={busy} />
        <button type="submit" className="btn" disabled={busy}>
          {busy ? "Changing\u2026" : "Change password"}
        </button>
      </form>
    </Panel>
  );
}

function SessionsPanel() {
  const logoutEverywhere = useLogoutEverywhere();
  return (
    <Panel title="Sign out everywhere" subtitle="Lost a phone? This ends every session of your account, including this one.">
      <ErrorNotice error={logoutEverywhere.error} title="You are still signed in" />
      <button type="button" className="btn btn--danger" onClick={() => logoutEverywhere.mutate()} disabled={logoutEverywhere.isPending}>
        <LogOut aria-hidden="true" size={16} /> Sign out everywhere
      </button>
    </Panel>
  );
}
