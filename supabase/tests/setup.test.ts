// Runs setup.sh in a copy of the repository, with stand-ins for the Supabase CLI and curl. Nothing leaves this computer.
const root = new URL("../../", import.meta.url).pathname;
const ref = "abcdefghijklmnopqrst";
const complete = {
	PROJECT_REF: ref,
	APPLE_TEAM_ID: "TEAM123456",
	APPLE_SIGN_IN_KEY_ID: "SIGNIN1234",
	APPLE_SIGN_IN_KEY_FILE: "sign in.p8",
	APNS_KEY_ID: "APNS123456",
	APNS_KEY_FILE: "apns.p8",
};
const optional = {
	GOOGLE_CLIENT_ID: "123-abc.apps.googleusercontent.com",
	SMTP_HOST: "smtp.example.com",
	SMTP_PORT: "465",
	SMTP_USER: "resend",
	SMTP_SENDER: "code@example.com",
	SMTP_PASSWORD_FILE: "smtp password",
	TURNSTILE_SITE_KEY: "0x4AAA-site",
	TURNSTILE_SECRET_FILE: "turnstile secret",
};
const smtpPassword = 'p4ss $(touch ran) "word"';
const turnstileSecret = "0x4AAA-secret";
const lines = (values: Record<string, string>) => Object.entries(values).map((pair) => pair.join("=")).join("\n");

// Writes down each call. `secrets set` also keeps the file that it gets.
const fakeCLI = `#!/bin/bash
shift 2
echo "$*" >>calls
case "$1 $2" in
	"whoami "*) [ ! -f signed-out ] ;;
	"login "*) rm signed-out ;;
	"projects list") echo '{"projects":[{"ref":"${ref}","name":"My project","region":"eu-west-1"}]}' ;;
	"projects api-keys") cat keys.json ;;
	"db query") cat history.json ;;
	"config push") env | grep -E '^(APPLE_SIGN_IN|(GOOGLE|EMAIL|SMTP)_[A-Z_]*|TURNSTILE_SECRET)=' | sort >sent-settings ;;
	"config diff") [ -f up-to-date ] || exit 2 ;;
	"secrets list") cat secrets.json ;;
	"secrets set") cp "$5" sent-secrets; echo "$5" >secrets-path ;;
esac`;
const fakeCurl = `#!/bin/bash
[ -f broken ] && echo '{"error":"internal"}' || echo '{"error":"not_signed_in"}'`;

function check(condition: unknown, message: string) {
	if (!condition) throw new Error(message);
}

async function newKey() {
	const { privateKey } = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]);
	const text = btoa(String.fromCharCode(...new Uint8Array(await crypto.subtle.exportKey("pkcs8", privateKey))));
	return `-----BEGIN PRIVATE KEY-----\n${text.match(/.{1,64}/g)!.join("\n")}\n-----END PRIVATE KEY-----`;
}
const [signInKey, apnsKey] = [await newKey(), await newKey()];

