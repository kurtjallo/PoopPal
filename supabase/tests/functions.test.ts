// Runs both edge functions against a real Postgres engine and fake Supabase, Apple, and APNs servers.
// Run: deno test -A supabase/tests
import { hoursAgo, openDatabase, poop } from "./db.mjs";
import deleteAccount from "../functions/delete-account/index.ts";
import notifyFriends from "../functions/notify-friends/index.ts";

const { db, as } = await openDatabase();
const ALEX = "00000000-0000-4000-8000-000000000001";
const BO = "00000000-0000-4000-8000-000000000002";
const phone = (n: number) => String(n).padStart(64, "a");

function equal(actual: unknown, expected: unknown) {
	const [a, b] = [JSON.stringify(actual), JSON.stringify(expected)];
	if (a !== b) throw new Error(`expected ${b}, got ${a}`);
}

const keys = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", keys.privateKey));
const p8 = `-----BEGIN PRIVATE KEY-----\n${btoa(String.fromCharCode(...der)).replace(/.{64}/g, "$&\n")}\n-----END PRIVATE KEY-----\n`;
const settings = {
	SUPABASE_URL: "https://project.supabase.co",
	SUPABASE_SECRET_KEYS: '{"default":"sb_secret_test"}',
	APPLE_TEAM_ID: "TEAM123456",
	APPLE_BUNDLE_ID: "com.example.app",
	APPLE_SIGN_IN_KEY_ID: "SIGNIN1234",
	APPLE_SIGN_IN_KEY: p8,
	APNS_KEY_ID: "APNS123456",
	APNS_KEY: p8,
};
for (const [name, value] of Object.entries(settings)) Deno.env.set(name, value);

async function readToken(token: string) {
	const [header, claims, signature] = token.split(".");
	const bytes = (text: string) =>
		Uint8Array.from(atob(text.replaceAll("-", "+").replaceAll("_", "/")), (char) => char.charCodeAt(0));
	const signed = new TextEncoder().encode(`${header}.${claims}`);
	const valid = await crypto.subtle.verify({ name: "ECDSA", hash: "SHA-256" }, keys.publicKey, bytes(signature), signed);
	if (!valid) throw new Error("bad signature");
	const json = (text: string) => JSON.parse(new TextDecoder().decode(bytes(text)));
	return { ...json(header), ...json(claims) };
}

type Server = (request: Request) => Response | Promise<Response>;
const supabase: Server = async (request) => {
	equal(request.headers.get("apikey"), "sb_secret_test");
	const path = new URL(request.url).pathname;
	if (path === "/auth/v1/user") {
		const id = request.headers.get("Authorization")?.replace("Bearer ", "");
		const { rows } = await db.query("select id from auth.users where id::text = $1", [id]);
		return rows.length ? Response.json(rows[0]) : Response.json({ code: "bad_jwt" }, { status: 403 });
	}
	if (path.startsWith("/auth/v1/admin/users/") && request.method === "DELETE") {
		await db.query("delete from auth.users where id = $1", [path.split("/").pop()]);
		return Response.json({});
	}
	const args = await request.json();
	if (path === "/rest/v1/rpc/claim_pushes") {
		return Response.json(await as(null, "select * from claim_pushes(sender => $1)", "service_role", [args.sender]));
	}
	if (path === "/rest/v1/rpc/drop_push_tokens") {
		await as(null, "select drop_push_tokens(dead => $1)", "service_role", [args.dead]);
		return new Response(null, { status: 204 });
	}
	throw new Error(`unexpected request to ${path}`);
};

/** Runs one test with a fresh database, fake servers, and a record of the logs and Apple requests. */
function test(name: string, run: (world: {
	servers: Record<string, Server>;
	calls: Request[];
	logs: string[];
}) => Promise<void>) {
	Deno.test(name, async () => {
		await db.exec(`delete from auth.users; insert into auth.users values ('${ALEX}'), ('${BO}')`);
		await as(ALEX, `insert into profiles values ('${ALEX}', 'Alex', 'UTC')`);
		await as(BO, `insert into profiles values ('${BO}', 'Bo', 'UTC')`);
		const [{ code }] = await as(ALEX, "select create_invite() code");
		await as(BO, `select accept_invite('${code}')`);

		const world = {
			servers: { "project.supabase.co": supabase } as Record<string, Server>,
			calls: [] as Request[],
			logs: [] as string[],
		};
		const real = { fetch: globalThis.fetch, error: console.error };
		console.error = (...parts) => world.logs.push(parts.join(" "));
		globalThis.fetch = async (input, init) => {
			const request = new Request(input, init);
			const host = new URL(request.url).host;
			if (host !== "project.supabase.co") world.calls.push(request.clone());
			const server = world.servers[host];
			if (!server) throw new Error("no connection");
			return await server(request);
		};
		try {
			await run(world);
		} finally {
			globalThis.fetch = real.fetch;
			console.error = real.error;
		}
	});
}

const call = (fn: typeof deleteAccount, user: string | null, body?: string) =>
	fn.fetch(new Request("https://project.supabase.co/functions/v1/x", {
		method: "POST",
		headers: user ? { Authorization: `Bearer ${user}` } : {},
		body,
	}));
