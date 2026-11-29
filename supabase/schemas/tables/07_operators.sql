-- Table: public.operators
create table public.operators (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  owner_id   uuid not null references public.profiles(id),
  status     operator_status not null default 'pending',
  created_at timestamptz not null default now()
);
