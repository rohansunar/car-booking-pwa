
-- 001_types.sql
-- Database enum types.
create type operator_status as enum ('pending','approved','suspended');
create type active_status   as enum ('pending','active','disabled');
create type booking_status  as enum ('pending','confirmed','cancelled');
create type booking_channel as enum ('customer','agent','operator_staff');


-- tables/01_profiles.sql
-- Table: public.profiles
create table public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text,
  avatar_url  text,
  phone       text,
  created_at  timestamptz not null default now()
);


-- tables/02_customers.sql
-- Table: public.customers
create table public.customers (
  id uuid primary key references public.profiles(id) on delete cascade
);


-- tables/03_permissions.sql
-- Table: public.permissions
create table public.permissions (
  key         text primary key,
  scope       text not null check (scope in ('platform','operator')),
  description text
);


-- tables/04_roles.sql
-- Table: public.roles
create table public.roles (
  id          uuid primary key default gen_random_uuid(),
  scope       text not null check (scope in ('platform','operator')),
  operator_id uuid,                       -- null = system template, set = custom role of one operator
  name        text not null,
  is_system   boolean not null default false,
  unique nulls not distinct (scope, operator_id, name)
);


-- tables/05_role_permissions.sql
-- Table: public.role_permissions
create table public.role_permissions (
  role_id        uuid not null references public.roles(id) on delete cascade,
  permission_key text not null references public.permissions(key) on delete cascade,
  primary key (role_id, permission_key)
);


-- tables/06_platform_members.sql
-- Table: public.platform_members
create table public.platform_members (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  role_id uuid not null references public.roles(id),
  status  active_status not null default 'active',
  created_at timestamptz not null default now()
);


-- tables/07_operators.sql
-- Table: public.operators
create table public.operators (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  owner_id   uuid not null references public.profiles(id),
  status     operator_status not null default 'pending',
  created_at timestamptz not null default now()
);


-- tables/08_operator_members.sql
-- Table: public.operator_members
create table public.operator_members (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  role_id     uuid not null references public.roles(id),
  status      active_status not null default 'active',
  created_at  timestamptz not null default now(),
  primary key (operator_id, user_id)
);


-- tables/09_invitations.sql
-- Table: public.invitations
create table public.invitations (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  kind        text not null check (kind in ('staff','driver')),
  role_id     uuid references public.roles(id),     -- required when kind = 'staff'
  token_hash  text not null unique,
  expires_at  timestamptz not null default now() + interval '7 days',
  accepted_by uuid references public.profiles(id),
  accepted_at timestamptz,
  created_by  uuid not null references public.profiles(id)
);


-- tables/10_drivers.sql
-- Table: public.drivers
create table public.drivers (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  license_no  text,
  status      active_status not null default 'active',
  primary key (operator_id, user_id)
);


-- tables/11_agents.sql
-- Table: public.agents
create table public.agents (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  status  active_status not null default 'pending'   -- approved by platform staff
);


-- tables/12_agent_grants.sql
-- Table: public.agent_grants
create table public.agent_grants (
  id             uuid primary key default gen_random_uuid(),
  agent_id       uuid not null references public.agents(user_id) on delete cascade,
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid,                      -- null = all vehicles of that operator
  can_book       boolean not null default true,
  commission_pct numeric(5,2) not null default 0 check (commission_pct between 0 and 100),
  status         active_status not null default 'active',
  unique nulls not distinct (agent_id, operator_id, vehicle_id)
);


-- tables/13_vehicle_layouts.sql
-- Reusable seat layouts keyed by the vehicle capacity they support.
create table public.vehicle_layouts (
  seat_count int primary key check (seat_count between 1 and 100),
  seat_rows  jsonb not null check (jsonb_typeof(seat_rows) = 'array')
);


-- tables/13_vehicles.sql
-- Vehicles use one of the reusable seat capacities defined in vehicle_layouts.
create table public.vehicles (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  plate_no    text not null,
  seat_count  int  not null references public.vehicle_layouts(seat_count),
  unique (operator_id, plate_no)
);


-- tables/14_trips.sql
-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references public.profiles(id),
  origin         text not null,
  destination    text not null,
  departs_at     timestamptz not null,
  arrives_at     timestamptz not null,
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  check (arrives_at > departs_at)
);


