
-- types.sql
-- Database enum types.
create type operator_status as enum ('pending','approved','suspended');
create type vehicle_status  as enum ('draft','pending','approved','active','suspended');
create type active_status   as enum ('pending','active','disabled');
create type booking_status  as enum ('pending','confirmed','cancelled');
create type booking_channel as enum ('customer','agent','operator_staff');
create type payment_status as enum ('not_submitted','submitted','verified','rejected');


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
  scope       text not null check (scope in ('platform','operator','customer')),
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
  user_id uuid primary key references auth.users(id) on delete cascade,
  role_id uuid not null references public.roles(id),
  status  active_status not null default 'active',
  created_at timestamptz not null default now()
);


-- tables/07_operators.sql
-- Table: public.operators
create table public.operators (
  id         uuid primary key default gen_random_uuid(),
  upi_id     text,
  owner_id   uuid not null references auth.users(id),
  status     operator_status not null default 'pending',
  created_at timestamptz not null default now()
);


-- tables/08_operator_members.sql
-- Table: public.operator_members
create table public.operator_members (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  role_id     uuid not null references public.roles(id),
  status      active_status not null default 'active',
  created_at  timestamptz not null default now(),
  primary key (operator_id, user_id)
);


-- tables/10_drivers.sql
-- Table: public.drivers
create table public.drivers (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  license_no  text,
  status      active_status not null default 'active',
  primary key (operator_id, user_id)
);


-- tables/11_agents.sql
-- Table: public.agents
create table public.agents (
  user_id uuid primary key references auth.users(id) on delete cascade,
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
  id         uuid not null unique default gen_random_uuid(),
  name       text not null,
  seat_count int primary key check (seat_count between 1 and 100),
  seat_rows  jsonb not null check (jsonb_typeof(seat_rows) = 'array'),
  vehicle_image_path text,
  seat_layout_image_path text,
  unique (id, seat_count)
);


-- tables/13_vehicles.sql
-- Vehicles use one of the reusable seat capacities defined in vehicle_layouts.
create table public.vehicles (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  plate_no    text not null,
  status      vehicle_status not null default 'draft',
  seat_count  int  not null references public.vehicle_layouts(seat_count),
  vehicle_layout_id uuid not null,
  foreign key (vehicle_layout_id, seat_count) references public.vehicle_layouts(id, seat_count),
  unique (operator_id, plate_no)
);


-- tables/14_trips.sql
-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references auth.users(id),
  operating_days smallint[],
  time_zone     text not null default 'Asia/Kolkata',
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (
    operating_days is null or (cardinality(operating_days) > 0
      and operating_days <@ array[1,2,3,4,5,6,7]::smallint[])
  )
);


-- tables/14a_locations.sql
-- Shared place catalog referenced by each trip's ordered stop list.
create table public.locations (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  created_at timestamptz not null default now(),
  unique (name)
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
  arrives_time  time,
  departs_time  time,
  unique (trip_id, stop_order),
  unique (trip_id, id),
  check (
    ((arrives_at is not null and departs_at is not null and departs_at >= arrives_at)
      or (arrives_time is not null or departs_time is not null))
  )
);


-- tables/14c_location_points.sql
-- Specific pickup and drop-off places within a broader route location.
create table public.location_points (
  id            uuid primary key default gen_random_uuid(),
  location_id   uuid not null references public.locations(id) on delete restrict,
  point_type    text not null check (point_type in ('pickup', 'dropoff', 'both')),
  name          text not null check (length(trim(name)) > 0),
  is_active     boolean not null default true,
  display_order int not null default 0,
  created_at    timestamptz not null default now(),
  unique (location_id, point_type, name)
);

create index location_points_active_by_location
  on public.location_points (location_id, point_type, display_order, name)
  where is_active;


