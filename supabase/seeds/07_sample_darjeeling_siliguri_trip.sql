-- Search demo for Darjeeling -> Siliguri, departing two days after db reset.
-- db reset starts with no signed-up users, so create a local demo account and
-- its public profile/customer records when no profile is available.

do $$
declare
  sample_owner_id uuid;
  darjeeling_id uuid;
  ghoom_id uuid;
  kurseong_id uuid;
  siliguri_id uuid;
  sample_service_date date := (now() at time zone 'Asia/Kolkata')::date + 2;
begin
  select id into sample_owner_id
  from public.profiles
  order by created_at, id
  limit 1;

  if sample_owner_id is null then
    insert into auth.users (
      id,
      aud,
      role,
      email,
      encrypted_password,
      email_confirmed_at,
      raw_app_meta_data,
      raw_user_meta_data,
      created_at,
      updated_at
    ) values (
      '10000000-0000-4000-8000-000000000001',
      'authenticated',
      'authenticated',
      'ridebook-demo-owner@local.test',
      '',
      now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      '{"full_name":"RideBook Demo Owner"}'::jsonb,
      now(),
      now()
    ) on conflict (id) do nothing;

    -- Local resets may not install an auth.users trigger, so ensure the demo
    -- account's public records exist even when handle_new_user is not attached.
    insert into public.profiles (id, full_name)
    values ('10000000-0000-4000-8000-000000000001', 'RideBook Demo Owner')
    on conflict (id) do nothing;

    insert into public.customers (id, name, email)
    values ('10000000-0000-4000-8000-000000000001', 'RideBook Demo Owner', 'ridebook-demo-owner@local.test')
    on conflict (id) do nothing;

    select id into sample_owner_id
    from public.profiles
    where id = '10000000-0000-4000-8000-000000000001';

    if sample_owner_id is null then
      raise exception 'Could not create the local demo owner profile for the route search sample.';
    end if;
  end if;

  select id into darjeeling_id from public.locations where name = 'Darjeeling' and city = 'Darjeeling';
  select id into ghoom_id from public.locations where name = 'Ghoom Station' and city = 'Ghoom';
  select id into kurseong_id from public.locations where name = 'Kurseong' and city = 'Kurseong';
  select id into siliguri_id from public.locations where name = 'Siliguri' and city = 'Siliguri';

  if darjeeling_id is null or ghoom_id is null or kurseong_id is null or siliguri_id is null then
    raise exception 'Route search sample requires Darjeeling, Ghoom Station, Kurseong, and Siliguri locations.';
  end if;

  insert into public.operators (id, name, owner_id, status)
  values ('20000000-0000-4000-8000-000000000001', 'Himalayan Valley Travels', sample_owner_id, 'approved')
  on conflict (id) do update
    set name = excluded.name, owner_id = excluded.owner_id, status = excluded.status;

  insert into public.vehicles (id, operator_id, plate_no, seat_count)
  values ('40000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'WB-73A-1001', 5)
  on conflict (id) do update
    set operator_id = excluded.operator_id, plate_no = excluded.plate_no, seat_count = excluded.seat_count;

  insert into public.trips (
    id, operator_id, vehicle_id, origin, destination, departs_at, arrives_at,
    departure_time, arrival_time, operating_days, time_zone, status
  )
  values (
    '50000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    '40000000-0000-4000-8000-000000000001',
    'Darjeeling', 'Siliguri',
    null, null, time '06:00', time '10:30', array[1,2,3,4,5,6,7]::smallint[], 'Asia/Kolkata',
    'scheduled'
  )
  on conflict (id) do update
    set operator_id = excluded.operator_id, vehicle_id = excluded.vehicle_id,
        origin = excluded.origin, destination = excluded.destination,
        departs_at = excluded.departs_at, arrives_at = excluded.arrives_at,
        departure_time = excluded.departure_time, arrival_time = excluded.arrival_time,
        operating_days = excluded.operating_days, time_zone = excluded.time_zone, status = excluded.status;

  insert into public.trip_stops (id, trip_id, location_id, stop_order, arrives_at, departs_at, arrives_time, departs_time) values
    ('70000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', darjeeling_id, 1, null, null, null, time '06:00'),
    ('70000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000001', ghoom_id,      2, null, null, time '06:30', time '06:40'),
    ('70000000-0000-4000-8000-000000000003', '50000000-0000-4000-8000-000000000001', kurseong_id,   3, null, null, time '08:00', time '08:10'),
    ('70000000-0000-4000-8000-000000000004', '50000000-0000-4000-8000-000000000001', siliguri_id,   4, null, null, time '10:30', null)
  on conflict (id) do update
    set trip_id = excluded.trip_id, location_id = excluded.location_id,
        stop_order = excluded.stop_order, arrives_at = excluded.arrives_at, departs_at = excluded.departs_at,
        arrives_time = excluded.arrives_time, departs_time = excluded.departs_time;

  insert into public.trip_segments (trip_id, segment_no, from_stop_order, to_stop_order) values
    ('50000000-0000-4000-8000-000000000001', 1, 1, 2),
    ('50000000-0000-4000-8000-000000000001', 2, 2, 3),
    ('50000000-0000-4000-8000-000000000001', 3, 3, 4)
  on conflict (trip_id, segment_no) do update
    set from_stop_order = excluded.from_stop_order, to_stop_order = excluded.to_stop_order;

  -- Store direct per-seat prices for each pickup/drop-off pair.
  insert into public.trip_seat_fares (trip_id, from_stop_order, to_stop_order, seat_code, price)
  select '50000000-0000-4000-8000-000000000001', fares.from_stop_order, fares.to_stop_order, fares.seat_code, fares.price
  from (values
    (1, 4, '1A', 1600), (1, 4, '2A', 1750), (1, 4, '2B', 1600), (1, 4, '2C', 1550),
    (1, 2, '1A', 600),  (1, 2, '2A', 650),  (1, 2, '2B', 600),  (1, 2, '2C', 575),
    (1, 3, '1A', 1050), (1, 3, '2A', 1150), (1, 3, '2B', 1050), (1, 3, '2C', 1000),
    (2, 4, '1A', 1050), (2, 4, '2A', 1200), (2, 4, '2B', 1050), (2, 4, '2C', 1000),
    (2, 3, '1A', 500),  (2, 3, '2A', 550),  (2, 3, '2B', 500),  (2, 3, '2C', 475),
    (3, 4, '1A', 700),  (3, 4, '2A', 750),  (3, 4, '2B', 700),  (3, 4, '2C', 675)
  ) as fares(from_stop_order, to_stop_order, seat_code, price)
  on conflict (trip_id, from_stop_order, to_stop_order, seat_code) do update set price = excluded.price;

  insert into public.customers (id, name)
  values ('90000000-0000-4000-8000-000000000001', 'Sample Seat Layout Booking')
  on conflict (id) do update set name = excluded.name;

  -- Reserve 2A only from stop 2 onward to demonstrate partial-route availability.
  insert into public.bookings (
    id, trip_id, operator_id, start_stop_id, end_stop_id, service_date, booked_by, customer_id,
    channel, status, total_amount
  ) values (
    '80000000-0000-4000-8000-000000000001',
    '50000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    '70000000-0000-4000-8000-000000000002',
    '70000000-0000-4000-8000-000000000004',
    sample_service_date,
    sample_owner_id,
    '90000000-0000-4000-8000-000000000001',
    'operator_staff', 'confirmed', 1200
  ) on conflict (id) do update
    set trip_id = excluded.trip_id, operator_id = excluded.operator_id,
        start_stop_id = excluded.start_stop_id, end_stop_id = excluded.end_stop_id,
        service_date = excluded.service_date,
        booked_by = excluded.booked_by, channel = excluded.channel,
        customer_id = excluded.customer_id, status = excluded.status,
        total_amount = excluded.total_amount, expires_at = null;

  update public.booking_seats
  set active = false
  where booking_id = '80000000-0000-4000-8000-000000000001'
    and (segment_no < 2 or segment_no >= 4);

  insert into public.booking_seats (booking_id, trip_id, service_date, seat_code, segment_no, active) values
    ('80000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', sample_service_date, '2A', 2, true),
    ('80000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', sample_service_date, '2A', 3, true)
  on conflict (booking_id, seat_code, segment_no) do update
    set service_date = excluded.service_date, active = true;
end;
$$;
