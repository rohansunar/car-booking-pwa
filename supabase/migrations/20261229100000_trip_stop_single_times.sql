-- A stop may have only an arrival or only a departure: the first stop usually has
-- only a departure and the last only an arrival, and route search already reads
-- coalesce(departs, arrives) and coalesce(arrives, departs). When both timestamps
-- are set, the departure must not be before the arrival.
do $$
declare
  c record;
begin
  for c in
    select conname
    from pg_constraint
    where conrelid = 'public.trip_stops'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%arrives_at%'
  loop
    execute format('alter table public.trip_stops drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.trip_stops add constraint trip_stops_times_check check (
  (arrives_at is not null or departs_at is not null or arrives_time is not null or departs_time is not null)
  and (arrives_at is null or departs_at is null or departs_at >= arrives_at)
);

notify pgrst, 'reload schema';
