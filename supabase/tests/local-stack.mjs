// Runs the app's own code against a complete Supabase on this computer: the real database, web API,
// login service, and edge runtime. Only Apple, Google, and Cloudflare are fake, and the emails stay here. See supabase/README.md.
// Needs Docker, Node, Deno, and Xcode. From the root of the repository:
//   deno run -A supabase/tests/local-stack.mjs [simulator name]
const simulator = Deno.args[0] ?? 'iPhone 17';
const cli = 'supabase@3.8.0';
const unused = 'studio,storage-api,realtime,imgproxy,logflare,vector,postgres-meta,supavisor';
const id = `pooppal-test-${crypto.randomUUID().slice(0, 8)}`;
const names = { db: `supabase_db_${id}`, auth: `supabase_auth_${id}`, rest: `supabase_rest_${id}`, gateway: `supabase_kong_${id}`, functions: `supabase_edge_runtime_${id}`, mail: `supabase_inbucket_${id}`, apple: `${id}-apple` };
const folder = Deno.makeTempDirSync({ prefix: `${id}-` });
const supabase = new URL('../', import.meta.url);

let stopCode; // set by Ctrl+C
const working = new Set();

async function run(command, args, { input, env, inherit = false, isCleanup = false } = {}) {
	if (stopCode && !isCleanup) throw new Error('Stopped');
	const child = new Deno.Command(command, {
		args, env,
		stdin: input === undefined ? 'null' : 'piped',
		stdout: inherit ? 'inherit' : 'piped',
		stderr: inherit ? 'inherit' : 'piped',
	}).spawn();
	if (!isCleanup) {
		working.add(child);
		child.status.finally(() => working.delete(child));
	}
	if (input !== undefined) {
		const writer = child.stdin.getWriter();
		await writer.write(new TextEncoder().encode(input));
		await writer.close();
	}
	if (inherit) return { ok: (await child.status).success };
	const { success, stdout, stderr } = await child.output();
	const text = (bytes) => new TextDecoder().decode(bytes);
	return { ok: success, out: text(stdout), error: text(stderr) };
}
async function must(command, args, options) {
	const result = await run(command, args, options);
	if (!result.ok) throw new Error(`${command} ${args[0]} failed: ${result.error || result.out}`);
	return result.out.trim();
}
const googleClient = '123-test.apps.googleusercontent.com';
const turnstileSecret = `0x${crypto.randomUUID()}`;
const cliEnv = {
	DO_NOT_TRACK: '1', SUPABASE_TELEMETRY_DISABLED: '1',
	// What setup.sh fills in for the real project.
	APPLE_SIGN_IN: 'true', GOOGLE_SIGN_IN: 'true', GOOGLE_CLIENT_IDS: googleClient,
	EMAIL_SIGN_IN: 'true', TURNSTILE_SECRET: turnstileSecret, SMTP_HOST: names.mail, SMTP_PORT: '1025', SMTP_USER: 'test', SMTP_PASSWORD: 'test', SMTP_SENDER: 'code@example.test',
};
const cliArgs = (...args) => ['--yes', cli, ...args, '--workdir', folder];
const openssl = (...args) => must('openssl', args);

async function until(what, check) {
	for (let i = 0; i < 100; i++) {
		if (stopCode) throw new Error('Stopped');
		if (await check().catch(() => false)) return;
		await new Promise((done) => setTimeout(done, 300));
	}
	throw new Error(`${what} did not start`);
}
function freePort() {
	const listener = Deno.listen({ hostname: '127.0.0.1', port: 0 });
	const { port } = listener.addr;
	listener.close();
	return port;
}

/** Copies what `supabase` needs, and leaves out any .env file, because it can hold real keys. */
function copy(from, to) {
	Deno.mkdirSync(to, { recursive: true });
	for (const { name, isDirectory } of Deno.readDirSync(from)) {
		if (name.startsWith('.')) continue;
		if (isDirectory) copy(new URL(`${name}/`, from), `${to}/${name}`);
		else Deno.copyFileSync(new URL(name, from), `${to}/${name}`);
	}
}

