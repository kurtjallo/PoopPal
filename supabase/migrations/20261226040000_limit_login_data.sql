-- The login service lets everyone who is signed in save any data with their login. The app never does that, but one
-- account could fill the disk for everyone. Google sends about 1 kB: the name, the email, and a link to the picture.
create function private.limit_login_data() returns trigger
language plpgsql set search_path = '' as $$
begin
	raise exception 'too_much_login_data';
end $$;
create trigger limit_login_data before insert or update on auth.users
	for each row when (octet_length(new.raw_user_meta_data::text) > 10000)
	execute function private.limit_login_data();
