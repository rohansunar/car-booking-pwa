-- Table: public.trips
create table public.trips (
  id             uuid primary key default gen_random_uuid(),
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid not null references public.vehicles(id),
  driver_user_id uuid references public.profiles(id),
  origin         text not null,
  destination    text not null,
  departs_at     timestamptz not null,
  arrives_at     timestamptz not null,
  price          numeric(10,2) not null check (price >= 0),
  status         text not null default 'scheduled' check (status in ('draft','scheduled','completed','cancelled')),
  check (arrives_at > departs_at)
);
