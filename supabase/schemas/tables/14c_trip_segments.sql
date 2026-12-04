-- A segment is one consecutive leg of a trip, such as Darjeeling -> Ghoom.
-- Seat reservations attach to legs; direct fares are keyed by stop pair separately.
create table public.trip_segments (
  trip_id         uuid not null references public.trips(id) on delete cascade,
  segment_no      int not null,
  from_stop_order int not null,
  to_stop_order   int not null,
  primary key (trip_id, segment_no),
  foreign key (trip_id, from_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  foreign key (trip_id, to_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  check (segment_no = from_stop_order and to_stop_order = from_stop_order + 1)
);

comment on table public.trip_segments is
  'One consecutive route leg between two trip stops. Reservations use these legs to detect overlapping bookings.';
comment on column public.trip_segments.segment_no is
  'The stop_order of the starting stop; identifies the atomic leg used for seat reservations.';
comment on column public.trip_segments.from_stop_order is
  'stop_order of the first stop in this leg.';
comment on column public.trip_segments.to_stop_order is
  'stop_order of the next stop; must equal from_stop_order + 1.';
