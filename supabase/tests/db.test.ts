// The privacy checks can run on the real project, so they must not trust another server or claim a check that never ran.

const run = async (env: Record<string, string>) => {
	const script = new URL("privacy.mjs", import.meta.url).href;
	const { code, stdout, stderr } = await new Deno.Command(Deno.execPath(), { args: ["run", "-A", script], env }).output();
	const read = (bytes: Uint8Array) => new TextDecoder().decode(bytes);
	return { code, text: read(stdout) + read(stderr) };
};

function check(isTrue: boolean, message: string) {
	if (!isTrue) throw new Error(message);
}

/** Answers like Postgres until the connection is encrypted, and then keeps what the client sends. */
function startServer(cert: string, key: string) {
	const received: string[] = [];
	const inside = Deno.listenTls({ hostname: "127.0.0.1", port: 0, cert, key });
	const outside = Deno.listen({ hostname: "localhost", port: 0 });
	const insideDone = (async () => {
		for await (const connection of inside) {
			const bytes = new Uint8Array(1000);
			const length = await connection.read(bytes).catch(() => null);
			if (length) received.push(new TextDecoder().decode(bytes.subarray(0, length)));
			connection.close();
		}
	})();
	const outsideDone = (async () => {
		for await (const client of outside) {
			await client.read(new Uint8Array(8)); // the request for encryption
			await client.write(new TextEncoder().encode("S"));
			const server = await Deno.connect({ hostname: "127.0.0.1", port: inside.addr.port });
			await Promise.allSettled([client.readable.pipeTo(server.writable), server.readable.pipeTo(client.writable)]);
		}
	})();
	const stop = async () => {
		inside.close();
		outside.close();
		await Promise.all([insideDone, outsideDone]);
	};
	return { received, stop, address: `postgresql://alex:secret-1@localhost:${outside.addr.port}/postgres` };
}

async function makeCertificate(folder: string, name: string, host: string) {
	const [key, cert] = [`${folder}/${name}.key`, `${folder}/${name}.crt`];
	const args = ["req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "1", "-subj", `/CN=${host}`, "-addext", `subjectAltName=DNS:${host}`, "-keyout", key, "-out", cert];
	check((await new Deno.Command("openssl", { args, stdout: "null", stderr: "null" }).output()).success, "openssl failed");
	return { path: cert, cert: Deno.readTextFileSync(cert), key: Deno.readTextFileSync(key) };
}

Deno.test("an empty address is an error, not a check of a new database", async () => {
	const { code, text } = await run({ POOPPAL_DATABASE_URL: "" });
	check(code !== 0 && !text.includes("PASS") && text.includes("not an address"), text);
});

Deno.test("a database elsewhere needs the certificate", async () => {
	const { code, text } = await run({ POOPPAL_DATABASE_URL: "postgresql://alex:secret-1@localhost:1/postgres" });
	check(code !== 0 && text.includes("POOPPAL_DATABASE_CERT is missing") && !text.includes("secret-1"), text);
});

Deno.test("a server gets a login only if the certificate proves its name", async () => {
	const folder = Deno.makeTempDirSync();
	try {
		const [real, other, wrongName] = await Promise.all([
			makeCertificate(folder, "real", "localhost"),
			makeCertificate(folder, "other", "localhost"),
			makeCertificate(folder, "wrong-name", "example.com"),
		]);
		for (const { shown, trusted, isReal } of [
			{ shown: real, trusted: real, isReal: true },
			{ shown: other, trusted: real, isReal: false },
			{ shown: wrongName, trusted: wrongName, isReal: false },
		]) {
			// The option must not turn the check off.
			for (const option of ["", "?sslmode=no-verify"]) {
				const server = startServer(shown.cert, shown.key);
				const { code, text } = await run({ POOPPAL_DATABASE_URL: server.address + option, POOPPAL_DATABASE_CERT: trusted.path });
				await server.stop();
				check(code !== 0 && !text.includes("secret-1"), text);
				check(server.received.some((data) => data.includes("alex")) === isReal, `${isReal} ${option}: ${text}`);
			}
		}
	} finally {
		Deno.removeSync(folder, { recursive: true });
	}
});
