-- 기분 조각: Supabase SQL Editor에 통째로 붙여 넣고 실행하세요.

-- 하루 한 줄 기록 (사람마다, 날짜마다 하나)
create table if not exists public.entries (
  user_id    uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day        date not null,
  mood       text not null check (char_length(mood) <= 40),
  text       text not null default '' check (char_length(text) <= 80),
  updated_at timestamptz not null default now(),
  primary key (user_id, day)
);

-- 내가 쓰는 감정 목록 (직접 추가한 감정, 숨김 여부 포함)
create table if not exists public.user_moods (
  user_id    uuid primary key default auth.uid() references auth.users (id) on delete cascade,
  moods      jsonb not null default '[]'::jsonb check (pg_column_size(moods) < 20000),
  updated_at timestamptz not null default now()
);

-- 본인 데이터만 읽고 쓸 수 있게 막기 (Row Level Security)
alter table public.entries    enable row level security;
alter table public.user_moods enable row level security;

drop policy if exists "본인 기록만" on public.entries;
create policy "본인 기록만" on public.entries
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop policy if exists "본인 감정 목록만" on public.user_moods;
create policy "본인 감정 목록만" on public.user_moods
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- 앱(로그인한 사용자)이 이 표에 접근할 수 있게 허용. 어떤 행을 볼 수 있는지는 위의 보안 규칙(RLS)이 정해요.
-- 로그인하지 않은 접근(anon)은 막아 둬요.
grant select, insert, update, delete on public.entries, public.user_moods to authenticated;
revoke all on public.entries, public.user_moods from anon;

-- (2차) 지운 기록도 다른 기기에 알리기: 행을 바로 없애지 않고 '지움' 표시를 남겨요.
alter table public.entries add column if not exists deleted boolean not null default false;

-- (2차) 계정 탈퇴: 로그인한 본인 계정만 지울 수 있어요. 기록은 on delete cascade로 함께 지워져요.
create or replace function public.delete_my_account()
returns void
language sql
security definer
set search_path = ''
as $$
  delete from auth.users where id = auth.uid();
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- (3차) 여러 기기에서 같은 날짜를 고칠 때: 더 오래된 수정이 늦게 도착해도 최신 기록을 덮지 않게 해요.
create or replace function public.keep_newer()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.updated_at < old.updated_at then
    return null; -- 이미 더 최근 기록이 있으면 이번 수정은 무시
  end if;
  return new;
end;
$$;
drop trigger if exists keep_newer on public.entries;
create trigger keep_newer before update on public.entries
  for each row execute function public.keep_newer();
drop trigger if exists keep_newer on public.user_moods;
create trigger keep_newer before update on public.user_moods
  for each row execute function public.keep_newer();

-- (C그룹) 즐겨찾기
alter table public.entries add column if not exists favorite boolean not null default false;

-- ============================================================
-- (V10) 베타테스트: 의견 받기 · 오류 기록 · 서버 시간
-- 사용자(로그인 여부와 상관없이)는 '쓰기'만 할 수 있고, 읽기는 운영자가 Supabase 대시보드에서만 해요.
-- 일기 원문·감정·로그인 정보는 담지 않아요.
-- ============================================================
create table if not exists public.feedback (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id uuid default auth.uid(),
  category text not null check (category in ('usability','bug','design','feature','etc')),
  rating smallint check (rating between 1 and 5),
  message text not null check (char_length(message) between 1 and 1000),
  contact text check (char_length(contact) <= 100),
  app_version text check (char_length(app_version) <= 20),
  platform text check (char_length(platform) <= 20),
  browser text check (char_length(browser) <= 20),
  display_mode text check (char_length(display_mode) <= 20),
  status text not null default 'new' check (status in ('new','checked','done'))
);
alter table public.feedback enable row level security;
revoke all on public.feedback from anon, authenticated;
grant insert (category, rating, message, contact, app_version, platform, browser, display_mode) on public.feedback to anon, authenticated;
drop policy if exists feedback_insert on public.feedback;
create policy feedback_insert on public.feedback for insert to anon, authenticated
  with check (status = 'new' and (user_id is null or user_id = auth.uid()));

create table if not exists public.error_logs (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  code text not null check (char_length(code) <= 40),
  message text check (char_length(message) <= 300),
  app_version text check (char_length(app_version) <= 20),
  platform text check (char_length(platform) <= 20),
  browser text check (char_length(browser) <= 20),
  display_mode text check (char_length(display_mode) <= 20)
);
alter table public.error_logs enable row level security;
revoke all on public.error_logs from anon, authenticated;
grant insert (code, message, app_version, platform, browser, display_mode) on public.error_logs to anon, authenticated;
drop policy if exists error_logs_insert on public.error_logs;
create policy error_logs_insert on public.error_logs for insert to anon, authenticated with check (true);

