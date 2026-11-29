-- Table: public.agent_grants
create table public.agent_grants (
  id             uuid primary key default gen_random_uuid(),
  agent_id       uuid not null references public.agents(user_id) on delete cascade,
  operator_id    uuid not null references public.operators(id) on delete cascade,
  vehicle_id     uuid,                      -- null = all vehicles of that operator
  can_book       boolean not null default true,
  commission_pct numeric(5,2) not null default 0 check (commission_pct between 0 and 100),
  status         active_status not null default 'active',
  unique nulls not distinct (agent_id, operator_id, vehicle_id)
);
