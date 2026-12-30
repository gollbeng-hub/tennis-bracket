# 🎾 테니스 대진표 — 독립 웹사이트 (Supabase + 무료 정적 호스팅)

클럽 회원 누구나 **링크 하나만 열면** (피클 앱 없이, 휴대폰·PC 아무 브라우저에서)

- **아이디 + 비밀번호 + 이름 + 생년월일**로 가입 신청 → 관리자가 **승인**한 회원만 로그인
- 승인된 회원은 대진표를 보고, **경기 점수를 입력**할 수 있음 → 점수는 모든 회원 화면에 자동 반영
- 관리자만 설정 변경·대진 새로 짜기·기록 삭제·회원 관리 가능

> 백엔드는 **Supabase 무료 플랜 (Auth + Postgres + RLS)** 이고, 사이트는 **정적 파일 6개**라서
> Netlify Drop / Vercel / GitHub Pages 같은 무료 호스팅에 그대로 올리면 끝납니다.

---

## 📁 파일 구성

| 파일 | 역할 |
|---|---|
| `index.html` | 앱 전체 (화면 + Supabase 로그인/동기화 코드 포함) |
| `config.js` | **Supabase 주소와 anon 키** — 4단계에서 직접 채웁니다 |
| `supabase-schema.sql` | Supabase SQL Editor에 붙여넣어 실행할 표·트리거·보안 정책 (+ 회원목록 RPC) |
| `supabase-member-directory-patch.sql` | 이미 만든 Supabase에 **회원목록(실명) 공개 RPC**만 따로 켜는 패치 (SQL Editor에서 한 번 실행) |
| `supabase-tennis-start-patch.sql` | 가입 시 **테니스 시작(연·월)** 저장 컬럼 + 자동 구력 표시용 회원목록 RPC 패치 (SQL Editor에서 한 번 실행) |
| `vercel.json` | Vercel 배포용 설정 (정적 사이트 + 캐시 헤더) |
| `netlify.toml` | Netlify 배포용 설정 (정적 사이트) |
| `README.md` | 이 안내문 |

---

## 🔐 누가 무엇을 할 수 있나요?

| 기능 | 관리자 (`role=admin` + 승인됨) | 승인된 회원 (`status=approved`) | 대기/거절 |
|---|---|---|---|
| 로그인 | ✅ | ✅ | ❌ (로그인 시 안내 후 자동 로그아웃) |
| 대진표 보기 · 순위 보기 | ✅ | ✅ | ❌ |
| **점수 입력 · 누적 저장** (대진표 탭) | ✅ | ✅ | ❌ |
| 설정·인원 변경, 대진 생성/다시 짜기, 선수 자리 바꾸기, 기록 삭제 | ✅ | ❌ (버튼이 잠기고 안내문 표시) | ❌ |
| 대진 공개 제어 (🔓 지금 바로 공개 · 🔒 17시 대기로 되돌리기) | ✅ | ❌ (버튼 숨김) | ❌ |
| 회원목록 보기 (승인 회원 실명 · 관리자 여부 · 테니스 구력 · 가입일) | ✅ | ✅ | ❌ |
| 회원관리 (승인·거절·차단·삭제) | ✅ | ❌ | ❌ |

- 설정·회원 관리는 **관리자만**, 점수 입력은 **승인된 회원 누구나** 가능합니다.
- 승인된 회원이 입력한 점수는 Supabase의 공유 대진표(`bracket_state`, id=1)에 저장되어
  **관리자·다른 회원 화면에도 반영**됩니다. (새로고침 버튼 · 탭으로 돌아올 때 · 45초마다 자동 갱신)
- 회원은 자기가 볼 수 있는 정보가 **본인 프로필 한 줄**뿐이고, role/status는 스스로 바꿀 수 없습니다.

---

## 🚀 배포 순서 (처음 한 번만, 약 20~30분)

### 1단계. Supabase 무료 프로젝트 만들기