async function prepareFiles(apiPort, dbPort, mailPort) {
	copy(new URL('migrations/', supabase), `${folder}/supabase/migrations`);
	copy(new URL('functions/', supabase), `${folder}/supabase/functions`);
	copy(new URL('templates/', supabase), `${folder}/supabase/templates`);
	// The settings stay as they are. Only the name and ports change, so another local stack can keep running.
	const config = Deno.readTextFileSync(new URL('config.toml', supabase))
		.replace(/^project_id = .*$/m, `project_id = "${id}"`)
		.replace(/^\[api\]$/m, `[api]\nport = ${apiPort}`)
		.replace(/^\[db\]$/m, `[db]\nport = ${dbPort}`) + `\n[local_smtp]\nport = ${mailPort}\n`;
	Deno.writeTextFileSync(`${folder}/supabase/config.toml`, config);

	const apple = `${folder}/apple`;
	Deno.mkdirSync(apple);
	Deno.copyFileSync(new URL('tests/local/fake-apple.js', supabase), `${apple}/fake-apple.js`);
	Deno.writeTextFileSync(`${apple}/server.ext`, 'subjectAltName=DNS:appleid.apple.com,DNS:api.push.apple.com,DNS:api.sandbox.push.apple.com,DNS:accounts.google.com,DNS:challenges.cloudflare.com');
	await openssl('req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '2', '-subj', '/CN=PoopPal local test', '-keyout', `${folder}/ca.key`, '-out', `${folder}/ca.crt`);
	await openssl('req', '-newkey', 'rsa:2048', '-nodes', '-subj', '/CN=appleid.apple.com', '-keyout', `${apple}/server.key`, '-out', `${folder}/server.csr`);
	await openssl('x509', '-req', '-days', '2', '-in', `${folder}/server.csr`, '-CA', `${folder}/ca.crt`, '-CAkey', `${folder}/ca.key`, '-CAcreateserial', '-extfile', `${apple}/server.ext`, '-out', `${apple}/server.crt`);

	// Stands in for both .p8 keys. Apple uses the same format.
	const keys = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign', 'verify']);
	const pem = async (format, key, label) => {
		const text = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey(format, key))));
		return `-----BEGIN ${label}-----\n${text.match(/.{1,64}/g).join('\n')}\n-----END ${label}-----`;
	};
	Deno.writeTextFileSync(`${apple}/app-key.pub`, await pem('spki', keys.publicKey, 'PUBLIC KEY'));
	const p8 = await pem('pkcs8', keys.privateKey, 'PRIVATE KEY');
	Deno.writeTextFileSync(`${folder}/supabase/functions/.env`, [
		'APPLE_TEAM_ID=TEAM123456', 'APPLE_BUNDLE_ID=com.kurtjallo.PoopPal',
		'APPLE_SIGN_IN_KEY_ID=SIGNIN1234', `APPLE_SIGN_IN_KEY="${p8}"`,
		'APNS_KEY_ID=APNS123456', `APNS_KEY="${p8}"`,
	].join('\n'));
}

/**
 * Puts a fake Apple, Google, and Cloudflare on the private network of this stack, and makes the two containers that call them trust it.
 * The functions and settings do not change, so nothing here can reach a real project.
 */
