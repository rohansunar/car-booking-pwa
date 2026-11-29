-- Table: public.invitations
create table public.invitations (
  id          uuid primary key default gen_random_uuid(),
  operator_id uuid not null references public.operators(id) on delete cascade,
  kind        text not null check (kind in ('staff','driver')),
  role_id     uuid references public.roles(id),     -- required when kind = 'staff'
  token_hash  text not null unique,
  expires_at  timestamptz not null default now() + interval '7 days',
  accepted_by uuid references public.profiles(id),
  accepted_at timestamptz,
  created_by  uuid not null references public.profiles(id)
);
