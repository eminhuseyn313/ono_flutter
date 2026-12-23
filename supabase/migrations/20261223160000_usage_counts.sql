-- Opt-in usage counts (Me → Settings → Share usage counts; off by default).
-- One row per random id and week: how many days ONO was opened, how many
-- days the list was held, and how many weeks since the person started.
-- No name, no email, no user id, no text, no health data. The random id
-- changes when the person resets it.
--
-- Clients can only insert (anyone, signed in or not); nobody can read,
-- change or delete rows through the API. Reading is for the project owner
-- in the dashboard.

create table if not exists public.usage_counts (
  anon_id     text        not null check (char_length(anon_id) between 16 and 64),
  week        date        not null,
  days_opened smallint    not null check (days_opened between 0 and 7),
  days_held   smallint    not null check (days_held between 0 and 7),
  weeks_in    smallint    not null check (weeks_in between 0 and 1000),
  created_at  timestamptz not null default now(),
  primary key (anon_id, week)
);

alter table public.usage_counts enable row level security;

revoke all on public.usage_counts from anon, authenticated;
grant insert on public.usage_counts to anon, authenticated;

drop policy if exists "usage counts: insert only" on public.usage_counts;
create policy "usage counts: insert only"
  on public.usage_counts for insert
  to anon, authenticated
  with check (week <= current_date and week > current_date - 60);
