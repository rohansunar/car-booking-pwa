-- Move booking contact fields into reusable customer records.
drop view public.driver_manifest;
alter table public.customers drop constraint customers_id_fkey;
alter table public.customers
  alter column id set default gen_random_uuid(),
  add column name text,
  add column phone text,
  add column email text,
  add column created_at timestamptz not null default now();

update public.customers c
set name = coalesce(nullif(p.full_name, ''), nullif(u.email, ''), 'Customer'),
    phone = p.phone,
    email = u.email
from public.profiles p
left join auth.users u on u.id = p.id
where c.id = p.id;
alter table public.customers alter column name set not null;

create temporary table booking_customer_backfill on commit drop as
select b.id as booking_id, gen_random_uuid() as customer_id
from public.bookings b where b.customer_id is null;
insert into public.customers (id, name, phone, email)
select m.customer_id, coalesce(nullif(trim(b.passenger_name), ''), 'Customer'), b.passenger_phone, null
from booking_customer_backfill m join public.bookings b on b.id = m.booking_id;

alter table public.bookings drop constraint bookings_customer_id_fkey;
update public.bookings b set customer_id = m.customer_id
from booking_customer_backfill m where b.id = m.booking_id;
alter table public.bookings
  alter column customer_id set not null,
  add constraint bookings_customer_id_fkey foreign key (customer_id)
    references public.customers(id);
alter table public.bookings drop column passenger_name, drop column passenger_phone;

create index customers_email_lower_idx on public.customers (lower(email));
create index customers_phone_normalized_idx on public.customers
  (regexp_replace(coalesce(phone, ''), '[^0-9]', '', 'g'));

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into profiles (id, full_name, avatar_url, phone)
  values (new.id, new.raw_user_meta_data->>'full_name',
          new.raw_user_meta_data->>'avatar_url', new.raw_user_meta_data->>'phone');
  insert into customers (id, name, phone, email)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'full_name', ''), new.email, 'Customer'),
          new.raw_user_meta_data->>'phone', new.email);
  return new;
end $$;

-- Reuse customer records by normalized phone or email while serializing concurrent inserts.
create function public.find_or_create_customer(p_name text, p_phone text, p_email text)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_name text := nullif(trim(p_name), '');
  v_phone text := nullif(trim(p_phone), '');
  v_phone_key text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), '');
  v_email text := nullif(lower(trim(p_email)), '');
  v_key text;
  v_matches uuid[];
  v_customer uuid;
begin
  if v_name is null then raise exception 'customer name is required'; end if;

  for v_key in
    select lock_key from unnest(array[
      case when v_phone_key is not null then 'phone:' || v_phone_key end,
      case when v_email is not null then 'email:' || v_email end
    ]) as locks(lock_key)
    where lock_key is not null order by lock_key
  loop
    perform pg_advisory_xact_lock(hashtextextended(v_key, 0));
  end loop;

  select array_agg(distinct c.id) into v_matches
  from customers c
  where (v_phone_key is not null and regexp_replace(coalesce(c.phone, ''), '[^0-9]', '', 'g') = v_phone_key)
     or (v_email is not null and lower(c.email) = v_email);

  if coalesce(cardinality(v_matches), 0) > 1 then
    raise exception 'customer phone and email belong to different records';
  elsif cardinality(v_matches) = 1 then
    v_customer := v_matches[1];
    update customers set name = v_name,
      phone = coalesce(v_phone, phone), email = coalesce(v_email, email)
    where id = v_customer;
    return v_customer;
  end if;

  insert into customers (name, phone, email)
  values (v_name, v_phone, v_email)
  returning id into v_customer;
  return v_customer;
end $$;

revoke all on function public.find_or_create_customer(text,text,text) from public, anon, authenticated;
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
  v_agent uuid; v_contact_customer uuid;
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
    v_channel := 'customer';
  end if;

  v_contact_customer := public.find_or_create_customer(p_passenger_name, p_passenger_phone, null);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id,
                        service_date, booked_by, customer_id, agent_id, channel,
                        status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, v_service_date,
          v_uid, v_contact_customer, v_agent, v_channel,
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