-- tables/14d_trip_seat_fares.sql
-- Store a direct fare for each seat and pickup/drop-off stop pair.
create table public.trip_seat_fares (
  trip_id         uuid not null references public.trips(id) on delete cascade,
  from_stop_order int not null,
  to_stop_order   int not null,
  seat_code       text not null,
  price           numeric(10,2) not null check (price >= 0),
  primary key (trip_id, from_stop_order, to_stop_order, seat_code),
  foreign key (trip_id, from_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  foreign key (trip_id, to_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  check (to_stop_order > from_stop_order)
);


-- tables/15_bookings.sql
-- Booking reference: 8 characters from A-Z and 2-9, without look-alikes (0/O, 1/I).
-- Generated until it is unused, so the default never returns a code that exists.
create function public.generate_booking_number()
returns text
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  candidate text;
begin
  loop
    candidate := '';
    for i in 1..8 loop
      candidate := candidate || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.bookings where booking_number = candidate);
  end loop;
  return candidate;
end $$;

revoke all on function public.generate_booking_number() from public, anon, authenticated;
grant execute on function public.generate_booking_number() to service_role;

-- Table: public.bookings
create table public.bookings (
  id              uuid primary key default gen_random_uuid(),
  booking_number  text not null unique default public.generate_booking_number()
                  check (booking_number ~ '^[A-HJ-NP-Z2-9]{8}$'),
  trip_id         uuid not null references public.trips(id),
  operator_id     uuid not null references public.operators(id),
  start_stop_id   uuid not null,
  end_stop_id     uuid not null,
  pickup_point_id uuid references public.location_points(id) on delete restrict,
  dropoff_point_id uuid references public.location_points(id) on delete restrict,
  service_date    date not null,
  booked_by       uuid references auth.users(id),                -- null for guest bookings
  customer_name   text not null,
  customer_phone  text,
  customer_email  text,
  agent_id        uuid references public.agents(user_id),         -- set when channel = agent
  channel         booking_channel not null,
  status          booking_status not null default 'pending',
  total_amount    numeric(10,2) not null check (total_amount >= 0),
  upi_transaction_id text unique,
  payment_status payment_status not null default 'not_submitted',
  expires_at      timestamptz,                                    -- pending holds expire
  created_at      timestamptz not null default now(),
  unique (id, trip_id),
  unique (id, trip_id, service_date),
  foreign key (trip_id, start_stop_id) references public.trip_stops(trip_id, id),
  foreign key (trip_id, end_stop_id) references public.trip_stops(trip_id, id),
  check (start_stop_id <> end_stop_id),
  check ((payment_status = 'not_submitted' and upi_transaction_id is null)
      or (payment_status <> 'not_submitted' and upi_transaction_id is not null))
);


-- tables/16_booking_seats.sql
-- One active row per booked seat and traveled segment. This enables seat reuse after a passenger exits.
create table public.booking_seats (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid not null,
  trip_id    uuid not null,
  service_date date not null,
  seat_code  text not null,
  segment_no int not null,  -- stop_order where this leg starts (leg n runs from stop n to n+1)
  active     boolean not null default true,
  foreign key (booking_id, trip_id) references public.bookings(id, trip_id) on delete cascade,
  foreign key (booking_id, trip_id, service_date)
    references public.bookings(id, trip_id, service_date) on delete cascade,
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


-- user_helpers.sql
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


-- search_route_stop_pairs.sql
-- One row per scheduled trip and valid pickup/dropoff stop pair.
create or replace view public.search_route_stop_pairs
with (security_invoker = true) as
select
  t.id as trip_id,
  t.operator_id,
  public.user_display_name(operator_row.owner_id) as operator_name,
  t.vehicle_id,
  layout.name as vehicle_name,
  vehicle.plate_no,
  vehicle.seat_count as vehicle_seat_count,
  pickup_location.name as trip_origin,
  dropoff_location.name as trip_destination,
  (select coalesce(first_stop.departs_time, first_stop.arrives_time)
     from public.trip_stops first_stop where first_stop.trip_id = t.id
     order by first_stop.stop_order limit 1) as first_stop_time,
  (select coalesce(last_stop.arrives_time, last_stop.departs_time)
     from public.trip_stops last_stop where last_stop.trip_id = t.id
     order by last_stop.stop_order desc limit 1) as last_stop_time,
  t.operating_days,
  t.time_zone,
  pickup.stop_order as pickup_order,
  dropoff.stop_order as dropoff_order,
  pickup.arrives_at as pickup_arrives_at,
  pickup.departs_at as pickup_departs_at,
  pickup.arrives_time as pickup_arrives_time,
  pickup.departs_time as pickup_departs_time,
  dropoff.arrives_at as dropoff_arrives_at,
  dropoff.departs_at as dropoff_departs_at,
  dropoff.arrives_time as dropoff_arrives_time,
  dropoff.departs_time as dropoff_departs_time,
  layout.vehicle_image_path
from public.trips t
join public.operators operator_row on operator_row.id = t.operator_id
join public.vehicles vehicle on vehicle.id = t.vehicle_id
join public.vehicle_layouts layout on layout.id = vehicle.vehicle_layout_id
join public.trip_stops pickup on pickup.trip_id = t.id
join public.locations pickup_location on pickup_location.id = pickup.location_id
join public.trip_stops dropoff on dropoff.trip_id = t.id
join public.locations dropoff_location on dropoff_location.id = dropoff.location_id
where t.status = 'scheduled'
  and vehicle.status = 'active'
  and dropoff.stop_order > pickup.stop_order
  and (
    select count(*)
    from public.trip_stops route_stop
    where route_stop.trip_id = t.id
      and route_stop.stop_order between pickup.stop_order and dropoff.stop_order
  ) = dropoff.stop_order - pickup.stop_order + 1;

comment on view public.search_route_stop_pairs is
  'Scheduled trips paired with valid pickup and dropoff rows from trip_stops.';

revoke all on public.search_route_stop_pairs from public, anon, authenticated;
grant select on public.search_route_stop_pairs to service_role;

-- The route search RPC and its security-invoker view read these tables as service_role.
grant select on
  public.trips,
  public.operators,
  public.vehicles,
  public.trip_stops,
  public.locations,
  public.vehicle_layouts,
  public.booking_seats,
  public.trip_seat_fares
to service_role;


-- search_route_available_seats.sql
-- Count available (unreserved) seats for a trip segment.
-- Counts all usable seats (excluding driver seat 'D') that have no active booking
-- across any segment in the requested stop range.
create or replace function public.search_route_available_seats(
  p_trip_id uuid,
  p_service_date date,
  p_vehicle_seat_count integer,
  p_from_stop_order integer,
  p_to_stop_order integer
)
returns integer
language sql stable security invoker set search_path = public as $$
  select count(distinct seat.seat_code)::integer
  from public.vehicle_layouts layout
  cross join lateral jsonb_array_elements(layout.seat_rows) as row_data(seats)
  cross join lateral jsonb_array_elements_text(
    case when jsonb_typeof(row_data.seats) = 'array' then row_data.seats else '[]'::jsonb end
  ) as seat(seat_code)
  where layout.seat_count = p_vehicle_seat_count
    and seat.seat_code <> 'D'
    and not exists (
      select 1
      from public.booking_seats reserved
      where reserved.trip_id = p_trip_id
        and reserved.service_date = p_service_date
        and reserved.active
        and reserved.seat_code = seat.seat_code
        and reserved.segment_no >= p_from_stop_order
        and reserved.segment_no < p_to_stop_order
    );
$$;

comment on function public.search_route_available_seats(uuid, date, integer, integer, integer) is
  'Counts layout seats not reserved over the trip segment range between two stops.';

revoke all on function public.search_route_available_seats(uuid, date, integer, integer, integer)
  from public, anon, authenticated;
grant execute on function public.search_route_available_seats(uuid, date, integer, integer, integer)
  to service_role;


-- search_available_routes.sql
-- Search for available carpool routes between two locations on a specific travel date.
-- Matches pickup/dropoff stop pairs, verifies seat availability, and returns future trips.
create or replace function public.search_available_routes(
  p_from text,
  p_to text,
  p_travel_date date,
  p_min_seats integer,
  p_time_zone text
)
returns table (
  trip_id uuid,
  operator_id uuid,
  operator_name text,
  vehicle_id uuid,
  vehicle_name text,
  plate_no text,
  vehicle_image_path text,
  trip_origin text,
  trip_destination text,
  trip_departs_at timestamptz,
  trip_arrives_at timestamptz,
  from_stop_order integer,
  to_stop_order integer,
  travel_date date,
  travel_time_minutes integer,
  available_seat_count integer,
  min_fare numeric,
  max_fare numeric
)
language sql stable security invoker set search_path = public as $$
  with
  -- Match stops by name and compute departure/arrival times in the trip's timezone.
  route_options as (
    select
      pair.trip_id,
      pair.operator_id,
      pair.operator_name,
      pair.vehicle_id,
      pair.vehicle_name,
      pair.plate_no,
      pair.vehicle_image_path,
      pair.vehicle_seat_count,
      pair.trip_origin,
      pair.trip_destination,
      pair.operating_days,
      pair.pickup_order,
      pair.dropoff_order,
      (p_travel_date + pair.first_stop_time) at time zone pair.time_zone as trip_departs_at,
      (p_travel_date + pair.last_stop_time) at time zone pair.time_zone as trip_arrives_at,
      p_travel_date as service_date,
      coalesce(
        pair.pickup_departs_at,
        pair.pickup_arrives_at,
        (p_travel_date + coalesce(pair.pickup_departs_time, pair.pickup_arrives_time)) at time zone pair.time_zone
      ) as pickup_at,
      coalesce(
        pair.dropoff_arrives_at,
        pair.dropoff_departs_at,
        (p_travel_date + coalesce(pair.dropoff_arrives_time, pair.dropoff_departs_time)) at time zone pair.time_zone
      ) as dropoff_at
    from public.search_route_stop_pairs pair
    where lower(pair.trip_origin) = lower(trim(p_from))
      and lower(pair.trip_destination) = lower(trim(p_to))
  ),
  -- Filter for future, valid routes operating on the requested date.
  scheduled_routes as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
      route.vehicle_image_path,
      route.vehicle_seat_count,
      route.trip_origin,
      route.trip_destination,
      route.operating_days,
      route.pickup_order,
      route.dropoff_order,
      route.trip_departs_at,
      route.trip_arrives_at,
      route.service_date,
      route.pickup_at,
      route.dropoff_at
    from route_options route
    where route.pickup_at is not null
      and route.trip_departs_at is not null
      and route.trip_arrives_at is not null
      and (route.pickup_at at time zone p_time_zone)::date = p_travel_date
      and route.pickup_at > now()
      and (route.operating_days is null or extract(isodow from p_travel_date)::smallint = any(route.operating_days))
  ),
  -- Count available seats for each route segment.
  route_inventory as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
      route.vehicle_image_path,
      route.trip_origin,
      route.trip_destination,
      route.trip_departs_at,
      route.trip_arrives_at,
      route.pickup_order,
      route.dropoff_order,
      route.service_date,
      route.pickup_at,
      route.dropoff_at,
      public.search_route_available_seats(
        route.trip_id,
        route.service_date,
        route.vehicle_seat_count,
        route.pickup_order,
        route.dropoff_order
      ) as available_seat_count
    from scheduled_routes route
  )
  select
    route.trip_id,
    route.operator_id,
    route.operator_name,
    route.vehicle_id,
    route.vehicle_name,
    route.plate_no,
    route.vehicle_image_path,
    route.trip_origin,
    route.trip_destination,
    route.trip_departs_at,
    route.trip_arrives_at,
    route.pickup_order as from_stop_order,
    route.dropoff_order as to_stop_order,
    route.service_date as travel_date,
    ceil(extract(epoch from (route.dropoff_at - route.pickup_at)) / 60)::integer as travel_time_minutes,
    route.available_seat_count,
    fare.min_fare,
    fare.max_fare
  from route_inventory route
  -- Price range across seats for this trip's exact pickup/drop-off stop pair.
  left join lateral (
    select min(seat_fare.price) as min_fare, max(seat_fare.price) as max_fare
    from public.trip_seat_fares seat_fare
    where seat_fare.trip_id = route.trip_id
      and seat_fare.from_stop_order = route.pickup_order
      and seat_fare.to_stop_order = route.dropoff_order
  ) fare on true
  where route.available_seat_count >= p_min_seats
  order by route.pickup_at, route.trip_id;
