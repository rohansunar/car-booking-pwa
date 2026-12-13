create sequence public.booking_number_seq;

alter table public.bookings
  add column booking_number bigint;

update public.bookings
set booking_number = nextval('public.booking_number_seq')
where booking_number is null;

alter table public.bookings
  alter column booking_number set default nextval('public.booking_number_seq'),
  alter column booking_number set not null,
  add constraint bookings_booking_number_key unique (booking_number);

alter sequence public.booking_number_seq
  owned by public.bookings.booking_number;
