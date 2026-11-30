import type { NextRequest } from "next/server";
import type { Tokens } from "@/lib/api-types";
import { fail, ok, readBody } from "@/lib/api";
import { googleStartUrl, PROVIDER_FAILED, signInWithGoogleCode } from "@/lib/provider-sign-in";

// 404 tells the app this server has no iOS Google client, so it uses /auth/oauth.
export function GET(request: NextRequest) {
  const params = request.nextUrl.searchParams;
  const start = googleStartUrl(params.get("codeChallenge") ?? "", params.get("nonce") ?? "");
  if (!start) return fail("That sign-in option isn't available.", 404);
  return ok(start);
}

export async function POST(request: Request) {
  const body = await readBody(request);
  const tokens = await signInWithGoogleCode(
    String(body.code ?? ""),
    String(body.codeVerifier ?? ""),
    String(body.nonce ?? ""),
  );
  if (!tokens) return fail(PROVIDER_FAILED, 401);
  return ok<Tokens>(tokens);
}
