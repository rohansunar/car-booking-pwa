-- Give each reusable layout a stable identifier and store that reference on vehicles.
alter table public.vehicle_layouts
  add column id uuid not null default gen_random_uuid();

alter table public.vehicle_layouts
  add constraint vehicle_layouts_id_key unique (id),
  add constraint vehicle_layouts_id_seat_count_key unique (id, seat_count);

alter table public.vehicles
  add column vehicle_layout_id uuid;

update public.vehicles vehicle
set vehicle_layout_id = layout.id
from public.vehicle_layouts layout
where layout.seat_count = vehicle.seat_count;

alter table public.vehicles
  alter column vehicle_layout_id set not null,
  add constraint vehicles_vehicle_layout_id_fkey
    foreign key (vehicle_layout_id) references public.vehicle_layouts(id),
  add constraint vehicles_layout_match_fkey
    foreign key (vehicle_layout_id, seat_count) references public.vehicle_layouts(id, seat_count);