drop function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,date);
create function public.book_guest_seats(
  p_trip uuid, p_from_stop uuid, p_to_stop uuid, p_seats text[],
  p_customer_name text, p_customer_phone text, p_customer_email text, p_service_date date)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  v_trip trips%rowtype;
  v_from_order int;
  v_to_order int;
  v_departure_at timestamptz;
  v_segment_count int;
  v_fare_count int;
  v_total numeric(10,2);
  v_customer uuid;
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
  if v_trip.operating_days is null then
    if p_service_date <> (v_trip.departs_at at time zone v_trip.time_zone)::date then
      raise exception 'service date does not match this trip';
    end if;
    v_departure_at := v_trip.departs_at;
  else
    if not (extract(isodow from p_service_date)::smallint = any(v_trip.operating_days)) then
      raise exception 'trip does not operate on the selected date';
    end if;
    if v_trip.service_start_date is not null and p_service_date < v_trip.service_start_date then
      raise exception 'trip service has not started';
    end if;
    if v_trip.service_end_date is not null and p_service_date > v_trip.service_end_date then
      raise exception 'trip service has ended';
    end if;
    v_departure_at := (p_service_date + v_trip.departure_time) at time zone v_trip.time_zone;
  end if;
  if v_departure_at <= now() then raise exception 'trip not bookable'; end if;

  select stop_order into v_from_order from trip_stops where trip_id = p_trip and id = p_from_stop;
  if not found then raise exception 'invalid pickup stop'; end if;
  select stop_order into v_to_order from trip_stops where trip_id = p_trip and id = p_to_stop;
  if not found or v_to_order <= v_from_order then raise exception 'invalid drop-off stop'; end if;

  if exists (
    select 1 from unnest(p_seats) as selected(seat_code)
    where not exists (
      select 1 from vehicles v
      join vehicle_layouts vl on vl.seat_count = v.seat_count
      cross join lateral jsonb_array_elements(vl.seat_rows) as layout_row(row_json)
      cross join lateral jsonb_array_elements_text(layout_row.row_json) as layout_seat(seat_code)
      where v.id = v_trip.vehicle_id and layout_seat.seat_code = selected.seat_code
        and layout_seat.seat_code <> 'D'
    )
  ) then raise exception 'one or more selected seats are not bookable'; end if;

  select count(*) into v_segment_count from trip_segments
  where trip_id = p_trip and segment_no >= v_from_order and segment_no < v_to_order;
  if v_segment_count <> v_to_order - v_from_order then
    raise exception 'trip route is missing one or more segments';
  end if;
  select count(*), coalesce(sum(price), 0) into v_fare_count, v_total
  from trip_seat_fares
  where trip_id = p_trip and from_stop_order = v_from_order and to_stop_order = v_to_order
    and seat_code = any(p_seats);
  if v_fare_count <> cardinality(p_seats) then
    raise exception 'fare is not configured for every selected seat and route';
  end if;

  v_customer := public.find_or_create_customer(p_customer_name, p_customer_phone, p_customer_email);

  insert into bookings (trip_id, operator_id, start_stop_id, end_stop_id, service_date,
                        booked_by, customer_id, channel, status, total_amount, expires_at)
  values (p_trip, v_trip.operator_id, p_from_stop, p_to_stop, p_service_date,
          null, v_customer, 'customer', 'pending', v_total, now() + interval '10 minutes')
  returning id into v_id;

  begin
    insert into booking_seats (booking_id, trip_id, service_date, seat_code, segment_no)
    select v_id, p_trip, p_service_date, seat_code, segment_no
    from unnest(p_seats) as selected(seat_code)
    cross join generate_series(v_from_order, v_to_order - 1) as segments(segment_no);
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

revoke all on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date)
  from public, anon, authenticated;
grant execute on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date)
  to service_role;


revoke all on function public.find_or_create_customer(text,text,text) from public, anon, authenticated;
create view public.driver_manifest as
select t.id as trip_id, t.origin, t.destination,
       coalesce(t.departs_at, (b.service_date + t.departure_time) at time zone t.time_zone) as departs_at,
       coalesce(t.arrives_at, (b.service_date + t.arrival_time) at time zone t.time_zone) as arrives_at,
       b.id as booking_id, c.name as passenger_name, c.phone as passenger_phone,
       pickup.name as pickup_location,
       dropoff.name as dropoff_location,
       array_agg(distinct bs.seat_code order by bs.seat_code) as seats,
       b.service_date
from trips t
join bookings b on b.trip_id = t.id and b.status = 'confirmed'
join public.customers c on c.id = b.customer_id
join trip_stops start_stop on start_stop.id = b.start_stop_id
join locations pickup on pickup.id = start_stop.location_id
join trip_stops end_stop on end_stop.id = b.end_stop_id
join locations dropoff on dropoff.id = end_stop.location_id
join booking_seats bs on bs.booking_id = b.id and bs.active
where t.driver_user_id = (select auth.uid())
group by t.id, t.origin, t.destination,
         coalesce(t.departs_at, (b.service_date + t.departure_time) at time zone t.time_zone),
         coalesce(t.arrives_at, (b.service_date + t.arrival_time) at time zone t.time_zone),
         b.id, c.name, c.phone,
         pickup.name, dropoff.name, b.service_date;

revoke all on public.driver_manifest from anon;
grant select on public.driver_manifest to authenticated;
