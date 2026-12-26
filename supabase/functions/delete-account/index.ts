import { env } from "../_shared/env.ts";
import { nowInSeconds, signAppleToken } from "../_shared/jwt.ts";
import { callerId, deleteUser } from "../_shared/supabase.ts";
import { forWeb } from "../_shared/web.ts";

async function callApple(path: string, fields: Record<string, string>): Promise<Response> {
	const clientId = env("APPLE_BUNDLE_ID");
	const issuedAt = nowInSeconds();
	const secret = await signAppleToken(env("APPLE_SIGN_IN_KEY"), env("APPLE_SIGN_IN_KEY_ID"), {
		iss: env("APPLE_TEAM_ID"),
		iat: issuedAt,
		exp: issuedAt + 300,
		aud: "https://appleid.apple.com",
		sub: clientId,
	});
	const response = await fetch(`https://appleid.apple.com${path}`, {
		method: "POST",
		body: new URLSearchParams({ client_id: clientId, client_secret: secret, ...fields }),
		signal: AbortSignal.timeout(5000),
	});
	if (!response.ok) {
		await response.body?.cancel();
		throw new Error(`Apple ${path} failed with status ${response.status}`);
	}
	return response;
}

/** Apple revokes tokens, not codes, so the code is exchanged first. See Apple TN3194. */
async function revokeAppleLogin(code: string): Promise<void> {
	const answer = await callApple("/auth/token", { grant_type: "authorization_code", code });
	// The error of a failed read quotes the answer, so a token could get into the logs.
	const tokens = await answer.json().catch(() => null);
	const type = tokens?.refresh_token ? "refresh_token" : "access_token";
	if (!tokens?.[type]) throw new Error("Apple sent no token to revoke");
	const response = await callApple("/auth/revoke", { token: tokens[type], token_type_hint: type });
	await response.body?.cancel();
}

async function handle(request: Request): Promise<Response> {
	if (request.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405 });
	const user = await callerId(request);
	if (!user) return Response.json({ error: "not_signed_in" }, { status: 401 });

	const body = await request.json().catch(() => null);
	const code = body?.apple_authorization_code;
	let appleRevoked = false;
	if (typeof code === "string" && code) {
		try {
			await revokeAppleLogin(code);
			appleRevoked = true;
		} catch (error) {
			console.error("Apple login not revoked:", (error as Error).message);
		}
	}

	if (!await deleteUser(user)) return Response.json({ error: "delete_failed" }, { status: 502 });
	return Response.json({ apple_revoked: appleRevoked });
}

export default { fetch: forWeb(handle) };
