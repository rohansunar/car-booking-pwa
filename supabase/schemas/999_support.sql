-- Functions, indexes, constraints, policies, views, and RPCs.

-- ---------- 2. IDENTITY ---------------------------------------------
-- auth.users is managed by Supabase. Everyone (Google/Apple/email/phone) lands there.

-- Every new sign-up becomes a profile + customer and NOTHING else.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name, avatar_url)
  values (new.id,
          new.raw_user_meta_data->>'full_name',
          new.raw_user_meta_data->>'avatar_url');
  insert into customers (id) values (new.id);
  return new;
end $$;

create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- ---------- 3. PERMISSION CATALOG & ROLES ---------------------------

-- ---------- 4. PLATFORM (ADMIN) STAFF -------------------------------

-- ---------- 5. OPERATORS & THEIR STAFF ------------------------------

alter table public.roles
  add constraint roles_operator_fk foreign key (operator_id) references public.operators(id) on delete cascade;

create index on public.operator_members (user_id);

-- Invite by one-time code (NOT by email: Apple "Hide My Email" breaks email matching)

-- ---------- 6. DRIVERS & AGENTS -------------------------------------

create index on public.drivers (user_id);

-- Which operator (and optionally which vehicle) an agent may sell for.

-- ---------- 7. FLEET, TRIPS, BOOKINGS -------------------------------

alter table public.agent_grants
  add constraint agent_grants_vehicle_fk foreign key (vehicle_id) references public.vehicles(id) on delete cascade;

create index on public.trips (operator_id, departs_at);
create index on public.trips (driver_user_id);

create index on public.bookings (trip_id);
create index on public.bookings (operator_id);
create index on public.bookings (customer_id);
create index on public.bookings (booked_by);

-- The unique partial index is what GUARANTEES no double-booking.

create unique index booking_seats_one_active_seat on public.booking_seats (trip_id, seat_no) where active;

-- ---------- 8. PERMISSION HELPER FUNCTIONS --------------------------
-- SECURITY DEFINER avoids RLS recursion; search_path is pinned for safety.
create function public.has_platform_perm(perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from platform_members m
    join role_permissions rp on rp.role_id = m.role_id
    where m.user_id = (select auth.uid()) and m.status = 'active' and rp.permission_key = perm);
$$;

create function public.has_operator_perm(op uuid, perm text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from operator_members m
    join role_permissions rp on rp.role_id = m.role_id
    where m.operator_id = op and m.user_id = (select auth.uid())
      and m.status = 'active' and rp.permission_key = perm);
$$;

create function public.is_operator_member(op uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from operator_members
    where operator_id = op and user_id = (select auth.uid()) and status = 'active');
$$;

create function public.agent_can_book(op uuid, veh uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from agent_grants g join agents a on a.user_id = g.agent_id
    where g.agent_id = (select auth.uid()) and a.status = 'active'
      and g.status = 'active' and g.can_book and g.operator_id = op
      and (g.vehicle_id is null or g.vehicle_id = veh));
$$;

-- ---------- 9. SEED: PERMISSIONS & SYSTEM ROLES ---------------------
-- ---------- 10. ROW LEVEL SECURITY ----------------------------------
alter table profiles          enable row level security;
alter table customers         enable row level security;
alter table permissions       enable row level security;
alter table roles             enable row level security;
alter table role_permissions  enable row level security;
alter table platform_members  enable row level security;
alter table operators         enable row level security;
alter table operator_members  enable row level security;
alter table invitations       enable row level security;
alter table drivers           enable row level security;
alter table agents            enable row level security;
alter table agent_grants      enable row level security;
alter table vehicles          enable row level security;
alter table trips             enable row level security;
alter table bookings          enable row level security;
alter table booking_seats     enable row level security;
alter table audit_log         enable row level security;

-- profiles / customers
create policy profiles_select on profiles for select to authenticated
  using (id = (select auth.uid()) or has_platform_perm('users.view'));
create policy profiles_update on profiles for update to authenticated
  using (id = (select auth.uid())) with check (id = (select auth.uid()));
create policy customers_select on customers for select to authenticated
  using (id = (select auth.uid()));

-- catalog (read-only to clients)
create policy permissions_select on permissions for select to authenticated using (true);
create policy role_perms_select  on role_permissions for select to authenticated using (true);
create policy roles_select on roles for select to authenticated
  using (operator_id is null or is_operator_member(operator_id));

-- platform staff (changes made via SQL editor / service role only)
create policy platform_members_select on platform_members for select to authenticated
  using (user_id = (select auth.uid()) or has_platform_perm('platform_staff.manage'));

-- operators
create policy operators_select on operators for select to authenticated
  using (status = 'approved' or owner_id = (select auth.uid())
         or is_operator_member(id) or has_platform_perm('operators.review'));
create policy operators_update on operators for update to authenticated
  using (has_operator_perm(id, 'operator.manage')) with check (has_operator_perm(id, 'operator.manage'));
