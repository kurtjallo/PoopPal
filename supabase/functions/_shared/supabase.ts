import { env } from "./env.ts";

function request(path: string, init: RequestInit & { headers?: Record<string, string> } = {}): Promise<Response> {
	const secretKey = JSON.parse(env("SUPABASE_SECRET_KEYS")).default;
	return fetch(env("SUPABASE_URL") + path, { signal: AbortSignal.timeout(10_000), ...init, headers: { apikey: secretKey, ...init.headers } });
}

/** Asks Supabase who sent this request, or returns null if the login is not valid. */
export async function callerId(incoming: Request): Promise<string | null> {
	const authorization = incoming.headers.get("Authorization");
	if (!authorization) return null;
	const response = await request("/auth/v1/user", { headers: { Authorization: authorization } });
	if (response.ok) return (await response.json()).id ?? null;
	await response.body?.cancel();
	if (response.status >= 500) throw new Error(`login check failed with status ${response.status}`);
	return null;
}

/** Returns true if the user is gone, including when an earlier try already deleted them. */
export async function deleteUser(id: string): Promise<boolean> {
	const response = await request(`/auth/v1/admin/users/${id}`, { method: "DELETE" });
	await response.body?.cancel();
	return response.ok || response.status === 404;
}

export async function callDatabase(name: string, args: Record<string, unknown>): Promise<Response> {
	const response = await request(`/rest/v1/rpc/${name}`, {
		method: "POST",
		headers: { "Content-Type": "application/json" },
		body: JSON.stringify(args),
	});
	if (!response.ok) {
		await response.body?.cancel();
		throw new Error(`${name} failed with status ${response.status}`);
	}
	return response;
}
