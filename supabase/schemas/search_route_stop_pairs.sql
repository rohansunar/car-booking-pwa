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

-- The route search RPC and its security-invoker view read these tables as service_role.
grant select on
  public.trips,
  public.operators,
  public.vehicles,
  public.trip_stops,
  public.locations,
  public.trip_segments,
  public.vehicle_layouts,
  public.booking_seats,
  public.trip_seat_fares
to service_role;