function test(name: string, run: (world: {
	write: (path: string, text: string) => void;
	read: (path: string) => string | null;
	remove: (path: string) => void;
	setup: (answers?: string) => Promise<{ code: number; text: string; calls: string[] }>;
}) => Promise<void>) {
	Deno.test(`setup.sh ${name}`, async () => {
		const folder = Deno.makeTempDirSync();
		const write = (path: string, text: string) => Deno.writeTextFileSync(`${folder}/${path}`, text);
		const read = (path: string) => {
			try {
				return Deno.readTextFileSync(`${folder}/${path}`);
			} catch {
				return null;
			}
		};
		try {
			for (const path of ["supabase", "Config", "PoopPal.xcodeproj", "bin"]) Deno.mkdirSync(`${folder}/${path}`);
			for (const path of ["supabase/setup.sh", "supabase/config.toml", "PoopPal.xcodeproj/project.pbxproj"]) {
				Deno.copyFileSync(root + path, `${folder}/${path}`);
			}
			for (const [path, text] of [["bin/npx", fakeCLI], ["bin/curl", fakeCurl]]) {
				write(path, text);
				Deno.chmodSync(`${folder}/${path}`, 0o755);
			}
			write("sign in.p8", signInKey);
			write("apns.p8", apnsKey);
			write("supabase/.env.setup", lines(complete));
			write("history.json", '[{"newest":null,"left_over":0}]');
			write("secrets.json", '{"secrets":[{"name":"SUPABASE_URL","value":"x"}]}');
			write("keys.json", JSON.stringify({
				keys: [
					{ type: "publishable", name: "default", api_key: "sb_publishable_1" },
					{ type: "secret", name: "default", api_key: "sb_secret_masked" },
				],
			}));
			const setup = async (answers = "") => {
				write("calls", "");
				const child = new Deno.Command(`${folder}/supabase/setup.sh`, {
					env: { PATH: `${folder}/bin:${Deno.env.get("PATH")}` },
					stdin: "piped", stdout: "piped", stderr: "piped",
				}).spawn();
				const writer = child.stdin.getWriter();
				// The script can stop before it reads everything.
				await writer.write(new TextEncoder().encode([...answers].join("\n") + "\n")).catch(() => {});
				await writer.close().catch(() => {});
				const { code, stdout, stderr } = await child.output();
				const text = new TextDecoder().decode(stdout) + new TextDecoder().decode(stderr);
				check(!text.includes(smtpPassword), "it showed the SMTP password");
				check(!read("calls")!.includes(smtpPassword), "the SMTP password was an argument of a command");
				check(!(text + read("calls")).includes(turnstileSecret), "it showed the secret of the check for robots");
				for (const key of [signInKey, apnsKey]) {
					check(!key.split("\n").slice(1, -1).some((line) => text.includes(line)), "it showed a secret key");
				}
				return { code, text, calls: read("calls")!.trim().split("\n") };
			};
			await run({ write, read, remove: (path) => Deno.removeSync(`${folder}/${path}`), setup });
		} finally {
			Deno.removeSync(folder, { recursive: true });
		}
	});
}

const changes = (calls: string[]) => calls.filter((call) => /^(link|config push|db push(?!.*--dry-run)|secrets set|functions deploy)/.test(call));

test("makes a form for the values the first time", async ({ remove, read, setup }) => {
	remove("supabase/.env.setup");
	const first = await setup("yyyyyy");
	check(first.code === 1 && first.calls[0] === "" && first.text.includes("Fill in supabase/.env.setup"), first.text);
	const { code, text, calls } = await setup("yyyyyy");
	check(code === 1 && calls[0] === "", text);
	check(text.includes("PROJECT_REF is empty") && !text.includes("APPLE_TEAM_ID is empty"), text);
	check(read("Config/Local.xcconfig") === null, "it wrote app settings");
});

test("names each wrong value", async ({ write, setup }) => {
	write("not-a-key", "-----BEGIN PRIVATE KEY-----\nnope\n-----END PRIVATE KEY-----");
	write("supabase/.env.setup", [
		"PROJECT_REF=https://x.supabase.co", "APPLE_TEAM_ID=$(touch ran)", "APPLE_SIGN_IN_KEY_ID=SIGNIN1234",
		"APPLE_SIGN_IN_KEY_FILE=missing.p8", "APNS_KEY_ID=APNS123456", "APNS_KEY_FILE=not-a-key",
	].join("\n"));
	const { code, text, calls } = await setup("yyyyyy");
	check(code === 1 && calls[0] === "", text);
	for (const problem of [
		"PROJECT_REF must be", "APPLE_TEAM_ID must be",
		"APPLE_SIGN_IN_KEY_FILE points to a file that does not exist", "APNS_KEY_FILE is not a .p8 key",
	]) check(text.includes(problem), `${problem} is not in: ${text}`);
	check(!text.includes("SIGN_IN_KEY_ID"), "it complained about a good value");
});

