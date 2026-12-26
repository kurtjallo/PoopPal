// Tries to break the privacy rules as a stranger, a friend, a former friend, a blocked person, and someone signed out.
// Run: deno run -A supabase/tests/privacy.mjs
// With the address of a Supabase database in POOPPAL_DATABASE_URL, it checks that one. See supabase/README.md.
import { hoursAgo, noonZone, openDatabase, openSupabase, poop, zoneAt } from './db.mjs';

const address = Deno.env.get('POOPPAL_DATABASE_URL');
// An empty address is a mistake, and must not look like a check of the real project.
const isSupabase = address !== undefined;
const { db, as } = isSupabase ? await openSupabase(address) : await openDatabase();
console.log(isSupabase ? `Checking the Supabase database at ${new URL(address).hostname}` : 'Checking a new database on this computer');
const id = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const [A, B, C, NOBODY] = [id(1), id(2), id(3), id(999)];
const entry = (n) => `10000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const token = (n) => String(n).padStart(64, 'a');

let bad = 0;
const ok = (name, passed, detail = '') => {
	if (!passed) bad++;
	console.log(passed ? 'PASS' : 'FAIL', name, passed ? '' : JSON.stringify(detail));
};
const errorOf = async (user, sql, role) => {
	try {
		return { rows: await as(user, sql, role) };
	} catch (error) {
		return error.message;
	}
};
const fails = async (name, message, user, sql, role) => {
	const error = await errorOf(user, sql, role);
	ok(name, typeof error === 'string' && error.includes(message), error);
};
const one = async (user, sql, role) => (await as(user, sql, role))[0];
const count = async (sql) => (await db.query(`select count(*)::int n from ${sql}`)).rows[0].n;
const see = () => one(B, 'select * from friends_today()');
const keys = (row) => [...new Set((row.poops_today ?? []).flatMap((p) => Object.keys(p)))].sort().join();
const share = (level) => as(A, `update friend_links set level = '${level}' where viewer_id = '${B}'`);
const invite = async (user) => (await one(user, 'select create_invite() c')).c;
const claim = (user) => as(null, `select * from claim_pushes('${user}')`, 'service_role');
const resetPushes = () => db.exec('delete from private.last_pushes; delete from private.new_poops');
const befriend = async () => as(B, `select accept_invite('${await invite(A)}')`);

await db.exec(`insert into auth.users (id) values ('${A}'), ('${B}'), ('${C}')`);

// Logins. The attacks on the real login service are in attacks.mjs.
const passwordOf = async (user) => (await db.query(`select encrypted_password p from auth.users where id = '${user}'`)).rows[0].p;
await db.exec(`update auth.users set encrypted_password = 'unproven' where id = '${C}'`);
await db.exec(`update auth.users set email_confirmed_at = now() where id = '${C}'`);
ok('a password from before the email was proven goes away', await passwordOf(C) === null);
await db.exec(`update auth.users set encrypted_password = 'proven' where id = '${C}'`);
await db.exec(`update auth.users set email_confirmed_at = now() + interval '1 second' where id = '${C}'`);
ok('a later password stays', await passwordOf(C) === 'proven');
const change = await db.exec(`update auth.users set email_change = 'b@example.com' where id = '${C}'`).catch((error) => error.message);
ok('an account cannot move to another email', change === 'email_change_not_allowed', change);

const saveWithLogin = (bytes) => db.exec(`update auth.users set raw_user_meta_data = jsonb_build_object('x', repeat('a', ${bytes})) where id = '${C}'`).catch((error) => error.message);
ok('a login cannot carry much data', await saveWithLogin(500_000) === 'too_much_login_data');
ok('a login can carry what Google sends', await saveWithLogin(2000) !== 'too_much_login_data');

// Before a profile exists
await fails('no profile: cannot invite', 'profile_required', A, 'select create_invite()');
await fails('no profile: cannot save an entry', 'foreign key', A, poop(entry(1), 'now()'));
for (const [user, name, zone] of [[A, 'Alex', noonZone], [B, 'Bo', 'America/Los_Angeles']]) {
	await as(user, `insert into profiles values ('${user}', '${name}', '${zone}')`);
}
await as(B, `select block_user('${NOBODY}')`);
const wrongInvite = `select accept_invite('nope')`;
const goodInvite = `select accept_invite('${await invite(A)}')`;
ok('no profile: a real and a wrong invite give the same error',
	await errorOf(C, wrongInvite) === await errorOf(C, goodInvite) && await errorOf(C, goodInvite) === 'profile_required');
ok('no profile: blocking a real and a missing account look the same',
	await errorOf(C, `select block_user('${A}')`) === await errorOf(C, `select block_user('${NOBODY}')`));
await as(C, `insert into profiles values ('${C}', 'Cy', 'UTC')`);

// Entries
const e1 = entry(1), e2 = entry(2);
await as(A, poop(e1, hoursAgo(0), { shape: 1, color: 'green' }));
await as(A, poop(e1, hoursAgo(0), { shape: 1, color: 'green' }));
ok('retry makes no duplicate', (await as(A, 'select * from entries')).length === 1);
await as(A, `insert into entries (id, kind, occurred_at, local_day, symptoms) values (gen_random_uuid(), 'check_in', now(), current_date, '{vomiting}')`);
ok('stranger sees no entries', (await as(B, 'select * from entries')).length === 0);
ok('stranger sees no friends', (await as(B, 'select * from friends_today()')).length === 0);
await as(B, poop(e1, 'now()', { shape: 7 }));
ok("same entry id: the other person's entry is unchanged", (await one(A, `select shape from entries where id = '${e1}'`)).shape === 1);
await as(B, `select delete_entry('${e1}')`);
ok("cannot delete another person's entry", (await as(A, `select * from entries where id = '${e1}'`)).length === 1);
await fails('cannot write entry as someone else', 'row-level security', B, `insert into entries (id, owner_id, kind, occurred_at, local_day, shape, size, color) values (gen_random_uuid(), '${A}', 'poop', now(), current_date, 1, 'small', 'brown')`);
await as(B, `insert into entries (id, kind, occurred_at, local_day) values ('${entry(3)}', 'check_in', now(), current_date)`);
await fails('cannot give an entry to someone else', 'row-level security', B, `update entries set owner_id = '${A}'`);
await as(B, `select delete_entry('${entry(3)}')`);

// Invites
const code = await invite(A);
await fails('cannot accept own invite', 'invite_not_valid', A, `select accept_invite('${code}')`);
await as(B, `select accept_invite('${code}')`);
await fails('invite works once', 'invite_not_valid', C, `select accept_invite('${code}')`);
await fails('wrong invite gives the same error', 'invite_not_valid', C, wrongInvite);

// Sharing levels
await as(A, poop(e2, hoursAgo(2)));
let r = await see();
ok('default: count and times only', r.pooped_today === true && r.poops_today.length === 2 && r.last_pooped_at !== null && keys(r) === 'at', r);
ok('times are oldest first', r.poops_today[0].at < r.poops_today[1].at, r);
await share('yes_no');
r = await see();
ok('yes_no: no count, no times', r.pooped_today === true && r.poops_today === null && r.last_pooped_at === null, r);
await share('times');
ok('friend still cannot read raw entries', (await as(B, `select * from entries where owner_id = '${A}'`)).length === 0);
ok('friend cannot read profile row', (await as(B, `select * from profiles where id = '${A}'`)).length === 0);
ok('friend cannot read what others share', (await as(B, `select * from friend_links where owner_id <> '${B}'`)).length === 0);
await as(B, `update friend_links set level = 'details' where owner_id = '${A}'`);
r = await see();
ok('friend cannot raise own access', keys(r) === 'at', r);
await as(B, `update friend_links set level = 'yes_no' where viewer_id = '${A}'`);
r = await see();
ok('friend list: name and the level you share', r.friend_id === A && r.display_name === 'Alex' && r.my_level === 'yes_no', r);
ok('friend list: each person sees their own level', (await one(A, 'select * from friends_today()')).my_level === 'times');
await as(B, `update friend_links set level = 'times' where viewer_id = '${A}'`);
await fails('cannot rewrite link owner', 'permission denied', B, `update friend_links set owner_id = '${B}'`);
await fails('cannot insert a link', 'permission denied', C, `insert into friend_links values ('${A}', '${C}', 'details')`);
await share('details');
r = await see();
ok('details: shape, size, and color', keys(r) === 'at,color,shape,size' && r.poops_today[1].shape === 1 && r.poops_today[1].size === 'large', r);

// Paused and off must look exactly the same
await as(A, `update profiles set sharing_paused = true`);
const paused = await see();
ok('pause hides everything', paused.pooped_today === null && paused.last_pooped_at === null && paused.poops_today === null, paused);
await as(A, `update profiles set sharing_paused = false`);
await share('off');
const off = await see();
ok('off and paused look the same', JSON.stringify(off) === JSON.stringify(paused), { off, paused });
await as(A, `update profiles set sharing_paused = true`);
ok('off and paused together look the same', JSON.stringify(await see()) === JSON.stringify(paused));
await as(A, `update profiles set sharing_paused = false`);
await share('times');

// Wrong days and times
await as(A, `update entries set local_day = current_date + 40`);
ok('a wrong local_day does not hide a poop', (await see()).poops_today.length === 2);
await as(A, `update entries set occurred_at = ${hoursAgo(30)}, local_day = (now() at time zone '${noonZone}')::date where kind = 'poop'`);
r = await see();
ok('older poop with a wrong local_day: none today, last time kept', r.pooped_today === false && r.poops_today.length === 0 && r.last_pooped_at !== null, r);
await as(A, poop(entry(4), hoursAgo(-2)));
r = await see();
ok('future poop stays hidden', r.pooped_today === false && r.last_pooped_at < new Date(), r);
await as(A, `select delete_entry('${entry(4)}')`);

await as(A, `insert into entries (id, kind, occurred_at, local_day) values ('${entry(8)}', 'check_in', ${hoursAgo(1)}, current_date)`);
ok('a check-in does not change the last time', (await see()).last_pooped_at.getTime() === r.last_pooped_at.getTime());
await as(A, `select delete_entry('${entry(8)}')`);

// "Today" is the day of the person who logs. One of the two zones differs from UTC at any hour.
for (const [hour, hours, isToday] of [[1, 3, false], [22, 20, true]]) {
	await as(A, `update profiles set time_zone = '${zoneAt(hour)}'`);
	await as(A, `update entries set occurred_at = ${hoursAgo(hours)} where kind = 'poop'`);
	ok(`it is ${hour}:00 for them: a poop from ${hours} hours ago is ${isToday ? 'today' : 'yesterday'}`, (await see()).pooped_today === isToday, await see());
}
await as(A, `update profiles set time_zone = '${noonZone}'`);
await as(A, `update entries set occurred_at = ${hoursAgo(30)} where kind = 'poop'`);

// Color causes
await as(A, `update entries set color_cause = 'unknown' where id = '${e1}'`);
ok('color cause can be "I don\'t know"', (await one(A, `select color_cause from entries where id = '${e1}'`)).color_cause === 'unknown');

// Rejected values
await fails('poop needs shape', 'check constraint', A, `insert into entries (id, kind, occurred_at, local_day) values (gen_random_uuid(), 'poop', now(), current_date)`);
await fails('poop needs size', 'check constraint', A, `insert into entries (id, kind, occurred_at, local_day, shape, color) values (gen_random_uuid(), 'poop', now(), current_date, 4, 'brown')`);
await fails('shape 8 rejected', 'check constraint', A, poop(entry(5), 'now()', { shape: 8 }));
for (const date of ['-infinity', '0001-01-01 BC']) {
	await fails(`${date} rejected, because it would break the friend list of each friend`, 'check constraint', A, poop(entry(5), `'${date}'::timestamptz`));
}
await fails('bad time zone rejected', 'check constraint', A, `update profiles set time_zone = 'Mars/Base'`);
await fails('name with a line break rejected', 'check constraint', A, `update profiles set display_name = E'Alex\\nhi'`);

await fails('a name cannot hide a huge text behind spaces, because every friend downloads it', 'check constraint', A,
	`update profiles set display_name = 'Alex' || repeat(' ', 100000)`);
await as(A, `update entries set on_period = true where id = '${e1}'`);
await as(A, `insert into entries (id, kind, occurred_at, local_day, shape, size, color) select id, kind, occurred_at, local_day, shape, size, color from entries where id = '${e1}'
	on conflict (owner_id, id) do update set shape = excluded.shape`);
ok('an edit from an app that does not know the period keeps it', (await one(A, `select on_period from entries where id = '${e1}'`)).on_period === true);
await fails('a huge list of symptoms is rejected', 'check constraint', A,
	`insert into entries (id, kind, occurred_at, local_day, symptoms) values (gen_random_uuid(), 'check_in', now(), current_date, array_fill('fever'::symptom, array[1000]))`);
await as(A, `insert into entries (id, kind, occurred_at, local_day, symptoms) values ('${entry(9)}', 'check_in', now(), current_date, enum_range(null::symptom))`);
ok('every symptom at once is fine', (await one(A, `select cardinality(symptoms) n from entries where id = '${entry(9)}'`)).n === 15);
await as(A, `select delete_entry('${entry(9)}')`);
await as(A, `insert into entries (id, kind, occurred_at, local_day, shape, size, color)
	select gen_random_uuid(), 'poop', ${hoursAgo(1)} + n * interval '1 second', current_date, 4, 'small', 'yellow' from generate_series(1, 200) n`);
r = await see();
ok('a friend gets the 100 newest poops of a day at most, oldest first',
	r.poops_today.length === 100 && r.poops_today[0].at < r.poops_today[99].at && new Date(r.poops_today[99].at).getTime() === r.last_pooped_at.getTime(), r.poops_today.length);
for (const { id: old } of await as(A, `select id from entries where color = 'yellow'`)) await as(A, `select delete_entry('${old}')`);

// Nobody can fill the disk, or make the friend list of someone else slow.
const checkIns = (from, to) => `insert into entries (id, kind, occurred_at, local_day)
	select gen_random_uuid(), 'check_in', now() - interval '1 day' - n * interval '1 second', current_date from generate_series(${from}, ${to}) n`;
await fails('one request cannot save thousands of entries', 'too_many_changes', A, checkIns(1, 201));
await fails('one request cannot change its own profile thousands of times', 'too_many_changes', A,
	`do $$ begin for n in 1..201 loop update profiles set display_name = 'Alex' where id = '${A}'; end loop; end $$`);
const own = `owner_id = '${A}'`;
const [entriesBefore, deletedBefore] = [await count(`entries where ${own}`), await count(`deleted_entries where ${own}`)];
await db.exec(`alter table entries disable trigger user;
	insert into entries (id, owner_id, kind, occurred_at, local_day)
		select md5('full' || n)::uuid, '${A}', 'check_in', now() - interval '1 day', current_date from generate_series(1, 20000 - ${entriesBefore}) n;
	alter table entries enable trigger user;
	insert into deleted_entries (owner_id, id) select '${A}', gen_random_uuid() from generate_series(1, 199999 - ${deletedBefore})`);
await fails('a full account cannot save more', 'too_many_entries', A, poop(entry(20), 'now()'));
await as(A, poop(e1, hoursAgo(0), { shape: 2, color: 'green' }));
ok('a full account can still change an entry', (await one(A, `select shape from entries where id = '${e1}'`)).shape === 2);
await as(A, `select delete_entry(md5('full1')::uuid)`);
ok('a full account can still delete', await count(`entries where ${own}`) === 19999 && await count(`deleted_entries where ${own}`) === 200000);
await fails('the list of deletions has a limit, and an entry never goes away without a note there', 'too_many_deletions', A, `select delete_entry(md5('full2')::uuid)`);
await as(A, `select delete_entry(md5('full1')::uuid)`);
ok('repeating an old deletion still works', await count(`entries where ${own}`) === 19999);
await as(A, poop(entry(20), 'now()'));
ok('there is room again after a deletion', await count(`entries where ${own}`) === 20000);
await db.exec(`delete from entries where ${own} and (id = '${entry(20)}' or id in (select md5('full' || n)::uuid from generate_series(1, 20000) n));
	delete from deleted_entries where ${own}`);

// Names that hide something
for (const name of ['\u202Etihs', 'Al\u2066ex', '\u200B', '\u200D\u2060', '\u3164', '\u2800', '\u{E0020}', '\u{1D173}', 'Al\u2028ex']) {
	const error = await as(A, 'update profiles set display_name = $1', 'authenticated', [name]).then(() => 'accepted', (error) => error.message);
	ok(`unreadable name refused: ${JSON.stringify(name)}`, error.includes('"display_name_is_readable"'), error);
}

// Offensive names. Each one is refused by its own rule, so the app can say why.
const rename = (user, name) => as(user, 'update profiles set display_name = $1', 'authenticated', [name]);
const nameError = (name) => rename(A, name).then(() => 'accepted', (error) => error.message);
for (const name of [
	'fuck', 'FUCK', 'Fuck You', 'motherfucker', 'MrFuckface', 'F.u-C_k', 'f u c k', 'fu ck', 'Bo fu ck', 'f-u-c-k-s', 'fuuuuck', 'fvck',
	'fu\u0308ck', 'f\u200Buck', '\u200Bfuck', 'ｆｕｃｋ', '𝐟𝐮𝐜𝐤', 'fuсk', 'fück', '   fuck', `${' '.repeat(40)}fuck`,
	'shit', 'S H Í T', '5hit', 'sh1t', '$h!t', '5h17', 'shit99', '99shit', 'big shit', 'SHITS', 'sh.it', 'ѕһіт',
	'Ana B1tch', 'cunt', 'ＣＵＮＴ', 'c-u-n-t', '@sshole', 'assh0le', 'a s s h o l e', 'N1gger', 'n i g g e r', 'f@ggot',
	'Hitler', 'h1tler', 'whore', 'Rapist', 'Pu$$y',
]) {
	const error = await nameError(name);
	ok(`offensive name refused: ${JSON.stringify(name)}`, error.includes('"display_name_is_polite"'), error);
}
for (const name of [
	'Alex', 'Bo', 'Zoë', 'José', "Siobhán O'Brien", 'Jean-Luc', 'Łukasz', 'Søren', 'İpek', 'Nguyễn', '李小明', 'さくら', '민준', 'Анастасия', 'Семён', 'Сергей Щит',
	'Γιώργος', 'محمد', 'علی\u200Cرضا', '👨\u200D👩\u200D👧 Zoë', '🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}', 'दीक्षित', 'Alex 💩', '🏳️‍🌈 Sam', 'K8', 'A.J.', 'Bo 2', 'Al!',
	// Real names and places that hold a listed word, or come close to one.
	'Scunthorpe', 'Matsushita', 'Ashitaka', 'Dikshit', 'Díkshit', 'Shittu', 'Shital', 'Shi T.', 'Shi Ting', 'Josh Ito', 'Cash Ito', 'Acunto',
	'Josef Uckermann', 'F. Uckermann', 'F.Uckermann', 'Wolf Uckert', 'Cass Hollen', 'Cass Hollis', 'Nigel', 'Nigerian Bo', 'Niger', 'Nigella', 'Fuchs', 'Fuk Kwan', 'Phuc Dat', 'Fu Chen', 'Fuke', 'Slutsky',
	'Babitch', 'Whorf', 'Tran Ny', 'Faggioli', 'Fagan', 'The Therapist', 'Hitt', 'Whittler', 'Dick', 'Cockburn', 'Hancock',
	'Van Dyke', 'Kike', 'Semen', 'Gaylord', 'Nazi Moradi', 'Siriporn', 'Cummings', 'Assad', 'Essex', 'Butts', 'Wang', 'Poopy',
]) {
	const error = await nameError(name);
	ok(`normal name accepted: ${JSON.stringify(name)}`, error === 'accepted', error);
}
await fails('a new profile cannot start with an offensive name', '"display_name_is_polite"', A,
	`insert into profiles values ('${A}', 'fuck', 'UTC') on conflict (id) do update set display_name = excluded.display_name`);
await rename(A, 'Alexandra');
ok('friends see a new name at once', (await see()).display_name === 'Alexandra');
await rename(A, 'Alex');
await rename(B, 'Alex').catch(() => {});
ok("cannot rename someone else", (await as(B, `update profiles set display_name = 'x' where id = '${A}' returning id`)).length === 0);
await rename(B, 'Bo');

// A deleted entry stays deleted
await as(A, `select delete_entry('${e2}')`);
await as(A, poop(e2, hoursAgo(0)));
ok('late retry does not bring an entry back', (await as(A, `select * from entries where id = '${e2}'`)).length === 0);
await as(A, `select delete_entry('${entry(6)}')`);
await as(A, `insert into entries (id, kind, occurred_at, local_day) values ('${entry(6)}', 'check_in', now(), current_date), ('${entry(7)}', 'check_in', now(), current_date)`);
ok('deleted before its first upload: only the other entry in the batch is saved',
	(await as(A, `select * from entries where id = '${entry(6)}'`)).length === 0 && (await as(A, `select * from entries where id = '${entry(7)}'`)).length === 1);
ok('a deleted entry keeps its id only', Object.keys(await one(A, 'select * from deleted_entries')).join() === 'owner_id,id');
ok('stranger cannot read deleted ids', (await as(C, 'select * from deleted_entries')).length === 0);
await as(C, `insert into entries (id, kind, occurred_at, local_day) values ('${e2}', 'check_in', now(), current_date)`);
ok('a deleted id does not affect another person', (await as(C, `select * from entries where id = '${e2}'`)).length === 1);
await fails("cannot probe another person's deleted id", 'row-level security', C, `insert into entries (id, owner_id, kind, occurred_at, local_day) values ('${e2}', '${A}', 'check_in', now(), current_date)`);
await fails('cannot delete without delete_entry', 'permission denied', A, 'delete from entries');
await fails('cannot undo a deletion', 'permission denied', A, 'delete from deleted_entries');

// Push tokens
await fails('bad push token rejected', 'token_not_valid', B, `select register_push_token('xyz', false)`);
await as(A, `select register_push_token('${token(1)}', false)`);
await as(B, `select register_push_token('${token(1).toUpperCase()}', true)`);
let tokens = (await db.query('select * from push_tokens')).rows;
ok('a phone that changes users has one owner', tokens.length === 1 && tokens[0].user_id === B && tokens[0].sandbox === true, tokens);
await as(A, `select remove_push_token('${token(1)}')`);
ok("cannot remove another person's token", await count('push_tokens') === 1);
await as(B, `select remove_push_token('${token(1)}')`);
ok('can remove own token', await count('push_tokens') === 0);
for (let n = 1; n <= 12; n++) {
	// Two calls can fall in the same millisecond, and then neither phone is newer.
	await db.exec(`update push_tokens set registered_at = registered_at - interval '1 minute'`);
	await as(B, `select register_push_token('${token(n)}', false)`);
}
tokens = (await db.query('select token from push_tokens')).rows.map((row) => row.token);
ok('only the 10 newest phones are kept', tokens.length === 10 && !tokens.includes(token(2)) && tokens.includes(token(12)), tokens);
await as(null, `select drop_push_tokens(array(select token from push_tokens where token <> '${token(12)}'))`, 'postgres');
ok('dead tokens are dropped', await count('push_tokens') === 1);

// Who gets a push
await resetPushes();
await as(A, poop(entry(20), hoursAgo(0.5)));
let pushes = await claim(A);
ok('first upload: the friend gets one push with a name only', pushes.length === 1 && pushes[0].token === token(12) && pushes[0].sender_name === 'Alex' && Object.keys(pushes[0]).sort().join() === 'sandbox,sender_name,token', pushes);
await db.exec('delete from private.last_pushes');
ok('a second claim sends nothing', (await claim(A)).length === 0);
await as(A, poop(entry(20), hoursAgo(0), { shape: 2 }));
ok('a retry or edit sends nothing', (await claim(A)).length === 0);
await as(A, poop(entry(21), hoursAgo(3)));
await as(A, poop(entry(21), hoursAgo(0)));
ok('a late upload sends nothing, even after an edit to now', (await claim(A)).length === 0);
await as(A, `insert into entries (id, kind, occurred_at, local_day, symptoms) values ('${entry(22)}', 'check_in', now(), current_date, '{fever}')`);
ok('a check-in sends nothing', (await claim(A)).length === 0);
await as(A, poop(entry(23), hoursAgo(-2)));
ok('a future poop sends nothing', (await claim(A)).length === 0);
await as(A, poop(entry(24), hoursAgo(0)));
await as(A, `select delete_entry('${entry(24)}')`);
ok('a deleted poop sends nothing', (await claim(A)).length === 0);
await as(A, poop(entry(25), hoursAgo(0)));
await db.exec(`update entries set occurred_at = now() - interval '61 minutes' where id = '${entry(25)}'`);
ok('a claim that comes too late sends nothing', (await claim(A)).length === 0);

const nextPoop = async (n) => {
	await resetPushes();
	await as(A, poop(entry(n), hoursAgo(0)));
	return claim(A);
};
await as(A, `update profiles set sharing_paused = true`);
ok('paused: no push', (await nextPoop(30)).length === 0);
await as(A, `update profiles set sharing_paused = false`);
await share('off');
ok('off: no push', (await nextPoop(31)).length === 0);
await share('yes_no');
ok('yes_no: no push after the first poop today, because it would reveal a count', (await nextPoop(32)).length === 0);
for (const { id: old } of await as(A, `select id from entries where kind = 'poop'`)) await as(A, `select delete_entry('${old}')`);
ok('yes_no: push for the first poop today', (await nextPoop(33)).length === 1);
for (const [hour, hours, pushed] of [[1, 3, 1], [22, 20, 0]]) {
	for (const { id: old } of await as(A, `select id from entries where kind = 'poop'`)) await as(A, `select delete_entry('${old}')`);
	await as(A, `update profiles set time_zone = '${zoneAt(hour)}'`);
	await as(A, poop(entry(300 + hour), hoursAgo(hours)));
	ok(`yes_no: it is ${hour}:00 for them, so a poop from ${hours} hours ago ${pushed ? 'does not count' : 'counts'} as today`, (await nextPoop(400 + hour)).length === pushed);
}
await as(A, `update profiles set time_zone = '${noonZone}'`);
await share('details');
ok('details: push', (await nextPoop(34)).length === 1);
await as(A, poop(entry(35), hoursAgo(0)));
ok('at most one push in 5 minutes', (await claim(A)).length === 0);
await db.exec(`insert into blocks values ('${B}', '${A}')`);
ok('blocked: no push, even if a link is left over', (await nextPoop(36)).length === 0);
await db.exec('delete from blocks');
await db.exec(`insert into blocks values ('${A}', '${B}')`);
ok('blocked the other way: no push either', (await nextPoop(37)).length === 0);
await db.exec('delete from blocks');

// Reports
await as(C, `select report_user('${A}', 'bad name')`);
ok('report is saved', await count(`reports where reporter_id = '${C}' and reported_id = '${A}'`) === 1);
ok('reporting a missing account looks the same', JSON.stringify(await errorOf(C, `select report_user('${A}', 'x')`)) === JSON.stringify(await errorOf(C, `select report_user('${NOBODY}', 'x')`)));
await fails('empty report rejected', 'reason_not_valid', C, `select report_user('${NOBODY}', ' ')`);
for (let n = 2; n < 10; n++) await as(C, `select report_user('${A}', 'again')`);
await fails('no more than 10 reports a day', 'too_many_reports', C, `select report_user('${A}', 'again')`);
await db.exec(`update reports set created_at = now() - interval '25 hours'`);
await as(C, `select report_user('${A}', 'next day')`);
ok('reports work again the next day', await count('reports') === 11);

// Remove and block
const [spare, spareForC] = [await invite(A), await invite(A)];
await as(A, `select remove_friend('${B}')`);
ok('former friend sees nothing', (await as(B, 'select * from friends_today()')).length === 0 && (await as(A, 'select * from friends_today()')).length === 0);
ok('former friend gets no push', (await nextPoop(40)).length === 0);
await fails('a former friend cannot come back with an older invite', 'invite_not_valid', B, `select accept_invite('${spare}')`);
await fails('and neither can their second account', 'invite_not_valid', C, `select accept_invite('${spareForC}')`);
await befriend();
const older = await invite(A);
await as(A, `update friend_links set level = 'off' where viewer_id = '${B}'`);
await as(B, `select remove_friend('${A}')`);
await fails('leaving and coming back does not undo the level "Nothing"', 'invite_not_valid', B, `select accept_invite('${older}')`);
const untouched = await invite(A);
await as(A, `select remove_friend('${NOBODY}')`);
await as(C, `select accept_invite('${untouched}')`);
ok('removing someone who is not a friend ends no invite', (await as(C, 'select * from friends_today()')).length === 1);
await as(C, `select remove_friend('${A}')`);
await befriend();
ok('a former friend can come back with a new invite, at the default level', (await one(A, 'select * from friends_today()')).my_level === 'times');
const beforeBlock = await invite(A);
await as(A, `select block_user('${B}')`);
await as(A, `select block_user('${B}')`);
ok('block ends friendship both ways', (await as(B, 'select * from friends_today()')).length === 0 && (await as(A, 'select * from friends_today()')).length === 0);
await fails('blocked person cannot re-add', 'invite_not_valid', B, `select accept_invite('${beforeBlock}')`);
await fails('blocker cannot add the blocked person by accident', 'invite_not_valid', A, `select accept_invite('${await invite(B)}')`);
ok('blocked person cannot see the block', (await as(B, 'select * from blocks')).length === 0);
await as(C, `select block_user('${C}')`);
await as(C, `select block_user('${NOBODY}')`);
ok('blocking yourself or a missing account does nothing', await count(`blocks where blocker_id = '${C}'`) === 0);
await as(A, `delete from blocks where blocked_id = '${B}'`);
await fails('an invite from before a block does not work after it', 'invite_not_valid', B, `select accept_invite('${beforeBlock}')`);
await befriend();
ok('the blocker can unblock', (await as(B, 'select * from friends_today()')).length === 1);

// Invite limits
await db.exec('delete from invites');
let last;
for (let n = 0; n < 10; n++) last = await invite(A);
await fails('no more than 10 open invites', 'too_many_invites', A, 'select create_invite()');
await db.exec(`update invites set expires_at = now() - interval '1 minute'`);
await fails('expired invite rejected', 'invite_not_valid', C, `select accept_invite('${last}')`);
await invite(A);
ok('expired invites are removed and free their places', await count('invites') === 1);
ok('an invite lasts 48 hours', await count(`invites where expires_at between now() + interval '47 hours 59 minutes' and now() + interval '48 hours'`) === 1);

// Nothing is open by accident
for (const table of ['profiles', 'entries', 'deleted_entries', 'friend_links', 'invites', 'blocks', 'reports', 'push_tokens']) {
	await fails(`signed out: cannot read ${table}`, 'permission denied', null, `select * from ${table}`, 'anon');
}
for (const table of ['invites', 'reports', 'push_tokens', 'private.new_poops', 'private.last_pushes']) {
	await fails(`signed in: cannot read ${table}`, 'permission denied', C, `select * from ${table}`);
}
const callable = async (role) => (await db.query(`select p.proname from pg_proc p where p.pronamespace = 'public'::regnamespace and has_function_privilege('${role}', p.oid, 'execute') order by 1`)).rows.map((row) => row.proname).join();
ok('signed out: can call nothing', await callable('anon') === '', await callable('anon'));
ok('signed in: can call only the app functions', await callable('authenticated') === 'accept_invite,block_user,create_invite,delete_entry,friends_today,register_push_token,remove_friend,remove_push_token,report_user', await callable('authenticated'));
ok('every table has row level security', await count(`pg_class where relnamespace = 'public'::regnamespace and relkind = 'r' and not relrowsecurity`) === 0);

// The consent screen tells people about everything that is stored. A new table or column needs new words there, and then here.
const consent = Deno.readTextFileSync(new URL('../../PoopPal/Settings/PrivacyPoints.swift', import.meta.url));
const words = {
	profiles: { display_name: 'your name', time_zone: 'time zone', sharing_paused: 'sharing is paused' },
	entries: {
		kind: 'poop and check-in', occurred_at: 'time', local_day: 'time', shape: 'shape', size: 'size', color: 'color',
		color_cause: 'its cause', // Not only "symptoms", because the screen also says that friends never see them.
		symptoms: 'and symptoms',
		on_period: 'on your period',
	},
	deleted_entries: { id: 'random ID' },
	friend_links: { viewer_id: 'your friends', level: 'what you share with each' },
	invites: { code_hash: 'your invites', expires_at: 'your invites', accepted_at: 'your invites' },
	blocks: { blocked_id: 'who you block' },
	reports: { reported_id: 'reports', reported_name: 'the reported name', reason: 'reports', created_at: 'reports' },
	push_tokens: { token: 'address that Apple gives this phone', sandbox: 'address that Apple gives this phone', registered_at: 'address that Apple gives this phone' },
	'private.new_poops': { entry_id: 'have not been told about yet' },
	'private.last_pushes': { sent_at: 'last handled a notification' },
};
// Whose row it is.
const owners = ['id', 'owner_id', 'user_id', 'inviter_id', 'blocker_id', 'reporter_id'];
const stored = (await db.query(`
	select case nspname when 'public' then '' else 'private.' end || relname as table, attname as column
	from pg_attribute join pg_class c on c.oid = attrelid join pg_namespace n on n.oid = relnamespace
	where nspname in ('public', 'private') and relkind = 'r' and attnum > 0 and not attisdropped`)).rows;
const untold = stored.filter(({ table, column }) => {
	const text = words[table]?.[column];
	return text ? !consent.toLowerCase().includes(text.toLowerCase()) : !owners.includes(column);
});
ok('the consent screen lists every table and column', untold.length === 0 && stored.length > 20, untold);
for (const text of ['Supabase', 'email', 'IP address', 'ID from Apple or Google', 'link to its picture', 'password', 'Cloudflare']) ok(`the consent screen names: ${text}`, consent.includes(text));

// Account deletion
await as(A, `select register_push_token('${token(50)}', false)`);
await as(A, poop(entry(50), hoursAgo(0)));
await as(A, `select block_user('${C}')`);
await as(B, `select report_user('${A}', 'x')`);
await as(A, `select report_user('${B}', 'x')`);
const history = (id) => db.exec(`insert into auth.audit_log_entries (id, payload) values
	(gen_random_uuid(), '{"actor_id":"${id}","actor_username":"a@example.com"}'),
	(gen_random_uuid(), '{"actor_id":"other","traits":{"user_id":"${id}"}}')`);
await history(A);
await history(C);
await db.exec(`delete from auth.users where id = '${A}'`);
const historyLeft = (await db.query('select payload::text from auth.audit_log_entries')).rows;
ok('account deletion removes the login history of that person only',
	historyLeft.length === 2 && historyLeft.every((row) => row.payload.includes(C)), historyLeft);
const columns = (await db.query(`
	select conrelid::regclass::text as table, a.attname as column from pg_constraint c
	join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any (c.conkey)
	where c.contype = 'f' and c.confrelid = 'profiles'::regclass`)).rows;
let left = await count(`profiles where id = '${A}'`) + await count(`private.new_poops where owner_id = '${A}'`);
for (const { table, column } of columns) left += await count(`${table} where ${column} = '${A}'`);
ok('account deletion removes all data in every table, except reports about that person', left === 0 && columns.length >= 10, { left, columns });
const kept = (await db.query(`select * from reports where reported_id = '${A}' and reporter_id = '${B}'`)).rows;
ok('a report outlives the account it is about, with the name and the reason', kept.length === 1 && kept[0].reported_name === 'Alex' && kept[0].reason === 'x', kept);
ok('a report goes away with the account that made it', await count(`reports where reporter_id = '${A}'`) === 0);

// Old reports about deleted accounts
await db.exec('delete from reports');
await as(B, `select report_user('${C}', 'old, and the account exists')`);
// One day more or less than a year. A number of days would be wrong in a leap year.
await db.exec(`update reports set created_at = now() - interval '1 year 1 day'`);
await db.exec(`insert into reports (reporter_id, reported_id, reported_name, reason, created_at) values
	('${B}', '${A}', 'Alex', 'old', now() - interval '1 year 1 day'), ('${B}', '${A}', 'Alex', 'newer', now() - interval '1 year' + interval '1 day')`);
await db.exec('select private.forget_old_reports()');
const reasons = (await db.query('select reason from reports order by 1')).rows.map((row) => row.reason).join();
ok('a report about a deleted account goes away after a year, and other reports stay', reasons === 'newer,old, and the account exists', reasons);
if (isSupabase) ok('the database forgets old reports each night', await count(`cron.job where jobname = 'forget-old-reports' and active`) === 1);

// Only the login service may rename its own table, so LocalStackTests covers this on Supabase.
if (!isSupabase) {
	await db.exec('alter table auth.audit_log_entries rename to moved');
	await db.exec(`delete from auth.users where id = '${C}'`);
	ok('a failed cleanup of the login history does not stop the deletion', await count(`profiles where id = '${C}'`) === 0);
}
await db.close();

console.log(bad ? `${bad} FAILED` : 'ALL PASSED');
Deno.exit(bad ? 1 : 0);
