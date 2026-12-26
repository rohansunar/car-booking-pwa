-- Booking reference: 8 characters from A-Z and 2-9, without look-alikes (0/O, 1/I).
-- Generated until it is unused, so the default never returns a code that exists.
create function public.generate_booking_number()
returns text
language plpgsql
volatile
security definer set search_path = public
as $$
declare
  alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  candidate text;
begin
  loop
    candidate := '';
    for i in 1..8 loop
      candidate := candidate || substr(alphabet, 1 + floor(random() * length(alphabet))::int, 1);
    end loop;
    exit when not exists (select 1 from public.bookings where booking_number = candidate);
  end loop;
  return candidate;
end $$;

revoke all on function public.generate_booking_number() from public, anon, authenticated;
grant execute on function public.generate_booking_number() to service_role;

-- Table: public.bookings
create table public.bookings (
  id              uuid primary key default gen_random_uuid(),
  booking_number  text not null unique default public.generate_booking_number()
                  check (booking_number ~ '^[A-HJ-NP-Z2-9]{8}$'),
  trip_id         uuid not null references public.trips(id),
  operator_id     uuid not null references public.operators(id),
  start_stop_id   uuid not null,
  end_stop_id     uuid not null,
  pickup_point_id uuid references public.location_points(id) on delete restrict,
  dropoff_point_id uuid references public.location_points(id) on delete restrict,
  service_date    date not null,
  booked_by       uuid references auth.users(id),                -- null for guest bookings
  customer_name   text not null,
  customer_phone  text,
  customer_email  text,
  agent_id        uuid references public.agents(user_id),         -- set when channel = agent
  channel         booking_channel not null,
  status          booking_status not null default 'pending',
  total_amount    numeric(10,2) not null check (total_amount >= 0),
  upi_transaction_id text unique,
  payment_status payment_status not null default 'not_submitted',
  rejection_reason text check (length(rejection_reason) <= 500), -- shown to the customer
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
