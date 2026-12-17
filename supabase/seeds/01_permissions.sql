-- Seed the permission catalog.

insert into permissions (key, scope, description) values
 ('operators.review','platform','Approve / suspend operators'),
 ('platform_staff.manage','platform','Manage admin staff'),
 ('users.view','platform','View user profiles'),
 ('bookings.view_all','platform','View all bookings'),
 ('operator.manage','operator','Edit operator details'),
 ('staff.view','operator','View operator staff'),
 ('staff.manage','operator','Change / remove staff'),
 ('vehicles.manage','operator','Manage vehicles'),
 ('trips.manage','operator','Create / edit trips'),
 ('bookings.view','operator','View operator bookings'),
 ('bookings.payment_review','operator','Confirm or reject submitted booking payments'),
 ('bookings.create','operator','Create bookings on behalf of passengers'),
 ('bookings.cancel','operator','Cancel bookings'),
 ('drivers.manage','operator','Manage drivers'),
 ('agents.manage','operator','Manage agent grants');
