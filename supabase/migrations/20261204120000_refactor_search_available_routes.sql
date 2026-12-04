-- Split route search into a stop-pair view, seat helper, and a readable RPC.
drop function if exists public.search_available_routes(text, text, date, integer, text);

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
  t.service_start_date,
  t.service_end_date,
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
    from public.trip_segments segment
    where segment.trip_id = t.id
      and segment.segment_no >= pickup.stop_order
      and segment.segment_no < dropoff.stop_order
  ) = dropoff.stop_order - pickup.stop_order;

comment on view public.search_route_stop_pairs is
  'Scheduled trips paired with valid pickup and dropoff rows from trip_stops.';

revoke all on public.search_route_stop_pairs from public, anon, authenticated;
grant select on public.search_route_stop_pairs to service_role;

-- Count usable seats that are not reserved across any segment in the requested stop range.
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
          and extract(isodow from p_travel_date)::smallint = any(route.operating_days)
          and (route.service_start_date is null or p_travel_date >= route.service_start_date)
          and (route.service_end_date is null or p_travel_date <= route.service_end_date))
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

notify pgrst, 'reload schema';
