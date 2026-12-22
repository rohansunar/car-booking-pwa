-- Table: public.roles
create table public.roles (
  id          uuid primary key default gen_random_uuid(),
  scope       text not null check (scope in ('platform','operator','customer')),
  operator_id uuid,                       -- null = system template, set = custom role of one operator
  name        text not null,
  is_system   boolean not null default false,
  unique nulls not distinct (scope, operator_id, name)
);