-- Column-level lock: operators may edit ONLY their name, never status/owner_id.
revoke update on public.operators from authenticated;
grant  update (name) on public.operators to authenticated;

-- operator staff + invitations (writes happen only through RPCs below)
create policy op_members_select on operator_members for select to authenticated
  using (user_id = (select auth.uid()) or has_operator_perm(operator_id, 'staff.view'));
create policy invitations_select on invitations for select to authenticated
  using (has_operator_perm(operator_id, 'staff.manage'));

-- drivers
create policy drivers_select on drivers for select to authenticated
  using (user_id = (select auth.uid()) or has_operator_perm(operator_id, 'drivers.manage'));
create policy drivers_write on drivers for all to authenticated
  using (has_operator_perm(operator_id, 'drivers.manage'))
  with check (has_operator_perm(operator_id, 'drivers.manage'));

-- agents (approval = platform staff via service role / dashboard)
create policy agents_select on agents for select to authenticated
  using (user_id = (select auth.uid()) or has_platform_perm('users.view'));
create policy agent_grants_select on agent_grants for select to authenticated
  using (agent_id = (select auth.uid()) or has_operator_perm(operator_id, 'agents.manage'));
create policy agent_grants_write on agent_grants for all to authenticated
  using (has_operator_perm(operator_id, 'agents.manage'))
  with check (has_operator_perm(operator_id, 'agents.manage'));

-- vehicles
create policy vehicles_select on vehicles for select to authenticated
  using (is_operator_member(operator_id));
create policy vehicles_write on vehicles for all to authenticated
  using (has_operator_perm(operator_id, 'vehicles.manage'))
  with check (has_operator_perm(operator_id, 'vehicles.manage'));

-- trips: scheduled trips are public to signed-in users
create policy trips_select on trips for select to authenticated
  using (status = 'scheduled' or is_operator_member(operator_id) or driver_user_id = (select auth.uid()));
create policy trips_write on trips for all to authenticated
  using (has_operator_perm(operator_id, 'trips.manage'))
  with check (has_operator_perm(operator_id, 'trips.manage'));

-- bookings: READ only. All writes go through book_seats / cancel_booking.
create policy bookings_select on bookings for select to authenticated
  using (customer_id = (select auth.uid())
         or booked_by = (select auth.uid())
         or has_operator_perm(operator_id, 'bookings.view')
         or has_platform_perm('bookings.view_all'));
create policy booking_seats_select on booking_seats for select to authenticated
  using (exists (select 1 from bookings b where b.id = booking_id));   -- inherits bookings RLS

create policy audit_select on audit_log for select to authenticated
  using (has_platform_perm('bookings.view_all'));

-- ---------- 11. DRIVER VIEW (limited columns, own trips only) -------
-- Drivers get NO policy on bookings. They read this view instead.
create view public.driver_manifest as
select t.id as trip_id, t.origin, t.destination, t.departs_at,
       b.id as booking_id, b.passenger_name, b.passenger_phone, bs.seat_no
from trips t
join bookings b       on b.trip_id = t.id and b.status = 'confirmed'
join booking_seats bs on bs.booking_id = b.id and bs.active
where t.driver_user_id = (select auth.uid());
revoke all on public.driver_manifest from anon;
grant select on public.driver_manifest to authenticated;

-- ---------- 12. RPCs (the ONLY write path for sensitive data) -------
-- Seats already taken on a trip (for the seat map) without exposing bookings.
create function public.taken_seats(p_trip uuid) returns int[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(seat_no order by seat_no), '{}') from booking_seats where trip_id = p_trip and active;
$$;

