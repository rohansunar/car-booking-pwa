-- Invitations are not used by the application. Dropping the table also drops its RLS policy.
drop table if exists public.invitations;

update public.permissions set description = 'Change / remove staff' where key = 'staff.manage';
