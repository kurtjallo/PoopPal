// Runs the app's real calls against Postgres and PostgREST, the web API that Supabase uses.
// Needs Docker and Xcode. From the root of the repository:
//   deno run -A supabase/tests/web-api.mjs [simulator name]
const simulator = Deno.args[0] ?? 'iPhone 17';
const name = `pooppal-web-api-${crypto.randomUUID().slice(0, 8)}`;
const secret = crypto.randomUUID() + crypto.randomUUID();
const people = [1, 2, 3, 4, 5, 6].map((number) => `00000000-0000-4000-8000-00000000000${number}`);

async function run(command, args, { input, inherit = false, env } = {}) {
	const child = new Deno.Command(command, {
		args, env,
		stdin: input ? 'piped' : 'null',
		stdout: inherit ? 'inherit' : 'piped',
		stderr: inherit ? 'inherit' : 'piped',
	}).spawn();
	if (input) {
		const writer = child.stdin.getWriter();
		await writer.write(new TextEncoder().encode(input));
		await writer.close();
	}
	if (inherit) return { ok: (await child.status).success };
	const { success, stdout, stderr } = await child.output();
	const text = (bytes) => new TextDecoder().decode(bytes).trim();
	return { ok: success, out: text(stdout), error: text(stderr) };
}
async function docker(args, input) {
	const result = await run('docker', args, { input });
	if (!result.ok) throw new Error(`docker ${args[0]} failed: ${result.error}`);
	return result.out;
}
async function until(what, check) {
	for (let i = 0; i < 100; i++) {
		if (await check().catch(() => false)) return;
		await new Promise((done) => setTimeout(done, 300));
	}
	throw new Error(`${what} did not start`);
}

const base64 = (bytes) => btoa(String.fromCharCode(...bytes)).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
async function tokenFor(id) {
	const encode = (value) => base64(new TextEncoder().encode(JSON.stringify(value)));
	const body = `${encode({ alg: 'HS256', typ: 'JWT' })}.${encode({
		sub: id, role: 'authenticated', exp: Math.floor(Date.now() / 1000) + 3600,
	})}`;
	const key = await crypto.subtle.importKey(
		'raw', new TextEncoder().encode(secret), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign'],
	);
	return `${body}.${base64(new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(body))))}`;
}

let ok = false;
let proxy;
try {
	await docker(['network', 'create', name]);
	await docker(['run', '-d', '--rm', '--name', `${name}-db`, '--network', name, '-e', `POSTGRES_PASSWORD=${secret}`, 'postgres:17-alpine']);
	const sql = (text) =>
		docker(['exec', '-i', `${name}-db`, 'psql', '-q', '-h', '127.0.0.1', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-1'], text);
	await until('Postgres', async () => (await sql('select 1;'), true));

	// The parts of Supabase that the migrations need.
	await sql(`
		create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;
		create role authenticator login noinherit password '${secret}';
		grant anon, authenticated, service_role to authenticator;
		create schema auth; create table auth.users (id uuid primary key, encrypted_password text, email_confirmed_at timestamptz, email_change text);
		create table auth.audit_log_entries (payload json);
		create function auth.uid() returns uuid language sql stable as
			$$ select nullif(current_setting('request.jwt.claims', true)::jsonb ->> 'sub', '')::uuid $$;
		grant usage on schema auth, public to anon, authenticated, service_role;
		alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
		alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
	`);
	const migrations = new URL('../migrations/', import.meta.url);
	for (const file of [...Deno.readDirSync(migrations)].map((file) => file.name).sort()) {
		await sql(Deno.readTextFileSync(new URL(file, migrations)));
	}
	await sql(`insert into auth.users (id) values ${people.map((id) => `('${id}')`).join(',')};`);

	await docker([
		'run', '-d', '--rm', '--name', `${name}-api`, '--network', name, '-p', '127.0.0.1::3000',
		'-e', `PGRST_DB_URI=postgres://authenticator:${secret}@${name}-db:5432/postgres`,
		'-e', 'PGRST_DB_SCHEMAS=public', '-e', 'PGRST_DB_ANON_ROLE=anon', '-e', 'PGRST_DB_MAX_ROWS=1000',
		'-e', `PGRST_JWT_SECRET=${secret}`, 'postgrest/postgrest:v13.0.7',
	]);
	const api = `http://${await docker(['port', `${name}-api`, '3000'])}`;
	await until('PostgREST', async () => {
		const response = await fetch(api);
		await response.body?.cancel();
		return response.ok;
	});

	// Supabase serves the web API under /rest/v1. Login and functions are not part of this test.
	proxy = Deno.serve({ port: 0, hostname: '127.0.0.1', onListen() {} }, async (request) => {
		const url = new URL(request.url);
		if (!url.pathname.startsWith('/rest/v1/')) return new Response(null, { status: 404 });
		const answer = await fetch(api + url.pathname.slice('/rest/v1'.length) + url.search, {
			method: request.method, headers: request.headers,
			body: request.body ? await request.arrayBuffer() : undefined,
		});
		return new Response(answer.body, answer);
	});

	// xcodebuild passes on variables that start with TEST_RUNNER_.
	const env = { TEST_RUNNER_POOPPAL_URL: `http://127.0.0.1:${proxy.addr.port}` };
	for (const [index, id] of people.entries()) env[`TEST_RUNNER_POOPPAL_TOKEN_${index + 1}`] = await tokenFor(id);
	({ ok } = await run('xcodebuild', [
		'test', '-project', 'PoopPal.xcodeproj', '-scheme', 'PoopPal', '-derivedDataPath', 'build/dd',
		'-destination', `platform=iOS Simulator,name=${simulator}`, '-parallel-testing-enabled', 'NO',
		'-only-testing:PoopPalTests/WebAPITests', '-quiet', 'CODE_SIGNING_ALLOWED=NO',
	], { env, inherit: true }));
} finally {
	await proxy?.shutdown();
	await run('docker', ['rm', '-f', `${name}-api`, `${name}-db`]);
	await run('docker', ['network', 'rm', name]);
}
console.log(ok ? 'The web API checks passed.' : 'The web API checks failed.');
Deno.exit(ok ? 0 : 1);
