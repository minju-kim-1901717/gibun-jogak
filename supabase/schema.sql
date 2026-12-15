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
