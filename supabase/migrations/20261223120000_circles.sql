-- Circles: an accountability partner (two people) or a small circle (up to
-- eight) who share a weekly update with each other. Only what a person
-- chooses to share, as they saw it before sharing, reaches the others.
-- Nothing else of their data leaves their own row.

create table if not exists public.circles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 60),
  kind text not null default 'circle' check (kind in ('partner', 'circle')),
  invite_code text not null unique,
  created_by uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.circle_members (
  circle_id uuid not null references public.circles (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  display_name text not null check (char_length(display_name) between 1 and 40),
  joined_at timestamptz not null default now(),
  primary key (circle_id, user_id)
);

create table if not exists public.circle_updates (
  id uuid primary key default gen_random_uuid(),
  circle_id uuid not null references public.circles (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  week date not null,
  body jsonb not null check (pg_column_size(body) < 8192),
  created_at timestamptz not null default now(),
  unique (circle_id, user_id, week)
);

create index if not exists circle_members_user on public.circle_members (user_id);
create index if not exists circle_updates_circle_week on public.circle_updates (circle_id, week);

-- Membership check that doesn't recurse through circle_members' own policy.
create or replace function public.is_circle_member(c uuid)
returns boolean
language sql
security definer
set search_path = public
stable
as $$
  select exists (
    select 1 from public.circle_members
    where circle_id = c and user_id = auth.uid()
  );
$$;

alter table public.circles enable row level security;
alter table public.circle_members enable row level security;
alter table public.circle_updates enable row level security;

-- Circles: members see theirs. Creating, joining and leaving go through the
-- functions below, so the invite code is never searchable.
drop policy if exists circles_select on public.circles;
create policy circles_select on public.circles
  for select using (public.is_circle_member(id));

drop policy if exists members_select on public.circle_members;
create policy members_select on public.circle_members
  for select using (public.is_circle_member(circle_id));

-- Leaving: delete your own membership.
drop policy if exists members_leave on public.circle_members;
create policy members_leave on public.circle_members
  for delete using (user_id = auth.uid());

drop policy if exists updates_select on public.circle_updates;
create policy updates_select on public.circle_updates
  for select using (public.is_circle_member(circle_id));

drop policy if exists updates_insert on public.circle_updates;
create policy updates_insert on public.circle_updates
  for insert with check (user_id = auth.uid() and public.is_circle_member(circle_id));

drop policy if exists updates_update on public.circle_updates;
create policy updates_update on public.circle_updates
  for update using (user_id = auth.uid()) with check (user_id = auth.uid() and public.is_circle_member(circle_id));

drop policy if exists updates_delete on public.circle_updates;
create policy updates_delete on public.circle_updates
  for delete using (user_id = auth.uid());

-- Create a circle and join it; returns the circle's row with its code.
create or replace function public.create_circle(p_name text, p_kind text, p_display_name text)
returns public.circles
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.circles;
  code text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  loop
    code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8));
    exit when not exists (select 1 from public.circles where invite_code = code);
  end loop;
  insert into public.circles (name, kind, invite_code, created_by)
    values (trim(p_name), coalesce(p_kind, 'circle'), code, auth.uid())
    returning * into c;
  insert into public.circle_members (circle_id, user_id, display_name)
    values (c.id, auth.uid(), trim(p_display_name));
  return c;
end;
$$;

-- Join with an invite code. A partner circle holds two, a circle eight.
create or replace function public.join_circle(p_code text, p_display_name text)
returns public.circles
language plpgsql
security definer
set search_path = public
as $$
declare
  c public.circles;
  n int;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select * into c from public.circles where invite_code = upper(trim(p_code));
  if c.id is null then raise exception 'no circle with that code'; end if;
  if exists (select 1 from public.circle_members where circle_id = c.id and user_id = auth.uid()) then
    return c;
  end if;
  select count(*) into n from public.circle_members where circle_id = c.id;
  if n >= (case when c.kind = 'partner' then 2 else 8 end) then
    raise exception 'that circle is full';
  end if;
  insert into public.circle_members (circle_id, user_id, display_name)
    values (c.id, auth.uid(), trim(p_display_name));
  return c;
end;
$$;

revoke all on function public.create_circle(text, text, text) from public, anon;
revoke all on function public.join_circle(text, text) from public, anon;
grant execute on function public.create_circle(text, text, text) to authenticated;
grant execute on function public.join_circle(text, text) to authenticated;
grant execute on function public.is_circle_member(uuid) to authenticated;

-- The last one out takes the circle and its updates with them.
create or replace function public.drop_empty_circle()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  delete from public.circles c
  where c.id = old.circle_id
    and not exists (select 1 from public.circle_members m where m.circle_id = old.circle_id);
  -- Their updates leave with them.
  delete from public.circle_updates u where u.circle_id = old.circle_id and u.user_id = old.user_id;
  return old;
end;
$$;

drop trigger if exists circle_member_left on public.circle_members;
create trigger circle_member_left after delete on public.circle_members
  for each row execute function public.drop_empty_circle();
