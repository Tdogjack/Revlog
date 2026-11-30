import "server-only";
import { and, eq, inArray } from "drizzle-orm";
import { db } from "@/db";
import { pushTokens } from "@/db/schema";
import { isApnsToken, sendApns, type ApnsEnvironment } from "@/lib/apns";
import { claimAction } from "@/lib/rate-limit";

const EXPO_PUSH_URL = "https://exp.host/--/api/v2/push/send";
// Expo takes at most 100 messages per request.
const BATCH_SIZE = 100;
const TOKEN_PATTERN = /^Expo(nent)?PushToken\[[\w-]+\]$/;
const PLATFORMS = new Set(["ios", "android"]);
// The native iPhone app's tokens go straight to Apple. Which of Apple's two
// services a token belongs to is kept in the platform column.
const APNS_PLATFORMS: Record<ApnsEnvironment, string> = {
  production: "apns",
  sandbox: "apns-sandbox",
};

export type PushMessage = {
  to: string;
  title: string;
  body: string;
  // Read by the app when the notification is tapped.
  data?: Record<string, string>;
};

type Ticket = { status: "ok" } | { status: "error"; message?: string; details?: { error?: string } };

// Saves this phone's token for the user. Returns what to fix, or null once saved.
// The Expo app sends an Expo token; the native iPhone app sends Apple's device
// token with `environment` saying whether it's a development build.
export async function registerPushToken(
  userId: string,
  rawToken: unknown,
  rawPlatform: unknown,
  environment?: unknown,
) {
  if (typeof rawPlatform !== "string" || !PLATFORMS.has(rawPlatform)) {
    return "Platform must be ios or android.";
  }
  let token: string;
  let platform: string;
  if (typeof rawToken === "string" && TOKEN_PATTERN.test(rawToken)) {
    token = rawToken;
    platform = rawPlatform;
  } else if (typeof rawToken === "string" && rawPlatform === "ios" && isApnsToken(rawToken)) {
    token = rawToken.toLowerCase();
    platform = APNS_PLATFORMS[environment === "sandbox" ? "sandbox" : "production"];
  } else {
    return "That push token isn't valid.";
  }
  await db
    .insert(pushTokens)
    .values({ userId, token, platform })
    .onConflictDoUpdate({
      target: pushTokens.token,
      set: { userId, platform, updatedAt: new Date() },
    });
  return null;
}

export async function removePushToken(userId: string, token: unknown) {
  if (typeof token !== "string") return;
  const stored = isApnsToken(token) ? token.toLowerCase() : token;
  await db
    .delete(pushTokens)
    .where(and(eq(pushTokens.userId, userId), eq(pushTokens.token, stored)));
}

export async function pushTokensFor(userIds: string[]) {
  if (userIds.length === 0) return new Map<string, string[]>();
  const rows = await db
    .select({ userId: pushTokens.userId, token: pushTokens.token })
    .from(pushTokens)
    .where(inArray(pushTokens.userId, userIds));
  const byUser = new Map<string, string[]>();
  for (const { userId, token } of rows) byUser.set(userId, [...(byUser.get(userId) ?? []), token]);
  return byUser;
}

// Native iPhone tokens go straight to Apple; the rest go through Expo's push
// service. Tokens Apple or Google say are gone (the app was deleted) are
// removed. Returns the tokens that were accepted.
export async function sendPush(messages: PushMessage[]) {
  const native = messages.filter((m) => isApnsToken(m.to));
  const expo = messages.filter((m) => !isApnsToken(m.to));
  const [fromExpo, fromApple] = await Promise.all([sendExpo(expo), sendNative(native)]);
  const gone = [...fromExpo.gone, ...fromApple.gone];
  if (gone.length > 0) await db.delete(pushTokens).where(inArray(pushTokens.token, gone));
  return new Set([...fromExpo.accepted, ...fromApple.accepted]);
}

async function sendNative(messages: PushMessage[]) {
  if (messages.length === 0) return { accepted: new Set<string>(), gone: [] as string[] };
  const rows = await db
    .select({ token: pushTokens.token, platform: pushTokens.platform })
    .from(pushTokens)
    .where(inArray(pushTokens.token, [...new Set(messages.map((m) => m.to))]));
  const sandbox = new Set(rows.filter((r) => r.platform === APNS_PLATFORMS.sandbox).map((r) => r.token));
  return sendApns(
    messages.map((m) => ({
      token: m.to,
      environment: sandbox.has(m.to) ? "sandbox" : "production",
      title: m.title,
      body: m.body,
      data: m.data,
    })),
  );
}

async function sendExpo(messages: PushMessage[]) {
  const accepted = new Set<string>();
  const gone: string[] = [];
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (process.env.EXPO_ACCESS_TOKEN) {
    headers.Authorization = `Bearer ${process.env.EXPO_ACCESS_TOKEN}`;
  }

  for (let i = 0; i < messages.length; i += BATCH_SIZE) {
    const batch = messages.slice(i, i + BATCH_SIZE);
    try {
      const response = await fetch(EXPO_PUSH_URL, {
        method: "POST",
        headers,
        body: JSON.stringify(batch.map((m) => ({ ...m, sound: "default" }))),
        signal: AbortSignal.timeout(10_000),
      });
      if (!response.ok) {
        console.error("Push send failed", response.status, await response.text());
        continue;
      }
      const { data } = (await response.json()) as { data: Ticket[] };
      data.forEach((ticket, index) => {
        const token = batch[index].to;
        if (ticket.status === "ok") accepted.add(token);
        else if (ticket.details?.error === "DeviceNotRegistered") gone.push(token);
        else console.error("Push rejected", ticket.message);
      });
    } catch (err) {
      console.error("Push send failed", err);
    }
  }
  return { accepted, gone };
}

// Sends a sample reminder to every phone the account is signed in on.
export async function sendTestPush(userId: string): Promise<{ error: string } | { message: string }> {
  const tokens = (await pushTokensFor([userId])).get(userId) ?? [];
  if (tokens.length === 0) {
    return { error: "Turn on notifications for Revlog on this phone first." };
  }
  if (!(await claimAction(userId, "test-push"))) {
    return { error: "You've sent several test notifications today. Try again tomorrow." };
  }
  const accepted = await sendPush(
    tokens.map((to) => ({
      to,
      title: "Revlog reminders are on",
      body: "This is how you'll hear when a service is due.",
    })),
  );
  if (accepted.size === 0) return { error: "Couldn't send the notification. Try again later." };
  return { message: "Sent. It should arrive in a few seconds." };
}
