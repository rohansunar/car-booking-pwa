-- Operators now create repeating trips only, running every day unless they pick days.
-- Existing one-time trips (operating_days null) are left as they are: their stops
-- store timestamps, so converting them would rewrite schedules that may be booked.
alter table public.trips
  alter column operating_days set default array[1,2,3,4,5,6,7]::smallint[];

notify pgrst, 'reload schema';