-- tables/14a_locations.sql
-- Shared place catalog referenced by each trip's ordered stop list.
create table public.locations (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  city       text not null,
  address    text,
  latitude   numeric(9,6) check (latitude between -90 and 90),
  longitude  numeric(9,6) check (longitude between -180 and 180),
  created_at timestamptz not null default now(),
  unique (name, city)
);


-- tables/14b_trip_stops.sql
-- Ordered pickup/drop-off points for a trip. Stop orders define its sellable segments.
create table public.trip_stops (
  id            uuid primary key default gen_random_uuid(),
  trip_id       uuid not null references public.trips(id) on delete cascade,
  location_id   uuid not null references public.locations(id),
  stop_order    int not null check (stop_order > 0),
  arrives_at    timestamptz,
  departs_at    timestamptz,
  unique (trip_id, stop_order),
  unique (trip_id, id),
  check (arrives_at is null or departs_at is null or departs_at >= arrives_at)
);


-- tables/14c_trip_segments.sql
-- A segment is one consecutive leg of a trip, such as Darjeeling -> Ghoom.
-- Fares and seat reservations attach to segments so seats can be reused on later legs.
create table public.trip_segments (
  trip_id         uuid not null references public.trips(id) on delete cascade,
  segment_no      int not null,
  from_stop_order int not null,
  to_stop_order   int not null,
  primary key (trip_id, segment_no),
  foreign key (trip_id, from_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  foreign key (trip_id, to_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  check (segment_no = from_stop_order and to_stop_order = from_stop_order + 1)
);

comment on table public.trip_segments is
  'One consecutive route leg between two trip stops. Seat fares and reservations are stored per segment, allowing a seat to be reused on non-overlapping legs.';
comment on column public.trip_segments.segment_no is
  'The stop_order of the starting stop; also identifies the segment used by fares and seat reservations.';
comment on column public.trip_segments.from_stop_order is
  'stop_order of the first stop in this leg.';
comment on column public.trip_segments.to_stop_order is
  'stop_order of the next stop; must equal from_stop_order + 1.';


-- tables/14d_trip_seat_fares.sql
-- Configure a fare for each seat on each segment; fares may vary by trip and seat.
create table public.trip_seat_fares (
  trip_id    uuid not null,
  segment_no int not null,
  seat_code  text not null,
  price      numeric(10,2) not null check (price >= 0),
  primary key (trip_id, segment_no, seat_code),
  foreign key (trip_id, segment_no) references public.trip_segments(trip_id, segment_no) on delete cascade
);


-- tables/15_bookings.sql
-- Table: public.bookings
create table public.bookings (
  id              uuid primary key default gen_random_uuid(),
  trip_id         uuid not null references public.trips(id),
  operator_id     uuid not null references public.operators(id),
  start_stop_id   uuid not null,
  end_stop_id     uuid not null,
  booked_by       uuid not null references public.profiles(id),   -- who pressed the button
  customer_id     uuid references public.profiles(id),            -- set when channel = customer
  agent_id        uuid references public.agents(user_id),         -- set when channel = agent
  channel         booking_channel not null,
  passenger_name  text not null,
  passenger_phone text,
  status          booking_status not null default 'pending',
  total_amount    numeric(10,2) not null check (total_amount >= 0),
  expires_at      timestamptz,                                    -- pending holds expire
  created_at      timestamptz not null default now(),
  unique (id, trip_id),
  foreign key (trip_id, start_stop_id) references public.trip_stops(trip_id, id),
  foreign key (trip_id, end_stop_id) references public.trip_stops(trip_id, id),
  check (start_stop_id <> end_stop_id)
);


-- tables/16_booking_seats.sql
-- One active row per booked seat and traveled segment. This enables seat reuse after a passenger exits.
create table public.booking_seats (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid not null,
  trip_id    uuid not null,
  seat_code  text not null,
  segment_no int not null,
  active     boolean not null default true,
  foreign key (booking_id, trip_id) references public.bookings(id, trip_id) on delete cascade,
  foreign key (trip_id, segment_no) references public.trip_segments(trip_id, segment_no),
  unique (booking_id, seat_code, segment_no)
);


-- tables/17_audit_log.sql
-- Table: public.audit_log
create table public.audit_log (
  id         bigint generated always as identity primary key,
  actor_id   uuid,
  action     text not null,
  entity     text,
  entity_id  uuid,
  detail     jsonb,
  created_at timestamptz not null default now()
);


-- 999_support.sql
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

create index on public.trip_stops (location_id);
create index on public.trips (operator_id, departs_at);
create index on public.trips (driver_user_id);

create index on public.bookings (trip_id);
create index on public.bookings (operator_id);
create index on public.bookings (customer_id);
create index on public.bookings (booked_by);

-- The unique partial index is what GUARANTEES no double-booking.

create unique index booking_seats_one_active_seat_segment
  on public.booking_seats (trip_id, seat_code, segment_no) where active;
create index booking_seats_by_booking on public.booking_seats (booking_id);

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
alter table locations          enable row level security;
alter table trip_stops        enable row level security;
alter table trip_segments     enable row level security;
alter table trip_seat_fares   enable row level security;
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

-- Shared locations are read-only to authenticated users; writes use trusted admin/service paths.
create policy locations_select on locations for select to authenticated
  using (exists (select 1 from trip_stops s join trips t on t.id = s.trip_id
    where s.location_id = locations.id
      and (t.status = 'scheduled' or is_operator_member(t.operator_id))));

-- trips: scheduled trips are public to signed-in users
create policy trips_select on trips for select to authenticated
  using (status = 'scheduled' or is_operator_member(operator_id) or driver_user_id = (select auth.uid()));
create policy trips_write on trips for all to authenticated
  using (has_operator_perm(operator_id, 'trips.manage'))
  with check (has_operator_perm(operator_id, 'trips.manage'));
create policy trip_stops_select on trip_stops for select to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and
    (t.status = 'scheduled' or is_operator_member(t.operator_id))));
