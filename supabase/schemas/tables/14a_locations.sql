-- Shared place catalog referenced by each trip's ordered stop list.
create table public.locations (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  city       text not null,
  address    text,
  latitude   numeric(9,6) check (latitude between -90 and 90),
  longitude  numeric(9,6) check (longitude between -180 and 180),
  created_at timestamptz not null default now(),
  unique (name, city)
);
