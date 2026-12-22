-- Seed system role templates.

insert into roles (scope, operator_id, name, is_system) values
 ('platform',null,'Super Admin',true), ('platform',null,'Support',true), ('platform',null,'Reviewer',true),
 ('operator',null,'Owner',true), ('operator',null,'Manager',true), ('operator',null,'Booking Clerk',true),
 ('customer',null,'Customer',true);