test("notices two keys that were mixed up", async ({ write, setup }) => {
	write("AuthKey_SIGNIN1234.p8", signInKey);
	write("AuthKey_APNS123456.p8", apnsKey);
	const use = (signIn: string, apns: string) =>
		write("supabase/.env.setup", lines({ ...complete, APPLE_SIGN_IN_KEY_FILE: signIn, APNS_KEY_FILE: apns }));
	use("AuthKey_APNS123456.p8", "AuthKey_SIGNIN1234.p8");
	const { code, text, calls } = await setup("yyyyyy");
	check(code === 1 && calls[0] === "", text);
	check(text.includes("APPLE_SIGN_IN_KEY_FILE is the key APNS123456, but APPLE_SIGN_IN_KEY_ID is SIGNIN1234"), text);
	check(text.includes("APNS_KEY_FILE is the key SIGNIN1234, but APNS_KEY_ID is APNS123456"), text);
	use("AuthKey_SIGNIN1234.p8", "AuthKey_APNS123456.p8");
	const right = await setup("yyyyyy");
	check(right.code === 0, right.text);
});

test("says at the end which steps were skipped", async ({ setup }) => {
	const some = await setup("yynyyn");
	check(some.code === 0 && some.text.includes("notify-friends works."), some.text);
	check(some.text.includes("You skipped: database\n") && some.text.includes("does not work"), some.text);
	const all = await setup("ynnnnn");
	check(all.text.includes("You skipped: settings, database, secrets, functions\n"), all.text);
	const none = await setup("yyyyyy");
	check(!none.text.includes("You skipped") && none.text.includes("Finished."), none.text);
});

test("leaves Google and email off without their values, and says so", async ({ read, setup }) => {
	const { code, text } = await setup("yyyyyy");
	check(code === 0, text);
	check(text.includes("Google sign-in: off, because both Google values are empty"), text);
	check(text.includes("Email sign-in: off, because the SMTP and Turnstile values are empty"), text);
	check(read("sent-settings") === [
		"APPLE_SIGN_IN=true", "EMAIL_SIGN_IN=false", "GOOGLE_CLIENT_IDS=", "GOOGLE_SIGN_IN=false",
		"SMTP_HOST=", "SMTP_PASSWORD=", "SMTP_PORT=587", "SMTP_SENDER=", "SMTP_USER=", "TURNSTILE_SECRET=", "",
	].join("\n"), read("sent-settings")!);
	check(!/GOOGLE|EMAIL/.test(read("Config/Local.xcconfig")!), "the app would show a choice that does not work");
});

test("turns on Google and email with their values", async ({ write, read, setup }) => {
	write("smtp password", `${smtpPassword}\r\n`);
	write("turnstile secret", `${turnstileSecret}\r\n`);
	write("supabase/.env.setup", lines({ ...complete, ...optional }));
	const { code, text } = await setup("yyyyyy");
	check(code === 0 && text.includes("Google sign-in: on, for the iPhone app\n") && text.includes("Email sign-in: on. smtp.example.com"), text);
	check(read("sent-settings") === [
		"APPLE_SIGN_IN=true", "EMAIL_SIGN_IN=true", `GOOGLE_CLIENT_IDS=${optional.GOOGLE_CLIENT_ID}`, "GOOGLE_SIGN_IN=true",
		"SMTP_HOST=smtp.example.com", `SMTP_PASSWORD=${smtpPassword}`, "SMTP_PORT=465",
		"SMTP_SENDER=code@example.com", "SMTP_USER=resend", `TURNSTILE_SECRET=${turnstileSecret}`, "",
	].join("\n"), read("sent-settings")!);
	check(read("ran") === null, "it ran the SMTP password");
	const app = read("Config/Local.xcconfig")!;
	check(app.endsWith(`GOOGLE_CLIENT_ID = ${optional.GOOGLE_CLIENT_ID}\nEMAIL_SIGN_IN = YES\nTURNSTILE_SITE_KEY = 0x4AAA-site\n`), app);
	const isHidden = "The app still hides the email choice";
	check(text.includes(isHidden), "it does not say that the domain is missing");
	write("Config/Local.xcconfig", "INVITE_DOMAIN =\n");
	check((await setup("yyyyy")).text.includes(isHidden), "an empty domain counts as set");
	write("Config/Local.xcconfig", "INVITE_DOMAIN = example.com\n");
	check(!(await setup("yyyyy")).text.includes(isHidden), "it says that a domain is missing, but it is there");
});

