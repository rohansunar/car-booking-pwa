-- Customer accounts for guest bookings. See Developer_Readme.md (Customer accounts).

create or replace function public.find_user_id_by_email(p_email text)
returns uuid
language sql stable security definer set search_path = '' as $$
  select u.id from auth.users u
  where lower(u.email) = lower(trim(p_email)) and not u.is_sso_user
  limit 1;
$$;

-- Gives the account the Customer role. The booking form is not verified, so the
-- only thing it may add to an account is a phone number where there is none.
create or replace function public.register_customer(p_user uuid, p_phone text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_role_id uuid;
begin
  select id into v_role_id from roles
   where scope = 'customer' and operator_id is null and name = 'Customer' and is_system;
  if v_role_id is null then raise exception 'system Customer role is missing'; end if;

  insert into customers (user_id, role_id) values (p_user, v_role_id)
  on conflict (user_id) do nothing;

  -- Kept apart from the 'phone' key so it never becomes an operator's own number.
  update auth.users
     set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
           || jsonb_build_object('customer_phone', trim(p_phone))
   where id = p_user
     and public.user_phone(p_user) is null
     and nullif(trim(raw_user_meta_data->>'customer_phone'), '') is null
     and nullif(trim(p_phone), '') is not null;
end $$;

create or replace function public.booking_contacts(p_booking_ids uuid[])
returns table (booking_id uuid, name text, phone text, email text)
language sql stable security definer set search_path = public as $$
  select b.id,
         public.user_display_name(b.customer_id),
         coalesce(public.user_phone(b.customer_id), u.raw_user_meta_data->>'customer_phone'),
         u.email::text
  from bookings b
  left join auth.users u on u.id = b.customer_id
  where b.id = any(p_booking_ids);
$$;

revoke all on function public.find_user_id_by_email(text) from public, anon, authenticated;
revoke all on function public.register_customer(uuid, text) from public, anon, authenticated;
revoke all on function public.booking_contacts(uuid[]) from public, anon, authenticated;
grant execute on function public.find_user_id_by_email(text) to service_role;
grant execute on function public.register_customer(uuid, text) to service_role;
grant execute on function public.booking_contacts(uuid[]) to service_role;
