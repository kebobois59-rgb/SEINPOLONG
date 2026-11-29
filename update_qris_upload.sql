-- SEINPEDIA: dukungan upload gambar QRIS dari panel admin.
-- Jalankan sekali di Supabase SQL Editor pada project yang dipakai website.
alter table public.payment_methods
  add column if not exists image_url text,
  add column if not exists image_path text;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('site-media','site-media',true,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=5242880,
  allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists "admin payment image upload" on storage.objects;
drop policy if exists "admin payment image update" on storage.objects;
drop policy if exists "admin payment image delete" on storage.objects;

create policy "admin payment image upload" on storage.objects
for insert to authenticated with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='payment-methods'
  and (storage.foldername(name))[2]=auth.uid()::text and public.is_admin()
);
create policy "admin payment image update" on storage.objects
for update to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='payment-methods'
  and (storage.foldername(name))[2]=auth.uid()::text and public.is_admin()
) with check (
  bucket_id='site-media' and (storage.foldername(name))[1]='payment-methods'
  and (storage.foldername(name))[2]=auth.uid()::text and public.is_admin()
);
create policy "admin payment image delete" on storage.objects
for delete to authenticated using (
  bucket_id='site-media' and (storage.foldername(name))[1]='payment-methods'
  and (storage.foldername(name))[2]=auth.uid()::text and public.is_admin()
);
