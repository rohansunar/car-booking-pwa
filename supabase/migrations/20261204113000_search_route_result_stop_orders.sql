-- Recreate route search with segment stop orders and date, without the internal pickup stop id.
-- Return matched stop endpoints and their segment travel time.
drop function if exists public.search_available_routes(text, text, date, integer, text);

-- Recreate the route search RPC and refresh PostgREST schema cache.
-- Search routes and seat inventory in one database-side join.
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
  with route_options as (
    select t.id as trip_id, t.operator_id, operator_row.name as operator_name,
           t.vehicle_id, vehicle.plate_no as vehicle_name, vehicle.plate_no,
           vehicle.seat_count as vehicle_seat_count,
           pickup_location.name as trip_origin, dropoff_location.name as trip_destination,
           coalesce(t.departs_at, (p_travel_date + t.departure_time) at time zone t.time_zone) as trip_departs_at,
           coalesce(t.arrives_at, (p_travel_date + t.arrival_time) at time zone t.time_zone) as trip_arrives_at,
           pickup.stop_order as pickup_order,
           dropoff.stop_order as dropoff_order,
           t.operating_days, t.service_start_date, t.service_end_date,
           case when t.operating_days is null
             then (t.departs_at at time zone t.time_zone)::date
             else p_travel_date
           end as service_date,
           coalesce(pickup.departs_at, pickup.arrives_at,
             (p_travel_date + coalesce(pickup.departs_time, pickup.arrives_time, t.departure_time))
               at time zone t.time_zone, t.departs_at) as pickup_at,
           coalesce(dropoff.arrives_at, dropoff.departs_at,
             (p_travel_date + coalesce(dropoff.arrives_time, dropoff.departs_time, t.arrival_time))
               at time zone t.time_zone, t.arrives_at) as dropoff_at
    from public.trips t
    join public.operators operator_row on operator_row.id = t.operator_id
    join public.vehicles vehicle on vehicle.id = t.vehicle_id
    join public.trip_stops pickup on pickup.trip_id = t.id
    join public.locations pickup_location on pickup_location.id = pickup.location_id
    join public.trip_stops dropoff on dropoff.trip_id = t.id
    join public.locations dropoff_location on dropoff_location.id = dropoff.location_id
    where t.status = 'scheduled'
      and (lower(pickup_location.name) = lower(trim(p_from))
        or lower(pickup_location.city) = lower(trim(p_from)))
      and (lower(dropoff_location.name) = lower(trim(p_to))
        or lower(dropoff_location.city) = lower(trim(p_to)))
      and dropoff.stop_order > pickup.stop_order
      and (select count(*) from public.trip_segments segment
        where segment.trip_id = t.id
          and segment.segment_no >= pickup.stop_order
          and segment.segment_no < dropoff.stop_order)
        = dropoff.stop_order - pickup.stop_order
  ),
  scheduled_routes as (
    select route.* from route_options route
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
  route_inventory as (
    select route.*,
           (select count(distinct layout_seat.seat_code)::integer
            from public.vehicle_layouts layout
            cross join lateral jsonb_array_elements(layout.seat_rows) as row_data(seats)
            cross join lateral jsonb_array_elements_text(
              case when jsonb_typeof(row_data.seats) = 'array' then row_data.seats else '[]'::jsonb end
            ) as layout_seat(seat_code)
            where layout.seat_count = route.vehicle_seat_count
              and layout_seat.seat_code <> 'D'
              and not exists (
                select 1 from public.booking_seats reserved
                where reserved.trip_id = route.trip_id
                  and reserved.service_date = route.service_date
                  and reserved.active
                  and reserved.seat_code = layout_seat.seat_code
                  and reserved.segment_no >= route.pickup_order
                  and reserved.segment_no < route.dropoff_order
              )) as available_seat_count
    from scheduled_routes route
  )
  select route.trip_id, route.operator_id, route.operator_name,
         route.vehicle_id, route.vehicle_name, route.plate_no,
         route.trip_origin, route.trip_destination,
         route.trip_departs_at, route.trip_arrives_at,
         route.pickup_order as from_stop_order,
         route.dropoff_order as to_stop_order,
         route.service_date as travel_date,
         ceil(extract(epoch from (route.dropoff_at - route.pickup_at)) / 60)::integer as travel_time_minutes,
         route.available_seat_count
  from route_inventory route
  where route.available_seat_count >= p_min_seats
  order by route.pickup_at, route.trip_id;
$$;

revoke all on function public.search_available_routes(text, text, date, integer, text) from public, anon, authenticated;
grant execute on function public.search_available_routes(text, text, date, integer, text) to service_role;

notify pgrst, 'reload schema';
