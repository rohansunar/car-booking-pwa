-- Configure a fare for each seat on each segment; fares may vary by trip and seat.
create table public.trip_seat_fares (
  trip_id    uuid not null,
  segment_no int not null,
  seat_code  text not null,
  price      numeric(10,2) not null check (price >= 0),
  primary key (trip_id, segment_no, seat_code),
  foreign key (trip_id, segment_no) references public.trip_segments(trip_id, segment_no) on delete cascade
);
