-- Give each newly registered auth user a profile, customer record, and their
-- own operator account with the seeded Owner role.
create or replace function public.handle_new_user() returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  operator_role_id uuid;
  operator_name text;
  new_operator_id uuid;
begin
  insert into public.profiles (id, full_name, avatar_url, phone)
  values (
    new.id,
    new.raw_user_meta_data ->> 'full_name',
    new.raw_user_meta_data ->> 'avatar_url',
    new.raw_user_meta_data ->> 'phone'
  )
  on conflict (id) do nothing;

  select id into operator_role_id
  from public.roles
  where scope = 'operator'
    and operator_id is null
    and name = 'Owner'
    and is_system = true;

  if operator_role_id is null then
    raise exception 'System operator Owner role is missing; seed the role tables before creating auth users.';
  end if;

  operator_name := coalesce(
    nullif(new.raw_user_meta_data ->> 'operator_name', ''),
    nullif(new.raw_user_meta_data ->> 'full_name', '') || '''s Operator',
    'New Operator'
  );

  insert into public.operators (name, owner_id)
  values (operator_name, new.id)
  returning id into new_operator_id;

  insert into public.operator_members (operator_id, user_id, role_id)
  values (new_operator_id, new.id, operator_role_id);

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- The auth trigger needs to run before the local sample account is inserted
-- from the seed scripts. Existing sample setup is idempotent with these rows.
