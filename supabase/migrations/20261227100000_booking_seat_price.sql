-- Saves the fare of each seat on booking_seats when a booking is created, so later
-- fare changes do not alter it. Both booking functions are otherwise unchanged.

-- Fare for the whole pickup to drop-off journey. It is repeated on every segment
-- row of the seat, so do not sum across segments. Null when not known.
alter table public.booking_seats
  add column seat_price numeric(10,2) check (seat_price >= 0);

-- Backfill existing bookings only where today's fares still add up to the amount
-- that was charged. Others stay null.
with seat_fares as (
  select distinct bs.booking_id, bs.seat_code, f.price, b.total_amount
  from public.booking_seats bs
  join public.bookings b on b.id = bs.booking_id
  join public.trip_stops s on s.trip_id = b.trip_id and s.id = b.start_stop_id
  join public.trip_stops e on e.trip_id = b.trip_id and e.id = b.end_stop_id
  left join public.trip_seat_fares f
    on f.trip_id = b.trip_id and f.from_stop_order = s.stop_order
   and f.to_stop_order = e.stop_order and f.seat_code = bs.seat_code
), matching as (
  select booking_id from seat_fares
  group by booking_id, total_amount
  having count(price) = count(*) and sum(price) = total_amount
)
update public.booking_seats bs
   set seat_price = f.price
  from seat_fares f
 where f.booking_id = bs.booking_id and f.seat_code = bs.seat_code
   and bs.booking_id in (select booking_id from matching);

create or replace function public.book_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_passenger_name text, p_passenger_phone text default null,
  p_service_date date default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_service_date date;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_channel booking_channel;
  v_agent uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'not authenticated'; end if;
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct selected.seat_code)
                                from unnest(p_seats) as selected(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  v_service_date := p_service_date;
  select (v_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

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
      join vehicle_layouts vl on vl.id = v.vehicle_layout_id
      cross join lateral public.layout_seat_codes(vl.seat_map) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id
        and layout_seat.seat_code = selected.seat_code
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;

  perform 1 from trip_seat_fares
   where trip_id = p_trip and from_stop_order = v_from_order
     and to_stop_order = v_to_order and seat_code = any(p_seats)
     for share;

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
    v_channel := 'customer';
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        service_date, booked_by, customer_name, customer_phone, customer_email,
                        agent_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, nullif(trim(p_passenger_name), ''), nullif(trim(p_passenger_phone), ''), null,
          v_agent, v_channel,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + public.booking_hold_interval() end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no, seat_price)
    select v_id, p_trip, v_service_date, f.seat_code, segments.segment_no, f.price
    from trip_seat_fares f
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no)
    where f.trip_id = p_trip
      and f.from_stop_order = v_from_order and f.to_stop_order = v_to_order
      and f.seat_code = any(p_seats);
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

create or replace function public.book_guest_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_customer_name text, p_customer_phone text, p_customer_email text, p_service_date date)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_departure_at timestamptz;
  v_stop_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_id uuid;
begin
  if p_seats is null or cardinality(p_seats) = 0 then raise exception 'no seats selected'; end if;
  if cardinality(p_seats) <> (select count(distinct seat_code) from unnest(p_seats) as s(seat_code)) then
    raise exception 'duplicate seats selected';
  end if;
  if nullif(trim(p_customer_name), '') is null then raise exception 'customer name is required'; end if;
  if nullif(trim(p_customer_phone), '') is null or nullif(trim(p_customer_email), '') is null then
    raise exception 'customer phone and email are required';
  end if;

  select * into v_trip from trips where id = p_trip for update;
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  if p_service_date is null then raise exception 'service date is required'; end if;
  if v_trip.operating_days is not null then
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
  end if;
  select (p_service_date + coalesce(departs_time, arrives_time)) at time zone v_trip.time_zone
    into v_departure_at from trip_stops where trip_id = p_trip and id = p_from_stop;
  if v_departure_at is null or v_departure_at <= now() then raise exception 'trip not bookable'; end if;

  select stop_order into v_from_order from trip_stops where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1 from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1 from vehicles v
      join vehicle_layouts vl on vl.id = v.vehicle_layout_id
      cross join lateral public.layout_seat_codes(vl.seat_map) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id and layout_seat.seat_code = selected.seat_code
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_stop_count from trip_stops
   where trip_id = p_trip and stop_order between v_from_order and v_to_order;
  if v_stop_count <> v_to_order - v_from_order + 1 then
    raise exception 'trip route is missing one or more stops';
  end if;
  perform 1 from trip_seat_fares
   where trip_id = p_trip and from_stop_order = v_from_order
     and to_stop_order = v_to_order and seat_code = any(p_seats)
     for share;

  select count(*), coalesce(sum(price), 0) into v_fare_count, v_total
  from trip_seat_fares
  where trip_id = p_trip and from_stop_order = v_from_order and to_stop_order = v_to_order
    and seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id, service_date,
                        booked_by, customer_name, customer_phone, customer_email,
                        channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, trim(p_customer_name), nullif(trim(p_customer_phone), ''), nullif(trim(p_customer_email), ''),
          'customer', 'pending', v_total, now() + public.booking_hold_interval())
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no, seat_price)
    select v_id, p_trip, p_service_date, f.seat_code, segments.segment_no, f.price
    from trip_seat_fares f
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no)
    where f.trip_id = p_trip
      and f.from_stop_order = v_from_order and f.to_stop_order = v_to_order
      and f.seat_code = any(p_seats);
  exception when unique_violation then
    raise exception 'one or more selected seats are already booked for part of this route';
  end;

  insert into audit_log (actor_id, action, entity, entity_id, detail)
  values (null, 'booking.create', 'booking', v_id,
          jsonb_build_object('channel', 'guest', 'seats', p_seats,
                             'from_stop', p_from_stop, 'to_stop', p_to_stop,
                             'total_amount', v_total));
  return v_id;
end $$;

notify pgrst, 'reload schema';
