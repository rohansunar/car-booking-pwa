-- Table: public.booking_seats
create table public.booking_seats (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  trip_id    uuid not null references public.trips(id),
  seat_no    int  not null check (seat_no > 0),
  active     boolean not null default true
);
