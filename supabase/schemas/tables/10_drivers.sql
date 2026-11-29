-- Table: public.drivers
create table public.drivers (
  operator_id uuid not null references public.operators(id) on delete cascade,
  user_id     uuid not null references public.profiles(id) on delete cascade,
  license_no  text,
  status      active_status not null default 'active',
  primary key (operator_id, user_id)
);
