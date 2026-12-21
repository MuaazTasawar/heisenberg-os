"use client";

import { useEffect } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { usePathname, useRouter } from "next/navigation";
import { api, isUnauthorized } from "./api";
import { leaveFor, loginUrl } from "./redirect";
import { useAuthStore } from "./store";
import type { ChangePasswordInput, LoginInput } from "./types";

export const SESSION_KEY = ["me"] as const;

/** Asks the server who is signed in and keeps the auth store in step with the answer. */
export function useSession() {
  return useQuery({
    queryKey: SESSION_KEY,
    staleTime: 60_000,
    queryFn: async () => {
      try {
        const user = await api.auth.me();
        useAuthStore.getState().setUser(user);
        return user;
      } catch (error) {
        if (isUnauthorized(error)) useAuthStore.getState().clear();
        throw error;
      }
    },
  });
}

/**
 * For pages that need a login: checks the session and sends anonymous visitors to the login
 * page, which sends them back here afterwards. `error` is a failure that is not "signed out"
 * (the server is down, say), with `retry` to ask again.
 */
export function useRequireSession() {
  const router = useRouter();
  const pathname = usePathname();
  const query = useSession();
  const status = useAuthStore((state) => state.status);
  const user = useAuthStore((state) => state.user);

  useEffect(() => {
    if (status === "anonymous") router.replace(loginUrl(pathname));
  }, [status, pathname, router]);

  const error = query.error && !isUnauthorized(query.error) ? query.error : null;
  return { status, user, error, retry: () => void query.refetch() };
}

/** Signs out on the server, forgets everything that was loaded and goes to the login page. */
export function useLogout() {
  const router = useRouter();
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: () => api.auth.logout(),
    onSettled: () => {
      // The cookie is cleared by the server; even if that call failed, this browser forgets the session.
      queryClient.clear();
      useAuthStore.getState().clear();
      router.replace("/login");
    },
  });
}

/** Ends every session of the account. Unlike a plain sign-out this only counts when the server did it. */
export function useLogoutEverywhere() {
  const router = useRouter();
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: () => api.auth.logoutAll(),
    onSuccess: () => {
      queryClient.clear();
      useAuthStore.getState().clear();
      router.replace("/login");
    },
  });
}

/** Changes the password. The server ends all other sessions and gives this browser a new cookie. */
export function useChangePassword() {
  return useMutation({ mutationFn: (input: ChangePasswordInput) => api.auth.changePassword(input) });
}

/**
 * Signs in. The server sets the session cookie; this only records who signed in, so the pages
 * that follow do not have to ask /auth/me again.
 */
export function useSignIn() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (input: LoginInput) => api.auth.login(input),
    onSuccess: (result) => {
      useAuthStore.getState().setUser(result.user);
      queryClient.setQueryData(SESSION_KEY, result.user);
    },
  });
}

/** Shows or hides the player on the public leaderboard. */
export function useLeaderboardVisibility() {
  const queryClient = useQueryClient();
  return useMutation({
    mutationFn: (hidden: boolean) => api.auth.updatePreferences({ leaderboard_hidden: hidden }),
    onSuccess: (user) => {
      useAuthStore.getState().setUser(user);
      queryClient.setQueryData(SESSION_KEY, user);
      void queryClient.invalidateQueries({ queryKey: ["leaderboard"] });
    },
  });
}

/**
 * Deletes the account for good, then reloads the landing page: the full page load forgets
 * everything this tab held (the server has already removed the session cookie).
 */
export function useDeleteAccount() {
  return useMutation({
    mutationFn: (password: string) => api.auth.deleteAccount(password),
    onSuccess: () => leaveFor("/?deleted=1"),
  });
}