async function startApple() {
	await must('docker', [
		'run', '-d', '--name', names.apple, '--network', `supabase_network_${id}`, '-p', '127.0.0.1::8080',
		'--network-alias', 'appleid.apple.com', '--network-alias', 'api.push.apple.com', '--network-alias', 'api.sandbox.push.apple.com', '--network-alias', 'accounts.google.com', '--network-alias', 'challenges.cloudflare.com',
		'-e', `GOOGLE_CLIENT_ID=${googleClient}`, '-e', `TURNSTILE_SECRET=${turnstileSecret}`,
		'-v', `${folder}/apple:/apple:ro`, 'denoland/deno:alpine-2.9.8', 'run', '-A', '/apple/fake-apple.js',
	]);
	for (const name of [names.auth, names.functions]) {
		await must('docker', ['cp', `${folder}/ca.crt`, `${name}:/usr/local/share/ca-certificates/local-test.crt`]);
		await must('docker', ['exec', '-u', '0', name, 'update-ca-certificates']);
	}
	// The edge runtime uses its own list of trusted servers unless it is told otherwise.
	await must('docker', ['exec', '-u', '0', names.functions, 'sh', '-c', `
		runtime=$(command -v edge-runtime) && mv $runtime $runtime-real &&
		printf '#!/bin/sh\nexport DENO_TLS_CA_STORE=system\nexec %s-real "$@"\n' $runtime > $runtime && chmod +x $runtime`]);
	await must('docker', ['restart', '-t', '2', names.auth, names.functions]);
	return `http://${await must('docker', ['port', names.apple, '8080'])}`;
}

/** Passes bytes on to Supabase, and can lose the connection when a test asks for it. */
function startConnection(apiPort) {
	const open = new Set();
	let uploads = 0;
	let losesAnswerOf = 0; // the number of the upload, or 0
	let isDown = false;
	const listener = Deno.listen({ hostname: '127.0.0.1', port: 0 });
	const close = (socket) => { try { socket.close(); } catch { /* closed already */ } };
	const cut = () => { isDown = true; open.forEach(close); open.clear(); };

	async function serve(phone) {
		if (isDown) return close(phone);
		const server = await Deno.connect({ hostname: '127.0.0.1', port: apiPort });
		open.add(phone).add(server);
		let losesNextAnswer = false;
		const pump = async (from, to, look) => {
			const buffer = new Uint8Array(65536);
			try {
				for (let size; (size = await from.read(buffer)) !== null;) {
					if (look(buffer.subarray(0, size)) === false) return cut();
					for (let sent = 0; sent < size;) sent += await to.write(buffer.subarray(sent, size));
				}
			} catch { /* the other side closed */ }
			close(from); close(to); open.delete(from); open.delete(to);
		};
		pump(phone, server, (data) => {
			if (new TextDecoder().decode(data).includes('POST /rest/v1/entries') && ++uploads === losesAnswerOf) losesNextAnswer = true;
		});
		// The server has finished the upload when its answer comes, so this loses only the answer.
		pump(server, phone, () => !losesNextAnswer);
	}
	(async () => { for await (const phone of listener) serve(phone).catch(() => close(phone)); })().catch(() => {});
	return {
		url: `http://127.0.0.1:${listener.addr.port}`,
		uploads: () => uploads,
		loseAnswer(ofUpload) { uploads = 0; losesAnswerOf = ofUpload; },
		restore() { isDown = false; losesAnswerOf = 0; },
		stop() { listener.close(); cut(); },
	};
}

const sql = (text) =>
	must('docker', ['exec', '-i', names.db, 'psql', '-qAt', '-U', 'supabase_admin', '-d', 'postgres', '-v', 'ON_ERROR_STOP=1'], { input: text });