const accounts = async () => (await db.query("select id from auth.users order by id")).rows.map((row) => (row as { id: string }).id);
const withCode = JSON.stringify({ apple_authorization_code: "code-1" });
const form = async (request: Request) => Object.fromEntries(new URLSearchParams(await request.text()));

// delete-account

test("delete-account revokes Apple's token, then deletes the user", async ({ servers, calls }) => {
	servers["appleid.apple.com"] = (request) =>
		request.url.endsWith("/auth/token")
			? Response.json({ access_token: "access-1", refresh_token: "refresh-1" })
			: new Response(null);
	const response = await call(deleteAccount, ALEX, withCode);
	equal([response.status, await response.json()], [200, { apple_revoked: true }]);
	equal(await accounts(), [BO]);

	equal(calls.map((request) => new URL(request.url).pathname), ["/auth/token", "/auth/revoke"]);
	const [exchange, revoke] = await Promise.all(calls.map(form));
	equal([exchange.grant_type, exchange.code, exchange.client_id], ["authorization_code", "code-1", "com.example.app"]);
	equal([revoke.token, revoke.token_type_hint], ["refresh-1", "refresh_token"]);
	const secret = await readToken(revoke.client_secret);
	equal(
		[secret.alg, secret.kid, secret.iss, secret.sub, secret.aud],
		["ES256", "SIGNIN1234", "TEAM123456", "com.example.app", "https://appleid.apple.com"],
	);
});

test("delete-account works without a code", async ({ calls }) => {
	for (const [user, body] of [[ALEX, undefined], [BO, "not json"]] as const) {
		const response = await call(deleteAccount, user, body);
		equal([response.status, await response.json()], [200, { apple_revoked: false }]);
	}
	equal([await accounts(), calls.length], [[], 0]);
});

test("delete-account still deletes when Apple rejects the code", async ({ servers, logs }) => {
	servers["appleid.apple.com"] = () => Response.json({ error: "invalid_grant" }, { status: 400 });
	const response = await call(deleteAccount, ALEX, withCode);
	equal([response.status, await response.json(), await accounts()], [200, { apple_revoked: false }, [BO]]);
	equal(logs, ["Apple login not revoked: Apple /auth/token failed with status 400"]);
});

test("delete-account does not claim success when Apple sends no token", async ({ servers }) => {
	servers["appleid.apple.com"] = () => Response.json({});
	const response = await call(deleteAccount, ALEX, withCode);
	equal([await response.json(), await accounts()], [{ apple_revoked: false }, [BO]]);
});

test("delete-account keeps Apple's tokens and keys out of the logs, also when Apple answers with nonsense", async ({ servers, logs }) => {
	servers["appleid.apple.com"] = () => new Response("refresh-1");
	equal((await call(deleteAccount, ALEX, withCode)).status, 200);
	Deno.env.set("APPLE_SIGN_IN_KEY", "key-1");
	try {
		equal((await call(deleteAccount, BO, withCode)).status, 200);
	} finally {
		Deno.env.set("APPLE_SIGN_IN_KEY", p8);
	}
	equal([await accounts(), logs.length], [[], 2]);
	for (const secret of ["refresh-1", "key-1", "code-1"]) equal(logs.filter((line) => line.includes(secret)), []);
});

test("delete-account can run twice at the same time, and again later", async ({ servers }) => {
	const waiting: (() => void)[] = [];
	servers["project.supabase.co"] = async (request) => {
		if (request.method !== "DELETE") return supabase(request);
		// Both calls checked the login before either one deletes. The second deletion then finds nobody.
		const isFirst = waiting.length === 0;
		await new Promise<void>((done) => waiting.push(done) === 2 && waiting.forEach((go) => go()));
		return isFirst ? supabase(request) : Response.json({ code: "user_not_found" }, { status: 404 });
	};
	const answers = await Promise.all([call(deleteAccount, ALEX), call(deleteAccount, ALEX)]);
	equal([answers.map((answer) => answer.status), await accounts()], [[200, 200], [BO]]);
	equal((await call(deleteAccount, ALEX)).status, 401);
});

test("delete-account still deletes when Apple is down or its key is missing", async () => {
	equal((await call(deleteAccount, ALEX, withCode)).status, 200);
	Deno.env.delete("APPLE_SIGN_IN_KEY");
	try {
		equal((await call(deleteAccount, BO, withCode)).status, 200);
	} finally {
		Deno.env.set("APPLE_SIGN_IN_KEY", p8);
	}
	equal(await accounts(), []);
});

test("delete-account refuses a missing or wrong login", async ({ calls }) => {
	equal((await call(deleteAccount, null, withCode)).status, 401);
	equal((await call(deleteAccount, "wrong", withCode)).status, 401);
	equal([await accounts(), calls.length], [[ALEX, BO], 0]);
});

test("delete-account reports a failed deletion", async ({ servers }) => {
	servers["project.supabase.co"] = (request) =>
		request.method === "DELETE" ? new Response(null, { status: 500 }) : supabase(request);
	const response = await call(deleteAccount, ALEX);
	equal([response.status, await response.json()], [502, { error: "delete_failed" }]);
});

