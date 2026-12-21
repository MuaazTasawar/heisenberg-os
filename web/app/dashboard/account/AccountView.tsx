"use client";

import { useState, type FormEvent } from "react";
import { useMutation } from "@tanstack/react-query";
import { Download, LogOut, Trash2 } from "lucide-react";
import DashboardShell from "../../components/DashboardShell";
import ErrorNotice from "../../components/ErrorNotice";
import Panel from "../../components/Panel";
import TextField from "../../components/TextField";
import { api } from "../../lib/api";
import { useChangePassword, useDeleteAccount, useLeaderboardVisibility, useLogoutEverywhere } from "../../lib/session";
import { useAuthStore } from "../../lib/store";
import { firstInvalid, LIMITS, validatePasswordChange, type FieldErrors, type PasswordField } from "../../lib/validation";

const FIELD_ORDER = ["current", "next", "confirm"] as const;
const EMPTY = { current: "", next: "", confirm: "" };

export default function AccountView() {
  return (
    <DashboardShell title="Account">
      <IdentityPanel />
      <PasswordPanel />
      <PrivacyPanel />
      <SessionsPanel />
      <DeletePanel />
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

/** Saves the export as a file. Split out so tests can watch it. */
export function saveJson(data: unknown, filename: string): void {
  const blob = new Blob([JSON.stringify(data, null, 2)], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = filename;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1_000);
}

function PrivacyPanel() {
  const user = useAuthStore((state) => state.user);
  const visibility = useLeaderboardVisibility();
  const exportData = useMutation({
    mutationFn: () => api.auth.exportAccount(),
    onSuccess: (data) => saveJson(data, `heisenberg-os-export-${new Date().toISOString().slice(0, 10)}.json`),
  });
  if (!user) return null;
  const hidden = visibility.isPending ? visibility.variables : Boolean(user.leaderboard_hidden);

  return (
    <Panel title="Privacy" subtitle="The leaderboard shows your alias, empire name, territories and clean money. Never your email or username.">
      <ErrorNotice error={visibility.error} title="The setting was not saved" />
      <label className="checkbox">
        <input type="checkbox" checked={hidden} disabled={visibility.isPending} onChange={(event) => visibility.mutate(event.target.checked)} />
        Hide me from the public leaderboard
      </label>
      <hr className="divider" />
      <ErrorNotice error={exportData.error} title="The export failed" />
      <p className="muted lead">Download everything the game stores about you: account, empire, ledger, case files and DEA history, as JSON.</p>
      <button type="button" className="btn btn--ghost" onClick={() => exportData.mutate()} disabled={exportData.isPending}>
        <Download aria-hidden="true" size={16} /> {exportData.isPending ? "Preparing\u2026" : "Download my data"}
      </button>
    </Panel>
  );
}

const CONFIRM_WORD = "DELETE";

function DeletePanel() {
  const remove = useDeleteAccount();
  const [open, setOpen] = useState(false);
  const [password, setPassword] = useState("");
  const [typed, setTyped] = useState("");
  const [errors, setErrors] = useState<{ password?: string; typed?: string }>({});

  function submit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    const found: typeof errors = {};
    if (!password) found.password = "Enter your password.";
    if (typed.trim() !== CONFIRM_WORD) found.typed = `Type ${CONFIRM_WORD} to confirm.`;
    setErrors(found);
    if (found.password || found.typed) {
      document.getElementById(found.password ? "delete-password" : "delete-confirm")?.focus();
      return;
    }
    remove.mutate(password);
  }

  const busy = remove.isPending;
  return (
    <Panel className="danger-zone" title="Delete the account" subtitle="Removes your account, empire, ledger, case files and DEA history for good. This cannot be undone.">
      {!open ? (
        <button type="button" className="btn btn--danger" onClick={() => setOpen(true)}>
          <Trash2 aria-hidden="true" size={16} /> Delete my account
        </button>
      ) : (
        <form onSubmit={submit} noValidate className="form-narrow">
          <ErrorNotice error={remove.error} title="The account was not deleted" />
          <TextField id="delete-password" label="Password" type="password" value={password} onChange={setPassword} error={errors.password} autoComplete="current-password" required disabled={busy} />
          <TextField id="delete-confirm" label={`Type ${CONFIRM_WORD} to confirm`} value={typed} onChange={setTyped} error={errors.typed} autoComplete="off" required disabled={busy} />
          <div className="form-actions">
            <button type="submit" className="btn btn--danger" disabled={busy}>
              {busy ? "Deleting\u2026" : "Delete everything"}
            </button>
            <button
              type="button"
              className="btn btn--ghost"
              disabled={busy}
              onClick={() => {
                setOpen(false);
                setPassword("");
                setTyped("");
                setErrors({});
                remove.reset();
              }}
            >
              Keep my account
            </button>
          </div>
        </form>
      )}
    </Panel>
  );
}
