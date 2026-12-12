-- Be-Tak: initial schema + RLS
-- Tables: profiles, properties, service_requests, request_photos,
--         request_events, invoices, messages
-- Security model:
--   - Row isolation by owner (auth.uid())
--   - Admin access only via profiles.is_admin (server-trusted)
--   - Clients cannot self-grant is_admin
-- Storage bucket policies for photos are intentionally NOT opened here.

-- ---------------------------------------------------------------------------
-- Extensions
-- ---------------------------------------------------------------------------
create extension if not exists "pgcrypto";

-- ---------------------------------------------------------------------------
-- Helper: trusted admin check (SECURITY DEFINER, reads profiles only)
-- ---------------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (select p.is_admin from public.profiles p where p.id = auth.uid()),
    false
  );
$$;

revoke all on function public.is_admin() from public;
grant execute on function public.is_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- profiles (1:1 with auth.users)
-- ---------------------------------------------------------------------------
create table public.profiles (
  id            uuid primary key references auth.users (id) on delete cascade,
  full_name     text,
  phone         text,
  is_admin      boolean not null default false,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index profiles_is_admin_idx on public.profiles (is_admin) where is_admin = true;

-- Auto-create profile on signup
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'),
    new.raw_user_meta_data->>'phone'
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- updated_at helper
create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- properties
-- ---------------------------------------------------------------------------
create table public.properties (
  id            uuid primary key default gen_random_uuid(),
  owner_id      uuid not null references public.profiles (id) on delete cascade,
  title         text not null,
  address       text,
  status        text not null default 'vacant'
                  check (status in ('vacant', 'rented')),
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index properties_owner_id_idx on public.properties (owner_id);
create index properties_status_idx on public.properties (status);

create trigger properties_set_updated_at
  before update on public.properties
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- service_requests
-- ---------------------------------------------------------------------------
create table public.service_requests (
  id            uuid primary key default gen_random_uuid(),
  property_id   uuid not null references public.properties (id) on delete cascade,
  requested_by  uuid not null references public.profiles (id) on delete restrict,
  service_type  text not null
                  check (service_type in ('cleaning', 'maintenance', 'inspection', 'pest_control', 'other')),
  status        text not null default 'pending'
                  check (status in ('pending', 'in_progress', 'completed', 'cancelled')),
  notes         text,
  scheduled_at  timestamptz,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index service_requests_property_id_idx on public.service_requests (property_id);
create index service_requests_requested_by_idx on public.service_requests (requested_by);
create index service_requests_status_idx on public.service_requests (status);

create trigger service_requests_set_updated_at
  before update on public.service_requests
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- request_photos (metadata only; storage path is opaque string)
-- ---------------------------------------------------------------------------
create table public.request_photos (
  id            uuid primary key default gen_random_uuid(),
  request_id    uuid not null references public.service_requests (id) on delete cascade,
  storage_path  text not null,
  kind          text not null check (kind in ('before', 'after', 'other')),
  uploaded_by   uuid not null references public.profiles (id) on delete restrict,
  created_at    timestamptz not null default now()
);

create index request_photos_request_id_idx on public.request_photos (request_id);

-- ---------------------------------------------------------------------------
-- request_events (audit / status timeline)
-- ---------------------------------------------------------------------------
create table public.request_events (
  id            uuid primary key default gen_random_uuid(),
  request_id    uuid not null references public.service_requests (id) on delete cascade,
  actor_id      uuid references public.profiles (id) on delete set null,
  event_type    text not null,
  payload       jsonb not null default '{}'::jsonb,
  created_at    timestamptz not null default now()
);

create index request_events_request_id_idx on public.request_events (request_id);
create index request_events_created_at_idx on public.request_events (created_at);

-- ---------------------------------------------------------------------------
-- invoices (no electronic payment fields)
-- ---------------------------------------------------------------------------
create table public.invoices (
  id            uuid primary key default gen_random_uuid(),
  property_id   uuid not null references public.properties (id) on delete cascade,
  request_id    uuid references public.service_requests (id) on delete set null,
  owner_id      uuid not null references public.profiles (id) on delete cascade,
  amount_cents  integer not null check (amount_cents >= 0),
  currency      text not null default 'EGP',
  status        text not null default 'unpaid'
                  check (status in ('unpaid', 'paid')),
  issued_at     timestamptz not null default now(),
  paid_at       timestamptz,
  notes         text,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);

create index invoices_owner_id_idx on public.invoices (owner_id);
create index invoices_property_id_idx on public.invoices (property_id);
create index invoices_status_idx on public.invoices (status);

create trigger invoices_set_updated_at
  before update on public.invoices
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------------
-- messages
-- ---------------------------------------------------------------------------
create table public.messages (
  id            uuid primary key default gen_random_uuid(),
  property_id   uuid references public.properties (id) on delete cascade,
  request_id    uuid references public.service_requests (id) on delete cascade,
  sender_id     uuid not null references public.profiles (id) on delete cascade,
  body          text not null check (char_length(body) > 0),
  created_at    timestamptz not null default now(),
  constraint messages_has_context check (property_id is not null or request_id is not null)
);

create index messages_property_id_idx on public.messages (property_id);
create index messages_request_id_idx on public.messages (request_id);
create index messages_sender_id_idx on public.messages (sender_id);
create index messages_created_at_idx on public.messages (created_at);

-- ===========================================================================
-- RLS
-- ===========================================================================
alter table public.profiles enable row level security;
alter table public.properties enable row level security;
alter table public.service_requests enable row level security;
alter table public.request_photos enable row level security;
alter table public.request_events enable row level security;
alter table public.invoices enable row level security;
alter table public.messages enable row level security;

-- ----- profiles -----
-- Users read/update own row; admins read all.
-- is_admin cannot be changed by the row owner (only by a true admin or service role).
create policy profiles_select_own_or_admin
  on public.profiles for select
  to authenticated
  using (id = auth.uid() or public.is_admin());

create policy profiles_update_own_safe
  on public.profiles for update
  to authenticated
  using (id = auth.uid() or public.is_admin())
  with check (
    -- non-admins may not change is_admin
    (
      public.is_admin()
    )
    or (
      id = auth.uid()
      and is_admin = (select p.is_admin from public.profiles p where p.id = auth.uid())
    )
  );

-- No insert policy for clients: profile is created by the trigger (security definer).
-- No delete policy for clients.

-- ----- properties -----
create policy properties_select_own_or_admin
  on public.properties for select
  to authenticated
  using (owner_id = auth.uid() or public.is_admin());

create policy properties_insert_own
  on public.properties for insert
  to authenticated
  with check (owner_id = auth.uid() or public.is_admin());

create policy properties_update_own_or_admin
  on public.properties for update
  to authenticated
  using (owner_id = auth.uid() or public.is_admin())
  with check (owner_id = auth.uid() or public.is_admin());

create policy properties_delete_own_or_admin
  on public.properties for delete
  to authenticated
  using (owner_id = auth.uid() or public.is_admin());

-- ----- service_requests -----
-- Visible if user owns the property, is the requester, or is admin.
create policy service_requests_select
  on public.service_requests for select
  to authenticated
  using (
    public.is_admin()
    or requested_by = auth.uid()
    or exists (
      select 1 from public.properties p
      where p.id = property_id and p.owner_id = auth.uid()
    )
  );

create policy service_requests_insert
  on public.service_requests for insert
  to authenticated
  with check (
    public.is_admin()
    or (
      requested_by = auth.uid()
      and exists (
        select 1 from public.properties p
        where p.id = property_id and p.owner_id = auth.uid()
      )
    )
  );

create policy service_requests_update
  on public.service_requests for update
  to authenticated
  using (
    public.is_admin()
    or requested_by = auth.uid()
    or exists (
      select 1 from public.properties p
      where p.id = property_id and p.owner_id = auth.uid()
    )
  )
  with check (
    public.is_admin()
    or requested_by = auth.uid()
    or exists (
      select 1 from public.properties p
      where p.id = property_id and p.owner_id = auth.uid()
    )
  );

-- Deletes: admin or owner of the property
create policy service_requests_delete
  on public.service_requests for delete
  to authenticated
  using (
    public.is_admin()
    or exists (
      select 1 from public.properties p
      where p.id = property_id and p.owner_id = auth.uid()
    )
  );

-- ----- request_photos -----
create policy request_photos_select
  on public.request_photos for select
  to authenticated
  using (
    public.is_admin()
    or exists (
      select 1
      from public.service_requests sr
      join public.properties p on p.id = sr.property_id
      where sr.id = request_id
        and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
    )
  );

create policy request_photos_insert
  on public.request_photos for insert
  to authenticated
  with check (
    uploaded_by = auth.uid()
    and (
      public.is_admin()
      or exists (
        select 1
        from public.service_requests sr
        join public.properties p on p.id = sr.property_id
        where sr.id = request_id
          and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
      )
    )
  );

create policy request_photos_delete
  on public.request_photos for delete
  to authenticated
  using (
    public.is_admin()
    or uploaded_by = auth.uid()
  );

-- ----- request_events -----
create policy request_events_select
  on public.request_events for select
  to authenticated
  using (
    public.is_admin()
    or exists (
      select 1
      from public.service_requests sr
      join public.properties p on p.id = sr.property_id
      where sr.id = request_id
        and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
    )
  );

create policy request_events_insert
  on public.request_events for insert
  to authenticated
  with check (
    (actor_id = auth.uid() or actor_id is null)
    and (
      public.is_admin()
      or exists (
        select 1
        from public.service_requests sr
        join public.properties p on p.id = sr.property_id
        where sr.id = request_id
          and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
      )
    )
  );

-- ----- invoices -----
create policy invoices_select
  on public.invoices for select
  to authenticated
  using (owner_id = auth.uid() or public.is_admin());

-- Only admins create/update invoices (billing is operational, not self-serve)
create policy invoices_insert_admin
  on public.invoices for insert
  to authenticated
  with check (public.is_admin());

create policy invoices_update_admin
  on public.invoices for update
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create policy invoices_delete_admin
  on public.invoices for delete
  to authenticated
  using (public.is_admin());

-- ----- messages -----
create policy messages_select
  on public.messages for select
  to authenticated
  using (
    public.is_admin()
    or sender_id = auth.uid()
    or exists (
      select 1 from public.properties p
      where p.id = property_id and p.owner_id = auth.uid()
    )
    or exists (
      select 1
      from public.service_requests sr
      join public.properties p on p.id = sr.property_id
      where sr.id = request_id
        and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
    )
  );

create policy messages_insert
  on public.messages for insert
  to authenticated
  with check (
    sender_id = auth.uid()
    and (
      public.is_admin()
      or exists (
        select 1 from public.properties p
        where p.id = property_id and p.owner_id = auth.uid()
      )
      or exists (
        select 1
        from public.service_requests sr
        join public.properties p on p.id = sr.property_id
        where sr.id = request_id
          and (p.owner_id = auth.uid() or sr.requested_by = auth.uid())
      )
    )
  );

-- No client delete/update of messages (immutable chat)

-- ===========================================================================
-- Grants (authenticated can use tables; RLS still applies)
-- ===========================================================================
grant usage on schema public to authenticated;
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.properties to authenticated;
grant select, insert, update, delete on public.service_requests to authenticated;
grant select, insert, delete on public.request_photos to authenticated;
grant select, insert on public.request_events to authenticated;
grant select on public.invoices to authenticated;
grant insert, update, delete on public.invoices to authenticated; -- gated by RLS admin policies
grant select, insert on public.messages to authenticated;

-- NOTE: Storage policies for photo objects are NOT created in this migration.
-- Open storage only after policies that bind object paths to request/property ownership.
