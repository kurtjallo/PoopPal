import { PGlite } from 'npm:@electric-sql/pglite@0.6.4';

/** Gives an empty Postgres the parts of Supabase that the migrations need, and then runs the migrations. */
export async function migrate(exec) {
	await exec(`
		create role anon; create role authenticated; create role service_role bypassrls;
		create schema auth; create table auth.users (id uuid primary key, encrypted_password text, email_confirmed_at timestamptz, email_change text, raw_user_meta_data jsonb);
		create table auth.audit_log_entries (id uuid, payload json);
		create function auth.uid() returns uuid language sql stable as
			$$ select (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')::uuid $$;
		grant usage on schema auth, public to anon, authenticated, service_role;
		alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
		alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
	`);
	const folder = new URL('../migrations/', import.meta.url);
	const files = [...Deno.readDirSync(folder)].map((file) => file.name).sort();
	for (const file of files) await exec(Deno.readTextFileSync(new URL(file, folder)));
}

/** A real Postgres engine inside this program. It has one connection only. */
export async function openDatabase() {
	const db = new PGlite();
	await migrate((sql) => db.exec(sql));
	return { db, as: actingOn(db) };
}

/**
 * A complete Supabase that already has the migrations, such as the real project. Everything happens in one
 * transaction that never ends, so closing the connection removes every trace.
 */
export async function openSupabase(address) {
	// The usual error for a bad address repeats it, and it holds the password.
	if (!URL.canParse(address)) throw new Error('POOPPAL_DATABASE_URL is not an address. Special characters in the password must be percent-encoded.');
	const url = new URL(address);
	url.search = ''; // options such as sslmode could turn off the check of the server
	const certificate = Deno.env.get('POOPPAL_DATABASE_CERT');
	const isLocal = url.hostname === '127.0.0.1';
	if (!isLocal && !certificate) throw new Error('POOPPAL_DATABASE_CERT is missing. It is the path of the certificate from the Supabase dashboard.');
	const { default: pg } = await import('npm:pg@8.16.3');
	// The certificate proves that this is the real server, before it gets the password.
	const client = new pg.Client({ connectionString: url.href, ssl: isLocal ? false : { ca: Deno.readTextFileSync(certificate) } });
	await client.connect();
	await client.query('begin');
	// The checks count rows in whole tables, and they lock tables that the app uses.
	if ((await client.query('select 1 from auth.users limit 1')).rowCount) {
		await client.end();
		throw new Error('This project has users already. The checks work only before the first sign-in. Nothing was changed.');
	}
	// An error would end the whole transaction, so each step can be undone alone.
	const step = async (sql, params) => {
		await client.query('savepoint step');
		try {
			return await client.query(sql, params);
		} catch (error) {
			await client.query('rollback to step');
			throw error;
		}
	};
	const db = { exec: (sql) => step(sql), query: step, close: () => client.end() };
	return { db, as: actingOn(db) };
}

/** Runs SQL as one person, with the login that the web API would pass on. */
const actingOn = (db) => async (user, sql, role = 'authenticated', params = []) => {
	const claims = user ? JSON.stringify({ sub: user, role }) : '';
	// Each call stands for one request, so it also starts the count of changed rows again.
	await db.exec(`select set_config('request.jwt.claims', '${claims}', false), set_config('pooppal.changed_rows', '', false); set role ${role}`);
	try {
		return (await db.query(sql, params)).rows;
	} finally {
		await db.exec('reset role');
	}
};

const start = Date.now();
/** A time zone where the local time is between `hour` and one hour later. */
export const zoneAt = (hour) => {
	let offset = hour - new Date(start).getUTCHours();
	if (offset < -12) offset += 24;
	if (offset > 14) offset -= 24;
	return offset === 0 ? 'Etc/GMT' : `Etc/GMT${offset > 0 ? '-' : '+'}${Math.abs(offset)}`; // Etc names flip the sign
};
// It is noon there now, so "two hours ago" is always the same day.
export const noonZone = zoneAt(12);
export const hoursAgo = (hours) => `'${new Date(start - hours * 3600e3).toISOString()}'::timestamptz`;

export const poop = (id, when, { shape = 4, color = 'brown', day = `(${when})::date` } = {}) => `
	insert into entries (id, kind, occurred_at, local_day, shape, size, color)
	values ('${id}', 'poop', ${when}, ${day}, ${shape}, 'large', '${color}')
	on conflict (owner_id, id) do update set shape = excluded.shape, color = excluded.color, occurred_at = excluded.occurred_at`;
