-- One active row per booked seat and traveled segment. This enables seat reuse after a passenger exits.
create table public.booking_seats (
  id         uuid primary key default gen_random_uuid(),
  booking_id uuid not null,
  trip_id    uuid not null,
  service_date date not null,
  seat_code  text not null,
  segment_no int not null,
  active     boolean not null default true,
  foreign key (booking_id, trip_id) references public.bookings(id, trip_id) on delete cascade,
  foreign key (booking_id, trip_id, service_date)
    references public.bookings(id, trip_id, service_date) on delete cascade,
  foreign key (trip_id, segment_no) references public.trip_segments(trip_id, segment_no),
  unique (booking_id, seat_code, segment_no)
);
