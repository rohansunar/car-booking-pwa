-- Ordered pickup/drop-off points for a trip. Stop orders define its sellable segments.
create table public.trip_stops (
  id            uuid primary key default gen_random_uuid(),
  trip_id       uuid not null references public.trips(id) on delete cascade,
  location_id   uuid not null references public.locations(id),
  stop_order    int not null check (stop_order > 0),
  arrives_at    timestamptz,
  departs_at    timestamptz,
  arrives_time  time,
  departs_time  time,
  unique (trip_id, stop_order),
  unique (trip_id, id),
  check (
    ((arrives_at is not null and departs_at is not null and departs_at >= arrives_at)
      or (arrives_time is not null or departs_time is not null))
  )
);
