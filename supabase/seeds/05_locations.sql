-- Sample shared places; attach these to trips through ordered trip_stops rows.

insert into public.locations (name) values
  ('Darjeeling'),
  ('Ghoom Station'),
  ('Kurseong'),
  ('Siliguri')
on conflict (name) do nothing;
