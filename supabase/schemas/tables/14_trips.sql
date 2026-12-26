-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references auth.users(id),
  -- Null only on one-time trips created before operators were limited to repeating ones.
  operating_days smallint[] default array[1,2,3,4,5,6,7]::smallint[],
  time_zone     text not null default 'Asia/Kolkata',
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  check (
    operating_days is null or (cardinality(operating_days) > 0
      and operating_days <@ array[1,2,3,4,5,6,7]::smallint[])
  )
);
