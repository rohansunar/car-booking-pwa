-- Table: public.bookings
create sequence public.booking_number_seq;

create table public.bookings (
  id              uuid primary key default gen_random_uuid(),
  booking_number  bigint not null unique default nextval('public.booking_number_seq'),
  trip_id         uuid not null references public.trips(id),
  operator_id     uuid not null references public.operators(id),
  start_stop_id   uuid not null,
  end_stop_id     uuid not null,
  pickup_point_id uuid references public.location_points(id) on delete restrict,
  dropoff_point_id uuid references public.location_points(id) on delete restrict,
  service_date    date not null,
  booked_by       uuid references public.profiles(id),            -- null for guest bookings
  customer_id     uuid not null references public.customers(id),
  agent_id        uuid references public.agents(user_id),         -- set when channel = agent
  channel         booking_channel not null,
  status          booking_status not null default 'pending',
  total_amount    numeric(10,2) not null check (total_amount >= 0),
  upi_transaction_id text unique,
  payment_status text not null default 'not_submitted'
    check (payment_status in ('not_submitted','submitted','verified','rejected')),
  expires_at      timestamptz,                                    -- pending holds expire
  created_at      timestamptz not null default now(),
  unique (id, trip_id),
  unique (id, trip_id, service_date),
  foreign key (trip_id, start_stop_id) references public.trip_stops(trip_id, id),
  foreign key (trip_id, end_stop_id) references public.trip_stops(trip_id, id),
  check (start_stop_id <> end_stop_id),
  check ((payment_status = 'not_submitted' and upi_transaction_id is null)
      or (payment_status <> 'not_submitted' and upi_transaction_id is not null))
);

alter sequence public.booking_number_seq
  owned by public.bookings.booking_number;
