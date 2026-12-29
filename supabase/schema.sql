-- Billora cloud storage. Run once in the Supabase dashboard:
-- SQL Editor > New query > paste this file > Run. Safe to run again.
--
-- Each row belongs to the account that created it (owner_id). Row Level
-- Security makes Postgres itself enforce that: the app never sends or
-- filters by owner_id, and a signed-out request can't read anything.

create table if not exists public.customers (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null default auth.uid()
             references auth.users (id) on delete cascade,
  -- {name, surname, number, due}
  details    jsonb not null check (jsonb_typeof(details) = 'object'),
  created_at timestamptz not null default now()
);

create table if not exists public.inventory (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null default auth.uid()
             references auth.users (id) on delete cascade,
  -- {name, subText, price?, variants?: [{weight, price}]}
  details    jsonb not null check (jsonb_typeof(details) = 'object'),
  created_at timestamptz not null default now()
);

create index if not exists customers_owner_idx
  on public.customers (owner_id, created_at);
create index if not exists inventory_owner_idx
  on public.inventory (owner_id, created_at);

-- Only signed-in users can reach the tables at all...
revoke all on public.customers, public.inventory from anon, authenticated;
grant select, insert, update, delete
  on public.customers, public.inventory to authenticated;

-- ...and each of them only their own rows.
alter table public.customers enable row level security;
alter table public.inventory enable row level security;

drop policy if exists "Owners manage their customers" on public.customers;
create policy "Owners manage their customers" on public.customers
  for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));

drop policy if exists "Owners manage their inventory" on public.inventory;
create policy "Owners manage their inventory" on public.inventory
  for all to authenticated
  using (owner_id = (select auth.uid()))
  with check (owner_id = (select auth.uid()));
