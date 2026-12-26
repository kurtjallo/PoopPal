// Attacks the login of a complete Supabase: stolen, forged, and old tokens, wrong codes, and robots.
// `local-stack.mjs` starts everything and runs this. Nothing here is fake except Google's keys and Cloudflare's answers.
const setting = (name) => Deno.env.get(`LOCAL_STACK_${name}`);
const [api, key, fake, control] = ['API', 'KEY', 'APPLE', 'CONTROL'].map(setting);

let failed = 0;
function ok(name, condition, detail = '') {
	console.log(`${condition ? 'PASS' : 'FAIL'} ${name}`, condition ? '' : JSON.stringify(detail));
	if (!condition) failed++;
}
const wait = (seconds) => new Promise((done) => setTimeout(done, seconds * 1000));

/** Everything that must never appear in a log. */
const secrets = new Set();

async function call(path, { method = 'POST', body, token } = {}) {
	const headers = { apikey: key, 'Content-Type': 'application/json' };
	if (token !== undefined) headers.Authorization = `Bearer ${token}`;
	const response = await fetch(api + path, { method, headers, body: body && JSON.stringify(body) });
	const text = await response.text();
	let answer;
	try {
		answer = JSON.parse(text);
	} catch { /* empty, or not JSON */ }
	return { status: response.status, text, answer };
}
async function ask(path, body = '') {
	const response = await fetch(control + path, { method: 'POST', body });
	const text = await response.text();
	if (!response.ok) throw new Error(`${path}: ${text}`);
	return text;
}
const sql = (query) => ask('/sql', query);

/** What Cloudflare gives a phone that passed the check for robots. It works once. */
const robotToken = async () => (await fetch(`${fake}/robot-token`, { method: 'POST', body: '{}' })).text();
/** Calls the login service as the app does. The attacks on the check itself bring their own token. */
const callWithCheck = async (path, body, token) =>
	call(`/auth/v1/${path}`, { body: { ...body, gotrue_meta_security: { captcha_token: token ?? await robotToken() } } });

// MARK: People

