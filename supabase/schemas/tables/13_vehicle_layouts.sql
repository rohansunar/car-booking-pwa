-- Reusable seat layouts keyed by the vehicle capacity they support.
create table public.vehicle_layouts (
  seat_count int primary key check (seat_count between 1 and 100),
  seat_rows  jsonb not null check (jsonb_typeof(seat_rows) = 'array')
);
