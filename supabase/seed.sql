-- Seed the permission catalog and system role templates.

insert into permissions (key, scope, description) values
 ('operators.review','platform','Approve / suspend operators'),
 ('platform_staff.manage','platform','Manage admin staff'),
 ('users.view','platform','View user profiles'),
 ('bookings.view_all','platform','View all bookings'),
 ('operator.manage','operator','Edit operator details'),
 ('staff.view','operator','View operator staff'),
 ('staff.manage','operator','Invite / change / remove staff'),
 ('vehicles.manage','operator','Manage vehicles'),
 ('trips.manage','operator','Create / edit trips'),
 ('bookings.view','operator','View operator bookings'),
 ('bookings.create','operator','Create bookings on behalf of passengers'),
 ('bookings.cancel','operator','Cancel bookings'),
 ('drivers.manage','operator','Manage drivers'),
 ('agents.manage','operator','Manage agent grants');

insert into roles (scope, operator_id, name, is_system) values
 ('platform',null,'Super Admin',true), ('platform',null,'Support',true), ('platform',null,'Reviewer',true),
 ('operator',null,'Owner',true), ('operator',null,'Manager',true), ('operator',null,'Booking Clerk',true);

insert into role_permissions (role_id, permission_key)
select r.id, p.key from roles r join permissions p on p.scope = r.scope
where r.name in ('Super Admin','Owner');

insert into role_permissions (role_id, permission_key)
select r.id, x.k from roles r
join (values ('Support','users.view'),('Support','bookings.view_all'),('Reviewer','operators.review'),
             ('Manager','staff.view'),('Manager','vehicles.manage'),('Manager','trips.manage'),
             ('Manager','bookings.view'),('Manager','bookings.create'),('Manager','bookings.cancel'),
             ('Manager','drivers.manage'),('Manager','agents.manage'),
             ('Booking Clerk','bookings.view'),('Booking Clerk','bookings.create'),('Booking Clerk','bookings.cancel')
     ) as x(n,k) on x.n = r.name and r.operator_id is null;

-- Seat layouts mirror src/data/vehicle-layouts.json. Each inner array is one row.
insert into public.vehicle_layouts (seat_count, seat_rows) values
  (5,  '[ ["1A", "D"], ["2A", "2B", "2C"] ]'::jsonb),
  (7,  '[ ["1A", "D"], ["2A", "2B", "2C"], ["3A", "3B"] ]'::jsonb),
  (9,  '[ ["1A", "D"], ["2A", "2B", "2C"], ["3A", "3B", "3C", "3D"] ]'::jsonb),
  (10, '[ ["1A", "1B", "D"], ["2A", "2B", "2C", "2D"], ["3A", "3B", "3C", "3D"] ]'::jsonb),
  (14, '[ ["1A", "D"], ["2A", "2B", "2C", "2D"], ["3A", "3B", "3C", "3D"], ["4A", "4B", "4C"], ["5A", "5B", "5C"] ]'::jsonb);

-- Bootstrap the first platform administrator manually after signing in once.
-- Replace the UUID with your auth.users id.
-- insert into platform_members (user_id, role_id)
-- select '<YOUR-AUTH-USER-UUID>', id from roles where name = 'Super Admin';
