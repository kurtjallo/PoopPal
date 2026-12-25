-- Rule: raw entries are readable by their owner only. Friends get data
-- through one function, friends_today(), which applies the sharing level.
--
-- Locking a person's profile row makes steps that touch that person take turns.
-- Limits, deletes, invites, and blocks depend on it. Two people are locked in id order.

create type entry_kind as enum ('poop', 'check_in');
create type stool_color as enum ('brown', 'green', 'yellow', 'red', 'black', 'pale');
create type stool_size as enum ('small', 'medium', 'large');
create type color_cause as enum ('food', 'medicine', 'unknown');
create type symptom as enum (
	'straining', 'unfinished', 'visible_blood', 'tarry',
	'mild_pain', 'severe_pain', 'fever', 'high_fever', 'vomiting',
	'cannot_pass_gas', 'lower_back_pain', 'weight_loss',
	'dehydration', 'faint', 'confusion'
);
-- Order matters: each level includes the levels before it.
create type share_level as enum ('off', 'yes_no', 'times', 'details');

create schema private;

create function private.is_time_zone(name text) returns boolean
language sql stable set search_path = '' as $$
	select exists (select 1 from pg_catalog.pg_timezone_names z where z.name = $1)
$$;

create function private.start_of_today(zone text) returns timestamptz
language sql stable set search_path = '' as $$
	select date_trunc('day', now() at time zone zone) at time zone zone
$$;

-- Refuses offensive words in the name that friends see. The list is short on purpose. People can report the rest.
-- It sees through accents, look-alike characters, repeated letters, and separators, as in "F.ü-c k".
-- Most words count only on their own, because real names hold them: Scunthorpe, Matsushita, Dikshit.
create function private.is_polite(name text) returns boolean
language sql immutable set search_path = '' as $$
	with plain as (
		select lower(translate(
			-- Splits accents, wide letters, and other styles into plain letters, then drops the accents and invisible characters.
			regexp_replace(
				normalize(left(btrim(name), 30), nfkd),
				'[\u00ad\u0300-\u036f\u200b-\u200f\u202a-\u202e\u2060-\u206f\u20d0-\u20ff\ufe00-\ufe0f\ufeff]', '', 'g'
			),
			-- Cyrillic, Greek, and other letters that look like ours
			'авсԁеһнікморгѕтухԝ' ||
			'АВСЕНІКМОРЅТУХ' ||
			'αεικορτυνωϲ' ||
			'ΑΒΕΗΙΚΜΝΟΡΤΥΧ' ||
			'ıɩɑɡøØłŁđĐħĦŧŦ',
			'abcdehhikmoprstyxw' ||
			'abcehikmopstyx' ||
			'aeikoptuvwc' ||
			'abehikmnoptyx' ||
			'iiagoollddhhtt'
		)) as text
	), words as (
		select word, false as anywhere from unnest(array[
			'arsehole', 'asshole', 'bitch', 'bullshit', 'chink', 'cunt', 'dickhead', 'hitler', 'nigga', 'pedophile',
			'pussy', 'rapist', 'retard', 'shit', 'shithead', 'slut', 'twat', 'wanker', 'whore'
		]) word
		union all
		-- No real name holds these, so they also count inside a longer word.
		select word, true from unnest(array['cocksucker', 'faggot', 'fuck', 'nigger']) word
	), spelled as (
		select anywhere, array_agg(case letter
			when 'a' then '[a4@]+' when 'e' then '[e3]+' when 'g' then '[g9]+' when 'i' then '[i1l!|]+' when 'l' then '[l1i|]+'
			when 'o' then '[o0]+' when 's' then '[s5$]+' when 't' then '[t7+]+' when 'u' then '[uv]+' else letter || '+'
		end order by position) as letters
		from words, unnest(string_to_array(word, null)) with ordinality as l (letter, position)
		group by word, anywhere
	)
	select not exists (
		select 1 from plain, spelled
		-- Split letters must stand alone, because Josef Uckermann is a name.
		where case when anywhere then text ~ array_to_string(letters, '')
				or text ~ ('(^|[^a-z])' || array_to_string(letters, '[^a-z]*') || '(e?s)?($|[^a-z])')
			-- Spaces count only between all letters ("s h i t"), because Shi T. is a name.
			else text ~ ('(^|[^a-z])(' || array_to_string(letters, '[^a-z ]*') || '|' || array_to_string(letters, '[^a-z]+')
				|| ')(e?s)?($|[^a-z])')
		end
	)
