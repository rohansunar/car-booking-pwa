-- Remove trips.origin, destination, service_start_date and service_end_date.
-- Route end points come from trip_stops; recurring trips run on operating_days until their status changes.

-- The view selects the removed columns, so it must be dropped and recreated.
drop view if exists public.search_route_stop_pairs;

-- One row per scheduled trip and valid pickup/dropoff stop pair.
create or replace view public.search_route_stop_pairs
with (security_invoker = true) as
select
  t.id as trip_id,
  t.operator_id,
  operator_row.name as operator_name,
  t.vehicle_id,
  vehicle.plate_no as vehicle_name,
  vehicle.plate_no,
  vehicle.seat_count as vehicle_seat_count,
  pickup_location.name as trip_origin,
  pickup_location.city as pickup_city,
  dropoff_location.name as trip_destination,
  dropoff_location.city as dropoff_city,
  t.departs_at,
  t.arrives_at,
  t.departure_time,
  t.arrival_time,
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
  dropoff.departs_time as dropoff_departs_time
from public.trips t
join public.operators operator_row on operator_row.id = t.operator_id
join public.vehicles vehicle on vehicle.id = t.vehicle_id
join public.trip_stops pickup on pickup.trip_id = t.id
join public.locations pickup_location on pickup_location.id = pickup.location_id
join public.trip_stops dropoff on dropoff.trip_id = t.id
join public.locations dropoff_location on dropoff_location.id = dropoff.location_id
where t.status = 'scheduled'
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

-- RPC flow: match requested stops, select the requested service date,
-- count segment availability, then return the public result fields.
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
  trip_origin text,
  trip_destination text,
  trip_departs_at timestamptz,
  trip_arrives_at timestamptz,
  from_stop_order integer,
  to_stop_order integer,
  travel_date date,
  travel_time_minutes integer,
  available_seat_count integer
)
language sql stable security invoker set search_path = public as $$
  with
  -- Match the requested names/cities and resolve local stop times for this date.
  route_options as (
    select pair.*,
           coalesce(pair.departs_at,
             (p_travel_date + pair.departure_time) at time zone pair.time_zone) as trip_departs_at,
           coalesce(pair.arrives_at,
             (p_travel_date + pair.arrival_time) at time zone pair.time_zone) as trip_arrives_at,
           case when pair.operating_days is null
             then (pair.departs_at at time zone pair.time_zone)::date
             else p_travel_date
           end as service_date,
           coalesce(pair.pickup_departs_at, pair.pickup_arrives_at,
             (p_travel_date + coalesce(pair.pickup_departs_time, pair.pickup_arrives_time, pair.departure_time))
               at time zone pair.time_zone, pair.departs_at) as pickup_at,
           coalesce(pair.dropoff_arrives_at, pair.dropoff_departs_at,
             (p_travel_date + coalesce(pair.dropoff_arrives_time, pair.dropoff_departs_time, pair.arrival_time))
               at time zone pair.time_zone, pair.arrives_at) as dropoff_at
    from public.search_route_stop_pairs pair
    where (lower(pair.trip_origin) = lower(trim(p_from))
        or lower(pair.pickup_city) = lower(trim(p_from)))
      and (lower(pair.trip_destination) = lower(trim(p_to))
        or lower(pair.dropoff_city) = lower(trim(p_to)))
  ),
  -- Keep future departures that operate on the requested local calendar date.
  scheduled_routes as (
    select route.*
    from route_options route
    where (route.pickup_at at time zone p_time_zone)::date = p_travel_date
      and route.pickup_at > now()
      and (
        (route.operating_days is null and route.trip_departs_at is not null
          and route.trip_arrives_at is not null)
        or (route.operating_days is not null
          and extract(isodow from p_travel_date)::smallint = any(route.operating_days))
      )
  ),
  -- Delegate seat counting so its reservation rules can be debugged independently.
  route_inventory as (
    select route.*,
           public.search_route_available_seats(
             route.trip_id,
             route.service_date,
             route.vehicle_seat_count,
             route.pickup_order,
             route.dropoff_order
           ) as available_seat_count
    from scheduled_routes route
  )
  -- Return the matched segment endpoints and the travel time between them.
  select route.trip_id,
         route.operator_id,
         route.operator_name,
         route.vehicle_id,
         route.vehicle_name,
         route.plate_no,
         route.trip_origin,
         route.trip_destination,
         route.trip_departs_at,
         route.trip_arrives_at,
         route.pickup_order as from_stop_order,
         route.dropoff_order as to_stop_order,
         route.service_date as travel_date,
         ceil(extract(epoch from (route.dropoff_at - route.pickup_at)) / 60)::integer as travel_time_minutes,
         route.available_seat_count
  from route_inventory route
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
  v_agent uuid; v_contact_customer uuid;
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
  v_service_date := coalesce(p_service_date, (v_trip.departs_at at time zone v_trip.time_zone)::date);
  if v_service_date is null then raise exception 'service date is required for recurring trips'; end if;
  if v_trip.operating_days is null then
    if p_service_date is not null and v_service_date <> (v_trip.departs_at at time zone v_trip.time_zone)::date then
      raise exception 'service date does not match this trip';
    end if;
    v_departure_at := v_trip.departs_at;
  else
    if not (extract(isodow from v_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
    v_departure_at := (v_service_date + v_trip.departure_time) at time zone v_trip.time_zone;
  end if;
  if v_departure_at <= now() then raise exception 'trip not bookable'; end if;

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

  v_contact_customer := public.find_or_create_customer(p_passenger_name, p_passenger_phone, null);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        service_date, booked_by, customer_id, agent_id, channel,
                        status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, v_contact_customer, v_agent, v_channel,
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
  v_customer uuid;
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
  if v_trip.operating_days is null then
    if p_service_date <> (v_trip.departs_at at time zone v_trip.time_zone)::date then
      raise exception 'service date does not match this trip';
    end if;
    v_departure_at := v_trip.departs_at;
  else
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
    v_departure_at := (p_service_date + v_trip.departure_time) at time zone v_trip.time_zone;
  end if;
  if v_departure_at <= now() then raise exception 'trip not bookable'; end if;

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

  v_customer := public.find_or_create_customer(p_customer_name, p_customer_phone, p_customer_email);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id, service_date,
                        booked_by, customer_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, v_customer, 'customer', 'pending', v_total, now() + interval '10 minutes')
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

alter table public.trips
  drop constraint if exists trips_check1,
  drop column if exists origin,
  drop column if exists destination,
  drop column if exists service_start_date,
  drop column if exists service_end_date;

notify pgrst, 'reload schema';
