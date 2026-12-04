-- Store a direct fare for each seat and pickup/drop-off stop pair.
create table public.trip_seat_fares (
  trip_id         uuid not null references public.trips(id) on delete cascade,
  from_stop_order int not null,
  to_stop_order   int not null,
  seat_code       text not null,
  price           numeric(10,2) not null check (price >= 0),
  primary key (trip_id, from_stop_order, to_stop_order, seat_code),
  foreign key (trip_id, from_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  foreign key (trip_id, to_stop_order) references public.trip_stops(trip_id, stop_order) on delete cascade,
  check (to_stop_order > from_stop_order)
);