$$;

comment on function public.search_available_routes(text, text, date, integer, text) is
  'Finds available trip segments between the requested stops and service date.';

revoke all on function public.search_available_routes(text, text, date, integer, text)
  from public, anon, authenticated;
grant execute on function public.search_available_routes(text, text, date, integer, text)
  to service_role;


-- 999_support.sql
-- Functions, indexes, constraints, policies, views, and RPCs.

create or replace function public.ensure_user_operator(p_user_id uuid, p_metadata jsonb, p_email text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  owner_role_id uuid;
  v_operator_id uuid;
begin
  select id into owner_role_id
  from public.roles
  where scope = 'operator' and operator_id is null
    and name = 'Owner' and is_system = true;

  if owner_role_id is null then
    raise exception 'System operator Owner role is missing; seed the role tables before creating auth users.';
  end if;

  select o.id into v_operator_id from public.operators as o where o.owner_id = p_user_id
  order by o.created_at, o.id limit 1;

  if v_operator_id is null then
    insert into public.operators (owner_id)
    values (p_user_id) returning id into v_operator_id;
  end if;

  insert into public.operator_members (operator_id, user_id, role_id, status)
  values (v_operator_id, p_user_id, owner_role_id, 'active')
  on conflict (operator_id, user_id) do update
    set role_id = excluded.role_id, status = 'active';
end $$;

revoke all on function public.ensure_user_operator(uuid, jsonb, text) from public, anon, authenticated;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform public.ensure_user_operator(new.id, new.raw_user_meta_data, new.email);
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.provision_current_user_operator()
returns void language plpgsql security definer set search_path = '' as $$
declare
  current_user_id uuid := auth.uid();
  current_user_metadata jsonb;
  current_user_email text;
begin
  if current_user_id is null then
    raise exception 'Authentication is required.' using errcode = '28000';
  end if;
  select raw_user_meta_data, email into current_user_metadata, current_user_email
  from auth.users where id = current_user_id;
  if not found then
    raise exception 'Authenticated user was not found.' using errcode = '28000';
  end if;
  perform public.ensure_user_operator(current_user_id, current_user_metadata, current_user_email);
end $$;

revoke all on function public.provision_current_user_operator() from public, anon;
grant execute on function public.provision_current_user_operator() to authenticated;

-- Add an application role claim without changing Supabase's Postgres `role`
-- claim, which must remain `authenticated` for signed-in users.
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


alter table public.roles
  add constraint roles_operator_fk foreign key (operator_id) references public.operators(id) on delete cascade;

create index on public.operator_members (user_id);

create index on public.drivers (user_id);

alter table public.agent_grants
  add constraint agent_grants_vehicle_fk foreign key (vehicle_id) references public.vehicles(id) on delete cascade;

create index trip_stops_location_id_idx on public.trip_stops (location_id);
create index locations_name_lower_idx on public.locations (lower(name));
create index trips_status_idx on public.trips (status);
create index trips_operator_id_idx on public.trips (operator_id);
create index on public.trips (driver_user_id);

create index on public.bookings (trip_id);
create index on public.bookings (operator_id);
create index on public.bookings (booked_by);

create unique index booking_seats_one_active_seat_segment
  on public.booking_seats (trip_id, service_date, seat_code, segment_no) where active;
create index booking_seats_by_booking on public.booking_seats (booking_id);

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

alter table permissions       enable row level security;
alter table roles             enable row level security;
alter table role_permissions  enable row level security;
alter table platform_members  enable row level security;
alter table operators         enable row level security;
alter table operator_members  enable row level security;
alter table drivers           enable row level security;
alter table agents            enable row level security;
alter table agent_grants      enable row level security;
alter table vehicles          enable row level security;
alter table trips             enable row level security;
alter table locations          enable row level security;
alter table location_points    enable row level security;
alter table trip_stops        enable row level security;
alter table trip_seat_fares   enable row level security;
alter table bookings          enable row level security;
alter table booking_seats     enable row level security;
alter table audit_log         enable row level security;

create policy permissions_select on permissions for select to authenticated using (true);
create policy role_perms_select  on role_permissions for select to authenticated using (true);
create policy roles_select on roles for select to authenticated
  using (operator_id is null or is_operator_member(operator_id));

create policy platform_members_select on platform_members for select to authenticated
  using (user_id = (select auth.uid()) or has_platform_perm('platform_staff.manage'));

create policy operators_select on operators for select to authenticated
  using (status = 'approved' or owner_id = (select auth.uid())
         or is_operator_member(id) or has_platform_perm('operators.review'));
create policy operators_update on operators for update to authenticated
  using (has_operator_perm(id, 'operator.manage')) with check (has_operator_perm(id, 'operator.manage'));

create policy op_members_select on operator_members for select to authenticated
  using (user_id = (select auth.uid()) or has_operator_perm(operator_id, 'staff.view'));

create policy drivers_select on drivers for select to authenticated
  using (user_id = (select auth.uid()) or has_operator_perm(operator_id, 'drivers.manage'));
create policy drivers_write on drivers for all to authenticated
  using (has_operator_perm(operator_id, 'drivers.manage'))
  with check (has_operator_perm(operator_id, 'drivers.manage'));

create policy agents_select on agents for select to authenticated
  using (user_id = (select auth.uid()) or has_platform_perm('users.view'));
create policy agent_grants_select on agent_grants for select to authenticated
  using (agent_id = (select auth.uid()) or has_operator_perm(operator_id, 'agents.manage'));
create policy agent_grants_write on agent_grants for all to authenticated
  using (has_operator_perm(operator_id, 'agents.manage'))
  with check (has_operator_perm(operator_id, 'agents.manage'));

create policy vehicles_select on vehicles for select to authenticated
  using (is_operator_member(operator_id));
create policy vehicles_write on vehicles for all to authenticated
  using (has_operator_perm(operator_id, 'vehicles.manage'))
  with check (has_operator_perm(operator_id, 'vehicles.manage'));

create policy locations_select on locations for select to authenticated
  using (exists (select 1 from trip_stops s join trips t on t.id = s.trip_id
    where s.location_id = locations.id
      and (t.status = 'scheduled' or is_operator_member(t.operator_id))));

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
create policy trip_seat_fares_select on trip_seat_fares for select to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and
    (t.status = 'scheduled' or is_operator_member(t.operator_id))));
