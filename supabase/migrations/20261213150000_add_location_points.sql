create table public.location_points (
  id            uuid primary key default gen_random_uuid(),
  location_id   uuid not null references public.locations(id) on delete restrict,
  point_type    text not null check (point_type in ('pickup', 'dropoff', 'both')),
  name          text not null check (length(trim(name)) > 0),
  address       text,
  landmark      text,
  latitude      numeric(9,6),
  longitude     numeric(9,6),
  instructions  text,
  is_active     boolean not null default true,
  display_order int not null default 0,
  created_at    timestamptz not null default now(),
  unique (location_id, point_type, name),
  check (latitude is null or latitude between -90 and 90),
  check (longitude is null or longitude between -180 and 180)
);

create index location_points_active_by_location
  on public.location_points (location_id, point_type, display_order, name)
  where is_active;

alter table public.location_points enable row level security;

alter table public.bookings
  add column pickup_point_id uuid references public.location_points(id) on delete restrict,
  add column dropoff_point_id uuid references public.location_points(id) on delete restrict;

create function public.assert_booking_location_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_pickup_point uuid,
  p_dropoff_point uuid
) returns void
language plpgsql security definer set search_path = public as $$
declare
  v_from_location uuid;
  v_to_location uuid;
  v_point_location uuid;
  v_point_type text;
  v_point_active boolean;
begin
  select from_stop.location_id, to_stop.location_id
    into v_from_location, v_to_location
  from trip_stops from_stop
  join trip_stops to_stop on to_stop.trip_id = from_stop.trip_id
  where from_stop.trip_id = p_trip
    and from_stop.id = p_from_stop
    and to_stop.id = p_to_stop;
  if not found then raise exception 'invalid pickup or drop-off stop'; end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_pickup_point;
  if not found or not v_point_active or v_point_location <> v_from_location
     or v_point_type not in ('pickup', 'both') then
    raise exception 'invalid pickup point for selected origin';
  end if;

  select location_id, point_type, is_active
    into v_point_location, v_point_type, v_point_active
  from location_points where id = p_dropoff_point;
  if not found or not v_point_active or v_point_location <> v_to_location
     or v_point_type not in ('dropoff', 'both') then
    raise exception 'invalid drop-off point for selected destination';
  end if;
end $$;

create function public.validate_booking_location_points()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.pickup_point_id is null and new.dropoff_point_id is null then
    return new;
  end if;
  if new.pickup_point_id is null or new.dropoff_point_id is null then
    raise exception 'pickup and drop-off points are both required';
  end if;
  perform public.assert_booking_location_points(
    new.trip_id,
    new.start_stop_id,
    new.end_stop_id,
    new.pickup_point_id,
    new.dropoff_point_id
  );
  return new;
end $$;

create trigger bookings_validate_location_points
  before insert or update of trip_id, start_stop_id, end_stop_id,
    pickup_point_id, dropoff_point_id
  on public.bookings
  for each row execute function public.validate_booking_location_points();

create function public.book_guest_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_customer_name text,
  p_customer_phone text,
  p_customer_email text,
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
    p_customer_name, p_customer_phone, p_customer_email, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

create function public.book_seats_with_points(
  p_trip uuid,
  p_from_stop uuid,
  p_to_stop uuid,
  p_seats text[],
  p_pickup_point_id uuid,
  p_dropoff_point_id uuid,
  p_passenger_name text,
  p_passenger_phone text,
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
    p_passenger_name, p_passenger_phone, p_service_date
  );
  update public.bookings
  set pickup_point_id = p_pickup_point_id,
      dropoff_point_id = p_dropoff_point_id
  where id = v_booking_id;
  return v_booking_id;
end $$;

revoke all on function public.assert_booking_location_points(uuid,uuid,uuid,uuid,uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.validate_booking_location_points()
  from public, anon, authenticated, service_role;
revoke all on function public.book_guest_seats(uuid,uuid,uuid,text[],text,text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats(uuid,uuid,uuid,text[],text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,text,date)
  from public, anon, authenticated, service_role;
revoke all on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,date)
  from public, anon, authenticated, service_role;
grant execute on function public.book_guest_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,text,date)
  to service_role;
grant execute on function public.book_seats_with_points(uuid,uuid,uuid,text[],uuid,uuid,text,text,date)
  to authenticated;
