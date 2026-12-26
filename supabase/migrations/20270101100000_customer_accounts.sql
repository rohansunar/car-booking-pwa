-- Guest booking contact details move to auth.users, with a Customer role, so a
-- later customer login uses the same accounts.

-- Table: public.customers
-- One row per auth user who has booked as a customer. Contact details live in
-- auth.users; this only records the customer role.
create table public.customers (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  role_id    uuid not null references public.roles(id),
  created_at timestamptz not null default now()
);

alter table public.customers enable row level security;

alter table public.bookings add column customer_id uuid references auth.users(id);
alter table public.bookings alter column customer_name drop not null;
alter table public.bookings add constraint bookings_customer_check
  check (customer_id is not null or customer_name is not null);
create index bookings_customer_id_idx on public.bookings (customer_id);

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Accounts created for a guest booking are customers, not operators. Signing in
  -- as an operator later still provisions one (provision_current_user_operator).
  if new.raw_user_meta_data->>'account_type' is distinct from 'customer' then
    perform public.ensure_user_operator(new.id, new.raw_user_meta_data, new.email);
  end if;
  return new;
end $$;

create or replace function public.find_user_id_by_email(p_email text)
returns uuid
language sql stable security definer set search_path = '' as $$
  select u.id from auth.users u
  where lower(u.email) = lower(trim(p_email)) and not u.is_sso_user
  limit 1;
$$;

-- Links a booking to its customer account, gives the account the Customer role,
-- and clears the booking's contact fields that only repeat the account. A field
-- that differs (a new phone number, a relative's name) stays on the booking.
-- The account itself is never changed: the booking form is not verified.
create or replace function public.attach_booking_customer(p_booking uuid, p_user uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_role_id uuid;
  v_email text;
begin
  select id into v_role_id from roles
   where scope = 'customer' and operator_id is null and name = 'Customer' and is_system;
  if v_role_id is null then raise exception 'system Customer role is missing'; end if;

  select email into v_email from auth.users where id = p_user;
  if not found then raise exception 'customer account not found'; end if;

  insert into customers (user_id, role_id) values (p_user, v_role_id)
  on conflict (user_id) do nothing;

  update bookings set
    customer_id = p_user,
    customer_name = nullif(customer_name, public.user_display_name(p_user)),
    customer_phone = nullif(customer_phone, public.user_phone(p_user)),
    customer_email = case when lower(customer_email) = lower(v_email) then null else customer_email end
  where id = p_booking and customer_id is null;
end $$;

-- A booking's contact details: its own values first, then the customer account's.
create or replace function public.booking_contacts(p_booking_ids uuid[])
returns table (booking_id uuid, name text, phone text, email text)
language sql stable security definer set search_path = public as $$
  select b.id,
         coalesce(b.customer_name, public.user_display_name(b.customer_id)),
         coalesce(b.customer_phone, public.user_phone(b.customer_id)),
         coalesce(b.customer_email, u.email::text)
  from bookings b
  left join auth.users u on u.id = b.customer_id
  where b.id = any(p_booking_ids);
$$;

revoke all on function public.find_user_id_by_email(text) from public, anon, authenticated;
revoke all on function public.attach_booking_customer(uuid, uuid) from public, anon, authenticated;
revoke all on function public.booking_contacts(uuid[]) from public, anon, authenticated;
grant execute on function public.find_user_id_by_email(text) to service_role;
grant execute on function public.attach_booking_customer(uuid, uuid) to service_role;
grant execute on function public.booking_contacts(uuid[]) to service_role;

-- Link earlier bookings to accounts that already exist. Their contact details
-- are left as they are.
update public.bookings b set customer_id = public.find_user_id_by_email(b.customer_email)
 where b.customer_email is not null
   and public.find_user_id_by_email(b.customer_email) is not null;

insert into public.customers (user_id, role_id)
select distinct b.customer_id, r.id
from public.bookings b
join public.roles r on r.scope = 'customer' and r.operator_id is null
  and r.name = 'Customer' and r.is_system
where b.customer_id is not null
on conflict (user_id) do nothing;

notify pgrst, 'reload schema';