test("can turn on only one of the two", async ({ write, read, setup }) => {
	write("supabase/.env.setup", lines({ ...complete, GOOGLE_CLIENT_ID: optional.GOOGLE_CLIENT_ID }));
	const { code, text } = await setup("yyyyyy");
	check(code === 0 && text.includes("Google sign-in: on") && text.includes("Email sign-in: off"), text);
	check(read("sent-settings")!.includes("EMAIL_SIGN_IN=false") && read("sent-settings")!.includes("GOOGLE_SIGN_IN=true"), text);
});

test("sets up the web app without an Apple account", async ({ write, read, setup }) => {
	const web = "456-web.apps.googleusercontent.com";
	write("supabase/.env.setup", lines({ PROJECT_REF: ref, GOOGLE_WEB_CLIENT_ID: web }));
	const { code, text, calls } = await setup("yyyyy");
	check(code === 0 && text.includes("Apple sign-in and notifications: off") && text.includes("Google sign-in: on, for the web app\n"), text);
	check(!text.includes("You skipped") && text.includes("notify-friends works."), text);
	check(!calls.some((call) => call.startsWith("secrets set")), "it sent secrets that do not exist");
	const sent = read("sent-settings")!;
	check(sent.includes("APPLE_SIGN_IN=false") && sent.includes(`GOOGLE_CLIENT_IDS=${web}\n`), sent);
	check(!read("Config/Local.xcconfig")!.includes("GOOGLE"), "the iPhone app got the client of the web app");
	check(text.includes("settings.txt in the PoopPal-website repository"), text);
	check(text.includes(`SUPABASE_URL = https://${ref}.supabase.co\nSUPABASE_KEY = sb_publishable_1\nGOOGLE_WEB_CLIENT_ID = ${web}\nEMAIL_SIGN_IN = off\n`), text);

	write("supabase/.env.setup", lines({ ...complete, GOOGLE_CLIENT_ID: optional.GOOGLE_CLIENT_ID, GOOGLE_WEB_CLIENT_ID: web }));
	const both = await setup("yyyyyy");
	check(both.text.includes("Google sign-in: on, for the iPhone app and the web app\n"), both.text);
	check(read("sent-settings")!.includes(`GOOGLE_CLIENT_IDS=${optional.GOOGLE_CLIENT_ID},${web}\n`), read("sent-settings")!);
});

test("removes the Apple keys from the server when Apple is off again, but only after a yes", async ({ write, setup }) => {
	write("supabase/.env.setup", lines({ PROJECT_REF: ref }));
	write("secrets.json", '{"secrets":[{"name":"APPLE_TEAM_ID","value":"x"},{"name":"APNS_KEY","value":"y"}]}');
	const unset = `secrets unset APPLE_TEAM_ID APPLE_BUNDLE_ID APPLE_SIGN_IN_KEY_ID APPLE_SIGN_IN_KEY APNS_KEY_ID APNS_KEY --remote=${ref} --yes`;
	const yes = await setup("yyyyyy");
	check(yes.code === 0 && yes.calls.includes(unset), yes.text + yes.calls.join("\n"));
	const no = await setup("yyynyy");
	check(!no.calls.some((call) => call.startsWith("secrets unset")) && no.text.includes("Notifications stay on"), no.text);
	write("secrets.json", '{"secrets":[]}');
	const none = await setup("yyyyy");
	check(!none.calls.some((call) => call.startsWith("secrets unset")) && none.text.includes("The functions need no secrets"), none.text);
});

