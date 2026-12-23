-- Operators choose from layouts but cannot change them. Only the service role (the
-- admin-vehicle-layouts edge function) writes. The table previously had full write grants
-- for anon and authenticated and no RLS, so any signed-in user could edit or delete layouts.
alter table public.vehicle_layouts enable row level security;
revoke all on public.vehicle_layouts from anon, authenticated;
grant select on public.vehicle_layouts to authenticated;
create policy vehicle_layouts_select on public.vehicle_layouts for select to authenticated using (true);

notify pgrst, 'reload schema';
