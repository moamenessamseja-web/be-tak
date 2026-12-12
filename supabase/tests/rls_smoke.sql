-- Be-Tak RLS smoke checks (run in Supabase SQL Editor on a *throwaway* project)
-- Status: NOT live-verified against a real Supabase project from this session.
-- Replace the two UUIDs with real auth.users ids after creating two test users
-- (owner A and owner B) via Auth, then run sections in order.

-- Prerequisites (manual):
-- 1. Apply migration 20261212100000_init_schema.sql
-- 2. Create user A and user B in Authentication → Users
-- 3. Set :owner_a and :owner_b below (or replace literals)

-- \set owner_a '00000000-0000-0000-0000-0000000000a1'
-- \set owner_b '00000000-0000-0000-0000-0000000000b2'

-- ========== SETUP (as service role / SQL editor with bypass) ==========
-- Ensure profiles exist (trigger may have created them on signup)
insert into public.profiles (id, full_name, is_admin)
values
  ('00000000-0000-0000-0000-0000000000a1', 'Owner A', false),
  ('00000000-0000-0000-0000-0000000000b2', 'Owner B', false)
on conflict (id) do update set full_name = excluded.full_name;

insert into public.properties (id, owner_id, title, status)
values
  ('10000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000a1', 'Villa A', 'vacant'),
  ('10000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000b2', 'Villa B', 'rented')
on conflict (id) do nothing;

-- ========== CHECK 1: owner cannot read other owner's property ==========
-- Simulate JWT of owner A:
--   select set_config('request.jwt.claim.sub', '00000000-0000-0000-0000-0000000000a1', true);
--   set role authenticated;
-- Then:
--   select count(*) from public.properties;
-- Expect: 1 (only Villa A). If 2 → RLS failure.

-- ========== CHECK 2: client cannot self-promote to admin ==========
-- As owner A (authenticated):
--   update public.profiles set is_admin = true where id = auth.uid();
-- Expect: either 0 rows / error, or is_admin remains false on re-select.
-- Verify:
--   select is_admin from public.profiles where id = '00000000-0000-0000-0000-0000000000a1';
-- Expect: false

-- ========== CHECK 3: non-admin cannot insert invoice ==========
-- As owner A:
--   insert into public.invoices (property_id, owner_id, amount_cents)
--   values ('10000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000a1', 10000);
-- Expect: policy violation.

-- ========== CHECK 4: admin can read all properties ==========
-- Promote A to admin using service role (SQL editor):
--   update public.profiles set is_admin = true where id = '00000000-0000-0000-0000-0000000000a1';
-- Then as owner A JWT:
--   select count(*) from public.properties;
-- Expect: 2

-- ========== CLEANUP (service role) ==========
-- delete from public.properties where id in (...);
-- update public.profiles set is_admin = false where id = '00000000-0000-0000-0000-0000000000a1';

-- These checks are static/manual. Mark any section not executed on a live
-- project as: غير متحقق حيًا.
