-- The update control panel. Run once, then edit the rows in Table Editor > app_release.
begin;
create table public.app_release (
  platform text primary key check (platform in ('ios','android')),
  latest_version text not null check (latest_version ~ '^\d+\.\d+\.\d+$'),
  min_version text not null check (min_version ~ '^\d+\.\d+\.\d+$'),  -- older than this = forced
  description text not null,
  download_url text not null check (download_url like 'https://%'),
  release_date date not null default current_date
);
insert into public.app_release (platform, latest_version, min_version, description, download_url) values
  ('ios', '1.1.0', '1.0.0', 'تسجيل الدخول وعجلة الحظ', 'https://github.com/saudalkwladh5-lab/laser_tag/releases/latest');
alter table public.app_release enable row level security;
revoke all on public.app_release from public, anon, authenticated;
grant select on public.app_release to anon, authenticated;  -- players read, only the owner writes
create policy read_release on public.app_release for select to anon, authenticated using (true);
commit;
