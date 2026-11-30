import { cookies } from "next/headers";
import { NextResponse, type NextRequest } from "next/server";
import { markEmailVerified } from "@/lib/email-verification";
import { APP_CALLBACK, APP_CALLBACK_NEXT } from "@/lib/provider-sign-in";
import { RESET_COOKIE } from "@/lib/reset-cookie";
import { createClient } from "@/lib/supabase/server";

// Supabase's confirmation and password-reset emails, and Google and Apple
// sign-in, land here with a one-time code.
export async function GET(request: NextRequest) {
  const { searchParams, origin } = request.nextUrl;
  const code = searchParams.get("code");
  const nextParam = searchParams.get("next");

  // The iPhone app's Google sign-in. Its code needs the verifier only the phone
  // has, so it goes on to the app untouched, and the app's sign-in browser closes.
  if (nextParam === APP_CALLBACK_NEXT) {
    const forward = new URLSearchParams();
    for (const key of ["code", "error", "error_description"]) {
      const value = searchParams.get(key);
      if (value) forward.set(key, value);
    }
    return NextResponse.redirect(`${APP_CALLBACK}?${forward}`);
  }
  // Only paths inside the app, never another site.
  const next =
    nextParam && nextParam.startsWith("/") && !nextParam.startsWith("//") ? nextParam : null;
  const cookieStore = await cookies();
  const resetting = cookieStore.has(RESET_COOKIE);

  if (code) {
    const supabase = await createClient();
    const { data, error } = await supabase.auth.exchangeCodeForSession(code);
    if (!error) {
      if (data.user) await markEmailVerified(data.user.id);
      if (resetting) {
        cookieStore.delete(RESET_COOKIE);
        return NextResponse.redirect(`${origin}/reset-password`);
      }
      return NextResponse.redirect(`${origin}${next ?? "/garage"}`);
    }
  }

  const reason = resetting ? "reset" : next || searchParams.has("error") ? "oauth" : "confirm";
  return NextResponse.redirect(`${origin}/login?error=${reason}`);
}
