-- The edge function uses these signed claims for authorization without
-- querying operator_members or role_permissions on each vehicle request.
create or replace function public.custom_access_token_hook(event jsonb)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  claims jsonb := event -> 'claims';
  active_operator_ids jsonb;
begin
  select coalesce(jsonb_agg(membership.operator_id::text), '[]'::jsonb)
  into active_operator_ids
  from public.operator_members as membership
  join public.roles as role_row on role_row.id = membership.role_id
  where membership.user_id = (event ->> 'user_id')::uuid
    and membership.status = 'active'
    and role_row.scope = 'operator';

  if jsonb_array_length(active_operator_ids) > 0 then
    claims := jsonb_set(coalesce(claims, '{}'::jsonb), '{user_role}', '"operator"'::jsonb, true);
    claims := jsonb_set(claims, '{operator_ids}', active_operator_ids, true);
  else
    claims := (coalesce(claims, '{}'::jsonb) - 'user_role') - 'operator_ids';
  end if;

  return jsonb_build_object('claims', claims);
end;
$$;

revoke all on function public.custom_access_token_hook(jsonb) from public, anon, authenticated;
grant execute on function public.custom_access_token_hook(jsonb) to supabase_auth_admin;
