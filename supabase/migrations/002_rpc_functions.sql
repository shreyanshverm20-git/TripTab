-- TripTab RPC Functions & Internal Helpers (v1)
-- Matches pure-Dart contracts in lib/core/username.dart, lib/core/invite_code.dart,
-- lib/core/online_models.dart, and lib/core/trip_invite_service.dart.

-- ============================================================================
-- 1. INTERNAL HELPERS (NOT EXPOSED TO CLIENTS)
-- ============================================================================

create or replace function public.internal_normalize_username(p_raw text)
returns text
language plpgsql
immutable
set search_path = public
as $$
declare
  v_val text;
begin
  if p_raw is null then
    return '';
  end if;
  v_val := btrim(p_raw);
  if left(v_val, 1) = '@' then
    v_val := substr(v_val, 2);
  end if;
  return lower(v_val);
end;
$$;

create or replace function public.internal_is_valid_username(p_raw text)
returns boolean
language plpgsql
immutable
set search_path = public
as $$
declare
  v_norm text;
begin
  v_norm := public.internal_normalize_username(p_raw);
  if v_norm !~ '^[a-z0-9][a-z0-9_]{2,19}$' then
    return false;
  end if;
  if v_norm in (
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
  ) then
    return false;
  end if;
  return true;
end;
$$;

create or replace function public.internal_normalize_invite_code(p_raw text)
returns text
language sql
immutable
set search_path = public
as $$
  select upper(regexp_replace(coalesce(p_raw, ''), '[\s-]+', '', 'g'));
$$;

-- Alphabet matches lib/core/invite_code.dart verbatim:
-- 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789' (length 32; 256 % 32 = 0, unbiased modulo)
create or replace function public.internal_generate_invite_code()
returns text
language plpgsql
volatile
set search_path = public
as $$
declare
  v_alphabet constant text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  v_bytes bytea;
  v_code text := '';
  v_i int;
  v_idx int;
begin
  v_bytes := uuid_send(gen_random_uuid());
  for v_i in 0..5 loop
    v_idx := (get_byte(v_bytes, v_i) % 32) + 1;
    v_code := v_code || substr(v_alphabet, v_idx, 1);
  end loop;
  return v_code;
end;
$$;

revoke all on function public.internal_normalize_username(text) from public, anon, authenticated;
revoke all on function public.internal_is_valid_username(text) from public, anon, authenticated;
revoke all on function public.internal_normalize_invite_code(text) from public, anon, authenticated;
revoke all on function public.internal_generate_invite_code() from public, anon, authenticated;

-- ============================================================================
-- 2. PROFILE & DISCOVERY RPCs
-- ============================================================================

