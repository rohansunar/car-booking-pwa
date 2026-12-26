-- Table: public.customers
-- One row per auth user who has booked as a customer. Contact details live in
-- auth.users; this only records the customer role.
create table public.customers (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  role_id    uuid not null references public.roles(id),
  created_at timestamptz not null default now()
);

alter table public.customers enable row level security;