// notify-friends

const entry = "10000000-0000-4000-8000-000000000001";
const register = (n: number, sandbox = false) => as(BO, `select register_push_token('${phone(n)}', ${sandbox})`);
const tokens = async () => (await db.query("select token from push_tokens order by 1")).rows.map((row) => (row as { token: string }).token);

test("notify-friends sends a private message once", async ({ servers, calls, logs }) => {
	servers["api.push.apple.com"] = servers["api.sandbox.push.apple.com"] = () => new Response(null);
	await register(1);
	await register(2, true);
	await as(ALEX, poop(entry, hoursAgo(0)));
	const response = await call(notifyFriends, ALEX);
	equal([response.status, await response.text()], [204, ""]);
	equal(calls.map((request) => request.url).sort(), [
		`https://api.push.apple.com/3/device/${phone(1)}`,
		`https://api.sandbox.push.apple.com/3/device/${phone(2)}`,
	]);
	for (const request of calls) {
		equal(await request.json(), { aps: { alert: { body: "You have an update from Alex" }, sound: "default" } });
		equal([request.headers.get("apns-topic"), request.headers.get("apns-push-type")], ["com.example.app", "alert"]);
		const token = await readToken(request.headers.get("authorization")!.replace("bearer ", ""));
		equal([token.alg, token.kid, token.iss], ["ES256", "APNS123456", "TEAM123456"]);
	}

	await db.exec("delete from private.last_pushes");
	await as(ALEX, poop(entry, hoursAgo(0), { shape: 6 }));
	equal((await call(notifyFriends, ALEX)).status, 204);
	equal([calls.length, logs], [2, []]);
});

test("notify-friends drops dead tokens and keeps the others", async ({ servers, logs }) => {
	const answers: Record<string, [number, string]> = {
		[phone(1)]: [410, "Unregistered"],
		[phone(2)]: [400, "BadDeviceToken"],
		[phone(3)]: [400, "DeviceTokenNotForTopic"],
		[phone(4)]: [503, "ServiceUnavailable"],
	};
	servers["api.push.apple.com"] = (request) => {
		const [status, reason] = answers[request.url.split("/").pop()!];
		return Response.json({ reason }, { status });
	};
	for (const n of [1, 2, 3, 4]) await register(n);
	await as(ALEX, poop(entry, hoursAgo(0)));
	equal((await call(notifyFriends, ALEX)).status, 204);
	equal(await tokens(), [phone(3), phone(4)]);
	equal(logs.sort(), ["APNs refused a push: 400 DeviceTokenNotForTopic", "APNs refused a push: 503 ServiceUnavailable"]);
});

test("a failed push leaves the saved log and the token alone", async ({ logs }) => {
	await register(1);
	await as(ALEX, poop(entry, hoursAgo(0)));
	equal((await call(notifyFriends, ALEX)).status, 204);
	equal([(await as(ALEX, "select id from entries")).length, await tokens()], [1, [phone(1)]]);
	equal(logs, ["APNs did not answer for 1 pushes"]);
});

test("notify-friends stays quiet when the project has no Apple keys", async ({ logs, calls }) => {
	await as(ALEX, poop(entry, hoursAgo(0)));
	Deno.env.delete("APNS_KEY");
	try {
		equal((await call(notifyFriends, ALEX)).status, 204);
	} finally {
		Deno.env.set("APNS_KEY", p8);
	}
	equal([logs, calls.length], [[], 0]);
});

test("notify-friends refuses a wrong login", async ({ calls }) => {
	await register(1);
	await as(ALEX, poop(entry, hoursAgo(0)));
	equal((await call(notifyFriends, "wrong")).status, 401);
	equal((await call(notifyFriends, BO)).status, 204);
	equal(calls.length, 0);
});

test("the web app may call both functions, and it can read the answer", async ({ calls }) => {
	for (const [name, { fetch }] of Object.entries({ "delete-account": deleteAccount, "notify-friends": notifyFriends })) {
		const address = `https://project.supabase.co/functions/v1/${name}`;
		const question = await fetch(new Request(address, { method: "OPTIONS", headers: {
			Origin: "https://app.example", "Access-Control-Request-Method": "POST",
			"Access-Control-Request-Headers": "authorization,apikey,content-type,x-client-info",
		} }));
		equal([question.status, question.headers.get("Access-Control-Allow-Origin")], [204, "*"]);
		const allowed = question.headers.get("Access-Control-Allow-Headers") ?? "";
		for (const header of ["authorization", "apikey", "content-type", "x-client-info"]) equal(allowed.includes(header), true);
		// The login is in a header and never in a cookie, so another site cannot use the login of a visitor.
		equal(question.headers.get("Access-Control-Allow-Credentials"), null);
		equal(calls.length, 0);

		const refused = await fetch(new Request(address, { method: "POST" }));
		equal([refused.status, refused.headers.get("Access-Control-Allow-Origin")], [401, "*"]);
	}
});