create or replace function public.check_username_available(p_username text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_norm text;
begin
  v_norm := public.internal_normalize_username(p_username);
  if not public.internal_is_valid_username(v_norm) then
    return false;
  end if;
  return not exists (
    select 1
    from public.profiles p
    where lower(p.username) = v_norm
  );
end;
$$;

revoke all on function public.check_username_available(text) from public;
grant execute on function public.check_username_available(text) to anon, authenticated;

create or replace function public.claim_profile(
  p_username text,
  p_display_name text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_username text;
  v_display_name text;
  v_profile public.profiles%rowtype;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  v_username := public.internal_normalize_username(p_username);
  if not public.internal_is_valid_username(v_username) then
    raise exception 'INVALID_USERNAME';
  end if;

  v_display_name := btrim(coalesce(p_display_name, ''));
  if char_length(v_display_name) < 1 or char_length(v_display_name) > 60 then
    raise exception 'INVALID_DISPLAY_NAME';
  end if;

  if exists (select 1 from public.profiles where id = v_uid) then
    raise exception 'PROFILE_ALREADY_EXISTS';
  end if;

  begin
    insert into public.profiles (id, username, display_name, is_linked)
    values (v_uid, v_username, v_display_name, false)
    returning * into v_profile;
  exception
    when unique_violation then
      raise exception 'USERNAME_TAKEN';
  end;

  return jsonb_build_object(
    'id', v_profile.id,
    'username', v_profile.username,
    'display_name', v_profile.display_name,
    'is_linked', v_profile.is_linked,
    'upi_id', v_profile.upi_id,
    'created_at', v_profile.created_at,
    'last_active_at', v_profile.last_active_at
  );
end;
$$;

revoke all on function public.claim_profile(text, text) from public, anon;
grant execute on function public.claim_profile(text, text) to authenticated;

create or replace function public.search_public_profiles(p_query text)
returns table (
  id uuid,
  username text,
  display_name text,
  is_linked boolean
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_norm text;
  v_pattern text;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  v_norm := public.internal_normalize_username(p_query);
  if char_length(v_norm) < 2 then
    return;
  end if;

  v_pattern := '%' ||
    replace(
      replace(
        replace(v_norm, '\', '\\'),
        '%', '\%'
      ),
      '_', '\_'
    ) || '%';

  return query
    select p.id, p.username, p.display_name, p.is_linked
    from public.profiles p
    where p.id <> v_uid
      and lower(p.username) like v_pattern escape '\'
    order by
      case when lower(p.username) = v_norm then 0
           when lower(p.username) like replace(replace(replace(v_norm, '\', '\\'), '%', '\%'), '_', '\_') || '%' escape '\' then 1
           else 2
      end,
      p.username asc
    limit 10;
end;
$$;

revoke all on function public.search_public_profiles(text) from public, anon;
grant execute on function public.search_public_profiles(text) to authenticated;

-- ============================================================================
-- 3. TRIP CREATION & OWNER CONTROLS
-- ============================================================================

create or replace function public.create_trip_with_code(
  p_trip_id uuid,
  p_name text,
  p_owner_display_name text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_name text;
  v_owner_name text;
  v_profile public.profiles%rowtype;
  v_existing public.trips%rowtype;
  v_trip public.trips%rowtype;
  v_member public.trip_members%rowtype;
  v_code text;
  v_attempt int;
  v_inserted boolean := false;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then
    raise exception 'UNAUTHORIZED';
  end if;

  v_name := btrim(coalesce(p_name, ''));
  if char_length(v_name) < 1 or char_length(v_name) > 80 then
    raise exception 'INVALID_TRIP_NAME';
  end if;

  -- Idempotent retry when p_trip_id already exists for the same active creator
  if p_trip_id is not null then
    select * into v_existing
    from public.trips
    where id = p_trip_id
      and created_by = v_uid
      and deleted_at is null;

    if found then
      select * into v_member
      from public.trip_members
      where trip_id = v_existing.id
        and user_id = v_uid
        and deleted_at is null
      limit 1;

      return jsonb_build_object(
        'trip', jsonb_build_object(
          'id', v_existing.id,
          'name', v_existing.name,
          'invite_code', v_existing.invite_code,
          'invites_enabled', v_existing.invites_enabled,
          'invite_expires_at', v_existing.invite_expires_at,
          'created_by', v_existing.created_by,
          'created_at', v_existing.created_at,
          'updated_at', v_existing.updated_at
        ),
        'owner_member', jsonb_build_object(
          'id', v_member.id,
          'trip_id', v_member.trip_id,
          'display_name', v_member.display_name,
          'user_id', v_member.user_id,
          'username', v_profile.username,
          'status', v_member.status,
          'role', v_member.role
        )
      );
    end if;
  end if;

  v_owner_name := btrim(coalesce(nullif(btrim(coalesce(p_owner_display_name, '')), ''), v_profile.display_name));
  if char_length(v_owner_name) < 1 or char_length(v_owner_name) > 60 then
    v_owner_name := v_profile.display_name;
  end if;

  for v_attempt in 1..10 loop
    v_code := public.internal_generate_invite_code();
    begin
      insert into public.trips (id, name, created_by, invite_code, invites_enabled, invite_expires_at)
      values (coalesce(p_trip_id, gen_random_uuid()), v_name, v_uid, v_code, true, null)
      returning * into v_trip;
      v_inserted := true;
      exit;
    exception
      when unique_violation then
        -- If the trip ID itself already exists (not the invite code), stop retrying
        if p_trip_id is not null and exists (select 1 from public.trips where id = p_trip_id) then
          raise exception 'TRIP_ID_CONFLICT';
        end if;
    end;
  end loop;

  if not v_inserted then
    raise exception 'CODE_GENERATION_FAILED';
  end if;

  insert into public.trip_members (trip_id, display_name, user_id, status, role)
  values (v_trip.id, v_owner_name, v_uid, 'accepted', 'owner')
  returning * into v_member;

  return jsonb_build_object(
    'trip', jsonb_build_object(
      'id', v_trip.id,
      'name', v_trip.name,
      'invite_code', v_trip.invite_code,
      'invites_enabled', v_trip.invites_enabled,
      'invite_expires_at', v_trip.invite_expires_at,
      'created_by', v_trip.created_by,
      'created_at', v_trip.created_at,
      'updated_at', v_trip.updated_at
    ),
    'owner_member', jsonb_build_object(
      'id', v_member.id,
      'trip_id', v_member.trip_id,
      'display_name', v_member.display_name,
      'user_id', v_member.user_id,
      'username', v_profile.username,
      'status', v_member.status,
      'role', v_member.role
    )
  );
end;
$$;

revoke all on function public.create_trip_with_code(uuid, text, text) from public, anon;
grant execute on function public.create_trip_with_code(uuid, text, text) to authenticated;

create or replace function public.reset_trip_invite_code(p_trip_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_old_code text;
  v_new_code text;
  v_trip public.trips%rowtype;
  v_attempt int;
  v_updated boolean := false;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  if not public.is_trip_owner(p_trip_id) then
    raise exception 'NOT_OWNER';
  end if;

  select invite_code into v_old_code
  from public.trips
  where id = p_trip_id and deleted_at is null
  for update;

  if not found then
    raise exception 'CODE_NOT_FOUND';
  end if;

  for v_attempt in 1..10 loop
    v_new_code := public.internal_generate_invite_code();
    if v_new_code = v_old_code then
      continue;
    end if;
    begin
      update public.trips
      set invite_code = v_new_code
      where id = p_trip_id
        and deleted_at is null
      returning * into v_trip;
      v_updated := true;
      exit;
    exception
      when unique_violation then
        continue;
    end;
  end loop;

  if not v_updated then
    raise exception 'CODE_GENERATION_FAILED';
  end if;

  return jsonb_build_object(
    'trip_id', v_trip.id,
    'trip_name', v_trip.name,
    'invite_code', v_trip.invite_code,
    'invites_enabled', v_trip.invites_enabled,
    'invite_expires_at', v_trip.invite_expires_at
  );
end;
$$;

revoke all on function public.reset_trip_invite_code(uuid) from public, anon;
grant execute on function public.reset_trip_invite_code(uuid) to authenticated;

create or replace function public.set_trip_invites_enabled(
  p_trip_id uuid,
  p_enabled boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_trip public.trips%rowtype;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  if not public.is_trip_owner(p_trip_id) then
    raise exception 'NOT_OWNER';
  end if;

  update public.trips
  set invites_enabled = coalesce(p_enabled, false)
  where id = p_trip_id
    and deleted_at is null
  returning * into v_trip;

  if not found then
    raise exception 'CODE_NOT_FOUND';
  end if;

  return jsonb_build_object(
    'trip_id', v_trip.id,
    'trip_name', v_trip.name,
    'invite_code', v_trip.invite_code,
    'invites_enabled', v_trip.invites_enabled,
    'invite_expires_at', v_trip.invite_expires_at
  );
end;
$$;

revoke all on function public.set_trip_invites_enabled(uuid, boolean) from public, anon;
grant execute on function public.set_trip_invites_enabled(uuid, boolean) to authenticated;

create or replace function public.soft_delete_trip(p_trip_id uuid)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  if not public.is_trip_owner(p_trip_id) then
    raise exception 'NOT_OWNER';
  end if;

  update public.trips
  set deleted_at = now(),
      invites_enabled = false
  where id = p_trip_id
    and deleted_at is null;

  return found;
end;
$$;

revoke all on function public.soft_delete_trip(uuid) from public, anon;
grant execute on function public.soft_delete_trip(uuid) to authenticated;

-- ============================================================================
-- 4. USERNAME INVITES
-- ============================================================================

create or replace function public.invite_member_by_username(
  p_trip_id uuid,
  p_username text
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_username text;
  v_target public.profiles%rowtype;
  v_existing public.trip_members%rowtype;
  v_member public.trip_members%rowtype;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  if not public.is_trip_member(p_trip_id) then
    raise exception 'UNAUTHORIZED';
  end if;

  v_username := public.internal_normalize_username(p_username);
  if not public.internal_is_valid_username(v_username) then
    raise exception 'INVALID_USERNAME';
  end if;

  select * into v_target
  from public.profiles
  where lower(username) = v_username;

  if not found then
    raise exception 'USER_NOT_FOUND';
  end if;

  select * into v_existing
  from public.trip_members
  where trip_id = p_trip_id
    and user_id = v_target.id
    and deleted_at is null;

  if found then
    if v_existing.status = 'accepted' then
      raise exception 'ALREADY_JOINED';
    elsif v_existing.status = 'pending' then
      raise exception 'ALREADY_INVITED';
    else
      update public.trip_members
      set status = 'pending',
          display_name = v_target.display_name
      where id = v_existing.id
      returning * into v_member;
    end if;
  else
    insert into public.trip_members (trip_id, display_name, user_id, status, role)
    values (p_trip_id, v_target.display_name, v_target.id, 'pending', 'member')
    returning * into v_member;
  end if;

  return jsonb_build_object(
    'id', v_member.id,
    'trip_id', v_member.trip_id,
    'display_name', v_member.display_name,
    'user_id', v_member.user_id,
    'username', v_target.username,
    'status', v_member.status,
    'role', v_member.role
  );
end;
$$;

revoke all on function public.invite_member_by_username(uuid, text) from public, anon;
grant execute on function public.invite_member_by_username(uuid, text) to authenticated;

create or replace function public.get_my_pending_invites()
returns table (
  member_slot_id uuid,
  trip_id uuid,
  trip_name text,
  creator_display_name text,
  creator_username text,
  member_count bigint,
  invited_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  return query
    select
      tm.id as member_slot_id,
      t.id as trip_id,
      t.name as trip_name,
      cp.display_name as creator_display_name,
      cp.username as creator_username,
      (
        select count(*)
        from public.trip_members mc
        where mc.trip_id = t.id
          and mc.deleted_at is null
          and mc.status in ('accepted', 'local')
      ) as member_count,
      tm.updated_at as invited_at
    from public.trip_members tm
    join public.trips t on t.id = tm.trip_id
    join public.profiles cp on cp.id = t.created_by
    where tm.user_id = v_uid
      and tm.status = 'pending'
      and tm.deleted_at is null
      and t.deleted_at is null
    order by tm.updated_at desc;
end;
$$;

revoke all on function public.get_my_pending_invites() from public, anon;
grant execute on function public.get_my_pending_invites() to authenticated;

create or replace function public.respond_to_trip_invite(
  p_trip_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_new_status text := case when p_accept then 'accepted' else 'declined' end;
  v_member public.trip_members%rowtype;
  v_username text;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  update public.trip_members tm
  set status = v_new_status
  where tm.trip_id = p_trip_id
    and tm.user_id = v_uid
    and tm.status = 'pending'
    and tm.deleted_at is null
    and exists (
      select 1 from public.trips t
      where t.id = p_trip_id and t.deleted_at is null
    )
  returning * into v_member;

  if not found then
    raise exception 'INVITE_NOT_FOUND';
  end if;

  select username into v_username from public.profiles where id = v_uid;

  return jsonb_build_object(
    'id', v_member.id,
    'trip_id', v_member.trip_id,
    'display_name', v_member.display_name,
    'user_id', v_member.user_id,
    'username', v_username,
    'status', v_member.status,
    'role', v_member.role
  );
end;
$$;

revoke all on function public.respond_to_trip_invite(uuid, boolean) from public, anon;
grant execute on function public.respond_to_trip_invite(uuid, boolean) to authenticated;

-- ============================================================================
-- 5. INVITE CODE PREVIEW & JOIN
-- ============================================================================

create or replace function public.preview_trip_by_code(p_code text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_code text;
  v_trip public.trips%rowtype;
  v_creator public.profiles%rowtype;
  v_already_joined boolean := false;
  v_has_pending_invite boolean := false;
  v_member_count bigint := 0;
  v_guest_slots jsonb := '[]'::jsonb;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  v_code := public.internal_normalize_invite_code(p_code);
  if v_code !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$' then
    raise exception 'INVALID_CODE';
  end if;

  select * into v_trip
  from public.trips
  where invite_code = v_code
    and deleted_at is null;

  if not found then
    raise exception 'CODE_NOT_FOUND';
  end if;

  select exists (
    select 1
    from public.trip_members
    where trip_id = v_trip.id
      and user_id = v_uid
      and status = 'accepted'
      and deleted_at is null
  ) into v_already_joined;

  select exists (
    select 1
    from public.trip_members
    where trip_id = v_trip.id
      and user_id = v_uid
      and status = 'pending'
      and deleted_at is null
  ) into v_has_pending_invite;

  if not v_already_joined then
    if not v_trip.invites_enabled then
      raise exception 'INVITES_PAUSED';
    end if;
    if v_trip.invite_expires_at is not null and now() >= v_trip.invite_expires_at then
      raise exception 'CODE_EXPIRED';
    end if;
  end if;

  select * into v_creator
  from public.profiles
  where id = v_trip.created_by;

  select count(*) into v_member_count
  from public.trip_members
  where trip_id = v_trip.id
    and deleted_at is null
    and status in ('accepted', 'local');

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', tm.id,
        'trip_id', tm.trip_id,
        'display_name', tm.display_name,
        'status', tm.status,
        'role', tm.role
      )
      order by tm.created_at asc
    ),
    '[]'::jsonb
  ) into v_guest_slots
  from public.trip_members tm
  where tm.trip_id = v_trip.id
    and tm.deleted_at is null
    and tm.status = 'local'
    and tm.user_id is null;

  return jsonb_build_object(
    'trip_id', v_trip.id,
    'trip_name', v_trip.name,
    'creator_display_name', v_creator.display_name,
    'creator_username', v_creator.username,
    'member_count', v_member_count,
    'already_joined', v_already_joined,
    'has_pending_invite', v_has_pending_invite,
    'invites_enabled', v_trip.invites_enabled,
    'guest_slots', v_guest_slots
  );
end;
$$;

revoke all on function public.preview_trip_by_code(text) from public, anon;
grant execute on function public.preview_trip_by_code(text) to authenticated;

create or replace function public.join_trip_by_code(
  p_code text,
  p_claim_member_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_code text;
  v_trip public.trips%rowtype;
  v_profile public.profiles%rowtype;
  v_existing public.trip_members%rowtype;
  v_guest public.trip_members%rowtype;
  v_member public.trip_members%rowtype;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  select * into v_profile from public.profiles where id = v_uid;
  if not found then
    raise exception 'UNAUTHORIZED';
  end if;

  v_code := public.internal_normalize_invite_code(p_code);
  if v_code !~ '^[ABCDEFGHJKLMNPQRSTUVWXYZ23456789]{6}$' then
    raise exception 'INVALID_CODE';
  end if;

  select * into v_trip
  from public.trips
  where invite_code = v_code
    and deleted_at is null
  for share;

  if not found then
    raise exception 'CODE_NOT_FOUND';
  end if;

  -- Idempotent return if already accepted
  select * into v_existing
  from public.trip_members
  where trip_id = v_trip.id
    and user_id = v_uid
    and status = 'accepted'
    and deleted_at is null;

  if found then
    return jsonb_build_object(
      'id', v_existing.id,
      'trip_id', v_existing.trip_id,
      'display_name', v_existing.display_name,
      'user_id', v_existing.user_id,
      'username', v_profile.username,
      'status', v_existing.status,
      'role', v_existing.role
    );
  end if;

  if not v_trip.invites_enabled then
    raise exception 'INVITES_PAUSED';
  end if;

  if v_trip.invite_expires_at is not null and now() >= v_trip.invite_expires_at then
    raise exception 'CODE_EXPIRED';
  end if;

  -- Soft-delete any prior pending/declined row for caller before claiming or inserting
  -- so the partial unique index (trip_id, user_id) where deleted_at is null is satisfied.
  update public.trip_members
  set deleted_at = now()
  where trip_id = v_trip.id
    and user_id = v_uid
    and status in ('pending', 'declined')
    and deleted_at is null;

  begin
    if p_claim_member_id is not null then
      select * into v_guest
      from public.trip_members
      where id = p_claim_member_id
        and trip_id = v_trip.id
        and deleted_at is null
      for update;

      if not found then
        raise exception 'SLOT_NOT_FOUND';
      end if;

      if v_guest.status <> 'local' or v_guest.user_id is not null then
        raise exception 'SLOT_ALREADY_CLAIMED';
      end if;

      -- Preserve the existing guest display_name when claiming
      update public.trip_members
      set user_id = v_uid,
          status = 'accepted'
      where id = v_guest.id
      returning * into v_member;
    else
      insert into public.trip_members (trip_id, display_name, user_id, status, role)
      values (v_trip.id, v_profile.display_name, v_uid, 'accepted', 'member')
      returning * into v_member;
    end if;
  exception
    when unique_violation then
      raise exception 'ALREADY_JOINED';
  end;

  return jsonb_build_object(
    'id', v_member.id,
    'trip_id', v_member.trip_id,
    'display_name', v_member.display_name,
    'user_id', v_member.user_id,
    'username', v_profile.username,
    'status', v_member.status,
    'role', v_member.role
  );
end;
$$;

revoke all on function public.join_trip_by_code(text, uuid) from public, anon;
grant execute on function public.join_trip_by_code(text, uuid) to authenticated;

-- ============================================================================
-- 6. ATOMIC EXPENSE + SPLITS UPSERT
-- ============================================================================

create or replace function public.upsert_expense_with_splits(
  p_expense_id uuid,
  p_trip_id uuid,
  p_title text,
  p_amount_paise bigint,
  p_paid_by_member_id uuid,
  p_splits jsonb,
  p_category text default 'General',
  p_expense_date date default current_date,
  p_note text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_title text;
  v_category text;
  v_existing_trip_id uuid;
  v_expense public.expenses%rowtype;
  v_split_item jsonb;
  v_member_id_text text;
  v_member_id uuid;
  v_share_text text;
  v_share_paise bigint;
  v_seen_members uuid[] := array[]::uuid[];
  v_total_share bigint := 0;
  v_saved_splits jsonb := '[]'::jsonb;
begin
  if v_uid is null then
    raise exception 'UNAUTHORIZED';
  end if;

  if not public.is_trip_member(p_trip_id) then
    raise exception 'UNAUTHORIZED';
  end if;

  v_title := btrim(coalesce(p_title, ''));
  if char_length(v_title) < 1 or char_length(v_title) > 120 then
    raise exception 'INVALID_TITLE';
  end if;

  if p_amount_paise is null or p_amount_paise <= 0 then
    raise exception 'INVALID_AMOUNT';
  end if;

  -- Reject cross-trip UUID reuse
  if p_expense_id is not null then
    select trip_id into v_existing_trip_id
    from public.expenses
    where id = p_expense_id;

    if found and v_existing_trip_id <> p_trip_id then
      raise exception 'EXPENSE_TRIP_CONFLICT';
    end if;
  end if;

  -- Validate payer belongs to this trip and is active
  if not exists (
    select 1
    from public.trip_members
    where id = p_paid_by_member_id
      and trip_id = p_trip_id
      and deleted_at is null
  ) then
    raise exception 'INVALID_PAYER';
  end if;

  -- Validate splits JSON array
  if p_splits is null or jsonb_typeof(p_splits) <> 'array' or jsonb_array_length(p_splits) = 0 then
    raise exception 'INVALID_SPLITS';
  end if;

  for v_split_item in select * from jsonb_array_elements(p_splits) loop
    if jsonb_typeof(v_split_item) <> 'object' then
      raise exception 'INVALID_SPLITS';
    end if;

    v_member_id_text := v_split_item->>'member_id';
    v_share_text := v_split_item->>'share_paise';

    if v_member_id_text is null or v_share_text is null then
      raise exception 'INVALID_SPLITS';
    end if;

    -- Ensure integer representation only (no decimals/booleans/strings)
    if jsonb_typeof(v_split_item->'share_paise') <> 'number' or v_share_text !~ '^[0-9]+$' then
      raise exception 'INVALID_SPLITS';
    end if;

    begin
      v_member_id := v_member_id_text::uuid;
      v_share_paise := v_share_text::bigint;
    exception
      when invalid_text_representation or numeric_value_out_of_range then
        raise exception 'INVALID_SPLITS';
    end;

    if v_share_paise < 0 then
      raise exception 'INVALID_SPLITS';
    end if;

    if v_member_id = any(v_seen_members) then
      raise exception 'INVALID_SPLITS';
    end if;

    if not exists (
      select 1
      from public.trip_members
      where id = v_member_id
        and trip_id = p_trip_id
        and deleted_at is null
    ) then
      raise exception 'INVALID_SPLITS';
    end if;

    v_seen_members := array_append(v_seen_members, v_member_id);
    v_total_share := v_total_share + v_share_paise;
  end loop;

  if v_total_share <> p_amount_paise then
    raise exception 'SPLIT_SUM_MISMATCH';
  end if;

  v_category := coalesce(nullif(btrim(coalesce(p_category, '')), ''), 'General');

  insert into public.expenses (
    id,
    trip_id,
    title,
    amount_paise,
    paid_by_member_id,
    category,
    expense_date,
    note,
    created_by,
    deleted_at
  )
  values (
    coalesce(p_expense_id, gen_random_uuid()),
    p_trip_id,
    v_title,
    p_amount_paise,
    p_paid_by_member_id,
    v_category,
    coalesce(p_expense_date, current_date),
    p_note,
    v_uid,
    null
  )
  on conflict (id) do update set
    title = excluded.title,
    amount_paise = excluded.amount_paise,
    paid_by_member_id = excluded.paid_by_member_id,
    category = excluded.category,
    expense_date = excluded.expense_date,
    note = excluded.note,
    deleted_at = null
  returning * into v_expense;

  delete from public.expense_splits
  where expense_id = v_expense.id;

  insert into public.expense_splits (expense_id, member_id, share_paise)
  select
    v_expense.id,
    (elem->>'member_id')::uuid,
    (elem->>'share_paise')::bigint
  from jsonb_array_elements(p_splits) as elem;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', es.id,
        'expense_id', es.expense_id,
        'member_id', es.member_id,
        'share_paise', es.share_paise,
        'updated_at', es.updated_at
      )
      order by es.member_id
    ),
    '[]'::jsonb
  ) into v_saved_splits
  from public.expense_splits es
  where es.expense_id = v_expense.id;

  return jsonb_build_object(
    'expense', jsonb_build_object(
      'id', v_expense.id,
      'trip_id', v_expense.trip_id,
      'title', v_expense.title,
      'amount_paise', v_expense.amount_paise,
      'paid_by_member_id', v_expense.paid_by_member_id,
      'category', v_expense.category,
      'expense_date', v_expense.expense_date,
      'note', v_expense.note,
      'created_by', v_expense.created_by,
      'created_at', v_expense.created_at,
      'updated_at', v_expense.updated_at,
      'deleted_at', v_expense.deleted_at
    ),
    'splits', v_saved_splits
  );
end;
$$;

revoke all on function public.upsert_expense_with_splits(uuid, uuid, text, bigint, uuid, jsonb, text, date, text) from public, anon;
grant execute on function public.upsert_expense_with_splits(uuid, uuid, text, bigint, uuid, jsonb, text, date, text) to authenticated;
