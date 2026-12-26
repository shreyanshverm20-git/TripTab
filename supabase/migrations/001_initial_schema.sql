-- TripTab Initial Database Schema (v1)
-- Pure DB layer: profiles, trips, trip_members, expenses, expense_splits
-- Auto-Bills remains strictly local-only in v1 (no tables or FKs here).

-- ============================================================================
-- 1. TABLES
-- ============================================================================

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  display_name text not null,
  is_linked boolean not null default false,
  upi_id text null,
  created_at timestamptz not null default now(),
  last_active_at timestamptz not null default now(),
  constraint profiles_username_format_chk
    check (username ~ '^[a-z0-9][a-z0-9_]{2,19}$'),
  constraint profiles_username_not_reserved_chk
    check (
      username not in (
        'admin',
        'root',
        'support',
        'triptab',
        'official',
        'system',
        'help',
        'null',
        'guest',
        'owner',
        'me',
        'you'
      )
    ),
  constraint profiles_display_name_len_chk
    check (char_length(btrim(display_name)) between 1 and 60)
);

create table if not exists public.trips (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  created_by uuid not null references public.profiles(id) on delete restrict,
  invite_code text not null,
  invites_enabled boolean not null default true,
  invite_expires_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint trips_name_len_chk
    check (char_length(btrim(name)) between 1 and 80),
  constraint trips_invite_code_format_chk
    check (invite_code ~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$'),
  constraint trips_invite_code_key unique (invite_code)
);

create table if not exists public.trip_members (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  display_name text not null,
  user_id uuid null references public.profiles(id) on delete set null,
  status text not null,
  role text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint trip_members_trip_id_id_key unique (trip_id, id),
  constraint trip_members_display_name_len_chk
    check (char_length(btrim(display_name)) between 1 and 60),
  constraint trip_members_status_chk
    check (status in ('local', 'pending', 'accepted', 'declined')),
  constraint trip_members_role_chk
    check (role in ('owner', 'member')),
  constraint trip_members_local_has_no_user_chk
    check (status <> 'local' or user_id is null),
  constraint trip_members_owner_must_be_accepted_chk
    check (role <> 'owner' or status = 'accepted')
);

create table if not exists public.expenses (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.trips(id) on delete cascade,
  title text not null,
  amount_paise bigint not null,
  paid_by_member_id uuid not null,
  category text not null default 'General',
  expense_date date not null default current_date,
  note text null,
  created_by uuid not null references public.profiles(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz null,
  constraint expenses_title_len_chk
    check (char_length(btrim(title)) between 1 and 120),
  constraint expenses_amount_positive_chk
    check (amount_paise > 0),
  constraint expenses_paid_by_same_trip_fk
    foreign key (trip_id, paid_by_member_id)
    references public.trip_members(trip_id, id)
    on delete restrict
);

create table if not exists public.expense_splits (
  id uuid primary key default gen_random_uuid(),
  expense_id uuid not null references public.expenses(id) on delete cascade,
  member_id uuid not null references public.trip_members(id) on delete restrict,
  share_paise bigint not null,
  updated_at timestamptz not null default now(),
  constraint expense_splits_share_non_negative_chk
    check (share_paise >= 0),
  constraint expense_splits_expense_member_key
    unique (expense_id, member_id)
);

-- ============================================================================
-- 2. INDEXES
-- ============================================================================

create unique index if not exists profiles_username_lower_uidx
  on public.profiles (lower(username));

create unique index if not exists trip_members_trip_user_active_uidx
  on public.trip_members (trip_id, user_id)
  where user_id is not null and deleted_at is null;

create index if not exists trip_members_user_status_active_idx
  on public.trip_members (user_id, status)
  where user_id is not null and deleted_at is null;

create index if not exists trip_members_trip_active_idx
  on public.trip_members (trip_id)
  where deleted_at is null;

create index if not exists expenses_trip_updated_idx
  on public.expenses (trip_id, updated_at);

create index if not exists expense_splits_expense_idx
  on public.expense_splits (expense_id);

create index if not exists expense_splits_member_idx
  on public.expense_splits (member_id);

-- ============================================================================
-- 3. UPDATED_AT TRIGGER
-- ============================================================================

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_trips_set_updated_at on public.trips;
create trigger trg_trips_set_updated_at
  before update on public.trips
  for each row execute function public.set_updated_at();

drop trigger if exists trg_trip_members_set_updated_at on public.trip_members;
create trigger trg_trip_members_set_updated_at
  before update on public.trip_members
  for each row execute function public.set_updated_at();

drop trigger if exists trg_expenses_set_updated_at on public.expenses;
create trigger trg_expenses_set_updated_at
  before update on public.expenses
  for each row execute function public.set_updated_at();

drop trigger if exists trg_expense_splits_set_updated_at on public.expense_splits;
create trigger trg_expense_splits_set_updated_at
  before update on public.expense_splits
  for each row execute function public.set_updated_at();

-- ============================================================================
-- 4. NON-RECURSIVE SECURITY DEFINER MEMBERSHIP HELPERS
-- ============================================================================

create or replace function public.is_trip_member(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trip_members tm
    join public.trips t on t.id = tm.trip_id
    where tm.trip_id = p_trip_id
      and tm.user_id = auth.uid()
      and tm.status = 'accepted'
      and tm.deleted_at is null
      and t.deleted_at is null
  );
$$;

create or replace function public.is_trip_owner(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.trip_members tm
    join public.trips t on t.id = tm.trip_id
    where tm.trip_id = p_trip_id
      and tm.user_id = auth.uid()
      and tm.role = 'owner'
      and tm.status = 'accepted'
      and tm.deleted_at is null
      and t.deleted_at is null
  );
$$;

revoke all on function public.is_trip_member(uuid) from public, anon;
grant execute on function public.is_trip_member(uuid) to authenticated;

revoke all on function public.is_trip_owner(uuid) from public, anon;
grant execute on function public.is_trip_owner(uuid) to authenticated;

-- ============================================================================
-- 5. ROW LEVEL SECURITY (RLS) & POLICIES
-- ============================================================================

alter table public.profiles enable row level security;
alter table public.trips enable row level security;
alter table public.trip_members enable row level security;
alter table public.expenses enable row level security;
alter table public.expense_splits enable row level security;

-- profiles: select/update own row only
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own
  on public.profiles
  for select
  to authenticated
  using (id = auth.uid());

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own
  on public.profiles
  for update
  to authenticated
  using (id = auth.uid())
  with check (id = auth.uid());

-- trips: select by accepted member, update by owner
drop policy if exists trips_select_member on public.trips;
create policy trips_select_member
  on public.trips
  for select
  to authenticated
  using (deleted_at is null and public.is_trip_member(id));

drop policy if exists trips_update_owner on public.trips;
create policy trips_update_owner
  on public.trips
  for update
  to authenticated
  using (deleted_at is null and public.is_trip_owner(id))
  with check (deleted_at is null and public.is_trip_owner(id));

-- trip_members: select by accepted member; direct insert/update restricted to local guest slots
drop policy if exists trip_members_select_member on public.trip_members;
create policy trip_members_select_member
  on public.trip_members
  for select
  to authenticated
  using (public.is_trip_member(trip_id));

drop policy if exists trip_members_insert_local_guest on public.trip_members;
create policy trip_members_insert_local_guest
  on public.trip_members
  for insert
  to authenticated
  with check (
    public.is_trip_member(trip_id)
    and user_id is null
    and status = 'local'
    and role = 'member'
  );

drop policy if exists trip_members_update_local_guest on public.trip_members;
create policy trip_members_update_local_guest
  on public.trip_members
  for update
  to authenticated
  using (
    public.is_trip_member(trip_id)
    and user_id is null
    and status = 'local'
    and role = 'member'
  )
  with check (
    public.is_trip_member(trip_id)
    and user_id is null
    and status = 'local'
    and role = 'member'
  );

-- expenses: select/insert/update by accepted member
drop policy if exists expenses_select_member on public.expenses;
create policy expenses_select_member
  on public.expenses
  for select
  to authenticated
  using (public.is_trip_member(trip_id));

drop policy if exists expenses_insert_member on public.expenses;
create policy expenses_insert_member
  on public.expenses
  for insert
  to authenticated
  with check (
    public.is_trip_member(trip_id)
    and created_by = auth.uid()
  );

drop policy if exists expenses_update_member on public.expenses;
create policy expenses_update_member
  on public.expenses
  for update
  to authenticated
  using (public.is_trip_member(trip_id))
  with check (public.is_trip_member(trip_id));

-- expense_splits: select only for members of the parent expense's trip
-- (all writes go via upsert_expense_with_splits RPC to enforce split sum)
drop policy if exists expense_splits_select_member on public.expense_splits;
create policy expense_splits_select_member
  on public.expense_splits
  for select
  to authenticated
  using (
    exists (
      select 1
      from public.expenses e
      where e.id = expense_splits.expense_id
        and public.is_trip_member(e.trip_id)
    )
  );

-- ============================================================================
-- 6. EXPLICIT GRANTS (COLUMN-SCOPED WRITES)
-- ============================================================================

grant usage on schema public to anon, authenticated;

revoke all on table public.profiles from public, anon, authenticated;
revoke all on table public.trips from public, anon, authenticated;
revoke all on table public.trip_members from public, anon, authenticated;
revoke all on table public.expenses from public, anon, authenticated;
revoke all on table public.expense_splits from public, anon, authenticated;

grant select on table public.profiles to authenticated;
grant select on table public.trips to authenticated;
grant select on table public.trip_members to authenticated;
grant select on table public.expenses to authenticated;
grant select on table public.expense_splits to authenticated;

grant update (display_name, upi_id, last_active_at)
  on table public.profiles to authenticated;

grant update (name)
  on table public.trips to authenticated;

grant insert (id, trip_id, display_name, user_id, status, role)
  on table public.trip_members to authenticated;
grant update (display_name, deleted_at)
  on table public.trip_members to authenticated;

grant insert (id, trip_id, title, amount_paise, paid_by_member_id, category, expense_date, note, created_by)
  on table public.expenses to authenticated;
grant update (title, amount_paise, paid_by_member_id, category, expense_date, note, deleted_at)
  on table public.expenses to authenticated;