/** The names of all tables, in every schema, with a row that contains one of these texts. */
const tablesWith = (texts) => sql(`
	select format('%I.%I', n.nspname, c.relname) from pg_class c join pg_namespace n on n.oid = c.relnamespace
	where c.relkind in ('r', 'm') and n.nspname not in ('pg_catalog', 'information_schema') and n.nspname not like 'pg\\_%'
		and exists (
			select 1 from unnest(array[${texts.map((text) => `'${text.replaceAll("'", "''")}'`).join(',')}]) as part
			where strpos(lower(query_to_xml(format('select * from %I.%I', n.nspname, c.relname), true, false, '')::text), lower(part)) > 0
		)
	order by 1`);

async function logs(name) {
	const { out, error } = await run('docker', ['logs', name]);
	return (out + error).replace(/\x1b\[\d*m/g, ''); // without colors
}

/** The names of the parts of the server that wrote one of these texts to their log. */
async function logsWith(texts) {
	const parts = ['db', 'auth', 'rest', 'gateway', 'functions'];
	const all = await Promise.all(parts.map((part) => logs(names[part])));
	return parts.filter((_, index) => texts.some((text) => all[index].includes(text))).join();
}

/** The HTML of each email to this address, the oldest first. */
async function emails(address, mailPort) {
	const mail = async (path) => (await fetch(`http://127.0.0.1:${mailPort}/api/v1/${path}`)).json();
	const { messages } = await mail(`search?query=${encodeURIComponent(`to:"${address}"`)}`);
	return Promise.all(messages.reverse().map(async ({ ID }) => (await mail(`message/${ID}`)).HTML));
}

/** What the tests in the simulator can ask this script to do. */
function startControl(connection, mailPort) {
	return Deno.serve({ port: 0, hostname: '127.0.0.1', onListen() {} }, async (request) => {
		const body = await request.text();
		try {
			switch (new URL(request.url).pathname) {
				case '/sql': return new Response(await sql(body));
				case '/tables-with': return new Response(await tablesWith(JSON.parse(body)));
				case '/function-logs': return new Response(await logs(names.functions));
				case '/database-logs': return new Response(await logs(names.db));
				case '/emails': return Response.json(await emails(body, mailPort));
				case '/signing-key': return new Response(await must('docker', ['exec', names.auth, 'printenv', 'GOTRUE_JWT_KEYS']));
				case '/logs-with': return new Response(await logsWith(JSON.parse(body)));
				case '/uploads': return new Response(String(connection.uploads()));
				case '/lose-answer': return new Response(connection.loseAnswer(Number(body)));
				case '/restore': return new Response(connection.restore());
				default: return new Response(null, { status: 404 });
			}
		} catch (error) {
			return new Response(error.message, { status: 500 });
		}
	});
}

let ok = false;
let connection;
let control;
async function cleanUp() {
	connection?.stop();
	await control?.shutdown();
	const quiet = { isCleanup: true };
	const containers = async () => (await run('docker', ['ps', '-aq', '--filter', `name=${id}`], quiet)).out.split('\n').filter(Boolean);
	await run('docker', ['rm', '-f', '-v', names.apple], quiet);
	await run('npx', cliArgs('stop', '--no-backup'), { env: cliEnv, ...quiet });
	// A command that was stopped halfway can leave containers that the CLI does not know about.
	const left = await containers();
	if (left.length) await run('docker', ['rm', '-f', '-v', ...left], quiet);
	const volumes = (await run('docker', ['volume', 'ls', '-q', '--filter', `name=${id}`], quiet)).out.split('\n').filter(Boolean);
	if (volumes.length) await run('docker', ['volume', 'rm', ...volumes], quiet);
	await run('docker', ['network', 'rm', `supabase_network_${id}`], quiet);
	if ((await containers()).length) console.error(`Some containers may be left. Look for the name ${id}.`);
	Deno.removeSync(folder, { recursive: true });
}
// Stops the work first. The cleanup at the end then runs as usual, and nothing starts behind its back.
for (const [signal, code] of [['SIGINT', 130], ['SIGTERM', 143]]) {
	Deno.addSignalListener(signal, () => {
		if (stopCode) return;
		stopCode = code;
		console.log('Stopping, and removing the containers.');
		for (const child of working) child.kill('SIGTERM');
	});
}

