-- Table: public.customers
create table public.customers (
  id uuid primary key references public.profiles(id) on delete cascade
);
