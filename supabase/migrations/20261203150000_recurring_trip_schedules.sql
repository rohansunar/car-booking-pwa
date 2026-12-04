-- Allow recurring schedules without storing a concrete trip date.
alter table public.trips
  alter column departs_at drop not null,
  alter column arrives_at drop not null,
  add column departure_time time,
  add column arrival_time time,
  add column operating_days smallint[],
  add column service_start_date date,
  add column service_end_date date,
  add column time_zone text not null default 'Asia/Kolkata',
  drop constraint trips_check,
  add constraint trips_schedule_check check (
    (operating_days is null and departs_at is not null and arrives_at is not null
      and arrives_at > departs_at and departure_time is null and arrival_time is null)
    or (operating_days is not null and cardinality(operating_days) > 0
      and operating_days <@ array[1,2,3,4,5,6,7]::smallint[]
      and departs_at is null and arrives_at is null
      and departure_time is not null and arrival_time is not null)
  ),
  add constraint trips_service_date_order_check check (
    service_end_date is null or service_start_date is null or service_end_date >= service_start_date
  );

alter table public.trip_stops add column arrives_time time, add column departs_time time;

-- Preserve old bookings by assigning their trip's local calendar date.
alter table public.bookings add column service_date date;
update public.bookings b set service_date = (t.departs_at at time zone 'Asia/Kolkata')::date
from public.trips t where t.id = b.trip_id and b.service_date is null;
alter table public.bookings alter column service_date set not null;
alter table public.bookings add constraint bookings_id_trip_service_date_key
  unique (id, trip_id, service_date);

alter table public.booking_seats add column service_date date;
update public.booking_seats bs set service_date = b.service_date
from public.bookings b where b.id = bs.booking_id and bs.service_date is null;
alter table public.booking_seats
  alter column service_date set not null,
  add constraint booking_seats_booking_occurrence_fk
    foreign key (booking_id, trip_id, service_date)
    references public.bookings(id, trip_id, service_date) on delete cascade;

drop index if exists public.booking_seats_one_active_seat_segment;
create unique index booking_seats_one_active_seat_segment
  on public.booking_seats (trip_id, service_date, seat_code, segment_no) where active;

-- Keep driver departure times meaningful for each booked service occurrence.
create or replace view public.driver_manifest as
select t.id as trip_id, t.origin, t.destination,
       coalesce(t.departs_at, (b.service_date + t.departure_time) at time zone t.time_zone) as departs_at,
       coalesce(t.arrives_at, (b.service_date + t.arrival_time) at time zone t.time_zone) as arrives_at,
       b.id as booking_id, b.passenger_name, b.passenger_phone,
       pickup.name as pickup_location, dropoff.name as dropoff_location,
       array_agg(distinct bs.seat_code order by bs.seat_code) as seats, b.service_date
from public.trips t
join public.bookings b on b.trip_id = t.id and b.status = 'confirmed'
join public.trip_stops start_stop on start_stop.id = b.start_stop_id
join public.locations pickup on pickup.id = start_stop.location_id
join public.trip_stops end_stop on end_stop.id = b.end_stop_id
join public.locations dropoff on dropoff.id = end_stop.location_id
join public.booking_seats bs on bs.booking_id = b.id and bs.active
where t.driver_user_id = (select auth.uid())
group by t.id, t.origin, t.destination,
         coalesce(t.departs_at, (b.service_date + t.departure_time) at time zone t.time_zone),
         coalesce(t.arrives_at, (b.service_date + t.arrival_time) at time zone t.time_zone),
         b.id, b.passenger_name, b.passenger_phone, pickup.name, dropoff.name, b.service_date;

-- Replace the legacy RPC so every reservation is scoped to one occurrence.
drop function if exists public.book_seats(uuid,uuid,uuid,text[],text,text);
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
  if not found or v_trip.status <> 'scheduled' then raise exception 'trip not bookable'; end if;
  v_service_date := coalesce(p_service_date, (v_trip.departs_at at time zone v_trip.time_zone)::date);
  if v_service_date is null then raise exception 'service date is required for recurring trips'; end if;
  if v_trip.operating_days is null then
    if p_service_date is not null and v_service_date <> (v_trip.departs_at at time zone v_trip.time_zone)::date then
      raise exception 'service date does not match this trip';
    end if;
    v_departure_at := v_trip.departs_at;
  else
    if not (extract(isodow from v_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
    if v_trip.service_start_date is not null and v_service_date < v_trip.service_start_date then
      raise exception 'trip service has not started';
    end if;
    if v_trip.service_end_date is not null and v_service_date > v_trip.service_end_date then
      raise exception 'trip service has ended';
    end if;
    v_departure_at := (v_service_date + v_trip.departure_time) at time zone v_trip.time_zone;
  end if;
  if v_departure_at <= now() then raise exception 'trip not bookable'; end if;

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
                        service_date, booked_by, customer_id, agent_id, channel,
                        passenger_name, passenger_phone, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, v_customer, v_agent, v_channel,
          p_passenger_name, p_passenger_phone,
          case when v_channel = 'customer' then 'pending' else 'confirmed' end::booking_status,
          v_total,
          case when v_channel = 'customer' then now() + interval '10 minutes' end)
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, v_service_date, seat_code, segment_no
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


revoke all on function public.book_seats(uuid,uuid,uuid,text[],text,text,date) from public, anon;
grant execute on function public.book_seats(uuid,uuid,uuid,text[],text,text,date) to authenticated;
