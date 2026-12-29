/* ============================================================
   🎾 테니스 대진표 — Supabase 연결 설정 (config.js)
   ------------------------------------------------------------
   Supabase 대시보드에서 아래 두 값을 복사해 따옴표 안에 붙여넣고 저장하세요.

   1) SUPABASE_URL
      · Supabase 대시보드 → Project Settings → Data API(또는 API)
      · "Project URL"  예) https://abcdefghijklmno.supabase.co

   2) SUPABASE_ANON_KEY
      · 같은 화면의 "anon public" 키 (새 대시보드에서는 "Publishable key" 도 가능)
      · 예) eyJhbGciOiJIUzI1NiIs...  또는  sb_publishable_...

   ⚠️ 꼭 지켜 주세요
   - "service_role" 키 / "secret" 키는 절대 여기에 넣지 마세요!
     anon(public) 키는 공개되어도 되는 키이고, 실제 보호는
     supabase-schema.sql 에 들어 있는 RLS(Row Level Security) 정책이 담당합니다.
   - SYNTHETIC_EMAIL_DOMAIN
     회원이 입력하는 "아이디"를 Supabase Auth 내부에서 "아이디@도메인" 이메일로
     바꿔 저장할 때 쓰는 값입니다. 실제로 메일을 보내는 게 아니므로 아무 도메인이나
     괜찮지만(기본값 tennis.local), 회원이 가입을 시작한 뒤에는 바꾸지 마세요.
     (도메인을 바꾸면 기존 아이디로 로그인이 안 됩니다)
   ============================================================ */

window.TB_CONFIG = {
  SUPABASE_URL: "https://onghvruulkdczmcjgqfr.supabase.co",
  SUPABASE_ANON_KEY: "sb_publishable_4NRM648wZFVlH0EM-P--Ug_SRZk67DF",
  SYNTHETIC_EMAIL_DOMAIN: "tennis.local"
};
