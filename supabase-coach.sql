-- Grit: מאמנת ומתאמנים
-- הרץ את כל הקובץ פעם אחת ב-Supabase: SQL Editor → New query → Run
-- (אחרי supabase.sql. מי שכבר רשום כשמריצים את הקובץ – כלומר את – הופכת למאמנת)

-- ---------- פרופיל לכל משתמש ----------
create table if not exists public.profiles (
  id uuid primary key references auth.users on delete cascade,
  email text,
  name text,
  role text not null default 'trainee' check (role in ('coach', 'trainee')),
  approved boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.profiles enable row level security;

-- פונקציות עזר (security definer כדי שיוכלו לבדוק תפקידים בלי להיחסם ב-RLS)
create or replace function public.is_coach() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'coach');
$$;
create or replace function public.is_approved() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and approved);
$$;
create or replace function public.is_coach_id(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = uid and role = 'coach');
$$;

drop policy if exists "read own profile, coach reads all" on public.profiles;
create policy "read own profile, coach reads all" on public.profiles
  for select using (id = auth.uid() or public.is_coach());
drop policy if exists "coach updates profiles" on public.profiles;
create policy "coach updates profiles" on public.profiles
  for update using (public.is_coach()) with check (public.is_coach());

-- פרופיל נוצר אוטומטית בכל הרשמה חדשה (כמתאמן שממתין לאישור)
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, email, name)
  values (new.id, new.email, coalesce(new.raw_user_meta_data ->> 'name', ''))
  on conflict (id) do nothing;
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- מי שכבר רשום עכשיו = המאמנת
insert into public.profiles (id, email, role, approved)
  select id, email, 'coach', true from auth.users
  on conflict (id) do update set role = 'coach', approved = true;

-- ---------- שיוך תוכניות ----------
alter table public.plans add column if not exists assignees uuid[] not null default '{}';
drop policy if exists "trainees read assigned plans" on public.plans;
create policy "trainees read assigned plans" on public.plans
  for select using (public.is_approved() and auth.uid() = any (assignees));

-- מתאמנים מאושרים רואים את מאגר התרגילים של המאמנת (רק קריאה)
drop policy if exists "approved read coach exercises" on public.exercises;
create policy "approved read coach exercises" on public.exercises
  for select using (public.is_approved() and public.is_coach_id(user_id));

-- ---------- התקדמות אישית (סימונים, אימונים שהושלמו, החלפות) ----------
create table if not exists public.progress (
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  id text not null,               -- מזהה התוכנית
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);
alter table public.progress enable row level security;
drop policy if exists "own progress" on public.progress;
create policy "own progress" on public.progress
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "coach reads progress" on public.progress;
create policy "coach reads progress" on public.progress
  for select using (public.is_coach());

-- ---------- הרשאות ----------
grant select, update on public.profiles to authenticated;
grant select, insert, update, delete on public.progress to authenticated;
grant execute on function public.is_coach(), public.is_approved(), public.is_coach_id(uuid) to authenticated;