create policy trip_seat_fares_write on trip_seat_fares for all to authenticated
  using (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')))
  with check (exists (select 1 from trips t where t.id = trip_id and has_operator_perm(t.operator_id, 'trips.manage')));

create policy bookings_select on bookings for select to authenticated
  using (booked_by = (select auth.uid())
         or has_operator_perm(operator_id, 'bookings.view')
         or has_platform_perm('bookings.view_all'));
create policy booking_seats_select on booking_seats for select to authenticated
  using (exists (select 1 from bookings b where b.id = booking_id));

create policy audit_select on audit_log for select to authenticated
  using (has_platform_perm('bookings.view_all'));

-- The create-booking Edge Function reads the created booking after the RPC returns.
grant select, update on public.bookings to service_role;



-- booking_seats.segment_no is the stop_order where a leg starts, so a stop with
-- reservations on the leg before or after it must not be removed or renumbered.
create function public.protect_booked_trip_stop() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Same row lock as the booking functions, so a concurrent booking is not missed.
  perform 1 from trips where id = old.trip_id for update;
  if exists (select 1 from booking_seats
             where trip_id = old.trip_id
               and segment_no in (old.stop_order - 1, old.stop_order)) then
    raise exception 'trip stop is used by bookings' using errcode = '23503';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end $$;

revoke all on function public.protect_booked_trip_stop() from public, anon, authenticated;

create trigger trip_stops_protect_delete before delete on public.trip_stops
  for each row execute function public.protect_booked_trip_stop();
create trigger trip_stops_protect_renumber before update of trip_id, stop_order on public.trip_stops
  for each row
  when (old.trip_id is distinct from new.trip_id or old.stop_order is distinct from new.stop_order)
  execute function public.protect_booked_trip_stop();

-- A vehicle cannot have two active trips departing at the same time on a shared day.
-- A recurring trip departs at its first stop's time, so trips without stops yet
-- also count as duplicates of each other.
create or replace function public.trip_departure_time(p_trip uuid) returns time
language sql stable set search_path = public as $$
  select coalesce(departs_time, arrives_time) from trip_stops
  where trip_id = p_trip order by stop_order limit 1;
$$;

create or replace function public.assert_trip_not_duplicate(p_new public.trips) returns void
language plpgsql set search_path = public as $$
declare
  v_time time := trip_departure_time(p_new.id);
begin
  -- Serialize writes per vehicle so concurrent requests cannot both pass the check.
  perform 1 from vehicles where id = p_new.vehicle_id for no key update;

  if exists (
    select 1 from trips t
    where t.vehicle_id = p_new.vehicle_id and t.id <> p_new.id and t.status in ('draft', 'scheduled')
      and case
        when p_new.operating_days is null and t.operating_days is null
          then trip_departure_time(t.id) is not distinct from v_time
        when p_new.operating_days is not null and t.operating_days is not null
          then t.time_zone = p_new.time_zone and t.operating_days && p_new.operating_days
            and trip_departure_time(t.id) is not distinct from v_time
        else false
      end
  ) then
    raise exception 'duplicate trip for this vehicle' using errcode = '23505';
  end if;
end $$;

create or replace function public.prevent_duplicate_trip() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status not in ('draft', 'scheduled') then return new; end if;
  -- Leave edits that keep the schedule alone.
  if tg_op = 'UPDATE' and old.status in ('draft', 'scheduled')
     and (old.vehicle_id, old.operating_days, old.time_zone)
       is not distinct from (new.vehicle_id, new.operating_days, new.time_zone) then
    return new;
  end if;
  perform assert_trip_not_duplicate(new);
  return new;
end $$;

-- Adding or retiming the first stop sets a recurring trip's departure time.
create or replace function public.prevent_duplicate_trip_departure() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_trip trips%rowtype;
begin
  select * into v_trip from trips where id = new.trip_id;
  if v_trip.operating_days is not null and v_trip.status in ('draft', 'scheduled')
     and not exists (select 1 from trip_stops
                     where trip_id = new.trip_id and stop_order < new.stop_order) then
    perform assert_trip_not_duplicate(v_trip);
  end if;
  return new;
end $$;

revoke all on function
  public.trip_departure_time(uuid), public.assert_trip_not_duplicate(public.trips),
  public.prevent_duplicate_trip(), public.prevent_duplicate_trip_departure()
from public, anon, authenticated;

drop trigger if exists trips_prevent_duplicate on public.trips;
create trigger trips_prevent_duplicate
  before insert or update of vehicle_id, operating_days, time_zone, status
  on public.trips for each row execute function public.prevent_duplicate_trip();

create or replace function public.set_trips_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger trips_set_updated_at
  before update on public.trips
  for each row execute function public.set_trips_updated_at();

drop trigger if exists trip_stops_prevent_duplicate on public.trip_stops;
create trigger trip_stops_prevent_duplicate
  after insert or update of departs_time, arrives_time, stop_order
  on public.trip_stops for each row execute function public.prevent_duplicate_trip_departure();

create function public.trip_pickup_points(p_trip uuid)
returns table (stop_id uuid, stop_order int, name text,
               arrives_at timestamptz, departs_at timestamptz)
language sql stable security definer set search_path = public as $$
  select s.id, s.stop_order, l.name, s.arrives_at, s.departs_at
  from trips t
  join trip_stops s on s.trip_id = t.id
  join locations l on l.id = s.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and s.stop_order < (select max(last_stop.stop_order)
                        from trip_stops last_stop where last_stop.trip_id = p_trip)
    and (select count(*) from trip_stops r
         where r.trip_id = p_trip and r.stop_order >= s.stop_order)
       = (select max(last_stop.stop_order) - s.stop_order + 1
          from trip_stops last_stop where last_stop.trip_id = p_trip)
  order by s.stop_order;
$$;

create function public.trip_drop_points(p_trip uuid, p_pickup_stop uuid)
returns table (stop_id uuid, stop_order int, name text,
               arrives_at timestamptz, departs_at timestamptz)
language sql stable security definer set search_path = public as $$
  select drop_stop.id, drop_stop.stop_order, l.name,
         drop_stop.arrives_at, drop_stop.departs_at
  from trips t
  join trip_stops pickup on pickup.trip_id = t.id and pickup.id = p_pickup_stop
  join trip_stops drop_stop on drop_stop.trip_id = t.id
  join locations l on l.id = drop_stop.location_id
  where t.id = p_trip and t.status = 'scheduled'
    and drop_stop.stop_order > pickup.stop_order
    and (select count(*) from trip_stops r
         where r.trip_id = p_trip
           and r.stop_order between pickup.stop_order and drop_stop.stop_order)
       = drop_stop.stop_order - pickup.stop_order + 1
  order by drop_stop.stop_order;
$$;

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

create or replace function public.book_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_passenger_name text, p_passenger_phone text default null,
  p_service_date date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_service_date date;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_channel booking_channel;
  v_agent uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct selected.seat_code)
                                from unnest(p_seats) as selected(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  v_service_date := p_service_date;
  select (v_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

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

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;

  select count(*), coalesce(sum(f.price), 0)
    into v_fare_count, v_total
  from trip_seat_fares f
  where f.trip_id = p_trip
    and f.from_stop_order = v_from_order and f.to_stop_order = v_to_order
    and f.seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  if has_operator_perm(v_trip.operator_id, 'bookings.create') then
    v_channel := 'operator_staff';
  elsif agent_can_book(v_trip.operator_id, v_trip.vehicle_id) then
    v_channel := 'agent'; v_agent := v_uid;
  else
    v_channel := 'customer';
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        service_date, booked_by, customer_name, customer_phone, customer_email,
                        agent_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, nullif(trim(p_passenger_name), ''), nullif(trim(p_passenger_phone), ''), null,
          v_agent, v_channel,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, v_service_date, seat_code, segment_no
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



create function public.release_expired_bookings() returns void
language sql security definer set search_path = public as $$
  with x as (update bookings set status = 'cancelled'
             where status = 'pending' and expires_at < now() returning id)
  update booking_seats set active = false where booking_id in (select id from x);
$$;

revoke all on function
  public.has_platform_perm(text), public.has_operator_perm(uuid,text), public.is_operator_member(uuid),
  public.agent_can_book(uuid,uuid), public.trip_pickup_points(uuid),
  public.trip_drop_points(uuid,uuid), public.taken_seats(uuid,uuid,uuid),
  public.book_seats(uuid,uuid,uuid,text[],text,text,date),
  public.release_expired_bookings()
from public, anon;

grant execute on function
  public.has_platform_perm(text), public.has_operator_perm(uuid,text), public.is_operator_member(uuid),
  public.agent_can_book(uuid,uuid), public.trip_pickup_points(uuid),
  public.trip_drop_points(uuid,uuid), public.taken_seats(uuid,uuid,uuid),
  public.book_seats(uuid,uuid,uuid,text[],text,text,date)
to authenticated;

create function public.book_guest_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_customer_name text, p_customer_phone text, p_customer_email text, p_service_date date)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_id uuid;
begin
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct seat_code) from unnest(p_seats) as s(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;
  if nullif(trim(p_customer_name), '') is null then raise exception 'customer name is required'; end if;
  if nullif(trim(p_customer_phone), '') is null or nullif(trim(p_customer_email), '') is null then
    raise exception 'customer phone and email are required';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  select (p_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

  select stop_order into v_from_order from trip_stops where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1 from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1 from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;
  select count(*), coalesce(sum(price), 0) into v_fare_count, v_total
  from trip_seat_fares
  where trip_id = p_trip and from_stop_order = v_from_order and to_stop_order = v_to_order
    and seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id, service_date,
                        booked_by, customer_name, customer_phone, customer_email,
                        channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, trim(p_customer_name), nullif(trim(p_customer_phone), ''), nullif(trim(p_customer_email), ''),
          'customer', 'pending', v_total, now() + interval '10 minutes')
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, p_service_date, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', 'guest', 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
  return v_id;
end $$;

revoke all on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date) from public, anon, authenticated;
grant execute on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date) to service_role;

