# 기분 조각 베타테스트 운영 메모 (V10)

## 운영자가 할 일
- **의견·오류 보기**: Supabase → Table Editor → `feedback`, `error_logs`
  (일반 사용자는 쓰기만 할 수 있고 읽을 수 없어요)
- **의견 처리 표시**: `feedback.status`를 `new` → `checked` → `done`으로 바꿔요.
  답장 이메일(`contact`)은 답장 후 지워 주세요 (개인정보 안내에 그렇게 적혀 있어요).
- **GA4**: 속성 '기분 조각 웹' · 측정 ID `G-JJD1238V5Y` (`config.js`의 `ga4Id`). 끄려면 빈 값으로 바꿔 배포해요.
  `first_diary_save`를 주요 이벤트(Key Event)로 표시해 주세요.
- **베타 끝내기**: `index.html`의 `BETA_MODE`를 `false`로 바꾸면 Beta 표시·안내가 모두 숨겨져요.
- **배포할 때**: `sw.js`의 `VERSION`과 `index.html`의 `APP_VERSION`을 같은 값으로 올려요.

## 보내는 이벤트 (GA4)
onboarding_view · onboarding_complete · mood_select · first_diary_save · diary_save ·
login_start · login_complete · sync_error · calendar_view · timeline_view · search_used ·
report_view · report_share · install_click · feedback_submit
(일기 글·감정 종류·검색어·닉네임·계정 정보는 보내지 않아요. 체험 모드에서는 보내지 않아요.)

## 자동으로 남는 오류 코드
JS_ERROR · AUTH_FAILED · LOCAL_SAVE_FAILED · SYNC_FAILED · BACKUP_IMPORT_FAILED ·
REPORT_EXPORT_FAILED · SW_UPDATE_FAILED

## 자주 쓰는 SQL
```sql
-- 새 의견
select created_at, category, rating, message, platform, browser, display_mode
from public.feedback where status = 'new' order by created_at desc;

-- 최근 7일 오류 횟수
select code, count(*) from public.error_logs
where created_at > now() - interval '7 days' group by code order by 2 desc;
```

## 파괴적인 테스트
전체 삭제·계정 탈퇴는 일반 참가자에게 맡기지 말고 QA용 카카오 계정으로 따로 해 보세요.
