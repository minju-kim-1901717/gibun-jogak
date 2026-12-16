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
