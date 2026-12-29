-- Where the game looks for a new version. Safe to run again.
begin;
create table if not exists public.app_release (
  platform text primary key check (platform in ('ios','android')),
  latest_version text not null check (latest_version ~ '^\d+\.\d+\.\d+$'),
  min_version text not null check (min_version ~ '^\d+\.\d+\.\d+$'),
  description text not null,
  download_url text not null check (download_url like 'https://%'),
  release_date date not null default current_date
);
insert into public.app_release (platform, latest_version, min_version, description, download_url) values
  ('android', '1.1.0', '1.0.0', 'PHANTOM AR', 'https://github.com/saudalkwladh5-lab/efwefwekfn32jifwj193/releases/latest/download/phantom-ar.apk'),
  ('ios', '1.1.0', '1.0.0', 'PHANTOM AR', 'https://github.com/saudalkwladh5-lab/efwefwekfn32jifwj193/releases/latest/download/phantom-ar.ipa')
on conflict (platform) do update set download_url = excluded.download_url;
alter table public.app_release enable row level security;
revoke all on public.app_release from public, anon, authenticated;
grant select on public.app_release to anon, authenticated;
drop policy if exists read_release on public.app_release;
create policy read_release on public.app_release for select to anon, authenticated using (true);
commit;
