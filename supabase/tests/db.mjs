// A real Postgres engine with the parts of Supabase that the migrations need.
import { PGlite } from 'npm:@electric-sql/pglite@0.6.4';

export async function openDatabase() {
	const db = new PGlite();
	await db.exec(`
		create role anon; create role authenticated; create role service_role bypassrls;
		create schema auth; create table auth.users (id uuid primary key);
		create table auth.audit_log_entries (payload json);
		create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
		grant usage on schema auth, public to anon, authenticated, service_role;
		alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
		alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
	`);
	const folder = new URL('../migrations/', import.meta.url);
	const files = [...Deno.readDirSync(folder)].map((file) => file.name).sort();
	for (const file of files) await db.exec(Deno.readTextFileSync(new URL(file, folder)));

	const as = async (user, sql, role = 'authenticated', params = []) => {
		await db.exec(`select set_config('test.uid', '${user ?? ''}', false); set role ${role}`);
		try {
			return (await db.query(sql, params)).rows;
		} finally {
			await db.exec('reset role');
		}
	};
	return { db, as };
}

// A time zone where it is noon now, so "two hours ago" is always the same day.
const start = Date.now();
const offset = 12 - new Date(start).getUTCHours();
export const noonZone = offset === 0 ? 'Etc/GMT' : `Etc/GMT${offset > 0 ? '-' : '+'}${Math.abs(offset)}`; // Etc names flip the sign
export const hoursAgo = (hours) => `'${new Date(start - hours * 3600e3).toISOString()}'::timestamptz`;

export const poop = (id, when, { shape = 4, color = 'brown', day = `(${when})::date` } = {}) => `
	insert into entries (id, kind, occurred_at, local_day, shape, size, color)
	values ('${id}', 'poop', ${when}, ${day}, ${shape}, 'large', '${color}')
	on conflict (owner_id, id) do update set shape = excluded.shape, color = excluded.color, occurred_at = excluded.occurred_at`;
