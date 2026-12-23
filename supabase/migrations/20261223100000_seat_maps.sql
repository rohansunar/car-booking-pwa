-- Seat maps: layouts become rows of cells (bench rows, gaps, window/middle/aisle,
-- facing), and vehicles stop copying seat_count.
-- Existing seat_rows are converted in place. Positions start as 'none'.

-- Seat maps describe a vehicle layout as rows of cells. Rows may hold different
-- numbers of cells, so bench rows and rows of four are supported:
--   {"rows": [
--     [{"type": "seat", "code": "1A", "position": "window", "facing": "forward"},
--      {"type": "space"},
--      {"type": "driver", "facing": "forward"}],
--     [{"type": "seat", "code": "2A", "position": "middle", "facing": "forward"}, ...]
--   ]}
-- Cell types: seat (bookable), driver (shown, not bookable), space (empty gap).
-- position: window | middle | aisle | none. facing: forward | backward | left | right.

create function public.layout_seat_codes(p_seat_map jsonb)
returns table (seat_code text)
language sql immutable set search_path = public as $$
  select (jsonb_path_query(p_seat_map, 'lax $.rows[*][*] ? (@.type == "seat").code') #>> '{}') as seat_code;
$$;

create function public.seat_map_is_valid(p_seat_map jsonb)
returns boolean
language sql immutable set search_path = public as $$
  select jsonb_typeof(p_seat_map) = 'object'
    and jsonb_typeof(p_seat_map -> 'rows') = 'array'
    and (select count(*) from public.layout_seat_codes(p_seat_map)) >= 1
    and (select count(distinct seat_code) from public.layout_seat_codes(p_seat_map))
      = (select count(*) from public.layout_seat_codes(p_seat_map));
$$;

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
  layout.seat_count as vehicle_seat_count,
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
  layout.vehicle_image_path,
  layout.id as vehicle_layout_id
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

-- Vehicles read seat capacity from their layout. This drops the copied seat_count
-- (and its composite foreign key) and points vehicles at layouts by id only.
alter table public.vehicles drop column seat_count;

-- Layouts: seat maps replace seat_rows, id becomes the key.
alter table public.vehicle_layouts add column seat_map jsonb;

-- Convert each old seat_rows row into a row of cells. "D" becomes the driver cell.
-- Window/middle/aisle positions are unknown for existing layouts, so they start as "none".
update public.vehicle_layouts vl
set seat_map = jsonb_build_object('rows', coalesce((
  select jsonb_agg(
    (select coalesce(jsonb_agg(
        case when cell.code = 'D'
          then jsonb_build_object('type', 'driver', 'facing', 'forward')
          else jsonb_build_object('type', 'seat', 'code', cell.code, 'position', 'none', 'facing', 'forward')
        end order by cell.ord), '[]'::jsonb)
     from jsonb_array_elements_text(row_source.row_json) with ordinality as cell(code, ord))
    order by row_source.ord)
  from jsonb_array_elements(vl.seat_rows) with ordinality as row_source(row_json, ord)
), '[]'::jsonb));

alter table public.vehicle_layouts alter column seat_map set not null;
alter table public.vehicle_layouts drop column seat_rows;
alter table public.vehicle_layouts drop constraint vehicle_layouts_pkey;
alter table public.vehicle_layouts drop constraint if exists vehicle_layouts_id_seat_count_key;
alter table public.vehicle_layouts drop constraint if exists vehicle_layouts_id_key;
alter table public.vehicle_layouts add primary key (id);
alter table public.vehicle_layouts add constraint vehicle_layouts_seat_map_valid
  check (public.seat_map_is_valid(seat_map));

-- Vehicles reference layouts by id only; added after the layout key change.
alter table public.vehicles add constraint vehicles_vehicle_layout_id_fkey
  foreign key (vehicle_layout_id) references public.vehicle_layouts (id);

drop function if exists public.search_route_available_seats(uuid, date, integer, integer, integer);

-- Count available (unreserved) seats for a trip segment.
-- Counts all bookable seats in the vehicle's layout (driver and gap cells excluded)
-- that have no active booking across any segment in the requested stop range.
create or replace function public.search_route_available_seats(
  p_trip_id uuid,
  p_service_date date,
  p_vehicle_layout_id uuid,
  p_from_stop_order integer,
  p_to_stop_order integer
)
returns integer
language sql stable security invoker set search_path = public as $$
  select count(distinct seat.seat_code)::integer
  from public.vehicle_layouts layout
  cross join lateral public.layout_seat_codes(layout.seat_map) as seat(seat_code)
  where layout.id = p_vehicle_layout_id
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

comment on function public.search_route_available_seats(uuid, date, uuid, integer, integer) is
  'Counts layout seats not reserved over the trip segment range between two stops.';

revoke all on function public.search_route_available_seats(uuid, date, uuid, integer, integer)
  from public, anon, authenticated;
grant execute on function public.search_route_available_seats(uuid, date, uuid, integer, integer)
  to service_role;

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
      pair.vehicle_layout_id,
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
      route.vehicle_layout_id,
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
        route.vehicle_layout_id,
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
      join vehicle_layouts vl on vl.id = v.vehicle_layout_id
      cross join lateral public.layout_seat_codes(vl.seat_map) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id
        and layout_seat.seat_code = selected.seat_code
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

create or replace function public.book_guest_seats(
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
      join vehicle_layouts vl on vl.id = v.vehicle_layout_id
      cross join lateral public.layout_seat_codes(vl.seat_map) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id and layout_seat.seat_code = selected.seat_code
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

notify pgrst, 'reload schema';