test("refuses only a part of the Apple values", async ({ write, setup }) => {
	write("supabase/.env.setup", lines({ PROJECT_REF: ref, APPLE_TEAM_ID: "TEAM123456" }));
	const { code, text, calls } = await setup("yyyyyy");
	check(code === 1 && calls[0] === "" && text.includes("APPLE_SIGN_IN_KEY_FILE is empty") && text.includes("APNS_KEY_ID is empty"), text);
});

test("names each wrong value for Google and email", async ({ write, setup }) => {
	write("supabase/.env.setup", lines({ ...complete, ...optional, GOOGLE_CLIENT_ID: "123", SMTP_PORT: "tls", SMTP_USER: "", SMTP_SENDER: "me" }));
	const { code, text, calls } = await setup("yyyyyy");
	check(code === 1 && calls[0] === "", text);
	for (const problem of [
		"GOOGLE_CLIENT_ID must be", "SMTP_PORT must be", "SMTP_USER is empty", "SMTP_SENDER must be",
		"SMTP_PASSWORD_FILE points to a file that does not exist",
	]) check(text.includes(problem), `${problem} is not in: ${text}`);
	write("smtp password", "\n");
	write("supabase/.env.setup", lines({ ...complete, ...optional }));
	const empty = await setup("yyyyyy");
	check(empty.code === 1 && empty.text.includes("SMTP_PASSWORD_FILE points to an empty file"), empty.text);
});

test("never turns on email without the check for robots", async ({ write, setup }) => {
	write("smtp password", smtpPassword);
	write("turnstile secret", turnstileSecret);
	const { TURNSTILE_SITE_KEY: site, TURNSTILE_SECRET_FILE: file, ...smtp } = optional;
	const wrong = [
		[{}, "TURNSTILE_SITE_KEY is empty"],
		[{ TURNSTILE_SITE_KEY: site }, "TURNSTILE_SECRET_FILE is empty"],
		[{ TURNSTILE_SITE_KEY: site, TURNSTILE_SECRET_FILE: "missing" }, "TURNSTILE_SECRET_FILE points to a file that does not exist"],
		// Cloudflare's own keys for tests accept every robot.
		[{ TURNSTILE_SITE_KEY: "1x00000000000000000000AA", TURNSTILE_SECRET_FILE: file }, "TURNSTILE_SITE_KEY must be"],
		[{ TURNSTILE_SITE_KEY: site, TURNSTILE_SECRET_FILE: "test secret" }, "TURNSTILE_SECRET_FILE must hold"],
		[{ TURNSTILE_SITE_KEY: site, TURNSTILE_SECRET_FILE: "site key" }, "TURNSTILE_SECRET_FILE must hold"],
	] as const;
	write("test secret", "1x0000000000000000000000000000000AA");
	write("site key", site);
	for (const [values, problem] of wrong) {
		write("supabase/.env.setup", lines({ ...complete, ...smtp, ...values }));
		const { code, text, calls } = await setup("yyyyyy");
		check(code === 1 && calls[0] === "" && text.includes(problem), `${problem} is not in: ${text}`);
	}
});

test("knows every env() value in config.toml", async ({ read }) => {
	const used = [...read("supabase/config.toml")!.matchAll(/env\((\w+)\)/g)].map(([, name]) => name);
	const script = read("supabase/setup.sh")!;
	check(used.length > 5, "config.toml has no env() values");
	for (const name of used) check(new RegExp(`^(export|\t).*\\b${name}\\b`, "m").test(script), `${name} is never set`);
});

test("changes nothing without a yes", async ({ setup }) => {
	for (const answers of ["", "n"]) {
		const { code, text, calls } = await setup(answers);
		check(code === 0 && text.includes(`My project (${ref}, eu-west-1)`), text);
		check(changes(calls).length === 0, calls.join("\n"));
	}
	const { calls } = await setup("ynnnnn");
	check(changes(calls).join() === `link --project-ref ${ref}`, calls.join("\n"));
});

