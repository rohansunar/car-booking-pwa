-- One active row per booked seat and traveled segment. This enables seat reuse after a passenger exits.
create table public.booking_seats (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid not null,
  trip_id    uuid not null,
  service_date date not null,
  seat_code  text not null,
  segment_no int not null,  -- stop_order where this leg starts (leg n runs from stop n to n+1)
  active     boolean not null default true,
  -- Fare of this seat for the whole pickup to drop-off journey, copied at booking time.
  -- Repeated on every segment row of the seat, so do not sum across segments.
  seat_price numeric(10,2) check (seat_price >= 0),
  foreign key (booking_id, trip_id) references public.bookings(id, trip_id) on delete cascade,
  foreign key (booking_id, trip_id, service_date)
    references public.bookings(id, trip_id, service_date) on delete cascade,
  unique (booking_id, seat_code, segment_no)
);
