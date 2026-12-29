-- ============================================================================
-- 🎾 '테니스 시작(연·월)' 추가 패치 — supabase-tennis-start-patch.sql
--
-- 사용법
--   1. Supabase 대시보드 → 왼쪽 메뉴 SQL Editor → New query
--   2. 이 파일 전체를 복사해서 붙여넣고 Run
--   3. "Success. No rows returned" 가 나오면 끝!
--
-- 이 패치가 하는 일
--   · public.profiles 에 tennis_start (YYYY-MM, 연·월) 컬럼을 추가한다.
--   · 가입 트리거(handle_new_user)가 가입할 때 보낸 tennis_start 를 함께 저장하게 바꾼다.
--   · 패치 전에 가입 신청한 회원의 tennis_start 를 auth.users 메타데이터에서 채워 넣는다.
--   · 회원목록 RPC(get_member_directory)가 '실명 · 권한 · 가입일 · 테니스 시작'을
--     돌려주도록 바꾼다. (생년월일 · 아이디 · user_id 는 여전히 내보내지 않는다)
--   · 여러 번 실행해도 안전(idempotent).
-- ============================================================================

-- 1) 컬럼 추가 (이미 있으면 그대로)
alter table public.profiles add column if not exists tennis_start text;

comment on column public.profiles.tennis_start is
  '테니스 시작 연·월 (YYYY-MM). 가입 시 입력. 구력 계산에 사용.';


-- ============================================================================
-- 2) 가입 트리거 갱신 : raw_user_meta_data 의 tennis_start 를 함께 저장
--    · 클라이언트가 role / status 를 보내도 절대 읽지 않는다 (항상 member / pending)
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

revoke execute on function public.handle_new_user() from public, anon, authenticated;


-- ============================================================================
-- 3) 기존 회원 백필 : 패치 전에 가입 신청해서 메타데이터에만 남아 있는 값 채우기
-- ============================================================================
update public.profiles p
   set tennis_start = substring(trim(u.raw_user_meta_data ->> 'tennis_start') from '^(\d{4}-(0[1-9]|1[0-2]))')
  from auth.users u
 where u.id = p.user_id
   and p.tennis_start is null
   and substring(trim(coalesce(u.raw_user_meta_data ->> 'tennis_start', '')) from '^(\d{4}-(0[1-9]|1[0-2]))') is not null;


-- ============================================================================
-- 4) 회원목록(실명) 공개 RPC 교체
--    · 반환 컬럼이 바뀌므로 drop 후 재생성한다.
--    · 승인된 회원끼리 '실명 · 권한 · 가입일 · 테니스 시작(연·월)'만 본다.
--    · 생년월일 · 아이디(username) · user_id · 대기/거절 회원은 내보내지 않는다.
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


-- 5) PostgREST 스키마 캐시 새로고침 (새 컬럼·바뀐 RPC를 앱이 바로 알아채도록)
notify pgrst, 'reload schema';

-- 확인용 (승인된 회원으로 로그인한 상태에서만 결과가 나옵니다):
-- select * from public.get_member_directory();
-- select username, name, tennis_start, status from public.profiles order by created_at desc;
