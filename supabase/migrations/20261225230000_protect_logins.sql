-- Anyone can sign up with an email that is not theirs and choose a password for it. The code later proves whose email
-- it is, but that password would still be there. So it goes away in the same step. The app then saves the password
-- of the person who typed the code. If that fails, there is no password, and "Forgot password" sets one.
create function private.forget_unproven_password() returns trigger
language plpgsql set search_path = '' as $$
begin
	new.encrypted_password := null;
	return new;
end $$;
create trigger forget_unproven_password before update on auth.users
	for each row when (old.email_confirmed_at is null and new.email_confirmed_at is not null)
	execute function private.forget_unproven_password();

-- The app cannot change the email of an account, but the login service can. A stranger could move their own account
-- to your email, and your first Google login would then open their account.
create function private.refuse_email_change() returns trigger
language plpgsql set search_path = '' as $$
begin
	raise exception 'email_change_not_allowed';
end $$;
create trigger refuse_email_change before update on auth.users
	for each row when (new.email_change is distinct from old.email_change and new.email_change <> '')
	execute function private.refuse_email_change();
