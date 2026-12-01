-- Sample shared places; attach these to trips through ordered trip_stops rows.

insert into public.locations (name, city) values
  ('Darjeeling', 'Darjeeling'),
  ('Ghoom Station', 'Ghoom'),
  ('Siliguri', 'Siliguri')
on conflict (name, city) do nothing;
