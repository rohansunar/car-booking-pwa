-- Tables: public.subscription_plans, public.vehicle_subscriptions
-- Operators pay a plan per vehicle; see migration 20261228100000_vehicle_subscriptions.sql
-- for the activation/expiry functions and the starting plans.
create table public.subscription_plans (
  id               uuid primary key default gen_random_uuid(),
  name             text not null check (length(trim(name)) between 1 and 60),
  months           smallint not null unique check (months between 1 and 60),
  base_price       numeric(10,2) not null check (base_price >= 0),
  discount_percent numeric(5,2) not null default 0 check (discount_percent between 0 and 100),
  price            numeric(10,2) generated always as (round(base_price * (100 - discount_percent) / 100)) stored,
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create table public.vehicle_subscriptions (
  id                   uuid primary key default gen_random_uuid(),
  vehicle_id           uuid not null references public.vehicles(id) on delete cascade,
  operator_id          uuid not null references public.operators(id) on delete cascade,
  plan_id              uuid not null references public.subscription_plans(id) on delete restrict,
  plan_name            text not null,
  months               smallint not null,
  discount_percent     numeric(5,2) not null,
  amount               numeric(10,2) not null check (amount >= 0),
  status               subscription_status not null default 'pending_payment',
  upi_transaction_id   text unique,
  payment_submitted_at timestamptz,
  reviewed_by          uuid references auth.users(id),
  reviewed_at          timestamptz,
  starts_at            timestamptz,
  ends_at              timestamptz,
  created_at           timestamptz not null default now(),
  check ((upi_transaction_id is null) = (payment_submitted_at is null))
);

create index vehicle_subscriptions_vehicle on public.vehicle_subscriptions (vehicle_id, created_at desc);
create index vehicle_subscriptions_operator on public.vehicle_subscriptions (operator_id, created_at desc);
create index vehicle_subscriptions_status on public.vehicle_subscriptions (status) where status in ('payment_submitted','active');

alter table public.subscription_plans enable row level security;
alter table public.vehicle_subscriptions enable row level security;
revoke all on public.subscription_plans, public.vehicle_subscriptions from public, anon, authenticated;
