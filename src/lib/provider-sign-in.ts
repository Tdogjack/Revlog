import "server-only";
import type { Session } from "@supabase/supabase-js";
import type { Tokens } from "@/lib/api-types";
import { markEmailVerified } from "@/lib/email-verification";
import { supabaseKey, supabaseUrl } from "@/lib/supabase/env";
import { createAuthClient } from "@/lib/supabase/server";

export const PROVIDER_FAILED = "Couldn't sign you in with that account. Try again, or use your email.";

// Apple and Google have already checked the email, so the account counts as confirmed.
async function toTokens(session: Session): Promise<Tokens> {
  await markEmailVerified(session.user.id);
  return {
    accessToken: session.access_token,
    refreshToken: session.refresh_token,
    expiresAt: session.expires_at ?? null,
  };
}

const BROWSER_PROVIDERS = ["google", "apple"];
// The app's own link scheme, plus the ones Expo uses while developing.
const APP_REDIRECTS = ["revlog://", "exp+revlog://", "exp://"];

// The app's sign-in link. Supabase sends anything off its redirect list to the
// website instead, which left the phone's sign-in browser sitting on the site.
// So Supabase returns to the website's own callback, already on the list for
// web sign-in, and that hands the code straight on to the app.
export const APP_CALLBACK = "revlog://auth-callback";
// The `next` that marks a callback as the app's, in the same shape web sign-in uses.
export const APP_CALLBACK_NEXT = "/app-sign-in";

// Where the phone's sign-in browser starts. Supabase sends it back to the app
// with a one-time code that only the phone's verifier can redeem.
export function oauthStartUrl(
  provider: string,
  redirectTo: string,
  codeChallenge: string,
  siteOrigin: string,
) {
  if (!BROWSER_PROVIDERS.includes(provider)) return null;
  if (!APP_REDIRECTS.some((prefix) => redirectTo.startsWith(prefix))) return null;
  if (!/^[A-Za-z0-9_-]{43,128}$/.test(codeChallenge)) return null;
  const returnTo =
    redirectTo === APP_CALLBACK
      ? `${siteOrigin}/auth/callback?next=${encodeURIComponent(APP_CALLBACK_NEXT)}`
      : redirectTo;
  const params = new URLSearchParams({
    provider,
    redirect_to: returnTo,
    code_challenge: codeChallenge,
    code_challenge_method: "s256",
  });
  return `${supabaseUrl}/auth/v1/authorize?${params}`;
}

// The iPhone's own Sign in with Apple sheet hands back a signed identity token.
export async function signInWithAppleToken(idToken: string, nonce: string) {
  if (!idToken || !nonce) return null;
  const { data, error } = await createAuthClient().auth.signInWithIdToken({
    provider: "apple",
    token: idToken,
    nonce,
  });
  if (error || !data.session) return null;
  return toTokens(data.session);
}

// Google straight from the iPhone, with Revlog's own iOS client: the sign-in
// page names Revlog instead of the Supabase project's address. Unset until the
// iOS client exists in Google Cloud, and the app falls back to the Supabase flow.
const googleIosClientId = process.env.GOOGLE_IOS_CLIENT_ID;

// Google's iOS clients return to the client id spelled backwards, as a scheme.
function googleRedirect(clientId: string) {
  const scheme = clientId.split(".").reverse().join(".");
  return { scheme, redirectUri: `${scheme}:/oauth2redirect` };
}

// The phone sends a hash of its verifier and of its nonce; only it holds both.
export function googleStartUrl(codeChallenge: string, nonceHash: string) {
  if (!googleIosClientId) return null;
  if (!/^[A-Za-z0-9_-]{43,128}$/.test(codeChallenge)) return null;
  if (!/^[a-f0-9]{64}$/.test(nonceHash)) return null;
  const { scheme, redirectUri } = googleRedirect(googleIosClientId);
  const params = new URLSearchParams({
    client_id: googleIosClientId,
    redirect_uri: redirectUri,
    response_type: "code",
    scope: "openid email profile",
    code_challenge: codeChallenge,
    code_challenge_method: "S256",
    nonce: nonceHash,
    prompt: "select_account",
  });
  return { url: `https://accounts.google.com/o/oauth2/v2/auth?${params}`, scheme };
}

// Trades Google's one-time code for an identity token, then signs in with it
// the same way as Apple. iOS clients have no secret: the verifier proves it.
export async function signInWithGoogleCode(code: string, codeVerifier: string, nonce: string) {
  if (!googleIosClientId || !code || !codeVerifier || !nonce) return null;
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: googleIosClientId,
      code,
      code_verifier: codeVerifier,
      grant_type: "authorization_code",
      redirect_uri: googleRedirect(googleIosClientId).redirectUri,
    }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) return null;
  const { id_token: idToken } = (await res.json()) as { id_token?: string };
  if (!idToken) return null;
  const { data, error } = await createAuthClient().auth.signInWithIdToken({
    provider: "google",
    token: idToken,
    nonce,
  });
  if (error || !data.session) return null;
  return toTokens(data.session);
}

// Browser sign-in (Google, and Apple off iOS) ends with a one-time code. The
// phone made the verifier, so only it can redeem the code, and it does so here
// because the Supabase key stays on the server.
export async function redeemOAuthCode(code: string, codeVerifier: string) {
  if (!code || !codeVerifier) return null;
  const res = await fetch(`${supabaseUrl}/auth/v1/token?grant_type=pkce`, {
    method: "POST",
    headers: { apikey: supabaseKey, "Content-Type": "application/json" },
    body: JSON.stringify({ auth_code: code, code_verifier: codeVerifier }),
    signal: AbortSignal.timeout(10_000),
  });
  if (!res.ok) return null;
  const session = (await res.json()) as Session;
  if (!session.access_token || !session.user) return null;
  return toTokens(session);
}
