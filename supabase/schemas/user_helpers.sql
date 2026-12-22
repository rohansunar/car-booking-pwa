-- User profile values live in auth.users metadata after removing public.profiles.
create or replace function public.user_display_name(p_user_id uuid)
returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    nullif(trim(u.raw_user_meta_data->>'display_name'), ''),
    nullif(trim(u.raw_user_meta_data->>'full_name'), ''),
    nullif(split_part(coalesce(u.email, ''), '@', 1), '')
  )
  from auth.users u
  where u.id = p_user_id;
$$;

create or replace function public.user_phone(p_user_id uuid)
returns text
language sql stable security definer set search_path = '' as $$
  select coalesce(
    nullif(trim(u.raw_user_meta_data->>'phone'), ''),
    nullif(trim(u.phone), '')
  )
  from auth.users u
  where u.id = p_user_id;
$$;

revoke all on function public.user_display_name(uuid) from public, anon, authenticated;
revoke all on function public.user_phone(uuid) from public, anon, authenticated;
grant execute on function public.user_display_name(uuid) to service_role;
grant execute on function public.user_phone(uuid) to service_role;
