// Stands in for Apple's login and notification servers, for the keys of Google's login, and for Cloudflare's check for robots. Runs in a container that only the local test stack can reach.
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
const [appleKey, wrongKey] = [await crypto.subtle.generateKey(rsa, true, ['sign', 'verify']), await crypto.subtle.generateKey(rsa, true, ['sign', 'verify'])];

const google = 'https://accounts.google.com';
const googleClient = Deno.env.get('GOOGLE_CLIENT_ID');

let calls = [];
let appleWorks = true;
let pushAnswer = 200;

/** What Apple or Google signs. An attack changes the audience, the issuer, the key, or the age in seconds. */
async function login({ provider, sub, email, name, nonce, audience, issuer, otherKey = false, age = 0 }) {
	const now = Math.floor(Date.now() / 1000) - age;
	const claims = { iss: 'https://appleid.apple.com', aud: audience, sub, email, email_verified: 'true', nonce, iat: now, exp: now + 600 };
	if (provider !== 'google') return { idToken: await idToken(claims) };
	// Google names its own client, and ties the ID token to an access token.
	const accessToken = crypto.randomUUID();
	const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', text(accessToken)));
	Object.assign(claims, {
		iss: issuer ?? google, aud: audience ?? googleClient, azp: audience ?? googleClient, email_verified: true,
		name, picture: `https://example.test/${sub}.jpg`, at_hash: encode(hash.slice(0, 16)),
	});
	return { idToken: await idToken(claims, otherKey ? wrongKey : appleKey), accessToken };
}

async function idToken(claims, key = appleKey) {
	const unsigned = `${encode(text(JSON.stringify({ alg: 'RS256', kid: 'fake' })))}.${encode(text(JSON.stringify(claims)))}`;
	return `${unsigned}.${encode(new Uint8Array(await crypto.subtle.sign(rsa, key.privateKey, text(unsigned))))}`;
}

// Google's website and its token server, with the rules that Google writes down for iPhone apps.
const googleCodes = new Map();
const callback = `${googleClient.split('.').reverse().join('.')}:/oauth2redirect`;

/** The person signs in on the page, and Google sends them back to the app. */
function googlePage({ page, ...person }) {
	const { origin, pathname, searchParams } = new URL(page);
	const asked = Object.fromEntries(searchParams);
	const isRight = origin + pathname === `${google}/o/oauth2/v2/auth` && asked.client_id === googleClient && asked.redirect_uri === callback
		&& asked.response_type === 'code' && asked.scope === 'openid email profile' && asked.code_challenge_method === 'S256' && asked.state && asked.nonce;
	if (!isRight) return new Response('Google does not accept this page', { status: 400 });
	const code = `4/${crypto.randomUUID()}+`;
	googleCodes.set(code, { ...person, nonce: asked.nonce, challenge: asked.code_challenge });
	return new Response(`${callback}?${new URLSearchParams({ state: asked.state, code })}`);
}

/** A code works once, and only with the secret behind the hash that the page got. */
async function googleTokens(form) {
	const person = googleCodes.get(form.get('code'));
	googleCodes.delete(form.get('code'));
	const challenge = encode(new Uint8Array(await crypto.subtle.digest('SHA-256', text(form.get('code_verifier') ?? ''))));
	const isRight = person?.challenge === challenge && form.get('client_id') === googleClient
		&& form.get('redirect_uri') === callback && form.get('grant_type') === 'authorization_code' && !form.has('client_secret');
	if (!isRight) return Response.json({ error: 'invalid_grant' }, { status: 400 });
	const { idToken, accessToken } = await login({ ...person, provider: 'google' });
	return Response.json({ id_token: idToken, access_token: accessToken, expires_in: 3599, token_type: 'Bearer', scope: 'openid' });
}

// Cloudflare's check for robots, with the rules that it writes down: a token works once, and only with the secret.
const robotTokens = new Set();

function newRobotToken() {
	const token = crypto.randomUUID();
	robotTokens.add(token);
	return new Response(token);
}

async function verifyRobotToken(form) {
	const token = form.get('response');
	if (token === 'cloudflare-is-down') return new Response('error', { status: 500 });
	if (form.get('secret') !== Deno.env.get('TURNSTILE_SECRET')) return Response.json({ success: false, 'error-codes': ['invalid-input-secret'] });
	const success = robotTokens.delete(token);
	return Response.json({ success, 'error-codes': success ? [] : ['timeout-or-duplicate'] });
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

Deno.serve({ port: 443, cert: read('server.crt'), key: read('server.key') }, async (request) => {
	const { hostname, pathname } = new URL(request.url);
	if (hostname === 'challenges.cloudflare.com') {
		if (pathname !== '/turnstile/v0/siteverify') return new Response(null, { status: 404 });
		return verifyRobotToken(new URLSearchParams(await request.text()));
	}
	return ['appleid.apple.com', 'accounts.google.com'].includes(hostname) ? signIn(request, `https://${hostname}`, pathname) : push(request, hostname, pathname);
});

// The tests steer Apple from here.
Deno.serve({ port: 8080 }, async (request) => {
	const { pathname } = new URL(request.url);
	if (pathname === '/google/token') return googleTokens(new URLSearchParams(await request.text()));
	const body = request.method === 'POST' ? await request.json() : {};
	switch (pathname) {
		case '/login':
			return Response.json(await login(body));
		case '/robot-token':
			return newRobotToken();
		case '/google/page':
			return googlePage(body);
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
