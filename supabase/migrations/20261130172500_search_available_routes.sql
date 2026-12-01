-- Indexes used by route and travel-date search.
create index if not exists locations_name_lower_idx on public.locations (lower(name));
create index if not exists locations_city_lower_idx on public.locations (lower(city));
create index if not exists trips_status_departure_idx on public.trips (status, departs_at);
create index if not exists trip_stops_location_id_idx on public.trip_stops (location_id);

-- Search scheduled trips by route and pickup date, returning only seats available
-- across every segment between the selected pickup and drop-off points.
create or replace function public.search_available_routes(
  p_from text,
  p_to text,
  p_travel_date date,
  p_min_seats int default 1,
  p_timezone text default 'Asia/Kolkata'
)
returns table (
  trip_id uuid,
  operator_id uuid,
  vehicle_id uuid,
  plate_no text,
  trip_origin text,
  trip_destination text,
  trip_departs_at timestamptz,
  trip_arrives_at timestamptz,
  pickup_stop_id uuid,
  pickup_point text,
  pickup_city text,
  pickup_order int,
  pickup_at timestamptz,
  dropoff_stop_id uuid,
  dropoff_point text,
  dropoff_city text,
  dropoff_order int,
  dropoff_at timestamptz,
  available_seat_count int,
  available_seats jsonb
)
language sql stable security definer set search_path = public as $$
  with route_options as (
    select t.id as trip_id,
           t.operator_id,
           t.vehicle_id,
           v.plate_no,
           t.origin as trip_origin,
           t.destination as trip_destination,
           t.departs_at as trip_departs_at,
           t.arrives_at as trip_arrives_at,
           pickup.id as pickup_stop_id,
           pickup_location.name as pickup_point,
           pickup_location.city as pickup_city,
           pickup.stop_order as pickup_order,
           coalesce(pickup.departs_at, pickup.arrives_at, t.departs_at) as pickup_at,
           dropoff.id as dropoff_stop_id,
           dropoff_location.name as dropoff_point,
           dropoff_location.city as dropoff_city,
           dropoff.stop_order as dropoff_order,
           coalesce(dropoff.arrives_at, dropoff.departs_at, t.arrives_at) as dropoff_at
    from trips t
    join vehicles v on v.id = t.vehicle_id
    join trip_stops pickup on pickup.trip_id = t.id
    join locations pickup_location on pickup_location.id = pickup.location_id
    join trip_stops dropoff on dropoff.trip_id = t.id
    join locations dropoff_location on dropoff_location.id = dropoff.location_id
    where t.status = 'scheduled'
      and p_min_seats >= 1
      and nullif(trim(p_from), '') is not null
      and nullif(trim(p_to), '') is not null
      and (
        lower(pickup_location.name) = lower(trim(p_from))
        or lower(pickup_location.city) = lower(trim(p_from))
      )
      and (
        lower(dropoff_location.name) = lower(trim(p_to))
        or lower(dropoff_location.city) = lower(trim(p_to))
      )
      and dropoff.stop_order > pickup.stop_order
      and (coalesce(pickup.departs_at, pickup.arrives_at, t.departs_at)
           at time zone p_timezone)::date = p_travel_date
      and coalesce(pickup.departs_at, pickup.arrives_at, t.departs_at) > now()
      and (
        select count(*)
        from trip_segments segment
        where segment.trip_id = t.id
          and segment.segment_no >= pickup.stop_order
          and segment.segment_no < dropoff.stop_order
      ) = dropoff.stop_order - pickup.stop_order
  ),
  available_seat_options as (
    select route.trip_id,
           route.pickup_stop_id,
           route.dropoff_stop_id,
           layout_seat.seat_code,
           sum(fare.price)::numeric(10,2) as total_price
    from route_options route
    join vehicles v on v.id = route.vehicle_id
    join vehicle_layouts layout on layout.seat_count = v.seat_count
    cross join lateral jsonb_array_elements(layout.seat_rows) as layout_row(row_json)
    cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
    join trip_segments segment
      on segment.trip_id = route.trip_id
     and segment.segment_no >= route.pickup_order
     and segment.segment_no < route.dropoff_order
    join trip_seat_fares fare
      on fare.trip_id = segment.trip_id
     and fare.segment_no = segment.segment_no
     and fare.seat_code = layout_seat.seat_code
    where layout_seat.seat_code <> 'D'
      and not exists (
        select 1
        from booking_seats reserved
        where reserved.trip_id = route.trip_id
          and reserved.seat_code = layout_seat.seat_code
          and reserved.segment_no = segment.segment_no
          and reserved.active
      )
    group by route.trip_id, route.pickup_stop_id, route.dropoff_stop_id,
             route.pickup_order, route.dropoff_order, layout_seat.seat_code
    having count(distinct segment.segment_no) = route.dropoff_order - route.pickup_order
  ),
  route_inventory as (
    select seat_option.trip_id,
           seat_option.pickup_stop_id,
           seat_option.dropoff_stop_id,
           count(*)::int as available_seat_count,
           jsonb_agg(
             jsonb_build_object('seat_code', seat_option.seat_code, 'total_price', seat_option.total_price)
             order by seat_option.seat_code
           ) as available_seats
    from available_seat_options seat_option
    group by seat_option.trip_id, seat_option.pickup_stop_id, seat_option.dropoff_stop_id
  )
  select route.trip_id,
         route.operator_id,
         route.vehicle_id,
         route.plate_no,
         route.trip_origin,
         route.trip_destination,
         route.trip_departs_at,
         route.trip_arrives_at,
         route.pickup_stop_id,
         route.pickup_point,
         route.pickup_city,
         route.pickup_order,
         route.pickup_at,
         route.dropoff_stop_id,
         route.dropoff_point,
         route.dropoff_city,
         route.dropoff_order,
         route.dropoff_at,
         inventory.available_seat_count,
         inventory.available_seats
  from route_options route
  join route_inventory inventory
    on inventory.trip_id = route.trip_id
   and inventory.pickup_stop_id = route.pickup_stop_id
   and inventory.dropoff_stop_id = route.dropoff_stop_id
  where inventory.available_seat_count >= p_min_seats
  order by route.pickup_at, route.trip_id;
$$;

comment on function public.search_available_routes(text, text, date, int, text) is
  'Searches scheduled trips by pickup, drop-off, and local travel date; returns seats with no active reservation on any requested segment and their summed segment fare.';

revoke all on function public.search_available_routes(text, text, date, int, text) from public, anon;
grant execute on function public.search_available_routes(text, text, date, int, text) to authenticated;
