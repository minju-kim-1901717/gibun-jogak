# 로그인 설정하기 (Supabase + 카카오)

`config.js`가 비어 있으면 기분 조각은 로그인 없이 이 기기에만 저장해요.
아래 순서대로 설정하면 카카오 로그인과 계정 저장이 켜져요. 모두 무료 요금제로 충분해요.

> 사이트 화면의 메뉴 이름은 조금씩 바뀔 수 있어요. 비슷한 이름을 찾아 주세요.

## 1. Supabase 프로젝트 만들기
1. https://supabase.com 에 가입하고 **New project**를 만들어요. Region은 `Northeast Asia (Seoul)`이 빨라요.
2. 왼쪽 **SQL Editor**에서 [`supabase/schema.sql`](supabase/schema.sql) 내용을 통째로 붙여 넣고 **Run**을 눌러요.
   - 기록 표(`entries`)와 감정 목록 표(`user_moods`)가 생기고, 본인 기록만 볼 수 있는 보안 규칙(RLS)이 켜져요.
3. **Project Settings → API**에서 두 값을 확인해 둬요.
   - `Project URL` (예: `https://abcd1234.supabase.co`)
   - `anon public` 키

## 2. 카카오 개발자 앱 만들기
1. https://developers.kakao.com → **내 애플리케이션 → 애플리케이션 추가하기**. 앱 이름은 `기분 조각`.
2. **앱 키**에서 **REST API 키**를 복사해 둬요.
3. **카카오 로그인**을 **활성화(ON)** 해요.
4. **카카오 로그인 → Redirect URI**에 아래 주소를 등록해요. (`abcd1234`는 내 Supabase 프로젝트 주소로)
   ```
   https://abcd1234.supabase.co/auth/v1/callback
   ```
5. **카카오 로그인 → 보안**에서 **Client Secret**을 만들고, 활성화 상태를 **사용함**으로 바꾼 뒤 값을 복사해요.
6. **카카오 로그인 → 동의항목**에서 **닉네임**, **프로필 사진**을 켜요.
   - 이메일은 비즈 앱 인증이 있어야 받을 수 있어서 켜지 않아도 돼요.
7. **플랫폼 → Web**에 사이트 도메인을 등록해요: `http://localhost:8765` 와 나중에 배포할 주소.

## 3. Supabase에 카카오 연결하기
1. Supabase **Authentication → Sign In / Providers → Kakao**를 켜요.
2. **REST API Key**(Client ID)와 **Client Secret**을 붙여 넣어요.
3. **Allow users without an email**을 켜요. (이메일 동의항목을 안 쓰기 때문)
4. **Authentication → URL Configuration**
   - **Site URL**: 배포할 주소 (아직 없으면 `http://localhost:8765`)
   - **Redirect URLs**에 `http://localhost:8765/**` 와 배포 주소를 추가해요.

## 4. config.js 채우기
```js
window.GIBUN_CONFIG = {
  supabaseUrl: 'https://abcd1234.supabase.co',
  supabaseAnonKey: 'eyJhbGciOi...',
};
```
anon 키는 웹페이지에 공개돼도 되는 키예요. 데이터는 1단계의 보안 규칙으로 보호돼요.
반대로 **service_role 키는 절대 넣지 마세요.** 그 키는 보안 규칙을 무시해요.

## 5. 확인
```bash
python3 -m http.server 8765
```
http://localhost:8765 에서 **카카오로 시작하기** → 로그인 → 사이드바에 내 이름과 `☁️ 계정에 저장됨`이 보이면 성공이에요.

## 문제가 생기면
- **KOE205 / 동의항목 오류**: 카카오 동의항목에서 닉네임·프로필 사진이 켜져 있는지, Supabase에서 *Allow users without an email*이 켜져 있는지 확인해요.
- **KOE006 / Redirect URI 오류**: 2-4의 주소가 Supabase 프로젝트 주소와 정확히 같은지 확인해요.
- **로그인 후 다시 로그인 화면**: 3-4의 Redirect URLs에 지금 주소가 들어 있는지 확인해요.

## 동기화 방식
- 로그인하지 않아도 이 기기에 저장돼요. 로그인하면 그동안 쓴 기록이 계정으로 올라가요.
- 같은 날짜를 두 곳에서 고쳤다면 **더 나중에 고친 쪽**이 남아요.
- 인터넷이 끊겨 있으면 기기에 먼저 저장하고, 다시 연결되면 자동으로 올려요.
- 로그아웃하면 이 기기에 있는 기록은 지워지고, 계정에는 그대로 남아요.