test("stops for a missing login, project, or secret key", async ({ write, read, setup }) => {
	write("signed-out", "");
	let result = await setup("n");
	check(result.code === 1 && !result.calls.includes("login"), result.text);
	result = await setup("yn");
	check(result.code === 0 && result.calls.includes("login") && read("signed-out") === null, result.text);

	write("keys.json", '{"keys":[{"type":"publishable","name":"default","api_key":"sb_publishable_1"}]}');
	result = await setup("yyyyyy");
	check(result.code === 1 && result.text.includes('no secret key named "default"') && !changes(result.calls).length, result.text);

	write("supabase/.env.setup", lines({ ...complete, PROJECT_REF: "z".repeat(20) }));
	result = await setup("yyyyyy");
	check(result.code === 1 && result.text.includes("no project zzzz") && !changes(result.calls).length, result.text);
});

test("sends everything to the one project, and can run again", async ({ write, read, setup }) => {
	const first = await setup("yyyyyy");
	check(first.code === 0 && first.text.includes("notify-friends works."), first.text);
	const sent = changes(first.calls).map((call) => call.replace(/--env-file \S+/, "--env-file F"));
	const remote = `--remote=${ref}`;
	const expected = [
		`link --project-ref ${ref}`, `config push ${remote} --yes`, `db push ${remote} --yes`,
		`secrets set ${remote} --env-file F --yes`, `functions deploy delete-account notify-friends ${remote} --use-api --yes`,
	];
	check(sent.join("\n") === expected.join("\n"), sent.join("\n"));
	check(read("sent-secrets") === [
		"APPLE_TEAM_ID=TEAM123456", "APPLE_BUNDLE_ID=com.kurtjallo.PoopPal", "APPLE_SIGN_IN_KEY_ID=SIGNIN1234",
		`APPLE_SIGN_IN_KEY="${signInKey}"`, "APNS_KEY_ID=APNS123456", `APNS_KEY="${apnsKey}"`, "",
	].join("\n"), "the secrets are wrong");
	try {
		Deno.statSync(read("secrets-path")!.trim());
		throw new Error("the secrets are still on the disk");
	} catch (error) {
		if (!(error instanceof Deno.errors.NotFound)) throw error;
	}
	const settings = `SUPABASE_URL = https:/$()/${ref}.supabase.co\nSUPABASE_PUBLISHABLE_KEY = sb_publishable_1\n`;
	check(read("Config/Local.xcconfig") === settings, "the app settings are wrong");

	write("Config/Local.xcconfig", "INVITE_DOMAIN = example.com\n");
	write("up-to-date", "");
	const second = await setup("ynyyy");
	check(second.code === 0 && second.text.includes("The settings look the same."), second.text);
	check(!second.calls.some((call) => call.startsWith("config push")), "it sent the settings without a yes");
	check(!second.text.includes("You skipped"), second.text);
	const third = await setup("yyyyyy");
	check(third.calls.includes(`config push ${remote} --yes`), "it cannot send a new SMTP password");
	check(read("Config/Local.xcconfig") === "INVITE_DOMAIN = example.com\n", "it replaced the app settings");
});

test("tells you to turn off the login history, and checks it", async ({ write, setup }) => {
	const clean = await setup("yyyyyy");
	check(clean.text.includes("Write audit logs to the database") && clean.text.includes("no login history now"), clean.text);
	check(!clean.text.includes("WARNING"), clean.text);
	// The CLI wraps the rows when an agent runs it.
	write("history.json", '{"rows":[{"newest":"2026-12-25 03:30","left_over":"2"}]}');
	const { code, text } = await setup("yyyyyy");
	check(code === 0 && text.includes("from 2026-12-25 03:30 UTC") && text.includes("WARNING: 2 of these"), text);
	write("history.json", "");
	const failed = await setup("yyyyyy");
	check(failed.code === 0 && failed.text.includes("could not be checked"), failed.text);
});

test("says so when a deployed function does not work", async ({ write, setup }) => {
	write("broken", "");
	const { code, text } = await setup("yyyyyy");
	check(code === 1 && text.includes("delete-account was deployed, but it does not answer"), text);
});
