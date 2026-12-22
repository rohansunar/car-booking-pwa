-- Table: public.platform_members
create table public.platform_members (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role_id uuid not null references public.roles(id),
  status  active_status not null default 'active',
  created_at timestamptz not null default now()
);
