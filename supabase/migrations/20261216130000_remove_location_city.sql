-- Stop catalog rows are now identified by their name alone.
drop function if exists public.search_available_routes(text, text, date, integer, text);
drop view if exists public.search_route_stop_pairs;
drop function if exists public.trip_pickup_points(uuid);
drop function if exists public.trip_drop_points(uuid, uuid);
drop index if exists public.locations_city_lower_idx;

alter table public.locations
  drop constraint if exists locations_name_city_key,
  drop column if exists city;

do $$
begin
  if exists (
    select 1 from public.locations group by name having count(*) > 1
  ) then
    raise exception 'Duplicate location names must be merged or renamed before adding unique names.';
  end if;
end $$;

alter table public.locations
  add constraint locations_name_key unique (name);

create view public.search_route_stop_pairs
with (security_invoker = true) as
select
  t.id as trip_id,
  t.operator_id,
  owner_profile.full_name as operator_name,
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
  dropoff.departs_time as dropoff_departs_time
from public.trips t
join public.operators operator_row on operator_row.id = t.operator_id
join public.profiles owner_profile on owner_profile.id = operator_row.owner_id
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

create function public.search_available_routes(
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
  route_options as (
    select
      pair.trip_id,
      pair.operator_id,
      pair.operator_name,
      pair.vehicle_id,
      pair.vehicle_name,
      pair.plate_no,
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
  scheduled_routes as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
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
  route_inventory as (
    select
      route.trip_id,
      route.operator_id,
      route.operator_name,
      route.vehicle_id,
      route.vehicle_name,
      route.plate_no,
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

revoke all on function public.trip_pickup_points(uuid), public.trip_drop_points(uuid, uuid)
  from public, anon;
grant execute on function public.trip_pickup_points(uuid), public.trip_drop_points(uuid, uuid)
  to authenticated;