create function public.submit_guest_booking_payment(p_booking uuid, p_utr text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_booking bookings%rowtype;
begin
  if p_utr is null or p_utr !~ '^[A-Za-z0-9/-]{6,64}$' then
    raise exception 'invalid UPI transaction ID';
  end if;

  select * into v_booking from bookings where id = p_booking for update;
  if not found or v_booking.booked_by is not null then raise exception 'guest booking not found'; end if;
  if v_booking.status <> 'pending' or v_booking.payment_status <> 'not_submitted' then
    raise exception 'booking is not awaiting payment submission';
  end if;
  if v_booking.expires_at is null or v_booking.expires_at <= now() then
    raise exception 'booking payment hold expired';
  end if;
  if not exists (select 1 from booking_seats where booking_id = p_booking and active) then
    raise exception 'booking has no active seats';
  end if;

  update bookings
  set upi_transaction_id = p_utr,
      payment_status = 'submitted',
      status = 'confirmed',
      expires_at = null
  where id = p_booking;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.payment_submitted', 'booking', p_booking,
          jsonb_build_object('payment_status', 'submitted'));
  return p_booking;
end $$;

revoke all on function public.submit_guest_booking_payment(uuid,text) from public, anon, authenticated;
grant execute on function public.submit_guest_booking_payment(uuid,text) to service_role;