1. <https://supabase.com> → **Start your project** → GitHub·Google 등으로 로그인
2. **New project**
   - Name: `tennis-bracket` (아무 이름)
   - Database Password: 아무거나 설정 (다른 곳에서 쓸 일은 없지만 꼭 저장해 두세요)
   - Region: **Northeast Asia (Seoul)** 추천
   - Plan: **Free**
3. **Create new project** → 1~2분 기다리면 대시보드가 열립니다.

### 2단계. `supabase-schema.sql` 실행

1. 왼쪽 메뉴 **SQL Editor** → **New query**
2. 이 폴더의 `supabase-schema.sql` 파일 내용을 **전체 복사**해서 붙여넣기
3. 오른쪽 아래 **Run** (또는 `Ctrl/Cmd + Enter`)
4. `Success. No rows returned` 가 나오면 성공!
5. 확인: 왼쪽 **Table Editor** 에 `profiles`, `bracket_state` 두 표가 보이고,
   `bracket_state` 에 `id = 1` 행이 하나 있어야 합니다.

> 스크립트는 여러 번 실행해도 안전하며, 기존 데이터는 지워지지 않습니다.
> 이미 사이트를 쓰고 있다면, **회원목록(실명) 공개 RPC 만** 따로 켜는 `supabase-member-directory-patch.sql` 을 SQL Editor에서 한 번 실행해도 됩니다.
> 가입 화면의 **테니스 시작(연·월)** 과 자동 구력 표시를 쓰려면 `supabase-tennis-start-patch.sql` 도 한 번 실행해 주세요.

### 3단계. 이메일 확인 끄기 (Confirm email OFF)

회원이 실제 이메일 주소를 입력하지 않고 **아이디**만 쓰기 때문에, 이메일 인증 메일을 받을 수 없습니다.

1. 왼쪽 메뉴 **Authentication** → **Sign In / Providers** (예전 UI: **Providers**)
2. **Email** 항목을 펼치기
3. **Confirm email** 스위치를 **꺼 주세요 (OFF)** → **Save**
4. 같은 화면에서 **Allow new users to sign up** 은 **켜져 있어야** 합니다 (기본값 ON)

> 이 설정을 안 끄면 가입 직후 로그인할 때 "Email not confirmed" 오류가 납니다.
> 나중에 다시 켜도 되지만, 그러면 회원이 가입 후 로그인을 못 합니다.

### 4단계. `config.js` 에 주소와 키 넣기

1. Supabase 대시보드 → 왼쪽 **Project Settings** → **Data API** (예전 UI: **API**)
   - **Project URL** 복사 → 예: `https://abcdefghijklmno.supabase.co`
   - 같은 화면의 **anon public** 키 복사 (새 대시보드에 **Publishable key** 가 있으면 그것도 OK)
2. `config.js` 파일을 텍스트 편집기로 열어 두 값을 붙여넣고 저장:

```js
window.TB_CONFIG = {
  SUPABASE_URL: "https://abcdefghijklmno.supabase.co",
  SUPABASE_ANON_KEY: "eyJhbGciOiJIUzI1NiIs...........",
  SYNTHETIC_EMAIL_DOMAIN: "tennis.local"
};
```

> ⚠️ **절대 `service_role` / `secret` 키를 넣지 마세요!**
> `anon` / `publishable` 키는 공개되어도 되는 키이고, 실제 보안은 2단계에서 넣은 RLS 정책이 책임집니다.
> `SYNTHETIC_EMAIL_DOMAIN` 은 회원이 입력한 아이디를 내부 이메일 `아이디@tennis.local` 로 바꿀 때 쓰는 값입니다.
> **회원이 가입하기 시작하면 바꾸지 마세요** (바꾸면 기존 아이디로 로그인 불가).

### 5단계. 무료 웹호스팅에 배포 (아래 중 하나만)

> 순서를 지켜 주세요: **4단계에서 `config.js` 를 채운 뒤** 이 폴더(`tennis-bracket-web`)를 통째로 올리면 됩니다.
> 나중에 `config.js` 만 바꿨다면 다시 배포하면 됩니다.

#### 방법 A. Netlify Drop — 가장 쉽습니다 (1분, 추천)