$$;

create table profiles (
	id uuid primary key references auth.users (id) on delete cascade,
	display_name text not null check (
		char_length(btrim(display_name)) between 1 and 30
		and display_name !~ '[[:cntrl:]]' -- the name appears in notifications
	),
	constraint display_name_is_polite check (private.is_polite(display_name)), -- the app looks for this name
	time_zone text not null check (private.is_time_zone(time_zone)),
	sharing_paused boolean not null default false
);

-- The login service can keep its own history, with the email of each person. Without this step,
-- that history would stay after the account is gone. A failure must not stop the deletion,
-- so it becomes a warning in the Postgres logs. supabase/setup.sh also counts what is left.
create function private.forget_login_history() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
	delete from auth.audit_log_entries a
	where a.payload ->> 'actor_id' = old.id::text or a.payload -> 'traits' ->> 'user_id' = old.id::text;
	return null;
exception when others then
	raise warning 'login history of a deleted account was not removed (%)', sqlstate; -- no personal data
	return null;
end $$;
create trigger forget_login_history after delete on auth.users
	for each row execute function private.forget_login_history();

create table entries (
	id uuid not null, -- made on the phone, so a retried upload cannot create a duplicate
	owner_id uuid not null default auth.uid() references profiles (id) on delete cascade,
	kind entry_kind not null,
	occurred_at timestamptz not null check (occurred_at >= '0001-01-01 00:00Z'), -- the app cannot read an older date, and one would break the list of each friend
	local_day date not null, -- for the owner's phone only; the server never trusts it
	shape smallint check (shape between 1 and 7),
	size stool_size,
	color stool_color,
	color_cause color_cause,
	symptoms symptom[] not null default '{}',
	primary key (owner_id, id), -- nobody can overwrite, block, or detect another person's entry
	check (
		(kind = 'poop' and shape is not null and size is not null and color is not null)
		or (kind = 'check_in' and shape is null and size is null and color is null and color_cause is null)
	)
);
create index on entries (owner_id, occurred_at desc);

-- Ids only, so an old upload that arrives late cannot bring an entry back.
create table deleted_entries (
	owner_id uuid not null references profiles (id) on delete cascade,
	id uuid not null,
	primary key (owner_id, id)
);

-- One row per direction. A friendship is two rows, each with its own level.
create table friend_links (
	owner_id uuid not null references profiles (id) on delete cascade,
	viewer_id uuid not null references profiles (id) on delete cascade,
	level share_level not null default 'times',
	primary key (owner_id, viewer_id),
	check (owner_id <> viewer_id)
);
create index on friend_links (viewer_id);

create table invites (
	code_hash bytea primary key,
	inviter_id uuid not null references profiles (id) on delete cascade,
	expires_at timestamptz not null default now() + interval '48 hours',
	accepted_at timestamptz
);
create index on invites (inviter_id);

create table blocks (
	blocker_id uuid not null references profiles (id) on delete cascade,
	blocked_id uuid not null references profiles (id) on delete cascade,
	primary key (blocker_id, blocked_id),
	check (blocker_id <> blocked_id)
);
create index on blocks (blocked_id);

