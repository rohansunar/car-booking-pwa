-- Table: public.agents
create table public.agents (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  status  active_status not null default 'pending'   -- approved by platform staff
);