1. <https://app.netlify.com/drop> 접속 (Netlify 계정으로 로그인 — 무료)
2. `tennis-bracket-web` **폴더를 통째로** 페이지 가운데에 **드래그 앤 드롭**
3. 몇 초 뒤 `https://랜덤이름.netlify.app` 주소가 생깁니다 → 이게 회원에게 줄 링크!
4. (선택) Site configuration → Change site name 으로 `tennis-club-이름.netlify.app` 처럼 보기 좋게 바꿀 수 있어요.

#### 방법 B. Vercel

1. <https://vercel.com> 가입 (무료 Hobby)
2. 이 폴더를 GitHub 저장소에 올린 뒤 **Add New → Project → Import** → Framework: **Other** → **Deploy**
   (명령줄을 쓴다면 이 폴더에서 `npx vercel` 후 안내대로 진행)
3. 배포되면 `https://프로젝트명.vercel.app` 주소가 생깁니다.
   같은 폴더의 `vercel.json` 이 정적 배포 + `config.js` 캐시 방지 헤더를 자동 적용합니다.

#### 방법 C. GitHub Pages

1. GitHub에서 새 저장소(Public)를 만들고 이 폴더의 파일 5개를 업로드
2. 저장소 **Settings → Pages** → Source: **Deploy from a branch** → Branch: `main` / `/ (root)` → Save
3. 1~2분 뒤 `https://아이디.github.io/저장소이름/` 으로 열립니다.
   (Public 저장소이므로 파일 내용은 누구나 볼 수 있지만, `config.js` 에는 공개돼도 되는 anon 키만 있으니 괜찮습니다)

> 💡 내 PC에서 먼저 시험해 보기: 이 폴더에서 `python3 -m http.server 5500` 실행 →
> 브라우저에서 `http://localhost:5500` 열기. (`index.html` 을 파일로 직접 여는 것보다 이 방법을 권장)

### 6단계. 본인 계정 가입 → 관리자로 승격

1. 배포된 주소를 열고 **회원가입** 탭에서 본인 아이디·비밀번호(6자 이상)·이름·생년월일로 **가입 신청**
   → "가입 신청이 접수되었어요! 관리자 승인 후 로그인할 수 있어요." 메시지가 나오면 정상
2. Supabase 대시보드 → **SQL Editor** → **New query** 에 아래 한 줄 실행 (`내아이디` 부분만 바꾸기):

```sql
update public.profiles
   set role = 'admin', status = 'approved', approved_at = now()
 where username = '내아이디';
```

3. 사이트로 돌아와 **로그인** → 상단에 **[관리자]** 표시와 **[회원관리]** 버튼이 생기면 완료! 🎉
   (아직 [회원관리] 버튼이 안 보이면 로그아웃 후 다시 로그인해 보세요.)

### 7단계. 단톡방에 링크 공유 & 회원 승인

1. 배포 주소(`https://....netlify.app` 등)를 클럽 단톡방에 공유
2. 회원이 링크를 열고 **회원가입** 탭에서 아이디·비밀번호·이름·생년월일 입력 → 가입 신청
   - 승인 전에 로그인하면 "관리자 승인 대기 중인 아이디예요" 라고 안내되고 자동으로 로그아웃됩니다.
3. 관리자 화면에서 **[회원관리]** 버튼 클릭 (대기 중인 인원이 있으면 버튼에 숫자 배지가 붙어요)
   - **승인 대기** 에서 **[승인]** → 그 회원은 바로 로그인 가능
   - **[거절]**: 승인 거절 / 승인된 회원 **[차단]**: 이용 정지 / **[삭제]**: 명단에서 완전히 제거
4. 승인된 회원은 로그인해서 **📋 대진표** 탭에서 점수를 입력할 수 있고, 입력한 점수는 관리자·다른 회원 화면에도 자동으로 나타납니다.
   - ⚠️ 여러 명이 **동시에** 서로 다른 점수를 입력하면, 늦게 저장한 사람 것을 기준으로 병합됩니다.
     (내가 바꾼 점수와 상대가 바꾼 점수는 최대한 함께 살리도록 병합하지만, 같은 경기의 같은 칸을 동시에 고치면 나중 것이 남습니다)
   - 점수가 안 맞아 보이면 상단 **🔄 새로고침** 을 누르거나 탭을 다시 열면 최신 상태로 맞춰집니다.

