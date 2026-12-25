-- Draft database for the poop tracker (Supabase Postgres).
-- Rule: raw entries are readable by their owner only. Friends get data
-- through one function, friends_today(), which applies the sharing level.

create type entry_kind as enum ('poop', 'check_in');
create type stool_color as enum ('brown', 'green', 'yellow', 'red', 'black', 'pale');
create type stool_size as enum ('small', 'medium', 'large');
create type color_cause as enum ('food', 'medicine');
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

create table profiles (
	id uuid primary key references auth.users (id) on delete cascade,
	display_name text not null check (char_length(btrim(display_name)) between 1 and 30),
	time_zone text not null check (private.is_time_zone(time_zone)),
	sharing_paused boolean not null default false
);

create table entries (
	id uuid primary key, -- made on the phone, so a retried upload cannot create a duplicate
	owner_id uuid not null default auth.uid() references profiles (id) on delete cascade,
	kind entry_kind not null,
	occurred_at timestamptz not null,
	local_day date not null, -- the calendar day on the owner's clock
	shape smallint check (shape between 1 and 7),
	size stool_size,
	color stool_color,
	color_cause color_cause,
	symptoms symptom[] not null default '{}',
	check (
		(kind = 'poop' and shape is not null and size is not null and color is not null)
		or (kind = 'check_in' and shape is null and size is null and color is null and color_cause is null)
	)
);
create index on entries (owner_id, occurred_at desc);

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

create table blocks (
	blocker_id uuid not null references profiles (id) on delete cascade,
	blocked_id uuid not null references profiles (id) on delete cascade,
	primary key (blocker_id, blocked_id)
);

create table reports (
	id uuid primary key default gen_random_uuid(),
	reporter_id uuid not null default auth.uid() references profiles (id) on delete cascade,
	reported_id uuid not null references profiles (id) on delete cascade,
	reason text not null check (char_length(reason) between 1 and 500),
	created_at timestamptz not null default now()
);

-- Table access: start from nothing, then grant only what the app needs.
alter table profiles enable row level security;
alter table entries enable row level security;
alter table friend_links enable row level security;
alter table invites enable row level security;
alter table blocks enable row level security;
alter table reports enable row level security;

revoke all on profiles, entries, friend_links, invites, blocks, reports from anon, authenticated;
grant select, insert, update on profiles to authenticated;
grant select, insert, update, delete on entries to authenticated;
grant select, update (level) on friend_links to authenticated;
grant select, delete on blocks to authenticated;
grant insert (reported_id, reason) on reports to authenticated;

create policy own_profile on profiles to authenticated
	using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy own_entries on entries to authenticated
	using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy own_links on friend_links to authenticated
	using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
create policy own_blocks on blocks to authenticated
	using (blocker_id = (select auth.uid()));
create policy own_reports on reports for insert to authenticated
	with check (reporter_id = (select auth.uid()));

-- The only way to see anything about a friend.
create function friends_today() returns table (
	friend_id uuid,
	display_name text,
	pooped_today boolean, -- null means "not sharing"
	last_pooped_at timestamptz,
	poops_today jsonb -- [{at, shape, size, color}], oldest first
)
language sql stable security definer set search_path = '' as $$
	select
		p.id,
		p.display_name,
		case when s.level >= 'yes_no' then today.poops is not null end,
		case when s.level >= 'times' then (
			select max(e.occurred_at) from public.entries e
			where e.owner_id = l.owner_id and e.kind = 'poop' and e.occurred_at <= now()
		) end,
		case when s.level >= 'times' then coalesce(today.poops, '[]'::jsonb) end
	from public.friend_links l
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
			and e.occurred_at <= now()
			and e.local_day = (now() at time zone p.time_zone)::date
	) today on true
	where l.viewer_id = (select auth.uid())
$$;

create function create_invite() returns text
language plpgsql security definer set search_path = '' as $$
declare
	code text := replace(gen_random_uuid()::text, '-', '');
begin
	insert into public.invites (code_hash, inviter_id)
	values (sha256(convert_to(code, 'UTF8')), auth.uid());
	return code;
end $$;

create function accept_invite(code text) returns void
language plpgsql security definer set search_path = '' as $$
declare
	me uuid := auth.uid();
	inviter uuid;
begin
	-- One statement claims the invite, so two people cannot both use it.
	update public.invites i set accepted_at = now()
	where i.code_hash = sha256(convert_to(code, 'UTF8'))
		and i.accepted_at is null
		and i.expires_at > now()
		and i.inviter_id <> me
		and not exists (
			select 1 from public.blocks b
			where (b.blocker_id, b.blocked_id) in ((me, i.inviter_id), (i.inviter_id, me))
		)
	returning i.inviter_id into inviter;

	if inviter is null then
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

create function block_user(other uuid) returns void
language sql security definer set search_path = '' as $$
	insert into public.blocks (blocker_id, blocked_id) values (auth.uid(), other)
	on conflict do nothing;
	delete from public.friend_links
	where (owner_id, viewer_id) in ((auth.uid(), other), (other, auth.uid()))
$$;

revoke execute on function friends_today(), create_invite(), accept_invite(text),
	remove_friend(uuid), block_user(uuid) from public, anon;
grant execute on function friends_today(), create_invite(), accept_invite(text),
	remove_friend(uuid), block_user(uuid) to authenticated;
grant usage on schema private to authenticated;
