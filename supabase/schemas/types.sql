-- Database enum types.
create type operator_status as enum ('pending','approved','suspended');
create type active_status   as enum ('pending','active','disabled');
create type booking_status  as enum ('pending','confirmed','cancelled');
create type booking_channel as enum ('customer','agent','operator_staff');
