-- ============================================================================
-- 🎾 테니스 대진표 — Supabase 스키마
--
-- 사용법
--   1. Supabase 대시보드 → 왼쪽 메뉴 SQL Editor → New query
--   2. 이 파일 전체를 복사해서 붙여넣고 Run (Ctrl/Cmd + Enter)
--   3. "Success. No rows returned" 가 나오면 정상입니다.
--
-- 이 스크립트는 여러 번 실행해도 안전합니다(idempotent).
-- 다시 실행해도 기존 회원·대진표 데이터는 지워지지 않습니다.
--
-- 구조
--   · public.profiles      : 회원 정보(아이디·이름·생년월일·테니스 시작 연·월·권한·승인 상태)
--   · public.bracket_state : 모두가 함께 보는 공유 대진표/누적기록 (id = 1 한 줄)
--   · auth.users 에 새 계정이 생기면 트리거가 profiles 행을 자동으로 만든다.
--   · 권한
--       - 관리자(role='admin', status='approved')
--           : 모든 회원 조회 · 승인/거절/차단 · 회원 삭제 · 대진표 수정
--       - 승인 회원(status='approved')
--           : 본인 정보만 조회 · 대진표/점수 수정 가능(점수 입력)
--       - 대기/거절 회원
--           : 아무것도 못 함 (로그인도 막힘)
-- ============================================================================

-- 0) 확장 (보통 이미 켜져 있음. 비밀번호 재설정 SQL을 쓸 때 필요)
create extension if not exists pgcrypto with schema extensions;


-- ============================================================================
-- 1) 회원 프로필 : public.profiles
-- ============================================================================
create table if not exists public.profiles (
  user_id      uuid primary key references auth.users(id) on delete cascade,
  username     text unique not null,
  name         text not null,
  birth        date,
  tennis_start text,
  role         text not null default 'member'  check (role  in ('admin', 'member')),
  status       text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  created_at   timestamptz not null default now(),
  approved_at  timestamptz
);

-- 이미 만들어 둔 표에도 '테니스 시작(연·월)' 컴럼을 더한다 (YYYY-MM)
alter table public.profiles add column if not exists tennis_start text;

comment on column public.profiles.tennis_start is
  '테니스 시작 연·월 (YYYY-MM). 가입 시 입력. 구력 계산에 사용.';

comment on table public.profiles is
  '앱 회원 정보. auth.users 가입 시 트리거가 자동 생성. role/status 는 관리자만 변경할 수 있다.';

create index if not exists profiles_status_idx   on public.profiles (status);
create index if not exists profiles_created_idx  on public.profiles (created_at desc);

-- 아이디는 항상 소문자·공백 제거로 저장 (클라이언트도 소문자로 보내지만 DB에서도 보장)
create or replace function public.normalize_profile_username()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  new.username := lower(trim(coalesce(new.username, '')));
  new.name     := trim(coalesce(new.name, ''));
  return new;
end;
$$;

drop trigger if exists profiles_normalize on public.profiles;
create trigger profiles_normalize
  before insert or update on public.profiles
  for each row execute function public.normalize_profile_username();

-- status 가 approved 로 바뀔 때 approved_at 을 자동으로 채워 준다
create or replace function public.touch_profile_approved()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'approved'
     and (old.status is distinct from 'approved')
     and new.approved_at is null then
    new.approved_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists profiles_touch_approved on public.profiles;
create trigger profiles_touch_approved
  before update on public.profiles
  for each row execute function public.touch_profile_approved();


-- ============================================================================
-- 2) 공유 대진표 : public.bracket_state  (id = 1 한 줄만 사용)
-- ============================================================================
create table if not exists public.bracket_state (
  id         int primary key check (id = 1),
  data       jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  updated_by uuid references auth.users(id)
);

comment on table public.bracket_state is
  '모든 회원이 함께 보는 대진표·누적 기록 JSON. id=1 행 하나만 쓴다.';

-- 시드 행 (id = 1) 이 없으면 만든다
insert into public.bracket_state (id, data)
values (1, '{}'::jsonb)
on conflict (id) do nothing;

-- 수정할 때마다 updated_at = now(), updated_by = 로그인한 회원 으로 자동 기록
create or replace function public.touch_bracket_state()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  new.updated_at := now();
  if auth.uid() is not null then
    new.updated_by := auth.uid();
  end if;
  return new;
end;
$$;

