-- Table: public.operator_members
create table public.operator_members (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  role_id     uuid not null references public.roles(id),
  status      active_status not null default 'active',
  created_at  timestamptz not null default now(),
  primary key (operator_id, user_id)
);
