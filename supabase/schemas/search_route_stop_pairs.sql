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
  -- Customers pay the operator by UPI, so an operator without a UPI ID is not listed.
  and nullif(btrim(operator_row.upi_id), '') is not null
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