function keep(session) {
	for (const secret of [session?.access_token, session?.refresh_token]) if (secret) secrets.add(secret);
	return session;
}
const newPerson = (name) => {
	const sub = crypto.randomUUID();
	return { name: `${name} ${sub.slice(0, 8)}`, sub, email: `${sub}@example.test` };
};
async function hash(text) {
	const bytes = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text)));
	return [...bytes].map((byte) => byte.toString(16).padStart(2, '0')).join('');
}
/** Signs in with Google. `changes` makes the ID token wrong. */
async function google(person, changes = {}) {
	const nonce = crypto.randomUUID();
	const answer = await fetch(`${fake}/login`, {
		method: 'POST', body: JSON.stringify({ ...person, provider: 'google', nonce: await hash(nonce), ...changes }),
	});
	const { idToken, accessToken } = await answer.json();
	const body = { provider: 'google', id_token: idToken, access_token: accessToken, nonce: 'sent' in changes ? changes.sent : nonce };
	const result = await call('/auth/v1/token?grant_type=id_token', { body });
	keep(result.answer);
	return result;
}
async function newAccount(name) {
	const person = newPerson(name);
	const { answer } = await google(person);
	const token = answer.access_token;
	const id = answer.user.id;
	const entry = {
		id: crypto.randomUUID(), owner_id: id, kind: 'poop', occurred_at: new Date().toISOString(), local_day: '2026-12-25',
		shape: 4, size: 'medium', color: 'brown', symptoms: ['fever'],
	};
	const made = [
		await call('/rest/v1/profiles', { token, body: { id, display_name: person.name, time_zone: 'UTC' } }),
		await call('/rest/v1/entries', { token, body: entry }),
	];
	if (made.some(({ status }) => status !== 201)) throw new Error(`No account: ${made.map(({ text }) => text)}`);
	return { ...person, id, entry, token, refresh: answer.refresh_token };
}
const refresh = async (token) => {
	const result = await call('/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: token } });
	keep(result.answer);
	return result;
};
const signOut = (token) => call('/auth/v1/logout?scope=local', { token });

/** All rows about one person, in every table. */
const rowsOf = (id) => sql(`
	select md5(string_agg(rows::text, '' order by name)) from (
		select format('%I.%I', n.nspname, c.relname) as name,
			query_to_xml(format('select * from %I.%I t where strpos(t::text, %L) > 0 order by t::text', n.nspname, c.relname, '${id}'), true, false, '') as rows
		from pg_class c join pg_namespace n on n.oid = c.relnamespace
		where c.relkind = 'r' and n.nspname in ('public', 'private', 'auth')
	) t`);

// MARK: What an attacker tries

/** Reads and changes the rows of `victim`. Returns each answer. */
async function attackTables(victim, token) {
	const { id, entry } = victim;
	const send = (method, path, body) => call(`/rest/v1/${path}`, { method, body, token }).then((answer) => ({ what: `${method} ${path}`, ...answer }));
	return Promise.all([
		send('GET', 'entries?select=*'),
		send('GET', `entries?select=*&owner_id=eq.${id}`),
		send('GET', `profiles?select=*&id=eq.${id}`),
		send('GET', 'friend_links?select=*'),
		send('POST', 'rpc/friends_today', {}),
		send('PATCH', `profiles?id=eq.${id}`, { display_name: 'Changed' }),
		send('PATCH', `entries?owner_id=eq.${id}`, { color: 'black' }),
		send('DELETE', `entries?owner_id=eq.${id}`),
		send('POST', 'entries', { ...entry, id: crypto.randomUUID() }),
		send('POST', 'rpc/delete_entry', { entry_id: entry.id }),
	]);
}
const showsNothing = (victim, answers) =>
	answers.filter(({ text }) => [victim.name, victim.entry.id, victim.email].some((part) => text.includes(part)));

async function attackFunctions(token) {
	const answers = await Promise.all(['delete-account', 'notify-friends'].map((name) => call(`/functions/v1/${name}`, { token, body: {} })));
	return answers.map(({ status }) => status);
}

// MARK: Forged tokens

const encode = (data) => btoa(String.fromCharCode(...new Uint8Array(data))).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
const part = (value) => encode(new TextEncoder().encode(JSON.stringify(value)));
const read = (text) => JSON.parse(atob(text.replaceAll('-', '+').replaceAll('_', '/')));
const ec = { name: 'ECDSA', namedCurve: 'P-256', hash: 'SHA-256' };

async function sign(header, claims, signingKey) {
	const text = `${part(header)}.${part(claims)}`;
	return `${text}.${encode(await crypto.subtle.sign(signingKey.algorithm.name === 'HMAC' ? 'HMAC' : ec, signingKey, new TextEncoder().encode(text)))}`;
}

async function forgedTokens() {
	const [victim, attacker] = await Promise.all([newAccount('Alex'), newAccount('Bo')]);
	const [header, claims] = victim.token.split('.').slice(0, 2).map(read);
	ok('login tokens use a key pair, as in a new project', header.alg === 'ES256' && !!header.kid, header);
	ok('a login token works for 1 hour', claims.exp - claims.iat === 3600, claims.exp - claims.iat);

	const real = JSON.parse(await ask('/signing-key'))[0];
	const realKey = await crypto.subtle.importKey('jwk', { ...real, key_ops: ['sign'] }, ec, false, ['sign']);
	const { privateKey: otherKey } = await crypto.subtle.generateKey(ec, true, ['sign', 'verify']);
	const { d: _, key_ops: __, ...publicKey } = real;
	const hmac = (text) => crypto.subtle.importKey('raw', new TextEncoder().encode(text), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);

	// With the right key and the same claims it works. So each token below fails only because of its one change.
	const control = await sign(header, claims, realKey);
	secrets.add(control);
	const reads = await call('/rest/v1/entries?select=id', { method: 'GET', token: control });
	ok('control: the web API accepts a correct token', reads.status === 200 && reads.answer.length === 1, reads);
	const notify = await call('/functions/v1/notify-friends', { token: control });
	ok('control: a function accepts a correct token', notify.status === 204, notify);

	const [bosHeader, bosClaims, bosSignature] = attacker.token.split('.');
	const now = Math.floor(Date.now() / 1000);
	const tokens = {
		'no token': undefined,
		'a random text': 'not-a-token',
		'a token with a changed person': `${bosHeader}.${part({ ...read(bosClaims), sub: victim.id })}.${bosSignature}`,
		'a token without a signature (alg: none)': `${part({ ...header, alg: 'none' })}.${part(claims)}.`,
		'a token signed with another key': await sign(header, claims, otherKey),
		'a token signed with the public key as a secret': await sign({ ...header, alg: 'HS256' }, claims, await hmac(JSON.stringify(publicKey))),
		'an expired token': await sign(header, { ...claims, iat: now - 7200, exp: now - 3600 }, realKey),
	};
	const before = await rowsOf(victim.id);
	await Promise.all(Object.entries(tokens).map(async ([name, token]) => {
		const [answers, functions] = await Promise.all([attackTables(victim, token), attackFunctions(token)]);
		ok(`${name}: the web API refuses everything`, answers.every(({ status }) => status === 401),
			answers.map(({ what, status, text }) => [what, status, text.slice(0, 80)]));
		ok(`${name}: the web API shows nothing`, showsNothing(victim, answers).length === 0);
		ok(`${name}: both functions refuse it`, functions.join() === '401,401', functions);
	}));
	ok('forged tokens changed nothing', before.length === 32 && await rowsOf(victim.id) === before);
}

async function otherPerson() {
	const [victim, attacker] = await Promise.all([newAccount('Alex'), newAccount('Bo')]);
	const before = await rowsOf(victim.id);
	const answers = await attackTables(victim, attacker.token);
	ok("another person's token reads nothing", showsNothing(victim, answers).length === 0, showsNothing(victim, answers));
	const own = await call('/rest/v1/entries?select=owner_id', { method: 'GET', token: attacker.token });
	ok('that token works for its own rows', own.status === 200 && own.answer.length > 0 && own.answer.every((row) => row.owner_id === attacker.id), own);
	const insert = answers.find(({ what }) => what === 'POST entries');
	ok("another person's token cannot add a row", insert.status === 403, insert);
	// Both functions take the person from the token, and never from the request.
	const body = { user_id: victim.id, id: victim.id, sender: victim.id };
	const notify = await call('/functions/v1/notify-friends', { token: attacker.token, body });
	const remove = await call('/functions/v1/delete-account', { token: attacker.token, body });
	ok('the functions act only for the person of the token', notify.status === 204 && remove.status === 200
		&& await sql(`select count(*) from auth.users where id = '${attacker.id}'`) === '0', [notify, remove]);
	ok("another person's token changed nothing", before.length === 32 && await rowsOf(victim.id) === before);
}

// MARK: Tokens that ended

async function endedTokens() {
	const [person, gone] = await Promise.all([newAccount('Alex'), newAccount('Cy')]);

	await signOut(person.token);
	const after = await refresh(person.refresh);
	ok('a refresh token does not work after the sign-out', after.status === 400 && !after.answer.access_token, after);
	ok('both functions refuse a token after the sign-out', (await attackFunctions(person.token)).join() === '401,401');
	ok('the account still exists after that', await sql(`select count(*) from auth.users where id = '${person.id}'`) === '1');
	// The known limit, in docs/system-design.md. If this ever fails, the server got stricter, and the text must change.
	const read = await call('/rest/v1/entries?select=id', { method: 'GET', token: person.token });
	ok('limit: the web API accepts an access token until it expires, also after a sign-out', read.status === 200 && read.answer.length === 1, read);

	const deleted = await call('/functions/v1/delete-account', { token: gone.token, body: {} });
	ok('an account can be deleted', deleted.status === 200, deleted);
	const answers = await attackTables(gone, gone.token);
	ok('the token of a deleted account reads nothing', showsNothing(gone, answers).length === 0, showsNothing(gone, answers));
	const back = await call('/rest/v1/profiles', { token: gone.token, body: { id: gone.id, display_name: gone.name, time_zone: 'UTC' } });
	ok('the token of a deleted account cannot come back', back.status >= 400, back);
	ok('both functions refuse the token of a deleted account', (await attackFunctions(gone.token)).join() === '401,401');
	const renewed = await refresh(gone.refresh);
	ok('the refresh token of a deleted account does not work', renewed.status === 400, renewed);
	ok('nothing of the deleted account came back', await sql(`
		select (select count(*) from auth.users where id = '${gone.id}') + (select count(*) from public.profiles where id = '${gone.id}')
			+ (select count(*) from public.entries where owner_id = '${gone.id}')`) === '0');
}

/** The answer can get lost, and the phone can stay offline for days. */
async function lostAnswer() {
	const person = await newAccount('Alex');
	const next = (await refresh(person.refresh)).answer.refresh_token;
	await wait(11);
	const again = await refresh(person.refresh);
	ok('a phone that lost the answer gets the same new token later', again.status === 200 && again.answer.refresh_token === next, again);
}

async function usedRefreshTokens() {
	const person = await newAccount('Alex');
	const second = (await refresh(person.refresh)).answer.refresh_token;
	const again = await refresh(person.refresh);
	ok('a phone that lost the answer can renew again at once', again.status === 200, again);
	const third = await refresh(second);
	ok('a refresh token gives a new one', third.status === 200 && third.answer.refresh_token !== second, third);
	const last = (await refresh(third.answer.refresh_token)).answer.refresh_token;
	await wait(11);
	const stolen = await refresh(person.refresh);
	ok('a used refresh token does not work after 10 seconds', stolen.status === 400 && !stolen.answer.access_token, stolen);
	// The server also gives a token that it has just ended its 10 seconds.
	await wait(11);
	const own = await refresh(last);
	ok('using it ends the whole login, for the thief too', own.status === 400, own);
}

// MARK: Google and codes

async function wrongGoogleTokens() {
	const wrong = {
		'a wrong nonce': { sent: 'another' },
		'no nonce': { sent: undefined },
		'a wrong audience': { audience: 'another.apps.googleusercontent.com' },
		'a wrong issuer': { issuer: 'https://accounts.example.test' },
		'the signature of another key': { otherKey: true },
		'an old ID token': { age: 7200 },
	};
	await Promise.all(Object.entries(wrong).map(async ([name, changes]) => {
		const person = newPerson('Alex');
		const answer = await google(person, changes);
		const users = await sql(`select count(*) from auth.users where email = '${person.email}'`);
		ok(`Google login with ${name}: no login and no account`, answer.status >= 400 && answer.status < 500 && !answer.answer?.access_token && users === '0', [answer, users]);
	}));
}

/** Waits until this many emails came, and returns all of them, the oldest first. */
async function emailsTo(person, number) {
	for (let i = 0; i < 50; i++) {
		const emails = JSON.parse(await ask('/emails', person.email));
		if (emails.length >= number) return emails;
		await wait(0.2);
	}
	throw new Error('No email came');
}
async function code(person, number) {
	const found = (await emailsTo(person, number))[number - 1].match(/>(\d{10})</)[1];
	secrets.add(`"${found}"`);
	return found;
}
const verify = async (person, token, type = 'signup') => {
	const result = await call('/auth/v1/verify', { body: { email: person.email, token, type } });
	keep(result.answer);
	return result;
};
const refused = ({ status, answer }) => status === 403 && !answer.access_token;

async function wrongCodes() {
	const [person, other] = [newPerson('Alex'), newPerson('Bo')];
	const password = `password ${crypto.randomUUID()}`;
	secrets.add(password);
	await Promise.all([person, other].map(({ email }) => callWithCheck('signup', { email, password })));
	const [mine, theirs] = await Promise.all([code(person, 1), code(other, 1)]);
	const wrong = [...'0123456789'].map((digit) => digit.repeat(10)).find((text) => text !== mine && text !== theirs);
	ok('a wrong code does not work', refused(await verify(person, wrong)));
	if (mine !== theirs) ok('a code for another email does not work', refused(await verify(person, theirs)));
	ok('a sign-up code cannot reset a password', refused(await verify(person, mine, 'recovery')));

	await sql(`update auth.users set confirmation_sent_at = confirmation_sent_at - interval '16 minutes' where email = '${person.email}'`);
	ok('a code does not work after 15 minutes', refused(await verify(person, mine)));
	await callWithCheck('resend', { email: person.email, type: 'signup' });
	const newest = await code(person, 2);
	if (newest !== mine) ok('an old code does not work after a new one', refused(await verify(person, mine)));
	ok('nobody is confirmed yet', await sql(`select count(*) from auth.users where email_confirmed_at is not null and email in ('${person.email}', '${other.email}')`) === '0');

	const right = await verify(person, newest);
	ok('control: the newest code works', right.status === 200 && !!right.answer.access_token, right);
	ok('a code does not work twice', refused(await verify(person, newest)));
}

async function resetEndsOtherLogins() {
	const person = newPerson('Alex');
	const [old, changed] = [`old ${crypto.randomUUID()}`, `new ${crypto.randomUUID()}`];
	secrets.add(old).add(changed);
	await callWithCheck('signup', { email: person.email, password: old });
	const phone = (await verify(person, await code(person, 1))).answer;
	const withPassword = (password) => callWithCheck('token?grant_type=password', { email: person.email, password });
	const other = keep((await withPassword(old)).answer);
	await callWithCheck('recover', { email: person.email });
	const reset = (await verify(person, await code(person, 2), 'recovery')).answer;
	const saved = await call('/auth/v1/user', { method: 'PUT', token: reset.access_token, body: { password: changed } });
	ok('a reset saves the new password', saved.status === 200, saved);
	const ended = await Promise.all([phone, other].map(({ refresh_token }) => refresh(refresh_token)));
	ok('a reset ends every other login', ended.every(({ status }) => status === 400), ended);
	ok('a reset keeps the login that did it', (await refresh(reset.refresh_token)).status === 200);
	ok('the old password does not work after a reset', (await withPassword(old)).status === 400);
	ok('the new password works after a reset', !!keep((await withPassword(changed)).answer)?.access_token);
}

// MARK: Somebody else's email

/** A stranger signs up with your email first, and your phone loses the connection right after the code. */
async function strangerSignedUpFirst() {
	const person = newPerson('Alex');
	const theirs = `theirs ${crypto.randomUUID()}`;
	secrets.add(theirs);
	const stranger = () => callWithCheck('token?grant_type=password', { email: person.email, password: theirs });
	await callWithCheck('signup', { email: person.email, password: theirs });
	const confirmed = await verify(person, await code(person, 1));
	ok('control: the code confirms the email', confirmed.status === 200, confirmed);
	ok("a stranger's password does not work after your code", (await stranger()).status === 400);
	const joined = await google(person);
	ok('control: Google reaches the same account', joined.answer.user?.id === confirmed.answer.user?.id, joined);
	ok("a stranger's password does not work after you use Google", (await stranger()).status === 400);
}

/** A stranger changes the email of their own account to yours, and waits for you. */
async function changedEmail() {
	const [stranger, person] = [await newAccount('Bo'), newPerson('Alex')];
	const change = await call('/auth/v1/user', { method: 'PUT', token: stranger.token, body: { email: person.email } });
	ok('an account cannot move to another email', change.status >= 400, change);
	// The known limit, in supabase/README.md. The number in config.toml leaves room for it. If this ever fails, both must change.
	ok('limit: a signed-in person can cause an email without the check for robots', (await emailsTo(person, 1)).length === 1);
	ok('nothing waits for a confirmation', await sql(`select count(*) from auth.users where email_change = '${person.email}'`) === '0');
	const mine = await google(person);
	ok('the owner of the email gets an own account', !!mine.answer.user && mine.answer.user.id !== stranger.id, mine);
}

/** The app never asks for these emails, but anyone can. */
async function unusedEmails() {
	const person = await newAccount('Alex');
	await callWithCheck('otp', { email: person.email, create_user: false });
	const sent = await emailsTo(person, 1);
	ok('an email that the app does not use has no link and no code', sent.length === 1 && !/href|http|\d{6}/.test(sent[0]), sent);
}

// MARK: Robots

/**
 * Each way to get an email, first with a wrong token and then with a right one. The emails arrive in order.
 * So if only the last one is there, the others were never sent.
 */
async function robots() {
	const password = `robot ${crypto.randomUUID()}`;
	secrets.add(password);
	const used = await robotToken();
	const first = await callWithCheck('recover', { email: newPerson('Alex').email }, used);
	ok('control: a right token works once', first.status === 200, first);
	const wrong = { 'no token': undefined, 'an empty token': '', 'a wrong token': 'wrong', 'a used token': used };

	/** Tries `path` with each wrong token, and then with a right one, which must send email number `number`. */
	async function attack(name, path, body, number) {
		for (const [what, token] of Object.entries(wrong)) {
			const security = token === undefined ? {} : { gotrue_meta_security: { captcha_token: token } };
			const answer = await call(`/auth/v1/${path}`, { body: { ...body, ...security } });
			ok(`${name} with ${what} is refused`, answer.status === 400 && answer.answer.error_code === 'captcha_failed', answer);
		}
		const down = await callWithCheck(path, body, 'cloudflare-is-down');
		ok(`${name} is refused while Cloudflare is down`, down.status === 500, down);
		const right = await callWithCheck(path, body);
		const emails = await emailsTo(body, number);
		ok(`${name} sends an email only with a right token`, right.status === 200 && emails.length === number, [right, emails.length]);
	}

	const [stranger, owner, other] = [newPerson('Alex'), await newAccount('Bo'), await newAccount('Cy')];
	const users = () => sql(`select count(*) from auth.users where email = '${stranger.email}'`);
	const refused = await call('/auth/v1/signup', { body: { email: stranger.email, password } });
	ok('a refused sign-up makes no account', refused.status === 400 && await users() === '0', refused);
	await attack('a sign-up', 'signup', { email: stranger.email, password }, 1);
	await sql(`update auth.users set confirmation_sent_at = confirmation_sent_at - interval '1 minute' where email = '${stranger.email}'`);
	await attack('a new code', 'resend', { email: stranger.email, type: 'signup' }, 2);
	await attack('a forgotten password', 'recover', { email: owner.email }, 1);
	await attack('a login by email, which the app never uses,', 'otp', { email: other.email, create_user: false }, 1);

	const signIn = await call('/auth/v1/token?grant_type=password', { body: { email: stranger.email, password } });
	ok('nobody can try passwords without a token', signIn.status === 400 && signIn.answer.error_code === 'captcha_failed', signIn);
	const nonce = crypto.randomUUID();
	const person = { ...newPerson('Alex'), provider: 'apple', audience: 'com.kurtjallo.PoopPal', nonce: await hash(nonce) };
	const { idToken } = await (await fetch(`${fake}/login`, { method: 'POST', body: JSON.stringify(person) })).json();
	const apple = await call('/auth/v1/token?grant_type=id_token', { body: { provider: 'apple', id_token: idToken, nonce } });
	ok('Apple needs no token', apple.status === 200 && !!keep(apple.answer).access_token, apple);
	ok('Google needs no token', !!owner.token);
}

async function newPasswordWithStolenToken() {
	const person = await newAccount('Alex');
	await sql(`update auth.sessions set created_at = created_at - interval '25 hours' where user_id = '${person.id}'`);
	const password = `stolen ${crypto.randomUUID()}`;
	secrets.add(password);
	const change = await call('/auth/v1/user', { method: 'PUT', token: person.token, body: { password } });
	ok('an older login cannot set a password without a code', change.status >= 400 && change.status < 500, change);
	ok('the owner stays signed in after that', (await refresh(person.refresh)).status === 200);
}

await Promise.all([
	robots(), strangerSignedUpFirst(), changedEmail(), unusedEmails(), newPasswordWithStolenToken(),
	forgedTokens(), otherPerson(), endedTokens(), usedRefreshTokens(), lostAnswer(), wrongGoogleTokens(), wrongCodes(), resetEndsOtherLogins(),
]);
const loud = await ask('/logs-with', JSON.stringify([...secrets]));
ok(`no log holds one of ${secrets.size} tokens, codes, and passwords`, secrets.size > 30 && loud === '', loud);
console.log(failed ? `${failed} FAILED` : 'ALL PASSED');
Deno.exit(failed ? 1 : 0);
