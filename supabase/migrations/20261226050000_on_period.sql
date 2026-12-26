-- "On my period" for one log. Only the owner can read it: friends_today() names each field that friends get, and this is not one.
-- An older app does not send this column, so its edits keep the value.
alter table entries add column on_period boolean not null default false;
