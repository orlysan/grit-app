-- הרץ את כל הקובץ הזה פעם אחת ב-Supabase: SQL Editor → New query → Run

create table if not exists public.exercises (
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);

create table if not exists public.plans (
  user_id uuid not null default auth.uid() references auth.users on delete cascade,
  id text not null,
  data jsonb not null,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);

-- כל משתמש רואה ועורך רק את השורות שלו
alter table public.exercises enable row level security;
alter table public.plans enable row level security;

create policy "own exercises" on public.exercises
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);
create policy "own plans" on public.plans
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- גישה לטבלאות דרך ה-API למשתמשים מחוברים בלבד (נחוץ אם לא סימנת "Grant API access" ביצירת הפרויקט)
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.exercises to authenticated;
grant select, insert, update, delete on public.plans to authenticated;