create table reports (
	id uuid primary key default gen_random_uuid(),
	reporter_id uuid not null references profiles (id) on delete cascade,
	reported_id uuid not null references profiles (id) on delete cascade,
	reason text not null check (char_length(reason) between 1 and 500),
	created_at timestamptz not null default now()
);

create index on reports (reporter_id, created_at);
create index on reports (reported_id);

create table push_tokens (
	token text primary key check (token ~ '^[0-9a-f]{64,200}$'),
	user_id uuid not null references profiles (id) on delete cascade,
	sandbox boolean not null, -- true for builds that Xcode installs
	registered_at timestamptz not null default now()
);
create index on push_tokens (user_id);

-- First uploads that friends have not been told about yet.
create table private.new_poops (
	owner_id uuid not null,
	entry_id uuid not null,
	primary key (owner_id, entry_id),
	foreign key (owner_id, entry_id) references entries (owner_id, id) on delete cascade
);

create table private.last_pushes (
	owner_id uuid primary key references profiles (id) on delete cascade,
	sent_at timestamptz not null
);

-- Table access: start from nothing, then grant only what the app needs.
alter table profiles enable row level security;
alter table entries enable row level security;
alter table deleted_entries enable row level security;
alter table friend_links enable row level security;
alter table invites enable row level security;
alter table blocks enable row level security;
alter table reports enable row level security;
alter table push_tokens enable row level security;

revoke all on profiles, entries, deleted_entries, friend_links, invites, blocks, reports, push_tokens
	from anon, authenticated;
grant select, insert, update on profiles to authenticated;
grant select, insert, update on entries to authenticated; -- delete only through delete_entry()
grant select on deleted_entries to authenticated;
grant select, update (level) on friend_links to authenticated;
grant select, delete on blocks to authenticated;

create policy own_profile on profiles to authenticated
	using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy own_entries on entries to authenticated
	using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy own_deleted_entries on deleted_entries for select to authenticated
	using (owner_id = (select auth.uid()));
create policy own_links on friend_links to authenticated
	using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy own_blocks on blocks to authenticated
	using (blocker_id = (select auth.uid()));

create function private.lock_people(people uuid[]) returns void
language plpgsql set search_path = '' as $$
begin
	perform 1 from public.profiles p where p.id = any (people) order by p.id for no key update;
end $$;

create function private.require_profile() returns uuid
language plpgsql set search_path = '' as $$
begin
	if not exists (select 1 from public.profiles p where p.id = auth.uid()) then
		raise exception 'profile_required';
	end if;
	return auth.uid();
end $$;

-- Runs with the caller's own access, so it cannot answer questions about other people's entries.
create function private.skip_deleted_entry() returns trigger
language plpgsql set search_path = '' as $$
begin
	perform 1 from public.profiles p where p.id = new.owner_id for no key update;
	if exists (select 1 from public.deleted_entries d where d.owner_id = new.owner_id and d.id = new.id) then
		return null;
	end if;
	return new;
end $$;
create trigger skip_deleted_entry before insert on entries
	for each row execute function private.skip_deleted_entry();

-- An upsert that finds an existing row counts as an update, so edits and retries never get here.
create function private.remember_new_poop() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
	if new.occurred_at > now() - interval '1 hour' then
		insert into private.new_poops (owner_id, entry_id) values (new.owner_id, new.id);
	end if;
	return null;
end $$;
create trigger remember_new_poop after insert on entries
	for each row when (new.kind = 'poop') execute function private.remember_new_poop();

