-- Friends download a person's name and poops each time they open the app, and Apple gets the name.
-- Without these limits, one person could make the app of every friend download many megabytes.

-- The first check on the name ignores spaces at the ends, so they had no limit. The app sends none.
-- Rows from before the limits are made to fit first, because one such row would stop this whole migration.
-- "Not valid" comes before the change, so no new row can break the limit in between.
alter table profiles add constraint display_name_length check (char_length(display_name) <= 30) not valid;
update profiles set display_name = btrim(display_name) where char_length(display_name) > 30;
alter table profiles validate constraint display_name_length;

-- There are 15 symptoms. The rest is room for new ones. The app never sends one twice.
alter table entries add constraint symptoms_count check (cardinality(symptoms) <= 50) not valid;
update entries set symptoms = array(select distinct unnest(symptoms)) where cardinality(symptoms) > 50;
alter table entries validate constraint symptoms_count;

-- The same as before, except that a friend gets the 100 newest poops of a day at most.
create or replace function friends_today() returns table (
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
		from (
			select * from public.entries
			where owner_id = l.owner_id
				and kind = 'poop'
				and occurred_at <= now() + interval '5 minutes'
				and occurred_at >= private.start_of_today(p.time_zone)
			order by occurred_at desc
			limit 100
		) e
	) today on true
	where l.viewer_id = (select auth.uid())
	order by lower(p.display_name), p.id
$$;
