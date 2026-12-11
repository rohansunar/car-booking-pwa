-- A vehicle cannot have two active trips departing at the same time on a shared day.
create or replace function public.prevent_duplicate_trip() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status not in ('draft', 'scheduled') then return new; end if;
  -- Leave edits that keep the schedule alone (for example, assigning a driver).
  if tg_op = 'UPDATE' and old.status in ('draft', 'scheduled')
     and (old.vehicle_id, old.departs_at, old.departure_time, old.operating_days, old.time_zone)
       is not distinct from
         (new.vehicle_id, new.departs_at, new.departure_time, new.operating_days, new.time_zone) then
    return new;
  end if;

  -- Serialize writes per vehicle so concurrent requests cannot both pass the check.
  perform 1 from vehicles where id = new.vehicle_id for no key update;

  if exists (
    select 1 from trips t
    where t.vehicle_id = new.vehicle_id and t.id <> new.id and t.status in ('draft', 'scheduled')
      and case
        when new.operating_days is null and t.operating_days is null
          then t.departs_at = new.departs_at
        when new.operating_days is not null and t.operating_days is not null
          then t.time_zone = new.time_zone and t.departure_time = new.departure_time
            and t.operating_days && new.operating_days
        when new.operating_days is null
          then (new.departs_at at time zone t.time_zone)::time = t.departure_time
            and extract(isodow from new.departs_at at time zone t.time_zone)::smallint = any(t.operating_days)
        else (t.departs_at at time zone new.time_zone)::time = new.departure_time
          and extract(isodow from t.departs_at at time zone new.time_zone)::smallint = any(new.operating_days)
      end
  ) then
    raise exception 'duplicate trip for this vehicle' using errcode = '23505';
  end if;
  return new;
end $$;

revoke all on function public.prevent_duplicate_trip() from public, anon, authenticated;

drop trigger if exists trips_prevent_duplicate on public.trips;
create trigger trips_prevent_duplicate
  before insert or update of vehicle_id, departs_at, departure_time, operating_days, time_zone, status
  on public.trips for each row execute function public.prevent_duplicate_trip();
