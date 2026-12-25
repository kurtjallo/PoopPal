import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { chmodSync, existsSync, mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";
import { checkSite } from "../check.mjs";
import { copyWebsite, serve } from "./helpers.mjs";

const linkFile = "/.well-known/apple-app-site-association";

function built(t) {
	const folder = copyWebsite(t, {});
	assert.equal(spawnSync("node", [join(folder, "build.mjs")]).status, 0);
	return join(folder, "dist");
}

test("a correct site passes", async (t) => {
	const folder = built(t);
	assert.deepEqual(await checkSite(await serve(t, folder), folder), []);
});

test("each fault on the server is reported", async (t) => {
	const folder = built(t);
	const faults = [
		[linkFile, (answer) => { answer.status = 301; answer.headers.location = "/x"; }, /redirect to \/x/],
		[linkFile, (answer) => { answer.status = 404; }, /returned 404/],
		[linkFile, (answer) => { answer.headers["content-type"] = "application/octet-stream"; }, /content-type/],
		["/privacy/", (answer) => { delete answer.headers["content-security-policy"]; }, /content-security-policy header: none/],
		["/i/", (answer) => { delete answer.headers["x-robots-tag"]; }, /x-robots-tag/],
		["/support/", (answer) => { answer.body += "<script src=/cdn-cgi/x.js></script>"; }, /different from the built file/],
		["/", (answer) => { answer.headers["set-cookie"] = "a=b"; }, /cookie/],
		["/no-such-page", (answer) => { answer.status = 200; }, /returned 200, not 404/],
	];
	for (const [path, breakIt, message] of faults) {
		const base = await serve(t, folder, (answer) => { if (answer.path === path) breakIt(answer); });
		const problems = await checkSite(base, folder);
		assert.equal(problems.length, 1, `${path}: ${problems}`);
		assert.match(problems[0], message);
	}
});

test("broken links and outside files are reported", async (t) => {
	const folder = built(t);
	const page = join(folder, "support/index.html");
	writeFileSync(page, readFileSync(page, "utf8").replace("</main>",
		'<a href="/gone/">a</a><a href="/privacy/#gone">b</a><img src="https://evil.app/x.png"></main>'));
	const problems = await checkSite(await serve(t, folder), folder);
	assert.equal(problems.length, 3, `${problems}`);
});

test("publish.sh uploads nothing while a value is missing", (t) => {
	const folder = copyWebsite(t, { DOMAIN: "" });
	const bin = join(folder, "bin");
	mkdirSync(bin);
	writeFileSync(join(bin, "npx"), `#!/bin/sh\necho "$@" >> "${folder}/calls"\n`);
	chmodSync(join(bin, "npx"), 0o755);
	const result = spawnSync("sh", [join(folder, "publish.sh")], { encoding: "utf8", env: { ...process.env, PATH: `${bin}:${process.env.PATH}` } });
	assert.notEqual(result.status, 0);
	assert.match(result.stderr, /DOMAIN is missing/);
	assert.ok(!existsSync(join(folder, "calls")));
});
