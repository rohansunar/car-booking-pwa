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
