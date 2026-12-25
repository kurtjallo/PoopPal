-- One account could fill the disk of the server for everyone. A friend with millions of check-ins could also
-- make your friend list so slow that it never loads. These limits are far above what a person logs.

-- Finds the poops of a friend without reading the check-ins between them.
create index entries_poops on entries (owner_id, occurred_at desc) where kind = 'poop';

-- An account holds 20,000 entries at most. That is 5 a day for almost 11 years.
create or replace function private.skip_deleted_entry() returns trigger
language plpgsql set search_path = '' as $$
begin
	perform 1 from public.profiles p where p.id = new.owner_id for no key update;
	if exists (select 1 from public.deleted_entries d where d.owner_id = new.owner_id and d.id = new.id) then
		return null;
	end if;
	-- An edit is an upsert, so it gets here too. It must still work when the account is full.
	if (select count(*) from public.entries e where e.owner_id = new.owner_id) >= 20000
		and not exists (select 1 from public.entries e where e.owner_id = new.owner_id and e.id = new.id) then
		raise exception 'too_many_entries';
	end if;
	return new;
end $$;

-- Each deletion leaves an ID, which keeps an old upload from another phone away. 200,000 are 50 a day for almost 11 years.
-- After that, a deletion fails. Without its ID, the entry could come back later, and nobody would know why.
create or replace function delete_entry(entry_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
begin
	perform private.lock_people(array[me]);
	if (select count(*) from public.deleted_entries d where d.owner_id = me) >= 200000
		and not exists (select 1 from public.deleted_entries d where d.owner_id = me and d.id = entry_id) then
		raise exception 'too_many_deletions';
	end if;
	insert into public.deleted_entries (owner_id, id) values (me, entry_id) on conflict do nothing;
	delete from public.entries e where e.owner_id = me and e.id = entry_id;
end $$;

-- A name must have something to see, and must not turn the words around it backwards.
-- The app removes these characters itself. DisplayName.swift has the same rule.
create function private.is_readable(name text) returns boolean
language sql immutable set search_path = '' as $$
	select name !~ '[\u061c\u200e\u200f\u2028-\u202e\u2066-\u2069]'
		and regexp_replace(name, '[\s\u00ad\u034f\u115f\u1160\u17b4\u17b5\u180b-\u180f\u200b-\u200d\u2060-\u206f\u2800\u3164\ufe00-\ufe0f\ufeff\uffa0\ufff0-\ufff8\U0001bca0-\U0001bca3\U0001d173-\U0001d17a\U000e0000-\U000e0fff]', '', 'g') <> ''
$$;
revoke execute on function private.is_readable(text) from public;
grant execute on function private.is_readable(text) to authenticated;
update profiles set display_name = 'Friend' where not private.is_readable(display_name);
alter table profiles add constraint display_name_is_readable check (private.is_readable(display_name));

-- Repeated changes to the same rows also fill the disk, because Postgres keeps the old versions for a while.
-- The app saves one entry in each request.
create function private.limit_batch() returns trigger
language plpgsql set search_path = '' as $$
declare
	n int := coalesce(nullif(current_setting('pooppal.changed_rows', true), ''), '0')::int + 1;
begin
	if n > 200 then
		raise exception 'too_many_changes';
	end if;
	perform set_config('pooppal.changed_rows', n::text, true); -- ends with the transaction
	return new;
end $$;
create trigger limit_batch before insert or update on entries
	for each row execute function private.limit_batch();
create trigger limit_batch before insert or update on profiles
	for each row execute function private.limit_batch();
