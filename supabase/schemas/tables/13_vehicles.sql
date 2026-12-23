-- Vehicles use a seat layout. Seat capacity comes from that layout and is not copied here.
create table public.vehicles (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  plate_no    text not null,
  status      vehicle_status not null default 'draft',
  vehicle_layout_id uuid not null references public.vehicle_layouts(id),
  unique (operator_id, plate_no)
);
