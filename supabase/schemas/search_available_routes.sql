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
