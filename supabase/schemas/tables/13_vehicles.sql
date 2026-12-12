-- Vehicles use one of the reusable seat capacities defined in vehicle_layouts.
create table public.vehicles (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  plate_no    text not null,
  status      vehicle_status not null default 'draft',
  seat_count  int  not null references public.vehicle_layouts(seat_count),
  vehicle_layout_id uuid not null,
  foreign key (vehicle_layout_id, seat_count) references public.vehicle_layouts(id, seat_count),
  unique (operator_id, plate_no)
);
