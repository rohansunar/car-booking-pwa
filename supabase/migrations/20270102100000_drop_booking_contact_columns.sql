-- Contact details now live only on the customer's auth.users account.

-- A private copy of the old values, so dropping the columns loses nothing.
-- Drop this table once it is no longer wanted.
create table public.booking_contact_archive as
  select id as booking_id, customer_name, customer_phone, customer_email
  from public.bookings;
alter table public.booking_contact_archive enable row level security;
revoke all on public.booking_contact_archive from public, anon, authenticated, service_role;

drop function public.attach_booking_customer(uuid, uuid);
drop function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,text,date);
drop function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,date);
drop function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date);
drop function public.book_seats(uuid,uuid,uuid,text[],text,text,date);

-- Gives the account the Customer role. The booking form is not verified, so the
-- only thing it may add to an account is a phone number where there is none.
create or replace function public.register_customer(p_user uuid, p_phone text)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_role_id uuid;
begin
  select id into v_role_id from roles
   where scope = 'customer' and operator_id is null and name = 'Customer' and is_system;
  if v_role_id is null then raise exception 'system Customer role is missing'; end if;

  insert into customers (user_id, role_id) values (p_user, v_role_id)
  on conflict (user_id) do nothing;

  -- Kept apart from the 'phone' key so it never becomes an operator's own number.
  update auth.users
     set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb)
           || jsonb_build_object('customer_phone', trim(p_phone))
   where id = p_user
     and public.user_phone(p_user) is null
     and nullif(trim(raw_user_meta_data->>'customer_phone'), '') is null
     and nullif(trim(p_phone), '') is not null;
end $$;

create or replace function public.booking_contacts(p_booking_ids uuid[])
returns table (booking_id uuid, name text, phone text, email text)
language sql stable security definer set search_path = public as $$
  select b.id,
         public.user_display_name(b.customer_id),
         coalesce(public.user_phone(b.customer_id), u.raw_user_meta_data->>'customer_phone'),
         u.email::text
  from bookings b
  left join auth.users u on u.id = b.customer_id
  where b.id = any(p_booking_ids);
$$;

revoke all on function public.find_user_id_by_email(text) from public, anon, authenticated;
revoke all on function public.register_customer(uuid, text) from public, anon, authenticated;
revoke all on function public.booking_contacts(uuid[]) from public, anon, authenticated;
grant execute on function public.find_user_id_by_email(text) to service_role;
grant execute on function public.register_customer(uuid, text) to service_role;
grant execute on function public.booking_contacts(uuid[]) to service_role;

-- Accounts without a phone number get the latest one they booked with.
select public.register_customer(latest.customer_id, latest.customer_phone)
from (
  select distinct on (customer_id) customer_id, customer_phone
  from public.bookings
  where customer_id is not null and nullif(trim(customer_phone), '') is not null
  order by customer_id, created_at desc
) latest;

alter table public.bookings drop constraint bookings_customer_check;
alter table public.bookings
  drop column customer_name,
  drop column customer_phone,
  drop column customer_email;

create or replace function public.book_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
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
                        service_date, booked_by, customer_id,
                        agent_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, case when v_channel = 'customer' then v_uid end,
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
  p_customer_id uuid, p_service_date date)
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
  if not exists (select 1 from customers where user_id = p_customer_id) then
    raise exception 'customer account is required';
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
                        booked_by, customer_id,
                        channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, p_customer_id,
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

create or replace function public.book_guest_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_customer_id uuid,
  p_service_date date
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_guest_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_customer_id, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

create or replace function public.book_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_service_date date
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_booking_id uuid;
begin
  perform public.assert_booking_location_points(
    p_trip, p_from_stop, p_to_stop, p_pickup_point_id, p_dropoff_point_id
  );
  v_booking_id := public.book_seats(
    p_trip, p_from_stop, p_to_stop, p_seats,
    p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

revoke all on function public.book_guest_seats(uuid,uuid,uuid,text[],uuid,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats(uuid,uuid,uuid,text[],date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,uuid,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,date)
  from public, anon, authenticated, service_role;
grant execute on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,uuid,date)
  to service_role;
grant execute on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,date)
  to authenticated;

notify pgrst, 'reload schema';
