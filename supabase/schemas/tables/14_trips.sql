-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references public.profiles(id),
  departs_at     timestamptz,
  arrives_at     timestamptz,
  operating_days smallint[],
  time_zone     text not null default 'Asia/Kolkata',
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  check (
    (operating_days is null and departs_at is not null and arrives_at is not null
      and arrives_at > departs_at)
    or (operating_days is not null and cardinality(operating_days) > 0
      and operating_days <@ array[1,2,3,4,5,6,7]::smallint[]
      and departs_at is null and arrives_at is null)
  )
);