---

## 🧭 화면 사용법 요약

- **로그인 후 상단 바**: `이름 (아이디)` · [회원관리(관리자만)] · [🔄 새로고침] · [로그아웃]
  - 그 아래 한 줄 상태 표시: 저장 중 / 저장 완료 / 불러오는 중 / 오류 안내
- **⚙️ 설정·인원** (관리자만 수정): 코트 수·인원·라운드·복식/단식·등급 매칭·성별 매칭, 선수 이름·성별, 대진 조건, 대진표 생성
- **📋 대진표**: 맨 위 **📅 대진 날짜** 칸(관리자는 날짜 변경 가능 · 바꾸면 모든 회원 화면에 반영, 승인 회원은 보기만), 점수 입력(입력하면 0.6초 뒤 자동 저장), [🔄 다시 짜기](관리자), [💾 누적 저장](날짜별 기록 저장)
  - 대진은 경기일 **전일 17:00(KST)** 에 자동 공개되고, 그 전까지 승인 회원에게는 대진표·오늘 순위·점수 입력이 잠겨요(실시간 카운트다운).
  - 관리자는 대진 날짜 칸의 **🔓 지금 바로 공개** 버튼으로 원할 때 즉시 공개하고, **🔒 17시 대기로 되돌리기**로 다시 잠글 수 있어요. 공개 상태는 공유 대진표(`bracket_state.cfg.revealNow`)에 저장되어 모든 회원 화면에 바로 반영되고, 대진 날짜를 다른 날로 바꾸면 수동 공개는 자동으로 초기화돼요.
- **🏆 순위·경기수**: 오늘 순위 / 통산 누적 승점, 선수 이름을 누르면 상세 기록

---

## ❓ 자주 묻는 질문 · 운영 팁

**Q. 데이터(대진표·점수·회원)는 어디에 저장되나요?**
→ Supabase 프로젝트의 Postgres에 저장됩니다. 브라우저를 바꾸거나 다른 사람 폰으로 로그인해도 같은 내용이 보입니다.

**Q. 무료 플랜으로 얼마나 쓸 수 있나요?**
→ 이 정도 규모(회원 수십 명, 대진표 JSON 한 줄)는 Supabase Free 한도(약 500MB DB, 월 수 GB 전송량, 월 활성 사용자 5만)에
아주 여유롭게 들어갑니다. 호스팅(Netlify/Vercel/GitHub Pages)도 무료 범위에서 충분합니다.
정확한 최신 한도는 각 서비스 요금 페이지에서 확인하세요.

**Q. 오래 안 쓰면 Supabase 프로젝트가 잠긴다고 하던데요?**
→ Supabase 무료 프로젝트는 **약 7일간 요청이 전혀 없으면 일시정지(pause)** 될 수 있습니다.
대시보드에서 **Restore** 를 누르면 되고, 시즌 중에 가끔 접속하면 보통 자동으로 유지됩니다.
정지 중에는 사이트 로그인이 안 되니, 안 쓰는 비시즌에는 그대로 두셔도 됩니다.

**Q. 회원이 비밀번호를 잊어버렸어요.**
→ 아이디가 실제 이메일이 아니라서 "비밀번호 찾기 메일"을 보낼 수 없습니다. 두 가지 방법 중 하나:
1. (간단) Supabase 대시보드 → **Authentication → Users** 에서 해당 계정을 **삭제** → `profiles` 행도 함께 지워지므로(연결 삭제) 그 회원이 **다시 회원가입** → 다시 승인.
2. (SQL, 고급) SQL Editor에서 임시 비밀번호로 바꿔 주기:

```sql
update auth.users
   set encrypted_password = extensions.crypt('임시비밀번호1234', extensions.gen_salt('bf', 10))
 where email = '아이디@tennis.local';
```
   → 회원에게 임시 비밀번호를 알려 주고 로그인하게 하세요. (비밀번호 변경 기능은 아직 없습니다)

