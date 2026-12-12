-- Seat layouts mirror src/data/vehicle-layouts.json. Each inner array is one row.

insert into public.vehicle_layouts (name, seat_count, seat_rows) values
  ('Swift Desire', 5,  '[ ["1A", "D"], ["2A", "2B", "2C"] ]'::jsonb),
  ('Mahindra Bolera', 7,  '[ ["1A", "D"], ["2A", "2B", "2C"], ["3A", "3B"] ]'::jsonb),
  ('Innova Crystal', 9,  '[ ["1A", "D"], ["2A", "2B", "2C"], ["3A", "3B", "3C", "3D"] ]'::jsonb),
  ('Tata Savari', 10, '[ ["1A", "1B", "D"], ["2A", "2B", "2C", "2D"], ["3A", "3B", "3C", "3D"] ]'::jsonb),
  ('Force Traveller', 14, '[ ["1A", "D"], ["2A", "2B", "2C", "2D"], ["3A", "3B", "3C", "3D"], ["4A", "4B", "4C"], ["5A", "5B", "5C"] ]'::jsonb);
