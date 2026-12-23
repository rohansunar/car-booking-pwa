-- Platform-wide seat layouts. Only platform admins create or change them (through the
-- admin-vehicle-layouts edge function, which uses the service role). Operators read them
-- and choose one per vehicle. Vehicles point at a layout; seat capacity is read from it.
create table public.vehicle_layouts (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  seat_count int not null check (seat_count between 1 and 100),
  seat_map   jsonb not null,
  vehicle_image_path text,
  seat_layout_image_path text,
  constraint vehicle_layouts_seat_map_valid check (public.seat_map_is_valid(seat_map))
);

-- Operators may read layouts but never write them. RLS is on, so the policy is the only read path.
alter table public.vehicle_layouts enable row level security;
revoke all on public.vehicle_layouts from anon, authenticated;
grant select on public.vehicle_layouts to authenticated;
create policy vehicle_layouts_select on public.vehicle_layouts for select to authenticated using (true);
