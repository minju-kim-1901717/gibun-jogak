// Supabase 연결 정보. 비워 두면 로그인 없이 이 기기에만 저장돼요.
// publishable(anon) 키는 공개돼도 괜찮아요. 데이터는 RLS(본인 기록만)로 보호돼요.
// ⚠️ secret / service_role 키는 절대 여기에 넣지 마세요.
window.GIBUN_CONFIG = {
  supabaseUrl: 'https://uqqjarhjlfyqfzkcovbu.supabase.co',
  supabaseAnonKey: 'sb_publishable_ZOj9-D6Ms0lSjHMtEJIwkg_u_DxpRq8',
  // GA4 측정 ID (예: 'G-XXXXXXXXXX'). 비워 두면 사용 통계를 모으지 않아요.
  ga4Id: 'G-JJD1238V5Y'
};
