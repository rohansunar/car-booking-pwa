-- Rename booking_settings to setting; all code reads/writes public.setting now.
alter table public.booking_settings rename to setting;
alter table public.setting rename constraint booking_settings_pkey to setting_pkey;
alter table public.setting rename constraint booking_settings_int_value_check to setting_int_value_check;

-- Redefine the hold interval helper so its body points at the renamed table.
create or replace function public.booking_hold_interval()
returns interval language sql stable security definer set search_path = public as $$
  select make_interval(mins => coalesce(
    (select int_value from setting where key = 'booking_hold_minutes'), 10))
$$;

revoke all on function public.booking_hold_interval() from public, anon, authenticated;
