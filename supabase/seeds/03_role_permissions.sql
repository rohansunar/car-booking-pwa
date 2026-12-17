-- Seed role-permission mappings.

insert into role_permissions (role_id, permission_key)
select r.id, p.key from roles r join permissions p on p.scope = r.scope
where r.name in ('Super Admin','Owner');

insert into role_permissions (role_id, permission_key)
select r.id, x.k from roles r
join (values ('Support','users.view'),('Support','bookings.view_all'),('Reviewer','operators.review'),
             ('Manager','staff.view'),('Manager','vehicles.manage'),('Manager','trips.manage'),
             ('Manager','bookings.view'),('Manager','bookings.create'),('Manager','bookings.cancel'),
             ('Manager','bookings.payment_review'),
             ('Manager','drivers.manage'),('Manager','agents.manage'),
             ('Booking Clerk','bookings.view'),('Booking Clerk','bookings.create'),('Booking Clerk','bookings.cancel'),
             ('Booking Clerk','bookings.payment_review')
     ) as x(n,k) on x.n = r.name and r.operator_id is null;
