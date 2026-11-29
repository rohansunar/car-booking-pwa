-- Table: public.bookings
create table public.bookings (
  id              uuid primary key default gen_random_uuid(),
  trip_id         uuid not null references public.trips(id),
  operator_id     uuid not null references public.operators(id),
  booked_by       uuid not null references public.profiles(id),   -- who pressed the button
  customer_id     uuid references public.profiles(id),            -- set when channel = customer
  agent_id        uuid references public.agents(user_id),         -- set when channel = agent
  channel         booking_channel not null,
  passenger_name  text not null,
  passenger_phone text,
  status          booking_status not null default 'pending',
  total_amount    numeric(10,2) not null,
  expires_at      timestamptz,                                    -- pending holds expire
  created_at      timestamptz not null default now()
);
