-- Specific pickup and drop-off places within a broader route location.
create table public.location_points (
  id            uuid primary key default gen_random_uuid(),
  location_id   uuid not null references public.locations(id) on delete restrict,
  point_type    text not null check (point_type in ('pickup', 'dropoff', 'both')),
  name          text not null check (length(trim(name)) > 0),
  is_active     boolean not null default true,
  display_order int not null default 0,
  created_at    timestamptz not null default now(),
  unique (location_id, point_type, name)
);

create index location_points_active_by_location
  on public.location_points (location_id, point_type, display_order, name)
  where is_active;
