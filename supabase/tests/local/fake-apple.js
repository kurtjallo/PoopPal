// Stands in for Apple's login and notification servers, and for the keys of Google's login. Runs in a container that only the local test stack can reach.
// It checks each signature with the test key, as Apple would with yours.
const read = (name) => Deno.readTextFileSync(new URL(name, import.meta.url));
const bytes = (text) => Uint8Array.from(atob(text), (char) => char.charCodeAt(0));
const encode = (data) => btoa(String.fromCharCode(...data)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const decode = (text) => bytes(text.replaceAll('-', '+').replaceAll('_', '/'));
const text = (value) => new TextEncoder().encode(value);
const json = (part) => JSON.parse(new TextDecoder().decode(decode(part)));

const ec = { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' };
const appKey = await crypto.subtle.importKey('spki', bytes(read('app-key.pub').replace(/-----[A-Z ]+-----|\s/g, '')), ec, false, ['verify']);
const rsa = { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256', modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]) };
const appleKey = await crypto.subtle.generateKey(rsa, true, ['sign', 'verify']);

const google = 'https://accounts.google.com';

let calls = [];
let appleWorks = true;
let pushAnswer = 200;

async function login({ provider, sub, email, name, nonce, audience }) {
	const now = Math.floor(Date.now() / 1000);
	const claims = { iss: 'https://appleid.apple.com', aud: audience, sub, email, email_verified: 'true', nonce, iat: now, exp: now + 600 };
	if (provider !== 'google') return { idToken: await idToken(claims) };
	// Google names its own client, and ties the ID token to an access token.
	const accessToken = crypto.randomUUID();
	const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', text(accessToken)));
	Object.assign(claims, {
		iss: google, aud: Deno.env.get('GOOGLE_CLIENT_ID'), azp: Deno.env.get('GOOGLE_CLIENT_ID'), email_verified: true,
		name, picture: `https://example.test/${sub}.jpg`, at_hash: encode(hash.slice(0, 16)),
	});
	return { idToken: await idToken(claims), accessToken };
}

async function idToken(claims) {
	const unsigned = `${encode(text(JSON.stringify({ alg: 'RS256', kid: 'fake' })))}.${encode(text(JSON.stringify(claims)))}`;
	return `${unsigned}.${encode(new Uint8Array(await crypto.subtle.sign(rsa, appleKey.privateKey, text(unsigned))))}`;
}

async function signedClaims(token) {
	const [header, claims, signature] = token.split('.');
	const ok = await crypto.subtle.verify(ec, appKey, decode(signature), text(`${header}.${claims}`));
	return ok ? { ...json(header), ...json(claims) } : null;
}

async function signIn(request, issuer, path) {
	if (path === '/.well-known/openid-configuration') {
		return Response.json({
			issuer, authorization_endpoint: `${issuer}/auth/authorize`, token_endpoint: `${issuer}/auth/token`,
			jwks_uri: `${issuer}/auth/keys`, id_token_signing_alg_values_supported: ['RS256'],
		});
	}
	if (path === '/auth/keys') {
		const { kty, n, e } = await crypto.subtle.exportKey('jwk', appleKey.publicKey);
		return Response.json({ keys: [{ kty, n, e, alg: 'RS256', use: 'sig', kid: 'fake' }] });
	}
	const form = Object.fromEntries(new URLSearchParams(await request.text()));
	const claims = await signedClaims(form.client_secret);
	calls.push({ host: 'appleid.apple.com', path, form: { ...form, client_secret: undefined }, claims });
	if (!appleWorks) return Response.json({ error: 'server_error' }, { status: 500 });
	if (!claims || claims.sub !== form.client_id) return Response.json({ error: 'invalid_client' }, { status: 400 });
	if (path === '/auth/token') return Response.json({ access_token: 'access', refresh_token: `refresh-for-${form.code}` });
	return new Response(null);
}

async function push(request, host, path) {
	const claims = await signedClaims(request.headers.get('authorization').replace('bearer ', ''));
	calls.push({ host, path, topic: request.headers.get('apns-topic'), body: await request.json(), claims });
	if (!claims) return Response.json({ reason: 'InvalidProviderToken' }, { status: 403 });
	if (pushAnswer === 200) return new Response(null);
	return Response.json({ reason: pushAnswer === 410 ? 'Unregistered' : 'ServiceUnavailable' }, { status: pushAnswer });
}

Deno.serve({ port: 443, cert: read('server.crt'), key: read('server.key') }, (request) => {
	const { hostname, pathname } = new URL(request.url);
	return ['appleid.apple.com', 'accounts.google.com'].includes(hostname) ? signIn(request, `https://${hostname}`, pathname) : push(request, hostname, pathname);
});

// The tests steer Apple from here.
Deno.serve({ port: 8080 }, async (request) => {
	const body = request.method === 'POST' ? await request.json() : {};
	switch (new URL(request.url).pathname) {
		case '/login':
			return Response.json(await login(body));
		case '/behave':
			({ appleWorks = true, pushAnswer = 200 } = body);
			calls = [];
			return new Response(null);
		case '/calls':
			return Response.json(calls);
		default:
			return new Response('ready');
	}
});
