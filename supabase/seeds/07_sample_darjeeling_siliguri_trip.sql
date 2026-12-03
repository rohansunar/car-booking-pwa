-- Search demo for Darjeeling -> Siliguri, departing two days after db reset.
-- db reset starts with no signed-up users, so create a local demo auth user when
-- no profile is available. The on_auth_user_created trigger creates its profile
-- and customer rows; this gives the sample operator a valid owner.

do $$
declare
  sample_owner_id uuid;
  darjeeling_id uuid;
  ghoom_id uuid;
  kurseong_id uuid;
  siliguri_id uuid;
  sample_trip_date date := (now() at time zone 'Asia/Kolkata')::date + 2;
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

  insert into public.trips (id, operator_id, vehicle_id, origin, destination, departs_at, arrives_at, status)
  values (
    '50000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000001',
    '40000000-0000-4000-8000-000000000001',
    'Darjeeling', 'Siliguri',
    (sample_trip_date + time '06:00') at time zone 'Asia/Kolkata',
    (sample_trip_date + time '10:30') at time zone 'Asia/Kolkata',
    'scheduled'
  )
  on conflict (id) do update
    set operator_id = excluded.operator_id, vehicle_id = excluded.vehicle_id,
        origin = excluded.origin, destination = excluded.destination,
        departs_at = excluded.departs_at, arrives_at = excluded.arrives_at, status = excluded.status;

  insert into public.trip_stops (id, trip_id, location_id, stop_order, arrives_at, departs_at) values
    ('70000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', darjeeling_id, 1, null, (sample_trip_date + time '06:00') at time zone 'Asia/Kolkata'),
    ('70000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000001', ghoom_id,      2, (sample_trip_date + time '06:30') at time zone 'Asia/Kolkata', (sample_trip_date + time '06:40') at time zone 'Asia/Kolkata'),
    ('70000000-0000-4000-8000-000000000003', '50000000-0000-4000-8000-000000000001', kurseong_id,   3, (sample_trip_date + time '08:00') at time zone 'Asia/Kolkata', (sample_trip_date + time '08:10') at time zone 'Asia/Kolkata'),
    ('70000000-0000-4000-8000-000000000004', '50000000-0000-4000-8000-000000000001', siliguri_id,   4, (sample_trip_date + time '10:30') at time zone 'Asia/Kolkata', null)
  on conflict (id) do update
    set trip_id = excluded.trip_id, location_id = excluded.location_id,
        stop_order = excluded.stop_order, arrives_at = excluded.arrives_at, departs_at = excluded.departs_at;

  insert into public.trip_segments (trip_id, segment_no, from_stop_order, to_stop_order) values
    ('50000000-0000-4000-8000-000000000001', 1, 1, 2),
    ('50000000-0000-4000-8000-000000000001', 2, 2, 3),
    ('50000000-0000-4000-8000-000000000001', 3, 3, 4)
  on conflict (trip_id, segment_no) do update
    set from_stop_order = excluded.from_stop_order, to_stop_order = excluded.to_stop_order;

  -- All passenger seats have a fare on each leg; D is the driver position.
  insert into public.trip_seat_fares (trip_id, segment_no, seat_code, price)
  select '50000000-0000-4000-8000-000000000001', fares.segment_no, fares.seat_code, fares.price
  from (values
    (1, '1A', 600), (1, '2A', 650), (1, '2B', 600), (1, '2C', 575),
    (2, '1A', 500), (2, '2A', 550), (2, '2B', 500), (2, '2C', 475),
    (3, '1A', 700), (3, '2A', 750), (3, '2B', 700), (3, '2C', 675)
  ) as fares(segment_no, seat_code, price)
  on conflict (trip_id, segment_no, seat_code) do update set price = excluded.price;
end;
$$;
