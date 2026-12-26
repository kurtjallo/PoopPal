import { env } from "../_shared/env.ts";
import { nowInSeconds, signAppleToken } from "../_shared/jwt.ts";
import { callDatabase, callerId } from "../_shared/supabase.ts";
import { forWeb } from "../_shared/web.ts";

type Push = { token: string; sandbox: boolean; sender_name: string };

// APNs rejects a token older than one hour, and also a new token more often than every 20 minutes.
let cached: { token: string; issuedAt: number } | undefined;
async function apnsToken(): Promise<string> {
	const issuedAt = nowInSeconds();
	if (!cached || issuedAt - cached.issuedAt > 40 * 60) {
		const claims = { iss: env("APPLE_TEAM_ID"), iat: issuedAt };
		cached = { token: await signAppleToken(env("APNS_KEY"), env("APNS_KEY_ID"), claims), issuedAt };
	}
	return cached.token;
}

/** Returns true if APNs says that the phone's token no longer works. */
async function send(push: Push, authorization: string, topic: string): Promise<boolean> {
	const host = push.sandbox ? "api.sandbox.push.apple.com" : "api.push.apple.com";
	const response = await fetch(`https://${host}/3/device/${push.token}`, {
		method: "POST",
		headers: {
			authorization,
			"apns-topic": topic,
			"apns-push-type": "alert",
			"apns-expiration": String(nowInSeconds() + 3600),
		},
		body: JSON.stringify({
			aps: { alert: { body: `You have an update from ${push.sender_name}` }, sound: "default" },
		}),
		signal: AbortSignal.timeout(10_000),
	});
	if (response.ok) {
		await response.body?.cancel();
		return false;
	}
	const { reason } = await response.json().catch(() => ({ reason: "unknown" }));
	const dead = response.status === 410 || reason === "BadDeviceToken";
	if (!dead) console.error("APNs refused a push:", response.status, reason);
	return dead;
}

async function handle(request: Request): Promise<Response> {
	if (request.method !== "POST") return Response.json({ error: "method_not_allowed" }, { status: 405 });
	const user = await callerId(request);
	if (!user) return Response.json({ error: "not_signed_in" }, { status: 401 });

	// Without an Apple account there is no iPhone app, so there is nobody to tell.
	if (!Deno.env.get("APNS_KEY")) return new Response(null, { status: 204 });

	// Read the settings first, so a missing key does not use up the only chance to send.
	const authorization = `bearer ${await apnsToken()}`;
	const topic = env("APPLE_BUNDLE_ID");
	const pushes: Push[] = await (await callDatabase("claim_pushes", { sender: user })).json();

	const results = await Promise.allSettled(pushes.map((push) => send(push, authorization, topic)));
	const dead = pushes.filter((_, index) => {
		const result = results[index];
		return result.status === "fulfilled" && result.value;
	}).map((push) => push.token);
	const failed = results.filter((result) => result.status === "rejected").length;
	if (failed) console.error("APNs did not answer for", failed, "pushes");
	if (dead.length) await (await callDatabase("drop_push_tokens", { dead })).body?.cancel();

	// The caller must not learn who has notifications on, so the answer is always empty.
	return new Response(null, { status: 204 });
}

export default { fetch: forWeb(handle) };
