// Checks steps that two phones do at the same moment. The privacy checks cannot, because they have one connection.
// Run: deno run -A supabase/tests/races.mjs <address of a throwaway Postgres or Supabase on this computer>
// It empties whole tables, so it refuses any other address, and a database that has users.
import pg from 'npm:pg@8.16.3';
import { migrate } from './db.mjs';

const address = Deno.args[0] ?? '';
if (!URL.canParse(address) || new URL(address).hostname !== '127.0.0.1') {
	console.error('Pass the address of a throwaway database on 127.0.0.1.');
	Deno.exit(2);
}
const connect = async () => {
	const client = new pg.Client({ connectionString: address });
	await client.connect();
	return client;
};
const [admin, first, second] = [await connect(), await connect(), await connect()];
if (!(await admin.query(`select to_regclass('auth.users') as users`)).rows[0].users) await migrate((sql) => admin.query(sql));
if ((await admin.query('select 1 from auth.users limit 1')).rowCount) {
	console.error('This database has users already. The race checks would delete their friends, blocks, and invites. Nothing was changed.');
	Deno.exit(2);
}

const count = async (sql) => (await admin.query(`select count(*)::int n from ${sql}`)).rows[0].n;
const person = async () => {
	const id = crypto.randomUUID();
	await admin.query(`insert into auth.users (id) values ('${id}')`);
	await admin.query(`insert into profiles values ('${id}', 'Test', 'UTC')`);
	return id;
};
const begin = (client, user) => client.query(`begin; set local role authenticated;
	select set_config('request.jwt.claims', '{"sub":"${user}","role":"authenticated"}', true)`);
const alone = async (user, sql) => {
	await begin(first, user);
	const { rows } = await first.query(sql);
	await first.query('commit');
	return rows[0];
};

/** `two` starts after `one` did its work, but before `one` is final. Returns the error of `two`, if any. */
async function overlap([oneUser, one], [twoUser, two]) {
	await begin(first, oneUser);
	await first.query(one);
	await begin(second, twoUser);
	const answer = second.query(two).then(() => second.query('commit'), async (error) => {
		await second.query('rollback');
		return error;
	});
	const pid = second.processID;
	// Goes on when `two` waits for `one`, or when it finished without waiting.
	for (let tries = 0; tries < 100; tries++) {
		const { rows: [{ state, wait_event_type: wait }] } = await admin.query(`select state, wait_event_type from pg_stat_activity where pid = ${pid}`);
		if (state === 'idle' || wait === 'Lock') break;
		await new Promise((done) => setTimeout(done, 20));
	}
	await first.query('commit');
	const result = await answer;
	return result instanceof Error ? result.message : undefined;
}

let bad = 0;
const ok = (name, passed, detail) => {
	if (!passed) bad++;
	console.log(passed ? 'PASS' : 'FAIL', name, passed ? '' : JSON.stringify(detail));
};

const [a, b] = [await person(), await person()];
const newInvite = async () => (await alone(a, 'select create_invite() c')).c;
const links = () => count(`friend_links where owner_id in ('${a}', '${b}')`);
const reset = () => admin.query(`delete from blocks; delete from friend_links; delete from invites`);

let error = await overlap([a, `select block_user('${b}')`], [b, `select accept_invite('${await newInvite()}')`]);
ok('a block during an accept: not friends', error === 'invite_not_valid' && await links() === 0, { error, links: await links() });
await reset();
error = await overlap([b, `select accept_invite('${await newInvite()}')`], [a, `select block_user('${b}')`]);
ok('an accept during a block: not friends', error === undefined && await links() === 0, { error, links: await links() });
await reset();

await alone(b, `select accept_invite('${await newInvite()}')`);
error = await overlap([a, `select remove_friend('${b}')`], [b, `select accept_invite('${await newInvite()}')`]);
ok('an accept during a removal: not friends', error === 'invite_not_valid' && await links() === 0, { error, links: await links() });
await reset();

const c = await person();
const code = await newInvite();
error = await overlap([b, `select accept_invite('${code}')`], [c, `select accept_invite('${code}')`]);
ok('two people accept one invite: only the first gets it', error === 'invite_not_valid' && await count(`friend_links where owner_id = '${c}'`) === 0, error);
await reset();

const upload = (id) => `insert into entries (id, kind, occurred_at, local_day) values ('${id}', 'check_in', now(), current_date)`;
const id = crypto.randomUUID();
error = await overlap([a, `select delete_entry('${id}')`], [a, upload(id)]);
ok('an upload during its deletion: the entry stays away', error === undefined && await count(`entries where id = '${id}'`) === 0, error);

for (let n = 0; n < 9; n++) await newInvite();
error = await overlap([a, 'select create_invite()'], [a, 'select create_invite()']);
ok('two invites at once: the limit of 10 holds', error === 'too_many_invites' && await count(`invites where inviter_id = '${a}'`) === 10, error);

const report = `select report_user('${b}', 'x')`;
for (let n = 0; n < 9; n++) await alone(a, report);
error = await overlap([a, report], [a, report]);
ok('two reports at once: the limit of 10 holds', error === 'too_many_reports' && await count(`reports where reporter_id = '${a}'`) === 10, error);

// The login service deletes the account, so this side is not a person who uses the app.
const d = (await person());
await admin.query('begin');
await admin.query(`delete from auth.users where id = '${d}'`);
await begin(first, b);
await first.query(`select report_user('${d}', 'x')`);
await first.query('commit');
await admin.query('commit');
ok('a report during the deletion of the reported account: it stays, with the name', await count(`reports where reported_id = '${d}' and reported_name = 'Test'`) === 1);

await admin.query(`delete from auth.users where id in ('${a}', '${b}', '${c}')`);
for (const client of [admin, first, second]) await client.end();
console.log(bad ? `${bad} FAILED` : 'ALL PASSED');
Deno.exit(bad ? 1 : 0);
