import "server-only";
import { createPrivateKey, sign } from "node:crypto";
import { connect, type ClientHttp2Session } from "node:http2";

// Sends to the native iPhone app straight through Apple's push service.
// The Expo app's tokens still go through Expo (src/lib/push.ts).

const HOSTS = {
  production: "https://api.push.apple.com",
  sandbox: "https://api.sandbox.push.apple.com",
} as const;

export type ApnsEnvironment = keyof typeof HOSTS;

// A device token is 32 bytes today, sent as hex; Apple says it may grow.
const TOKEN_PATTERN = /^[0-9a-f]{64,200}$/i;
// Apple takes a signing token for up to an hour and refuses new ones more
// often than every 20 minutes, so one is kept for 50.
const JWT_LIFETIME_MS = 50 * 60 * 1000;
const REQUEST_TIMEOUT_MS = 10_000;
// Reasons that mean the token will never work again.
const GONE_REASONS = new Set(["BadDeviceToken", "Unregistered", "DeviceTokenNotForTopic"]);

export const isApnsToken = (token: string) => TOKEN_PATTERN.test(token);

export type ApnsMessage = {
  token: string;
  environment: ApnsEnvironment;
  title: string;
  body: string;
  data?: Record<string, string>;
};

type Config = { keyId: string; teamId: string; key: string; topic: string };

function config(): Config | null {
  const { APNS_KEY_ID, APNS_TEAM_ID, APNS_PRIVATE_KEY, APNS_BUNDLE_ID } = process.env;
  if (!APNS_KEY_ID || !APNS_TEAM_ID || !APNS_PRIVATE_KEY || !APNS_BUNDLE_ID) return null;
  return {
    keyId: APNS_KEY_ID.trim(),
    teamId: APNS_TEAM_ID.trim(),
    // Pasted keys sometimes arrive with their line breaks written as "\n".
    key: APNS_PRIVATE_KEY.replace(/\\n/g, "\n").trim(),
    topic: APNS_BUNDLE_ID.trim(),
  };
}

export const apnsConfigured = () => config() != null;

const base64url = (input: string | Buffer) => Buffer.from(input).toString("base64url");

let cached: { jwt: string; keyId: string; madeAt: number } | null = null;

// The ES256 token Apple checks each request against.
export function signingToken(settings: Config, now = Date.now()) {
  if (cached && cached.keyId === settings.keyId && now - cached.madeAt < JWT_LIFETIME_MS) {
    return cached.jwt;
  }
  const header = base64url(JSON.stringify({ alg: "ES256", kid: settings.keyId }));
  const claims = base64url(JSON.stringify({ iss: settings.teamId, iat: Math.floor(now / 1000) }));
  const input = `${header}.${claims}`;
  const signature = sign("sha256", Buffer.from(input), {
    key: createPrivateKey(settings.key),
    dsaEncoding: "ieee-p1363",
  });
  const jwt = `${input}.${base64url(signature)}`;
  cached = { jwt, keyId: settings.keyId, madeAt: now };
  return jwt;
}

type Outcome = { token: string; ok: boolean; gone: boolean };

function send(
  session: ClientHttp2Session,
  message: ApnsMessage,
  settings: Config,
  jwt: string,
): Promise<Outcome> {
  const payload = JSON.stringify({
    aps: { alert: { title: message.title, body: message.body }, sound: "default" },
    ...message.data,
  });
  return new Promise((resolve) => {
    const done = (ok: boolean, gone = false) => resolve({ token: message.token, ok, gone });
    const request = session.request({
      ":method": "POST",
      ":path": `/3/device/${message.token}`,
      authorization: `bearer ${jwt}`,
      "apns-topic": settings.topic,
      "apns-push-type": "alert",
      "apns-priority": "10",
      "content-type": "application/json",
    });
    request.setTimeout(REQUEST_TIMEOUT_MS, () => {
      request.close();
      done(false);
    });
    let status = 0;
    let body = "";
    request.on("response", (headers) => {
      status = Number(headers[":status"]);
    });
    request.setEncoding("utf8");
    request.on("data", (chunk: string) => {
      body += chunk;
    });
    request.on("end", () => {
      if (status === 200) return done(true);
      let reason = "";
      try {
        reason = (JSON.parse(body) as { reason?: string }).reason ?? "";
      } catch {}
      const gone = status === 410 || GONE_REASONS.has(reason);
      if (!gone) console.error("APNs rejected", status, reason);
      done(false, gone);
    });
    request.on("error", (err) => {
      console.error("APNs send failed", err);
      done(false);
    });
    request.end(payload);
  });
}

/** Sends each message to Apple. Returns the tokens Apple accepted and the ones it says are gone. */
export async function sendApns(messages: ApnsMessage[]) {
  const accepted = new Set<string>();
  const gone: string[] = [];
  const settings = config();
  if (!settings || messages.length === 0) return { accepted, gone };

  let jwt: string;
  try {
    jwt = signingToken(settings);
  } catch (err) {
    console.error("APNs key couldn't be read. Check APNS_PRIVATE_KEY.", err);
    return { accepted, gone };
  }

  for (const environment of Object.keys(HOSTS) as ApnsEnvironment[]) {
    const batch = messages.filter((m) => m.environment === environment);
    if (batch.length === 0) continue;
    const session = connect(HOSTS[environment]);
    session.on("error", (err) => console.error("APNs connection failed", err));
    try {
      const outcomes = await Promise.all(batch.map((m) => send(session, m, settings, jwt)));
      for (const outcome of outcomes) {
        if (outcome.ok) accepted.add(outcome.token);
        else if (outcome.gone) gone.push(outcome.token);
      }
    } finally {
      session.close();
    }
  }
  return { accepted, gone };
}