try {
	const [apiPort, dbPort, mailPort] = [freePort(), freePort(), freePort()];
	await prepareFiles(apiPort, dbPort, mailPort);
	console.log('Starting Supabase. The first time, this downloads about 1 GB.');
	await must('npx', cliArgs('start', '-x', unused), { env: cliEnv });
	const appleURL = await startApple();
	const { PUBLISHABLE_KEY: key } = JSON.parse(await must('npx', cliArgs('status', '-o', 'json'), { env: cliEnv }));
	const api = `http://127.0.0.1:${apiPort}`;
	const answers = async (url, status, options) => {
		const response = await fetch(url, options);
		await response.body?.cancel();
		return response.status === status;
	};
	await until('The fake Apple', () => answers(appleURL, 200));
	await until('The login service', () => answers(`${api}/auth/v1/health`, 200, { headers: { apikey: key } }));
	await until('The functions', () => answers(`${api}/functions/v1/notify-friends`, 401, { method: 'POST' }));

	// Before the first sign-in, as on the real project.
	const privacy = await run(Deno.execPath(), ['run', '-A', new URL('tests/privacy.mjs', supabase).href], {
		env: { POOPPAL_DATABASE_URL: `postgresql://postgres:postgres@127.0.0.1:${dbPort}/postgres` },
	});
	if (!privacy.ok) throw new Error(`The privacy checks failed:\n${privacy.out.replace(/^PASS.*\n/gm, '')}${privacy.error}`);
	console.log('The privacy checks passed on this Supabase.');
	const races = await run(Deno.execPath(), ['run', '-A', new URL('tests/races.mjs', supabase).href, `postgresql://postgres:postgres@127.0.0.1:${dbPort}/postgres`]);
	if (!races.ok) throw new Error(`The race checks failed:\n${races.out.replace(/^PASS.*\n/gm, '')}${races.error}`);
	console.log('The race checks passed on this Supabase.');

	connection = startConnection(apiPort);
	control = startControl(connection, mailPort);
	// The app builds in the meantime. The attacks go around the connection that the app's tests cut.
	const attacks = run(Deno.execPath(), ['run', '-A', new URL('tests/attacks.mjs', supabase).href], {
		env: {
			LOCAL_STACK_API: api, LOCAL_STACK_KEY: key, LOCAL_STACK_APPLE: appleURL,
			LOCAL_STACK_CONTROL: `http://127.0.0.1:${control.addr.port}`,
		},
	});
	// xcodebuild passes on variables that start with TEST_RUNNER_.
	const env = {
		TEST_RUNNER_LOCAL_STACK_URL: connection.url,
		TEST_RUNNER_LOCAL_STACK_KEY: key,
		TEST_RUNNER_LOCAL_STACK_APPLE: appleURL,
		TEST_RUNNER_LOCAL_STACK_CONTROL: `http://127.0.0.1:${control.addr.port}`,
	};
	console.log('Supabase runs. Building the app and running its tests.');
	({ ok } = await run('xcodebuild', [
		'test', '-project', 'PoopPal.xcodeproj', '-scheme', 'PoopPal', '-derivedDataPath', 'build/dd',
		'-destination', `platform=iOS Simulator,name=${simulator}`, '-parallel-testing-enabled', 'NO',
		'-only-testing:PoopPalTests/LocalStackTests', '-quiet', 'CODE_SIGNING_ALLOWED=NO',
	], { env, inherit: true }));
	const { ok: isSafe, out, error } = await attacks;
	console.log(isSafe ? 'The server refused every attack.' : `The attack tests failed:\n${out.replace(/^PASS.*\n/gm, '')}${error}`);
	ok &&= isSafe;
} catch (error) {
	// Ctrl+C also stops the commands that run at that moment, and their errors say nothing new.
	if (!stopCode) console.error(error.message);
} finally {
	await cleanUp();
}
if (stopCode) Deno.exit(stopCode);
console.log(ok ? 'The local Supabase checks passed.' : 'The local Supabase checks failed.');
Deno.exit(ok ? 0 : 1);