drop trigger if exists bracket_state_touch on public.bracket_state;
create trigger bracket_state_touch
  before insert or update on public.bracket_state
  for each row execute function public.touch_bracket_state();


-- ============================================================================
-- 3) RLS 도우미 함수 (security definer → RLS 재귀 방지)
-- ============================================================================
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = auth.uid()
      and p.role = 'admin'
      and p.status = 'approved'
  );
$$;

create or replace function public.is_approved()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where p.user_id = auth.uid()
      and p.status = 'approved'
  );
$$;

revoke all on function public.is_admin()    from public, anon;
revoke all on function public.is_approved() from public, anon;
grant execute on function public.is_admin()    to authenticated;
grant execute on function public.is_approved() to authenticated;


-- ============================================================================
-- 3-1) 회원목록(실명) 공개 RPC : public.get_member_directory()
--   · 승인된 회원끼리 서로의 '실명 · 권한 · 가입일 · 테니스 시작(연·월)'만 볼 수 있게 한다.
--   · profiles 의 SELECT RLS 는 그대로(본인 + 관리자만) 두고,
--     이 함수(SECURITY DEFINER)가 승인된 회원의 공개 필드만 돌려준다.
--   · 생년월일 · 아이디(username) · user_id · 대기/거절 회원은 내보내지 않는다.
--   · 반환 컴럼이 바뀌었을 수 있으니 drop 후 재생성한다.
-- ============================================================================
drop function if exists public.get_member_directory();

create function public.get_member_directory()
returns table (
  display_name text,
  role text,
  joined_at timestamptz,
  tennis_start text
)
language sql
stable
security definer
set search_path = public
as $$
  select
    coalesce(nullif(trim(p.name), ''), p.username) as display_name,
    p.role,
    p.created_at as joined_at,
    nullif(trim(coalesce(p.tennis_start, '')), '') as tennis_start
  from public.profiles p
  where (public.is_approved() or public.is_admin())
    and p.status = 'approved'
  order by
    case when p.role = 'admin' then 0 else 1 end,
    coalesce(nullif(trim(p.name), ''), p.username) asc;
$$;

revoke all on function public.get_member_directory() from public, anon;
grant execute on function public.get_member_directory() to authenticated;


-- ============================================================================
-- 4) 가입 트리거 : auth.users 에 새 계정 → public.profiles 자동 생성
--    · raw_user_meta_data 의 username / name / birth / tennis_start 만 읽는다.
--    · 클라이언트가 role / status 를 보내도 절대 읽지 않는다!
--      → 항상 role='member', status='pending' 으로 시작 (스스로 관리자가 될 수 없음)
-- ============================================================================
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_username text;
  v_name     text;
  v_birth    date;
  v_ts       text;
begin
  -- 아이디: signUp(options.data.username). 없으면 이메일 앞부분(아이디@도메인) 사용
  v_username := lower(trim(coalesce(new.raw_user_meta_data ->> 'username', '')));
  if v_username = '' then
    v_username := lower(split_part(coalesce(new.email, ''), '@', 1));
  end if;
  if v_username = '' then
    raise exception 'username is required';
  end if;

  v_name := trim(coalesce(new.raw_user_meta_data ->> 'name', ''));
  if v_name = '' then
    v_name := v_username;
  end if;

  begin
    v_birth := nullif(trim(coalesce(new.raw_user_meta_data ->> 'birth', '')), '')::date;
  exception when others then
    v_birth := null;
  end;

  -- 테니스 시작 연·월: 'YYYY-MM' (혹시 'YYYY-MM-DD' 로 오면 연·월만 자른다) · 아니면 null
  v_ts := nullif(trim(coalesce(new.raw_user_meta_data ->> 'tennis_start', '')), '');
  if v_ts is not null and v_ts !~ '^\d{4}-(0[1-9]|1[0-2])$' then
    if v_ts ~ '^\d{4}-(0[1-9]|1[0-2])-\d{2}$' then
      v_ts := left(v_ts, 7);
    else
      v_ts := null;
    end if;
  end if;

  -- role / status 는 클라이언트 입력을 무시하고 항상 member / pending
  insert into public.profiles (user_id, username, name, birth, tennis_start, role, status)
  values (new.id, v_username, v_name, v_birth, v_ts, 'member', 'pending')
  on conflict (user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 트리거 함수들은 직접 호출할 필요가 없으므로 실행 권한을 회수
-- (트리거로 발동하는 것은 권한과 무관하게 그대로 동작합니다)
revoke execute on function public.handle_new_user()              from public, anon, authenticated;
revoke execute on function public.normalize_profile_username()  from public, anon, authenticated;
revoke execute on function public.touch_profile_approved()      from public, anon, authenticated;
revoke execute on function public.touch_bracket_state()         from public, anon, authenticated;


-- ============================================================================
-- 5) RLS 정책 (두 테이블 모두 RLS 켬 = 기본은 전부 거부)
-- ============================================================================
alter table public.profiles      enable row level security;
alter table public.bracket_state enable row level security;

