-- Preserve existing adjacent-leg prices as direct fares for those same stop pairs.
alter table public.trip_seat_fares
  add column from_stop_order int,
  add column to_stop_order int;

update public.trip_seat_fares fare
set from_stop_order = segment.from_stop_order,
    to_stop_order = segment.to_stop_order
from public.trip_segments segment
where segment.trip_id = fare.trip_id
  and segment.segment_no = fare.segment_no;

alter table public.trip_seat_fares
  alter column from_stop_order set not null,
  alter column to_stop_order set not null,
  drop constraint trip_seat_fares_pkey,
  drop constraint trip_seat_fares_trip_id_segment_no_fkey,
  drop column segment_no,
  add constraint trip_seat_fares_pkey
    primary key (trip_id, from_stop_order, to_stop_order, seat_code),
  add constraint trip_seat_fares_trip_fk
    foreign key (trip_id) references public.trips(id) on delete cascade,
  add constraint trip_seat_fares_from_stop_fk
    foreign key (trip_id, from_stop_order)
    references public.trip_stops(trip_id, stop_order) on delete cascade,
  add constraint trip_seat_fares_to_stop_fk
    foreign key (trip_id, to_stop_order)
    references public.trip_stops(trip_id, stop_order) on delete cascade,
  add constraint trip_seat_fares_forward_route_check
    check (to_stop_order > from_stop_order);

-- Booking totals now use the configured fare for the exact requested route.
create or replace function public.book_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_passenger_name text, p_passenger_phone text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_segment_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_channel booking_channel;
  v_agent uuid; v_customer uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct selected.seat_code)
                                from unnest(p_seats) as selected(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' or v_trip.departs_at <= now() then
    raise exception 'trip not bookable';
  end if;

  select stop_order into v_from_order from trip_stops
   where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops
   where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1
    from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1
      from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id
        and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_segment_count from trip_segments
   where trip_id = p_trip and segment_no >= v_from_order and segment_no < v_to_order;
  if v_segment_count <> v_to_order - v_from_order then
    raise exception 'trip route is missing one or more segments';
  end if;

  select count(*), coalesce(sum(f.price), 0)
    into v_fare_count, v_total
  from trip_seat_fares f
  where f.trip_id = p_trip
    and f.from_stop_order = v_from_order and f.to_stop_order = v_to_order
    and f.seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  if has_operator_perm(v_trip.operator_id, 'bookings.create') then
    v_channel := 'operator_staff';
  elsif agent_can_book(v_trip.operator_id, v_trip.vehicle_id) then
    v_channel := 'agent'; v_agent := v_uid;
  else
    v_channel := 'customer'; v_customer := v_uid;
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        booked_by, customer_id, agent_id, channel,
                        passenger_name, passenger_phone, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop,
          v_uid, v_customer, v_agent, v_channel,
          p_passenger_name, p_passenger_phone,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, seat_code, segment_no)
    select v_id, p_trip, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (v_uid, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', v_channel, 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
  return v_id;
end $$;
