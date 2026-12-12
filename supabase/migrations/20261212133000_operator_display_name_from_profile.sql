create or replace view public.search_route_stop_pairs
with (security_invoker = true) as
select
  t.id as trip_id,
  t.operator_id,
  owner_profile.full_name as operator_name,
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

update public.profiles profile
set full_name = operator.name
from public.operators operator
where operator.owner_id = profile.id
  and nullif(trim(profile.full_name), '') is null;

alter table public.operators
  drop column if exists name;

grant select on public.profiles to service_role;

create or replace function public.ensure_user_operator(p_user_id uuid, p_metadata jsonb, p_email text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  owner_role_id uuid;
  v_operator_id uuid;
begin
  insert into public.profiles (id, full_name, avatar_url, phone)
  values (p_user_id, p_metadata->>'full_name', p_metadata->>'avatar_url', p_metadata->>'phone')
  on conflict (id) do nothing;

  select id into owner_role_id
  from public.roles
  where scope = 'operator' and operator_id is null
    and name = 'Owner' and is_system = true;

  if owner_role_id is null then
    raise exception 'System operator Owner role is missing; seed the role tables before creating auth users.';
  end if;

  select operator_row.id into v_operator_id from public.operators as operator_row
  where operator_row.owner_id = p_user_id
  order by operator_row.created_at, operator_row.id limit 1;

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
