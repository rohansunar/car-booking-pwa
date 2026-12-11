-- Provision operator records only; customers are created when someone makes
-- a customer booking, not automatically for every OAuth account.
create or replace function public.ensure_user_operator(p_user_id uuid, p_metadata jsonb, p_email text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  owner_role_id uuid;
  v_operator_id uuid;
  display_name text;
begin
  insert into public.profiles (id, full_name, avatar_url, phone)
  values (p_user_id, p_metadata ->> 'full_name', p_metadata ->> 'avatar_url', p_metadata ->> 'phone')
  on conflict (id) do nothing;

  select r.id into owner_role_id
  from public.roles as r
  where r.scope = 'operator' and r.operator_id is null and r.name = 'Owner' and r.is_system;
  if owner_role_id is null then
    raise exception 'System operator Owner role is missing; apply and seed the role tables first.';
  end if;

  select o.id into v_operator_id
  from public.operators as o
  where o.owner_id = p_user_id
  order by o.created_at, o.id
  limit 1;

  if v_operator_id is null then
    display_name := coalesce(nullif(p_metadata ->> 'operator_name', ''),
                             nullif(p_metadata ->> 'full_name', '') || '''s Operator',
                             'New Operator');
    insert into public.operators (name, owner_id)
    values (display_name, p_user_id)
    returning id into v_operator_id;
  end if;

  insert into public.operator_members (operator_id, user_id, role_id, status)
  values (v_operator_id, p_user_id, owner_role_id, 'active')
  on conflict (operator_id, user_id) do update
    set role_id = excluded.role_id, status = 'active';
end;
$$;

revoke all on function public.ensure_user_operator(uuid, jsonb, text) from public, anon, authenticated;
