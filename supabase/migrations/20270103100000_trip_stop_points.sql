-- Operators choose the pickup/drop-off points offered at each trip stop.

-- Pickup/drop-off points an operator selects for a trip stop. A selected point is
-- offered for both boarding and drop-off. A stop with no active selection offers
-- every active catalog point of its location, filtered by the point's type.
create table public.trip_stop_points (
  trip_stop_id      uuid not null references public.trip_stops(id) on delete cascade,
  location_point_id uuid not null references public.location_points(id) on delete cascade,
  created_at        timestamptz not null default now(),
  primary key (trip_stop_id, location_point_id)
);

-- No policies: only the service role and security definer functions reach it.
alter table public.trip_stop_points enable row level security;
revoke all on public.trip_stop_points from public, anon, authenticated;
grant select, insert, update, delete on public.trip_stop_points to service_role;

create function public.validate_trip_stop_point() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if not exists (
    select 1 from trip_stops s
    join location_points p on p.location_id = s.location_id
    where s.id = new.trip_stop_id and p.id = new.location_point_id and p.is_active
  ) then
    raise exception 'point is not available for this stop' using errcode = '23514';
  end if;
  return new;
end $$;

create trigger trip_stop_points_validate
  before insert or update on public.trip_stop_points
  for each row execute function public.validate_trip_stop_point();

-- A booked boarding or drop-off stop keeps its location; otherwise a change of
-- location discards the selection, which belongs to the old one.
create function public.reset_trip_stop_points() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- Same row lock as the booking functions, so a concurrent booking is not missed.
  perform 1 from trips where id = old.trip_id for update;
  if exists (select 1 from bookings
             where (start_stop_id = old.id or end_stop_id = old.id)
               and status <> 'cancelled') then
    raise exception 'trip stop location is used by bookings' using errcode = '23503';
  end if;
  delete from trip_stop_points where trip_stop_id = old.id;
  return new;
end $$;

create trigger trip_stops_reset_points
  before update of location_id on public.trip_stops
  for each row
  when (old.location_id is distinct from new.location_id)
  execute function public.reset_trip_stop_points();

-- The one place the rule lives: every active point of the stop's location, with
-- whether the operator selected it and whether customers may use it.
create function public.trip_stop_point_options(p_trip_stop uuid)
returns table (id uuid, point_type text, name text, selected boolean,
               for_pickup boolean, for_dropoff boolean)
language sql stable security definer set search_path = public as $$
  with points as (
    select p.id, p.point_type, p.name, p.display_order,
           sp.location_point_id is not null as selected
    from trip_stops s
    join location_points p on p.location_id = s.location_id and p.is_active
    left join trip_stop_points sp
      on sp.trip_stop_id = s.id and sp.location_point_id = p.id
    where s.id = p_trip_stop
  ), choice as (
    select coalesce(bool_or(selected), false) as made from points
  )
  select points.id, points.point_type, points.name, points.selected,
         case when choice.made then points.selected
              else points.point_type in ('pickup', 'both') end,
         case when choice.made then points.selected
              else points.point_type in ('dropoff', 'both') end
  from points cross join choice
  order by points.display_order, points.name;
$$;

-- Replaces a stop's selection in one transaction. An empty list clears it.
create function public.set_trip_stop_points(p_trip_stop uuid, p_points uuid[])
returns void
language plpgsql security definer set search_path = public as $$
begin
  perform 1 from trip_stops where id = p_trip_stop for update;
  delete from trip_stop_points where trip_stop_id = p_trip_stop;
  insert into trip_stop_points (trip_stop_id, location_point_id)
  select p_trip_stop, point_id
  from (select distinct unnest(p_points) as point_id) chosen;
end $$;

revoke all on function public.validate_trip_stop_point() from public, anon, authenticated;
revoke all on function public.reset_trip_stop_points() from public, anon, authenticated;
revoke all on function public.trip_stop_point_options(uuid) from public, anon, authenticated;
revoke all on function public.set_trip_stop_points(uuid,uuid[]) from public, anon, authenticated;
grant execute on function public.trip_stop_point_options(uuid) to service_role;
grant execute on function public.set_trip_stop_points(uuid,uuid[]) to service_role;

create or replace function public.assert_booking_location_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_pickup_point uuid,
  p_dropoff_point uuid
) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (
    select 1 from trip_stops from_stop
    join trip_stops to_stop on to_stop.trip_id = from_stop.trip_id
    where from_stop.trip_id = p_trip
      and from_stop.id = p_from_stop
      and to_stop.id = p_to_stop
  ) then raise exception 'invalid pickup or drop-off stop'; end if;

  if not exists (select 1 from public.trip_stop_point_options(p_from_stop) o
                 where o.id = p_pickup_point and o.for_pickup) then
    raise exception 'invalid pickup point for selected origin';
  end if;
  if not exists (select 1 from public.trip_stop_point_options(p_to_stop) o
                 where o.id = p_dropoff_point and o.for_dropoff) then
    raise exception 'invalid drop-off point for selected destination';
  end if;
end $$;