create function public.review_booking_payment(
  p_vehicle uuid,
  p_booking uuid,
  p_operator uuid,
  p_actor uuid,
  p_decision text
)
returns payment_status
language plpgsql security definer set search_path = public as $$
declare
  v_status payment_status;
begin
  if p_decision is null or p_decision not in ('confirm', 'reject') then
    raise exception 'invalid payment review decision';
  end if;

  update bookings b
  set payment_status = case p_decision
    when 'confirm' then 'verified'::payment_status
    else 'rejected'::payment_status
  end
  where b.id = p_booking
    and b.operator_id = p_operator
    and b.payment_status = 'submitted'
    and exists (
      select 1 from trips t
      where t.id = b.trip_id and t.vehicle_id = p_vehicle
    )
  returning b.payment_status into v_status;

  if v_status is null then
    raise exception 'booking payment is not awaiting review' using errcode = 'P0001';
  end if;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (
    p_actor,
    case p_decision when 'confirm' then 'booking.payment_verified' else 'booking.payment_rejected' end,
    'booking',
    p_booking,
    jsonb_build_object('payment_status', v_status)
  );
  return v_status;
end $$;

revoke all on function public.review_booking_payment(uuid,uuid,uuid,uuid,text)
  from public, anon, authenticated;
grant execute on function public.review_booking_payment(uuid,uuid,uuid,uuid,text)
  to service_role;