create function delete_entry(entry_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
begin
	perform private.lock_people(array[me]);
	insert into public.deleted_entries (owner_id, id) values (me, entry_id) on conflict do nothing;
	delete from public.entries e where e.owner_id = me and e.id = entry_id;
end $$;

-- The only way to see anything about a friend.
-- "Today" comes from the time of each poop and the owner's time zone, not from local_day.
-- Five minutes of tolerance covers a phone clock that runs fast.
create function friends_today() returns table (
	friend_id uuid,
	display_name text,
	my_level share_level, -- what you share with them
	pooped_today boolean, -- null means "not sharing"
	last_pooped_at timestamptz,
	poops_today jsonb -- [{at, shape, size, color}], oldest first
)
language sql stable security definer set search_path = '' as $$
	select
		p.id,
		p.display_name,
		mine.level,
		case when s.level >= 'yes_no' then today.poops is not null end,
		case when s.level >= 'times' then (
			select max(e.occurred_at) from public.entries e
			where e.owner_id = l.owner_id and e.kind = 'poop' and e.occurred_at <= now() + interval '5 minutes'
		) end,
		case when s.level >= 'times' then coalesce(today.poops, '[]'::jsonb) end
	from public.friend_links l
	join public.friend_links mine on mine.owner_id = l.viewer_id and mine.viewer_id = l.owner_id
	join public.profiles p on p.id = l.owner_id
	cross join lateral (
		select case when p.sharing_paused then 'off'::public.share_level else l.level end as level
	) s
	left join lateral (
		select jsonb_agg(
			case when s.level >= 'details'
				then jsonb_build_object('at', e.occurred_at, 'shape', e.shape, 'size', e.size, 'color', e.color)
				else jsonb_build_object('at', e.occurred_at)
			end
			order by e.occurred_at
		) as poops
		from public.entries e
		where e.owner_id = l.owner_id
			and e.kind = 'poop'
			and e.occurred_at <= now() + interval '5 minutes'
			and e.occurred_at >= private.start_of_today(p.time_zone)
	) today on true
	where l.viewer_id = (select auth.uid())
	order by lower(p.display_name), p.id
$$;

create function create_invite() returns text
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
	code text := replace(gen_random_uuid()::text, '-', '');
begin
	perform private.lock_people(array[me]);
	delete from public.invites i
	where i.inviter_id = me and (i.accepted_at is not null or i.expires_at <= now());
	if (select count(*) from public.invites i where i.inviter_id = me) >= 10 then
		raise exception 'too_many_invites';
	end if;
	insert into public.invites (code_hash, inviter_id)
	values (sha256(convert_to(code, 'UTF8')), me);
	return code;
end $$;

create function accept_invite(code text) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
	hash bytea := sha256(convert_to(code, 'UTF8'));
	inviter uuid;
begin
	select i.inviter_id into inviter from public.invites i where i.code_hash = hash;
	perform private.lock_people(array[me, inviter]);

	-- One statement claims the invite, so two people cannot both use it.
	update public.invites i set accepted_at = now()
	where i.code_hash = hash
		and i.accepted_at is null
		and i.expires_at > now()
		and i.inviter_id <> me
		and not exists (
			select 1 from public.blocks b
			where (b.blocker_id, b.blocked_id) in ((me, i.inviter_id), (i.inviter_id, me))
		);
	-- One error for every cause, so it does not reveal a block or a used invite.
	if not found then
		raise exception 'invite_not_valid';
	end if;

	insert into public.friend_links (owner_id, viewer_id)
	values (me, inviter), (inviter, me)
	on conflict do nothing;
end $$;

create function remove_friend(other uuid) returns void
language sql security definer set search_path = '' as $$
	delete from public.friend_links
	where (owner_id, viewer_id) in ((auth.uid(), other), (other, auth.uid()))
$$;

-- Neither function fails for an id that has no account. The caller can still see that no block row
-- appeared. Ids are random and only friends receive them, and keeping rows for deleted accounts
-- would be worse.
create function block_user(other uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
begin
	perform private.lock_people(array[me, other]);
	insert into public.blocks (blocker_id, blocked_id)
	select me, p.id from public.profiles p where p.id = other and p.id <> me
	on conflict do nothing;
	perform public.remove_friend(other);
end $$;

create function report_user(other uuid, reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
begin
	perform private.lock_people(array[me]);
	if reason is null or char_length(btrim(reason)) not between 1 and 500 then
		raise exception 'reason_not_valid';
	end if;
	if (
		select count(*) from public.reports r
		where r.reporter_id = me and r.created_at > now() - interval '1 day'
	) >= 10 then
		raise exception 'too_many_reports';
	end if;
	insert into public.reports (reporter_id, reported_id, reason)
	select me, p.id, btrim(report_user.reason) from public.profiles p where p.id = other;
end $$;

-- A phone has one token. Registering it again moves it to whoever is signed in now.
create function register_push_token(device_token text, is_sandbox boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := private.require_profile();
begin
	perform private.lock_people(array[me]);
	if device_token is null or is_sandbox is null or lower(device_token) !~ '^[0-9a-f]{64,200}$' then
		raise exception 'token_not_valid';
	end if;
	insert into public.push_tokens (token, user_id, sandbox)
	values (lower(device_token), me, is_sandbox)
	on conflict (token) do update
		set user_id = excluded.user_id, sandbox = excluded.sandbox, registered_at = now();
	delete from public.push_tokens t where t.token in (
		select old.token from public.push_tokens old where old.user_id = me
		order by old.registered_at desc offset 10
	);
end $$;

create function remove_push_token(device_token text) returns void
language sql security definer set search_path = '' as $$
	delete from public.push_tokens t where t.token = lower(device_token) and t.user_id = auth.uid()
$$;

-- For the notify-friends function only. Returns each phone to notify, once per new poop.
create function claim_pushes(sender uuid) returns table (token text, sandbox boolean, sender_name text)
language plpgsql security definer set search_path = '' as $$
declare
	fresh uuid[];
	first_today boolean;
begin
	with claimed as (
		delete from private.new_poops n where n.owner_id = sender returning n.entry_id
	)
	select array_agg(e.id) into fresh
	from claimed c join public.entries e on e.owner_id = sender and e.id = c.entry_id
	where e.kind = 'poop'
		and e.occurred_at between now() - interval '1 hour' and now() + interval '5 minutes';
	if fresh is null then
		return;
	end if;

	insert into private.last_pushes as last (owner_id, sent_at) values (sender, now())
	on conflict (owner_id) do update set sent_at = now()
		where last.sent_at <= now() - interval '5 minutes';
	if not found then
		return;
	end if;

	-- A yes_no friend must not learn a count from the number of notifications.
	select bool_and(e.id = any (fresh)) into first_today
	from public.entries e join public.profiles p on p.id = e.owner_id
	where e.owner_id = sender
		and e.kind = 'poop'
		and e.occurred_at <= now() + interval '5 minutes'
		and e.occurred_at >= private.start_of_today(p.time_zone);

	return query
	select t.token, t.sandbox, p.display_name
	from public.friend_links l
	join public.profiles p on p.id = l.owner_id
	join public.push_tokens t on t.user_id = l.viewer_id
	where l.owner_id = sender
		and not p.sharing_paused
		and (l.level >= 'times' or (l.level = 'yes_no' and first_today))
		and not exists (
			select 1 from public.blocks b
			where (b.blocker_id, b.blocked_id) in ((l.owner_id, l.viewer_id), (l.viewer_id, l.owner_id))
		);
end $$;

create function drop_push_tokens(dead text[]) returns void
language sql security definer set search_path = '' as $$
	delete from public.push_tokens t where t.token = any (dead)
$$;

revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema private from public;
grant usage on schema private to authenticated;
grant execute on function private.is_time_zone(text), private.is_polite(text) to authenticated;
grant execute on function friends_today(), create_invite(), accept_invite(text), remove_friend(uuid),
	block_user(uuid), report_user(uuid, text), delete_entry(uuid),
	register_push_token(text, boolean), remove_push_token(text) to authenticated;
grant execute on function claim_pushes(uuid), drop_push_tokens(text[]) to service_role;