create policy trip_stops_write on trip_stops for all to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')))
  with check (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')));
create policy trip_segments_select on trip_segments for select to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and
    (t.status = 'scheduled' or is_operator_member(t.operator_id))));
create policy trip_segments_write on trip_segments for all to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')))
  with check (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')));
create policy trip_seat_fares_select on trip_seat_fares for select to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and
    (t.status = 'scheduled' or is_operator_member(t.operator_id))));
create policy trip_seat_fares_write on trip_seat_fares for all to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')))
  with check (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')));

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
select t.id as trip_id, t.origin, t.destination, t.departs_at, t.arrives_at,
       b.id as booking_id, b.passenger_name, b.passenger_phone,
       pickup.name as pickup_location,
       dropoff.name as dropoff_location,
       array_agg(distinct bs.seat_code order by bs.seat_code) as seats
from trips t
join bookings b on b.trip_id = t.id and b.status = 'confirmed'
join trip_stops start_stop on start_stop.id = b.start_stop_id
join locations pickup on pickup.id = start_stop.location_id
join trip_stops end_stop on end_stop.id = b.end_stop_id
join locations dropoff on dropoff.id = end_stop.location_id
join booking_seats bs on bs.booking_id = b.id and bs.active
where t.driver_user_id = (select auth.uid())
group by t.id, t.origin, t.destination, t.departs_at, t.arrives_at,
         b.id, b.passenger_name, b.passenger_phone,
         pickup.name, dropoff.name;
revoke all on public.driver_manifest from anon;
grant select on public.driver_manifest to authenticated;

-- ---------- 12. RPCs (the ONLY write path for sensitive data) -------
-- Return pickup choices from this trip only, excluding its final stop.
create function public.trip_pickup_points(p_trip uuid)
returns table (stop_id uuid, stop_order int, name text, city text,
               arrives_at timestamptz, departs_at timestamptz)
language sql stable security definer set search_path = public as $$
  select s.id, s.stop_order, l.name, l.city, s.arrives_at, s.departs_at
  from trips t
  join trip_stops s on s.trip_id = t.id
  join locations l on l.id = s.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and s.stop_order < (select max(last_stop.stop_order)
                        from trip_stops last_stop where last_stop.trip_id = p_trip)
    and (select count(*) from trip_segments seg
         where seg.trip_id = p_trip and seg.segment_no >= s.stop_order
           and seg.segment_no < (select max(last_stop.stop_order)
                                 from trip_stops last_stop where last_stop.trip_id = p_trip))
        = (select max(last_stop.stop_order) - s.stop_order
           from trip_stops last_stop where last_stop.trip_id = p_trip)
  order by s.stop_order;
$$;

-- Return only later stops on the same trip, so drop-off cannot precede pickup
-- or come from a different route.
create function public.trip_drop_points(p_trip uuid, p_pickup_stop uuid)
returns table (stop_id uuid, stop_order int, name text, city text,
               arrives_at timestamptz, departs_at timestamptz)
language sql stable security definer set search_path = public as $$
  select drop_stop.id, drop_stop.stop_order, l.name, l.city,
         drop_stop.arrives_at, drop_stop.departs_at
  from trips t
  join trip_stops pickup on pickup.trip_id = t.id and pickup.id = p_pickup_stop
  join trip_stops drop_stop on drop_stop.trip_id = t.id
  join locations l on l.id = drop_stop.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and drop_stop.stop_order > pickup.stop_order
    and (select count(*) from trip_segments seg
         where seg.trip_id = p_trip and seg.segment_no >= pickup.stop_order
           and seg.segment_no < drop_stop.stop_order)
        = drop_stop.stop_order - pickup.stop_order
  order by drop_stop.stop_order;
$$;

-- Seats already occupied on any segment between the selected trip stops.
create function public.taken_seats(p_trip uuid, p_from_stop uuid, p_to_stop uuid) returns text[]
language sql stable security definer set search_path = public as $$
  with route as (
    select f.stop_order as from_order, t.stop_order as to_order
    from trip_stops f join trip_stops t on t.trip_id = f.trip_id
    where f.trip_id = p_trip and f.id = p_from_stop and t.id = p_to_stop
  )
  select coalesce(array_agg(distinct bs.seat_code order by bs.seat_code), '{}')
  from route r join booking_seats bs
    on bs.trip_id = p_trip and bs.active
   and bs.segment_no >= r.from_order and bs.segment_no < r.to_order;
$$;

-- Reserve a set of seats over a selected portion of the trip.
-- Each seat is inserted once for every segment traveled. The partial unique index
-- makes overlapping seat reservations impossible, while allowing reuse after drop-off.
create function public.book_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_passenger_name text, p_passenger_phone text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_segment_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_channel booking_channel;
  v_agent uuid; v_customer uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct selected.seat_code)
                                from unnest(p_seats) as selected(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' or v_trip.departs_at <= now() then
    raise exception 'trip not bookable';
  end if;

  select stop_order into v_from_order from trip_stops
   where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops
   where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1
    from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1
      from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id
        and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_segment_count from trip_segments
   where trip_id = p_trip and segment_no >= v_from_order and segment_no < v_to_order;
  if v_segment_count <> v_to_order - v_from_order then
    raise exception 'trip route is missing one or more segments';
  end if;

  select count(*), coalesce(sum(f.price), 0)
    into v_fare_count, v_total
  from trip_seat_fares f
  where f.trip_id = p_trip
    and f.segment_no >= v_from_order and f.segment_no < v_to_order
    and f.seat_code = any(p_seats);
  if v_fare_count <> v_segment_count * cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and segment';
  end if;

  if has_operator_perm(v_trip.operator_id, 'bookings.create') then
    v_channel := 'operator_staff';
  elsif agent_can_book(v_trip.operator_id, v_trip.vehicle_id) then
    v_channel := 'agent'; v_agent := v_uid;
  else
    v_channel := 'customer'; v_customer := v_uid;
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        booked_by, customer_id, agent_id, channel,
                        passenger_name, passenger_phone, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop,
          v_uid, v_customer, v_agent, v_channel,
          p_passenger_name, p_passenger_phone,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, seat_code, segment_no)
    select v_id, p_trip, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (v_uid, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', v_channel, 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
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
  public.agent_can_book(uuid,uuid), public.trip_pickup_points(uuid),
  public.trip_drop_points(uuid,uuid), public.taken_seats(uuid,uuid,uuid),
  public.book_seats(uuid,uuid,uuid,text[],text,text),
  public.cancel_booking(uuid), public.release_expired_bookings(), public.create_operator(text),
  public.review_operator(uuid,operator_status), public.create_invitation(uuid,text,uuid),
  public.accept_invitation(text)
from public, anon;

grant execute on function
  public.has_platform_perm(text), public.has_operator_perm(uuid,text), public.is_operator_member(uuid),
  public.agent_can_book(uuid,uuid), public.trip_pickup_points(uuid),
  public.trip_drop_points(uuid,uuid), public.taken_seats(uuid,uuid,uuid),
  public.book_seats(uuid,uuid,uuid,text[],text,text),
  public.cancel_booking(uuid), public.create_operator(text), public.review_operator(uuid,operator_status),
  public.create_invitation(uuid,text,uuid), public.accept_invitation(text)
to authenticated;
