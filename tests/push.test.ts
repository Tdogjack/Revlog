import { generateKeyPairSync, verify } from "node:crypto";
import { beforeEach, describe, expect, it, vi } from "vitest";

const { values, onConflictDoUpdate, deleteWhere, selectRows, sendApns } = vi.hoisted(() => {
  const onConflictDoUpdate = vi.fn();
  return {
    onConflictDoUpdate,
    values: vi.fn(() => ({ onConflictDoUpdate })),
    deleteWhere: vi.fn(),
    selectRows: vi.fn(() => [] as { token: string; platform: string }[]),
    sendApns: vi.fn(async () => ({ accepted: new Set<string>(), gone: [] as string[] })),
  };
});

vi.mock("@/db", () => ({
  db: {
    insert: () => ({ values }),
    delete: () => ({ where: deleteWhere }),
    select: () => ({ from: () => ({ where: selectRows }) }),
  },
}));
vi.mock("@/lib/rate-limit", () => ({ claimAction: async () => true }));
vi.mock("@/lib/apns", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/apns")>()),
  sendApns,
}));

const APPLE_TOKEN = "a".repeat(64);
const EXPO_TOKEN = "ExponentPushToken[abc123]";

beforeEach(() => vi.clearAllMocks());

describe("registerPushToken", () => {
  it("keeps Expo tokens as they were", async () => {
    const { registerPushToken } = await import("@/lib/push");
    expect(await registerPushToken("u", EXPO_TOKEN, "ios")).toBeNull();
    expect(values).toHaveBeenCalledWith({ userId: "u", token: EXPO_TOKEN, platform: "ios" });
  });

  it("saves an Apple device token with its environment", async () => {
    const { registerPushToken } = await import("@/lib/push");
    expect(await registerPushToken("u", APPLE_TOKEN.toUpperCase(), "ios", "sandbox")).toBeNull();
    expect(values).toHaveBeenCalledWith({ userId: "u", token: APPLE_TOKEN, platform: "apns-sandbox" });
    expect(await registerPushToken("u", APPLE_TOKEN, "ios", "production")).toBeNull();
    expect(values).toHaveBeenLastCalledWith({ userId: "u", token: APPLE_TOKEN, platform: "apns" });
  });

  it.each([
    ["a short token", "abc", "ios"],
    ["an Apple token from Android", APPLE_TOKEN, "android"],
    ["an unknown platform", EXPO_TOKEN, "web"],
  ])("refuses %s", async (_, token, platform) => {
    const { registerPushToken } = await import("@/lib/push");
    expect(await registerPushToken("u", token, platform)).toMatch(/valid|Platform/);
    expect(values).not.toHaveBeenCalled();
  });
});

describe("sendPush", () => {
  it("sends Apple tokens to Apple in their own environment, and Expo tokens to Expo", async () => {
    const fetchMock = vi.fn(async () => Response.json({ data: [{ status: "ok" }] }));
    vi.stubGlobal("fetch", fetchMock);
    selectRows.mockReturnValueOnce([{ token: APPLE_TOKEN, platform: "apns-sandbox" }]);
    sendApns.mockResolvedValueOnce({ accepted: new Set([APPLE_TOKEN]), gone: [] });

    const { sendPush } = await import("@/lib/push");
    const accepted = await sendPush([
      { to: APPLE_TOKEN, title: "T", body: "B", data: { url: "/" } },
      { to: EXPO_TOKEN, title: "T", body: "B" },
    ]);

    expect(sendApns).toHaveBeenCalledWith([
      { token: APPLE_TOKEN, environment: "sandbox", title: "T", body: "B", data: { url: "/" } },
    ]);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const [, init] = fetchMock.mock.calls[0] as unknown as [string, RequestInit];
    expect(JSON.parse(String(init.body))).toEqual([
      { to: EXPO_TOKEN, title: "T", body: "B", sound: "default" },
    ]);
    expect([...accepted].sort()).toEqual([APPLE_TOKEN, EXPO_TOKEN].sort());
    vi.unstubAllGlobals();
  });

  it("removes Apple tokens Apple says are gone", async () => {
    sendApns.mockResolvedValueOnce({ accepted: new Set(), gone: [APPLE_TOKEN] });
    const { sendPush } = await import("@/lib/push");
    await sendPush([{ to: APPLE_TOKEN, title: "T", body: "B" }]);
    expect(deleteWhere).toHaveBeenCalledTimes(1);
  });
});

describe("signingToken", () => {
  it("makes an ES256 token Apple can check with the key", async () => {
    const { privateKey, publicKey } = generateKeyPairSync("ec", { namedCurve: "P-256" });
    const key = privateKey.export({ type: "pkcs8", format: "pem" }).toString();
    const { signingToken } = await import("@/lib/apns");
    const jwt = signingToken({ keyId: "KEY1234567", teamId: "TEAM123456", key, topic: "me.revlog.app" }, 1_000_000);

    const [header, claims, signature] = jwt.split(".");
    expect(JSON.parse(Buffer.from(header, "base64url").toString())).toEqual({ alg: "ES256", kid: "KEY1234567" });
    expect(JSON.parse(Buffer.from(claims, "base64url").toString())).toEqual({ iss: "TEAM123456", iat: 1000 });
    expect(
      verify(
        "sha256",
        Buffer.from(`${header}.${claims}`),
        { key: publicKey, dsaEncoding: "ieee-p1363" },
        Buffer.from(signature, "base64url"),
      ),
    ).toBe(true);
  });
});
