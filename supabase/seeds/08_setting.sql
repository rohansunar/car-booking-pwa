insert into public.setting (key, int_value)
values ('booking_hold_minutes', 5)
on conflict (key) do nothing;