-- 너무 많이 들어오면 막기 (스팸·반복 오류 방지)
create or replace function public.limit_inserts()
returns trigger language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if tg_table_name = 'feedback' then
    select count(*) into n from public.feedback where created_at > now() - interval '1 minute';
    if n >= 20 then raise exception 'too many feedback' using errcode = 'P0001'; end if;
    if auth.uid() is not null then
      select count(*) into n from public.feedback where user_id = auth.uid() and created_at > now() - interval '10 minutes';
      if n >= 5 then raise exception 'too many feedback' using errcode = 'P0001'; end if;
    end if;
  else
    select count(*) into n from public.error_logs where created_at > now() - interval '1 minute';
    if n >= 60 then return null; end if; -- 오류 기록은 조용히 건너뛰기
  end if;
  return new;
end $$;
drop trigger if exists limit_inserts on public.feedback;
create trigger limit_inserts before insert on public.feedback for each row execute function public.limit_inserts();
drop trigger if exists limit_inserts on public.error_logs;
create trigger limit_inserts before insert on public.error_logs for each row execute function public.limit_inserts();

-- 기기 시계가 틀려도 '더 최근 수정'을 바르게 가리도록 서버 시간을 알려 주는 함수
create or replace function public.server_now() returns timestamptz language sql stable set search_path = '' as $$ select now() $$;
revoke all on function public.server_now() from public;
grant execute on function public.server_now() to anon, authenticated;

-- ============================================================
-- (V11) 베타 마무리 설문 (첫 기록 14일 뒤 앱 안에서 받아요)
-- 일기 원문·감정은 담지 않고, 설문 답과 기록 개수만 받아요. 읽기는 운영자만.
-- ============================================================
create table if not exists public.beta_survey (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  user_id uuid default auth.uid(),
  satisfaction smallint not null check (satisfaction between 1 and 5),
  nps smallint not null check (nps between 0 and 10),
  features text[] not null default '{}' check (cardinality(features) <= 10 and features <@ array['today','calendar','timeline','search','weekly','monthly','mosaic','share','moods','memo']::text[]),
  keep_using text not null check (keep_using in ('yes','maybe','no')),
  app_wish text check (app_wish in ('install','web','unsure')),
  liked text check (char_length(liked) <= 500),
  wished text check (char_length(wished) <= 500),
  contact text check (char_length(contact) <= 100),
  days_used int check (days_used between 0 and 3650),
  entry_count int check (entry_count between 0 and 100000),
  app_version text check (char_length(app_version) <= 20),
  platform text check (char_length(platform) <= 20),
  browser text check (char_length(browser) <= 20),
  display_mode text check (char_length(display_mode) <= 20)
);
alter table public.beta_survey enable row level security;
revoke all on public.beta_survey from anon, authenticated;
grant insert (satisfaction, nps, features, keep_using, app_wish, liked, wished, contact, days_used, entry_count, app_version, platform, browser, display_mode) on public.beta_survey to anon, authenticated;
drop policy if exists beta_survey_insert on public.beta_survey;
create policy beta_survey_insert on public.beta_survey for insert to anon, authenticated
  with check (user_id is null or user_id = auth.uid());

create or replace function public.limit_inserts()
returns trigger language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  if tg_table_name = 'feedback' then
    select count(*) into n from public.feedback where created_at > now() - interval '1 minute';
    if n >= 20 then raise exception 'too many feedback' using errcode = 'P0001'; end if;
    if auth.uid() is not null then
      select count(*) into n from public.feedback where user_id = auth.uid() and created_at > now() - interval '10 minutes';
      if n >= 5 then raise exception 'too many feedback' using errcode = 'P0001'; end if;
    end if;
  elsif tg_table_name = 'beta_survey' then
    select count(*) into n from public.beta_survey where created_at > now() - interval '1 minute';
    if n >= 20 then raise exception 'too many survey' using errcode = 'P0001'; end if;
    if auth.uid() is not null then
      select count(*) into n from public.beta_survey where user_id = auth.uid() and created_at > now() - interval '1 day';
      if n >= 2 then raise exception 'too many survey' using errcode = 'P0001'; end if;
    end if;
  else
    select count(*) into n from public.error_logs where created_at > now() - interval '1 minute';
    if n >= 60 then return null; end if; -- 오류 기록은 조용히 건너뛰기
  end if;
  return new;
end $$;
drop trigger if exists limit_inserts on public.beta_survey;
create trigger limit_inserts before insert on public.beta_survey for each row execute function public.limit_inserts();
