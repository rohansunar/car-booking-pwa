-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references public.profiles(id),
  origin         text not null,
  destination    text not null,
  departs_at     timestamptz,
  arrives_at     timestamptz,
  departure_time time,
  arrival_time   time,
  operating_days smallint[],
  service_start_date date,
  service_end_date   date,
  time_zone     text not null default 'Asia/Kolkata',
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  check (
    (operating_days is null and departs_at is not null and arrives_at is not null
      and arrives_at > departs_at and departure_time is null and arrival_time is null)
    or (operating_days is not null and cardinality(operating_days) > 0
      and operating_days <@ array[1,2,3,4,5,6,7]::smallint[]
      and departs_at is null and arrives_at is null
      and departure_time is not null and arrival_time is not null)
  ),
  check (service_end_date is null or service_start_date is null or service_end_date >= service_start_date)
);
