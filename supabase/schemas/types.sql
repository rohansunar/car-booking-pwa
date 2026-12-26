-- Database enum types.
create type operator_status as enum ('pending','approved','suspended');
create type vehicle_status  as enum ('draft','pending','approved','active','suspended');
create type active_status   as enum ('pending','active','disabled');
create type booking_status  as enum ('pending','confirmed','cancelled');
create type booking_channel as enum ('customer','agent','operator_staff');
create type payment_status as enum ('not_submitted','submitted','verified','rejected');
create type subscription_status as enum ('pending_payment','payment_submitted','active','rejected','expired','cancelled');
