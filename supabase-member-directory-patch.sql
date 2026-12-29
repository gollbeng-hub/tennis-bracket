-- ============================================================================
-- 👥 회원목록(실명) 공개 패치 — supabase-member-directory-patch.sql
--
-- 사용법
--   1. Supabase 대시보드 → 왼쪽 메뉴 SQL Editor → New query
--   2. 이 파일 전체를 복사해서 붙여넣고 Run
--   3. "Success. No rows returned" 가 나오면 끝!
--
-- 이 패치가 하는 일
--   · 승인된 회원끼리 서로의 '실명 · 권한(관리자/회원) · 가입일'만 볼 수 있는
--     함수 public.get_member_directory() 를 만든다.
--   · 생년월일 · 아이디(username) · user_id · 승인 대기/거절 회원은 내보내지 않는다.
--   · public.profiles 의 SELECT RLS 는 그대로 둔다(본인 + 관리자만 조회).
--   · 여러 번 실행해도 안전(idempotent).
-- ============================================================================

create or replace function public.get_member_directory()
returns table (
  display_name text,
  role text,
  joined_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    coalesce(nullif(trim(p.name), ''), p.username) as display_name,
    p.role,
    p.created_at as joined_at
  from public.profiles p
  where (public.is_approved() or public.is_admin())
    and p.status = 'approved'
  order by
    case when p.role = 'admin' then 0 else 1 end,
    coalesce(nullif(trim(p.name), ''), p.username) asc;
$$;

revoke all on function public.get_member_directory() from public, anon;
grant execute on function public.get_member_directory() to authenticated;

-- 확인용 (승인된 회원으로 로그인한 상태에서만 결과가 나옵니다):
-- select * from public.get_member_directory();
