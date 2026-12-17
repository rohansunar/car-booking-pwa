alter table public.location_points
  drop column if exists address,
  drop column if exists landmark,
  drop column if exists latitude,
  drop column if exists longitude;
