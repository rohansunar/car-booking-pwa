-- Count available (unreserved) seats for a trip segment.
-- Counts all usable seats (excluding driver seat 'D') that have no active booking
-- across any segment in the requested stop range.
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
