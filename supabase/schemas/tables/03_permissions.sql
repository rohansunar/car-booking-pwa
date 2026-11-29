-- Table: public.permissions
create table public.permissions (
  key         text primary key,
  scope       text not null check (scope in ('platform','operator')),
  description text
);
