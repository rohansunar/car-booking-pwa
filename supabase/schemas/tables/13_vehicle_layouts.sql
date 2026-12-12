-- Reusable seat layouts keyed by the vehicle capacity they support.
create table public.vehicle_layouts (
  id         uuid not null unique default gen_random_uuid(),
  name       text not null,
  seat_count int primary key check (seat_count between 1 and 100),
  seat_rows  jsonb not null check (jsonb_typeof(seat_rows) = 'array'),
  vehicle_image_path text,
  seat_layout_image_path text,
  unique (id, seat_count)
);