create function public.assert_booking_location_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_pickup_point uuid,
  p_dropoff_point uuid
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_from_location uuid;
  v_to_location uuid;
  v_point_location uuid;
  v_point_type text;
  v_point_active boolean;
begin
  select from_stop.location_id, to_stop.location_id
    into v_from_location, v_to_location
  from trip_stops from_stop
  join trip_stops to_stop on to_stop.trip_id = from_stop.trip_id
  where from_stop.trip_id = p_trip
    and from_stop.id = p_from_stop
    and to_stop.id = p_to_stop;
  if not found then raise exception 'invalid pickup or drop-off stop'; end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_pickup_point;
  if not found or not v_point_active or v_point_location <> v_from_location
     or v_point_type not in ('pickup', 'both') then
    raise exception 'invalid pickup point for selected origin';
  end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_dropoff_point;
  if not found or not v_point_active or v_point_location <> v_to_location
     or v_point_type not in ('dropoff', 'both') then
    raise exception 'invalid drop-off point for selected destination';
  end if;
end $$;

create function public.validate_booking_location_points()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.pickup_point_id is null and new.dropoff_point_id is null then
    return new;
  end if;
  if new.pickup_point_id is null or new.dropoff_point_id is null then
    raise exception 'pickup and drop-off points are both required';
  end if;
  perform public.assert_booking_location_points(
    new.trip_id,
    new.start_stop_id,
    new.end_stop_id,
    new.pickup_point_id,
    new.dropoff_point_id
  );
  return new;
end $$;

drop trigger if exists bookings_validate_location_points on public.bookings;
create trigger bookings_validate_location_points
  before insert or update of trip_id, start_stop_id, end_stop_id,
    pickup_point_id, dropoff_point_id
  on public.bookings
  for each row execute function public.validate_booking_location_points();

create function public.book_guest_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_customer_name text,
  p_customer_phone text,
  p_customer_email text,
  p_service_date date
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_guest_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_customer_name, p_customer_phone, p_customer_email, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

create function public.book_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_passenger_name text,
  p_passenger_phone text,
  p_service_date date
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_passenger_name, p_passenger_phone, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

revoke all on function public.assert_booking_location_points(uuid,uuid,uuid,uuid,uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.validate_booking_location_points()
  from public, anon, authenticated, service_role;
revoke all on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats(uuid,uuid,uuid,text[],text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,date)
  from public, anon, authenticated, service_role;
grant execute on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,text,date)
  to service_role;
grant execute on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,date)
  to authenticated;