**Q. 회원을 삭제했는데 다시 가입시키고 싶어요.**
→ [회원관리]의 **삭제**는 `profiles`(명단)만 지웁니다. 로그인 계정(`auth.users`)은 Supabase 대시보드 → **Authentication → Users** 에서 같은 아이디를 지워야 다시 가입할 수 있습니다.

**Q. 가입할 때 "내부 이메일 형식이 거부됐어요" 같은 오류가 나요.**
→ Supabase가 `아이디@tennis.local` 형식을 거부하는 경우입니다. `config.js` 의 `SYNTHETIC_EMAIL_DOMAIN` 을 `tennis.club` 같은 다른 도메인으로 바꾸고 다시 배포하세요. **아직 가입자가 없을 때만** 바꾸세요.

**Q. 가입했는데 로그인이 안 돼요.**
→ ① 관리자 [회원관리]에서 승인했는지 확인, ② 3단계 Confirm email 이 꺼져 있는지 확인,
③ 아이디/비밀번호 오타 확인(아이디는 소문자로 저장됩니다), ④ 브라우저를 새로고침.

**Q. 사이트 화면이 "⚙️ Supabase 설정이 아직 비어 있어요" 라고 나와요.**
→ `config.js` 에 `SUPABASE_URL` / `SUPABASE_ANON_KEY` 를 아직 안 넣었거나, 고친 파일을 다시 배포하지 않은 경우입니다.

**Q. "Supabase 라이브러리를 불러오지 못했어요" 라고 나와요.**
→ `index.html` 이 `cdn.jsdelivr.net` 에서 `@supabase/supabase-js@2` 를 불러옵니다. 인터넷이 안 되거나 회사·학교 네트워크에서 CDN이 막힌 경우입니다. 다른 네트워크(휴대폰 LTE)에서 열어 보세요. 계속 막히면 supabase-js 파일을 내려받아 `vendor/supabase.js` 로 두고 `index.html` 의 해당 `<script src="...">` 주소만 바꿔 주세요.

**Q. 관리자만 대진표를 고치게 다시 막고 싶어요.**
→ `supabase-schema.sql` 아래쪽 주석에 있는 SQL(정책 교체)을 실행하면 관리자만 수정 가능하게 바뀝니다. (지금은 승인 회원 점수 입력이 가능하도록 열려 있습니다) 이 경우 회원이 점수를 입력해도 저장되지 않고 상태줄에 권한 오류가 표시되니, 화면의 안내문(`body.tb-member` 관련 문구)도 함께 정리하면 좋습니다.

**Q. 관리자를 한 명 더 지정하고 싶어요.**
→ 6단계의 SQL을 그 회원의 `username` 으로 한 번 더 실행하세요.

---

## 🛡️ 보안 수칙 (꼭 지켜 주세요)

1. **`service_role` / `secret` 키는 절대 `config.js` 나 저장소에 넣지 마세요.** 그 키는 RLS를 무시하고 모든 데이터를 읽고 쓸 수 있습니다.
2. `index.html` · `config.js` 는 누구나 볼 수 있는 파일입니다. 그 안에는 공개돼도 되는 anon(publishable) 키만 있어야 합니다.
3. `supabase-schema.sql` 의 **RLS를 끄지 마세요.** 회원은 본인 프로필만 볼 수 있고 role/status 는 관리자만 바꿀 수 있는 보호가 RLS에 들어 있습니다. 회원목록 공개는 RLS를 열지 않고 `get_member_directory()` 함수가 승인 회원의 **실명 · 권한 · 가입일 · 테니스 시작(연·월)**만 돌려주는 방식입니다 (생년월일 · 아이디 · user_id · 대기/거절 회원은 나오지 않음).
4. Supabase 대시보드 계정(프로젝트 소유자)은 2단계 인증(2FA)을 켜 두는 걸 권장합니다.
5. 회원에게는 **꼭 필요한 이름·생년월일 정도만** 받으세요. (생년월일은 입력 필수이지만, 정확한 값을 원치 않으면 회원이 대략적인 값으로 넣어도 동작에 문제없습니다)