-- 이전/다른 이름의 정책이 남아 있지 않도록 정리
drop policy if exists "profiles_select_own"           on public.profiles;
drop policy if exists "profiles_admin_select_all"     on public.profiles;
drop policy if exists "profiles_admin_update"         on public.profiles;
drop policy if exists "profiles_admin_delete"         on public.profiles;
drop policy if exists "bracket_state_select_approved" on public.bracket_state;
drop policy if exists "bracket_state_insert_approved" on public.bracket_state;
drop policy if exists "bracket_state_update_approved" on public.bracket_state;

-- ---------- profiles ----------
-- (1) 로그인한 회원은 본인 행만 조회
create policy "profiles_select_own"
  on public.profiles for select to authenticated
  using (user_id = auth.uid());

-- (2) 관리자는 전체 회원 조회
create policy "profiles_admin_select_all"
  on public.profiles for select to authenticated
  using (public.is_admin());

-- (3) 관리자만 승인/거절(update) 가능
--     비관리자는 update 정책 자체가 없다 → 자기 role/status 를 바꾸는 것도 불가능
create policy "profiles_admin_update"
  on public.profiles for update to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- (4) 관리자는 '관리자가 아닌' 회원 행만 삭제 가능 (관리자 계정은 못 지움)
create policy "profiles_admin_delete"
  on public.profiles for delete to authenticated
  using (public.is_admin() and role <> 'admin');

-- profiles 에는 insert 정책이 없음 : 누구도 직접 insert 못 하고,
-- 가입 시에는 auth.users 트리거(handle_new_user, security definer)가 대신 만든다.

-- ---------- bracket_state ----------
-- (5) 승인된 회원(관리자 포함)만 조회
create policy "bracket_state_select_approved"
  on public.bracket_state for select to authenticated
  using (id = 1 and (public.is_approved() or public.is_admin()));

-- (6) 승인된 회원(관리자 포함)은 수정 가능
--     → 승인된 회원도 대진표 탭에서 입력한 점수를 공유 대진표에 저장할 수 있음
create policy "bracket_state_update_approved"
  on public.bracket_state for update to authenticated
  using (id = 1 and (public.is_approved() or public.is_admin()))
  with check (id = 1 and (public.is_approved() or public.is_admin()));

-- (7) 시드 행(id=1)이 실수로 지워진 경우를 대비해 승인된 회원이 다시 만들 수 있게
create policy "bracket_state_insert_approved"
  on public.bracket_state for insert to authenticated
  with check (id = 1 and (public.is_approved() or public.is_admin()));

-- [참고] 나중에 '관리자만' 대진표를 고칠 수 있게 다시 조이고 싶다면 아래 주석을 실행하세요.
--   drop policy "bracket_state_update_approved" on public.bracket_state;
--   drop policy "bracket_state_insert_approved" on public.bracket_state;
--   create policy "bracket_state_update_admin" on public.bracket_state
--     for update to authenticated using (public.is_admin()) with check (public.is_admin());
--   create policy "bracket_state_insert_admin" on public.bracket_state
--     for insert to authenticated with check (public.is_admin() and id = 1);

-- ---------- 테이블 권한 ----------
revoke all on public.profiles      from anon;
revoke all on public.bracket_state from anon;

grant select, update, delete on public.profiles      to authenticated;
grant select, insert, update on public.bracket_state to authenticated;
-- (profiles insert 는 트리거만 수행하므로 authenticated 에게 주지 않습니다.)


-- ============================================================================
-- 6) [관리자 승격] — 5단계 배포 후 본인 아이디로 '회원가입'을 먼저 한 다음,
--    아래 주석을 풀고 '내아이디' 부분만 바꿔서 Run 하세요.
-- ============================================================================
-- update public.profiles
--    set role = 'admin', status = 'approved', approved_at = now()
--  where username = '내아이디';

-- 승격 결과 확인용:
-- select username, name, role, status, created_at, approved_at
--   from public.profiles
--  order by created_at desc;
