-- Shared place catalog referenced by each trip's ordered stop list.
create table public.locations (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  city       text not null,
  created_at timestamptz not null default now(),
  unique (name, city)
);
