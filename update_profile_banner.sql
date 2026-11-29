
-- SEINPEDIA UI UPDATE: foto profil dan banner layanan (aman dijalankan ulang)
alter table public.profiles add column if not exists avatar_url text;

create table if not exists public.site_banners (
  id uuid primary key default gen_random_uuid(),
  title text not null default '',
  image_url text not null,
  image_path text not null,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
alter table public.site_banners enable row level security;
drop policy if exists "site banners public read" on public.site_banners;
drop policy if exists "site banners admin manage" on public.site_banners;
create policy "site banners public read" on public.site_banners
for select to anon, authenticated using (is_active or public.is_admin());
create policy "site banners admin manage" on public.site_banners
for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select on public.site_banners to anon, authenticated;
grant insert, update, delete on public.site_banners to authenticated;
grant update(display_name, avatar_url) on public.profiles to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('site-media','site-media',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=5242880,
  allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "site media public read" on storage.objects;
drop policy if exists "user avatar upload own" on storage.objects;
drop policy if exists "user avatar update own" on storage.objects;
drop policy if exists "user avatar delete own" on storage.objects;
drop policy if exists "admin banner upload" on storage.objects;
drop policy if exists "admin banner update" on storage.objects;
drop policy if exists "admin banner delete" on storage.objects;
create policy "site media public read" on storage.objects
for select to anon, authenticated using (bucket_id='site-media');
create policy "user avatar upload own" on storage.objects
for insert to authenticated with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='avatars'
  and (storage.foldername(name))[2]=auth.uid()::text
);
create policy "user avatar update own" on storage.objects
for update to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='avatars'
  and (storage.foldername(name))[2]=auth.uid()::text
) with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='avatars'
  and (storage.foldername(name))[2]=auth.uid()::text
);
create policy "user avatar delete own" on storage.objects
for delete to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='avatars'
  and (storage.foldername(name))[2]=auth.uid()::text
);
create policy "admin banner upload" on storage.objects
for insert to authenticated with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='banners'
  and public.is_admin()
);
create policy "admin banner update" on storage.objects
for update to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='banners'
  and public.is_admin()
) with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='banners'
  and public.is_admin()
);
create policy "admin banner delete" on storage.objects
for delete to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='banners'
  and public.is_admin()
);
