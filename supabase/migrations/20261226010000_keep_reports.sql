-- A person who deletes their account must not erase the reports about them.
-- A report now keeps the name at that time, and the ID of an account that can be gone.
-- Reports that a person made still go away with that person's account.
alter table reports drop constraint reports_reported_id_fkey;
alter table reports add column reported_name text;
update reports r set reported_name = p.display_name from profiles p where p.id = r.reported_id;
alter table reports alter column reported_name set not null;

create or replace function report_user(other uuid, reason text) returns void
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
	insert into public.reports (reporter_id, reported_id, reported_name, reason)
	select me, p.id, p.display_name, btrim(report_user.reason) from public.profiles p where p.id = other;
end $$;

-- Nobody needs these reports forever. A year after a report was made, it goes away if the account it is about is gone.
create function private.forget_old_reports() returns void
language sql set search_path = '' as $$
	delete from public.reports r
	where r.created_at < now() - interval '1 year'
		and not exists (select 1 from auth.users u where u.id = r.reported_id)
$$;
revoke execute on function private.forget_old_reports() from public;

-- The database does this itself each night, so it does not depend on anyone using the app.
-- Supabase has pg_cron. The small test databases do not, so privacy.mjs checks on Supabase that the job exists.
do $$ begin
	if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
		create extension if not exists pg_cron;
		perform cron.schedule('forget-old-reports', '17 4 * * *', 'select private.forget_old_reports()');
	end if;
end $$;
