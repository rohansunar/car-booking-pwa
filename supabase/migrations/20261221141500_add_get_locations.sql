create or replace function public.get_locations()
returns table (id uuid, name text, created_at timestamptz)
language sql stable security invoker set search_path = public as $$
  select id, name, created_at from public.locations order by name;
$$;

comment on function public.get_locations() is
  'Returns all available locations/stop points.';

revoke all on function public.get_locations()
  from public, anon, authenticated;
grant execute on function public.get_locations() to service_role;

notify pgrst, 'reload schema';
