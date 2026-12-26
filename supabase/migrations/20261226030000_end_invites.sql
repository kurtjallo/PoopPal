-- Someone who had a second, unused invite link could become a friend again after a removal, a block, or the level
-- "Nothing", and then start at the level "Times". So the open links of both people end with their friendship.
create or replace function remove_friend(other uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
	-- An accept at the same moment waits, and then finds no link.
	perform private.lock_people(array[auth.uid(), other]);
	delete from public.friend_links
	where (owner_id, viewer_id) in ((auth.uid(), other), (other, auth.uid()));
	if found then
		delete from public.invites i where i.accepted_at is null and i.inviter_id in (auth.uid(), other);
	end if;
end $$;