-- One function serves customers, agents and operator staff.
create function public.book_seats(
  p_trip uuid, p_seats int[], p_passenger_name text, p_passenger_phone text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_seat_count int;
  v_channel booking_channel;
  v_agent uuid; v_customer uuid;
  v_id uuid; s int;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;

  select * into v_trip from trips where id = p_trip for update;       -- serialises bookings per trip
  if not found or v_trip.status <> 'scheduled' or v_trip.departs_at <= now() then
    raise exception 'trip not bookable';
  end if;
  select seat_count into v_seat_count from vehicles where id = v_trip.vehicle_id;

  if has_operator_perm(v_trip.operator_id, 'bookings.create') then
    v_channel := 'operator_staff';
  elsif agent_can_book(v_trip.operator_id, v_trip.vehicle_id) then
    v_channel := 'agent'; v_agent := v_uid;
  else
    v_channel := 'customer'; v_customer := v_uid;
  end if;

  insert into bookings (trip_id, operator_id, booked_by, customer_id, agent_id, channel,
                        passenger_name, passenger_phone, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, v_uid, v_customer, v_agent, v_channel,
          p_passenger_name, p_passenger_phone,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_trip.price * cardinality(p_seats),
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  foreach s in array p_seats loop
    if s < 1 or s > v_seat_count then raise exception 'invalid seat %', s; end if;
    begin
      insert into booking_seats (booking_id, trip_id, seat_no) values (v_id, p_trip, s);
    exception when unique_violation then
      raise exception 'seat % already taken', s;
    end;
  end loop;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (v_uid, 'booking.create', 'booking', v_id, jsonb_build_object('channel', v_channel, 'seats', p_seats));
  return v_id;
end $$;

create function public.cancel_booking(p_booking uuid) returns void
language plpgsql security definer set search_path = public as $$
declare b bookings%rowtype; v_uid uuid := auth.uid();
begin
  select * into b from bookings where id = p_booking for update;
  if not found then raise exception 'not found'; end if;
  if not (b.customer_id = v_uid or b.booked_by = v_uid or has_operator_perm(b.operator_id, 'bookings.cancel')) then
    raise exception 'not allowed';
  end if;
  update bookings set status = 'cancelled' where id = p_booking;
  update booking_seats set active = false where booking_id = p_booking;
  insert into audit_log (actor_id, action, entity, entity_id) values (v_uid, 'booking.cancel', 'booking', p_booking);
end $$;

-- Schedule with pg_cron every minute: release unpaid holds.
create function public.release_expired_bookings() returns void
language sql security definer set search_path = public as $$
  with x as (update bookings set status = 'cancelled'
             where status = 'pending' and expires_at < now() returning id)
  update booking_seats set active = false where booking_id in (select id from x);
$$;

-- Apply to become an operator (starts as 'pending', caller becomes Owner).
create function public.create_operator(p_name text) returns uuid
language plpgsql security definer set search_path = public as $$
declare v_op uuid; v_owner_role uuid;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select id into v_owner_role from roles where scope = 'operator' and operator_id is null and name = 'Owner';
  insert into operators (name, owner_id) values (p_name, auth.uid()) returning id into v_op;
  insert into operator_members (operator_id, user_id, role_id) values (v_op, auth.uid(), v_owner_role);
  return v_op;
end $$;

-- Platform staff approve / suspend operators.
create function public.review_operator(p_op uuid, p_status operator_status) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not has_platform_perm('operators.review') then raise exception 'not allowed'; end if;
  update operators set status = p_status where id = p_op;
  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (auth.uid(), 'operator.review', 'operator', p_op, jsonb_build_object('status', p_status));
end $$;

-- Invite staff or a driver with a one-time code. Returns the plain code ONCE.
create function public.create_invitation(p_op uuid, p_kind text, p_role uuid default null) returns text
language plpgsql security definer set search_path = public, extensions as $$
declare v_token text := encode(gen_random_bytes(16), 'hex');
begin
  if not has_operator_perm(p_op, case when p_kind = 'driver' then 'drivers.manage' else 'staff.manage' end) then
    raise exception 'not allowed';
  end if;
  if p_kind = 'staff' then
    if p_role is null then raise exception 'role required'; end if;
    if exists (select 1 from roles where id = p_role and name = 'Owner') then
      raise exception 'cannot invite an Owner';                      -- no privilege escalation
    end if;
    if not exists (select 1 from roles where id = p_role and scope = 'operator'
                   and (operator_id is null or operator_id = p_op)) then
      raise exception 'invalid role';
    end if;
  end if;
  insert into invitations (operator_id, kind, role_id, token_hash, created_by)
  values (p_op, p_kind, p_role, encode(digest(v_token, 'sha256'), 'hex'), auth.uid());
  return v_token;
end $$;

create function public.accept_invitation(p_token text) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare i invitations%rowtype;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into i from invitations
   where token_hash = encode(digest(p_token, 'sha256'), 'hex')
     and accepted_at is null and expires_at > now() for update;
  if not found then raise exception 'invalid or expired invitation'; end if;
  if i.kind = 'staff' then
    insert into operator_members (operator_id, user_id, role_id) values (i.operator_id, auth.uid(), i.role_id)
    on conflict (operator_id, user_id) do update set role_id = excluded.role_id, status = 'active';
  else
    insert into drivers (operator_id, user_id) values (i.operator_id, auth.uid())
    on conflict (operator_id, user_id) do update set status = 'active';
  end if;
  update invitations set accepted_by = auth.uid(), accepted_at = now() where id = i.id;
end $$;

-- Lock down function execution: signed-in users only, never anon.
revoke all on function
  public.has_platform_perm(text), public.has_operator_perm(uuid,text), public.is_operator_member(uuid),
  public.agent_can_book(uuid,uuid), public.taken_seats(uuid), public.book_seats(uuid,int[],text,text),
  public.cancel_booking(uuid), public.release_expired_bookings(), public.create_operator(text),
  public.review_operator(uuid,operator_status), public.create_invitation(uuid,text,uuid),
  public.accept_invitation(text)
from public, anon;

grant execute on function
  public.has_platform_perm(text), public.has_operator_perm(uuid,text), public.is_operator_member(uuid),
  public.agent_can_book(uuid,uuid), public.taken_seats(uuid), public.book_seats(uuid,int[],text,text),
  public.cancel_booking(uuid), public.create_operator(text), public.review_operator(uuid,operator_status),
  public.create_invitation(uuid,text,uuid), public.accept_invitation(text)
to authenticated;
