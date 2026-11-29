-- SEINPEDIA: skema database dan keamanan (aman dijalankan ulang).
-- Jalankan seluruh file ini di Supabase SQL Editor pada PROJECT AKTIF.
create extension if not exists pgcrypto;

create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text unique not null check (username ~ '^[a-z0-9_]{3,24}$'),
  display_name text not null default '',
  role text not null default 'user' check (role in ('user','admin')),
  created_at timestamptz not null default now()
);
create table if not exists public.wallets (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  balance bigint not null default 0 check (balance >= 0),
  updated_at timestamptz not null default now()
);
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  platform text not null check (platform in ('TikTok','Instagram','WhatsApp')),
  name text not null,
  description text not null default '',
  price bigint not null check (price > 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists public.deposits (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  amount bigint not null check (amount >= 10000),
  payment_method text not null,
  proof_path text not null,
  status text not null default 'pending' check (status in ('pending','approved','rejected')),
  admin_note text not null default '',
  reviewed_by uuid references public.profiles(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id),
  product_id uuid references public.products(id) on delete set null,
  product_name text not null,
  unit_price bigint not null check (unit_price > 0),
  quantity integer not null check (quantity > 0),
  total bigint not null check (total > 0),
  target text not null,
  status text not null default 'pending' check (status in ('pending','processing','completed','failed')),
  created_at timestamptz not null default now()
);
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  title text not null,
  body text not null,
  created_at timestamptz not null default now()
);
create table if not exists public.support_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  sender_id uuid not null references public.profiles(id),
  message text not null check (length(trim(message)) between 1 and 2000),
  created_at timestamptz not null default now()
);
create table if not exists public.payment_methods (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  owner text not null default '',
  detail text not null,
  note text not null default '',
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Kolom dan tabel program undang teman (referral).
alter table public.profiles add column if not exists referral_code text;
update public.profiles
set referral_code = upper(substr(replace(id::text,'-',''),1,10))
where referral_code is null or referral_code = '';
create unique index if not exists profiles_referral_code_uidx on public.profiles(referral_code);
alter table public.profiles alter column referral_code set not null;

create table if not exists public.referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  referred_user_id uuid not null unique references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  constraint referrals_not_self check (referrer_id <> referred_user_id)
);
alter table public.referrals enable row level security;

-- Catatan bonus referral: satu bonus pendaftaran per teman dan satu bonus
-- deposit untuk setiap deposit yang disetujui admin (bukan saat masih pending).
create table if not exists public.referral_rewards (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  referred_user_id uuid not null references public.profiles(id) on delete cascade,
  reward_type text not null check (reward_type in ('signup','deposit')),
  amount bigint not null check (amount > 0),
  deposit_id uuid references public.deposits(id) on delete set null,
  created_at timestamptz not null default now(),
  constraint referral_reward_deposit_required check
    ((reward_type = 'signup' and deposit_id is null) or
     (reward_type = 'deposit' and deposit_id is not null))
);
create unique index if not exists referral_signup_reward_once
  on public.referral_rewards(referred_user_id) where reward_type = 'signup';
create unique index if not exists referral_deposit_reward_once
  on public.referral_rewards(deposit_id) where reward_type = 'deposit';
alter table public.referral_rewards enable row level security;

-- Buat profil dan dompet otomatis saat user Auth terdaftar.
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public
as $$
declare u text; referrer uuid; new_code text; new_referral_id uuid; reward_id uuid;
begin
  u := lower(coalesce(new.raw_user_meta_data->>'username',''));
  if u !~ '^[a-z0-9_]{3,24}$' then
    u := 'user_' || substr(replace(new.id::text,'-',''),1,12);
  end if;
  new_code := upper(substr(replace(new.id::text,'-',''),1,10));
  select id into referrer from public.profiles
    where referral_code = upper(coalesce(new.raw_user_meta_data->>'referral_code',''))
      and id <> new.id limit 1;
  insert into public.profiles(id,username,display_name,referral_code)
  values(new.id,u,coalesce(new.raw_user_meta_data->>'display_name',''),new_code)
  on conflict(id) do nothing;
  insert into public.wallets(user_id) values(new.id) on conflict(user_id) do nothing;
  if referrer is not null then
    insert into public.referrals(referrer_id,referred_user_id)
    values(referrer,new.id)
    on conflict(referred_user_id) do nothing
    returning id into new_referral_id;
    if new_referral_id is not null then
      insert into public.referral_rewards(referrer_id,referred_user_id,reward_type,amount)
      values(referrer,new.id,'signup',500)
      on conflict do nothing returning id into reward_id;
      if reward_id is not null then
        update public.wallets set balance = balance + 500, updated_at = now()
        where user_id = referrer;
        insert into public.notifications(user_id,title,body)
        values(referrer,'Bonus undang teman','Bonus Rp500 diterima: teman berhasil mendaftar melalui link undanganmu.');
      end if;
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public
as $$ select exists(select 1 from public.profiles where id = auth.uid() and role = 'admin') $$;

drop policy if exists "users read own referrals" on public.referrals;
drop policy if exists "users read own referral rewards" on public.referral_rewards;
create policy "users read own referrals" on public.referrals
for select to authenticated using (referrer_id = auth.uid() or public.is_admin());
grant select on public.referrals, public.referral_rewards to authenticated;
create policy "users read own referral rewards" on public.referral_rewards
for select to authenticated using (referrer_id = auth.uid() or public.is_admin());

-- Pemesanan + pemotongan saldo dilakukan atomik di database.
create or replace function public.place_order(
  p_product_id uuid, p_target text, p_quantity integer
) returns jsonb language plpgsql security definer set search_path = public
as $$
declare p public.products%rowtype; w public.wallets%rowtype;
        total_numeric numeric; t bigint; oid uuid;
begin
  if auth.uid() is null then raise exception 'Login diperlukan'; end if;
  if p_quantity is null or p_quantity < 1 or p_quantity > 1000000
     or length(trim(coalesce(p_target,''))) < 3 then
    raise exception 'Target atau jumlah tidak valid';
  end if;
  select * into p from public.products
  where id = p_product_id and is_active = true;
  if not found then raise exception 'Produk tidak tersedia'; end if;

  total_numeric := p.price::numeric * p_quantity::numeric;
  if total_numeric <= 0 or total_numeric > 9223372036854775807 then
    raise exception 'Total pesanan tidak valid';
  end if;
  t := total_numeric::bigint;

  select * into w from public.wallets where user_id = auth.uid() for update;
  if not found or w.balance < t then
    raise exception 'Saldo tidak cukup, mohon isi ulang.';
  end if;

  update public.wallets set balance = balance - t, updated_at = now()
  where user_id = auth.uid();
  insert into public.orders(user_id,product_id,product_name,unit_price,quantity,total,target)
  values(auth.uid(),p.id,p.name,p.price,p_quantity,t,trim(p_target))
  returning id into oid;
  insert into public.notifications(user_id,title,body)
  values(auth.uid(),'Pesanan dibuat','Pesanan '||p.name||' dibuat. Saldo dipotong Rp'||t);
  return jsonb_build_object('order_id',oid,'total',t,'balance_after',w.balance-t);
end;
$$;

create or replace function public.review_deposit(
  p_deposit_id uuid, p_approve boolean, p_note text default ''
) returns void language plpgsql security definer set search_path = public
as $$
declare d public.deposits%rowtype; referral_owner uuid; reward_id uuid;
begin
  if auth.uid() is null or not public.is_admin() then
    raise exception 'Akses admin diperlukan';
  end if;
  select * into d from public.deposits where id = p_deposit_id for update;
  if not found or d.status <> 'pending' then
    raise exception 'Deposit tidak ditemukan atau sudah diproses';
  end if;
  update public.deposits
  set status = case when p_approve then 'approved' else 'rejected' end,
      admin_note = coalesce(p_note,''), reviewed_by = auth.uid(), reviewed_at = now()
  where id = d.id;
  if p_approve then
    update public.wallets set balance = balance + d.amount, updated_at = now()
    where user_id = d.user_id;
    if not found then raise exception 'Dompet pengguna tidak ditemukan'; end if;

    -- Bonus Rp1.000 diberikan kepada pengundang setiap deposit teman disetujui.
    -- Unique index pada deposit_id mencegah bonus ganda untuk deposit yang sama.
    select referrer_id into referral_owner from public.referrals
      where referred_user_id = d.user_id;
    if referral_owner is not null then
      insert into public.referral_rewards(referrer_id,referred_user_id,reward_type,amount,deposit_id)
      values(referral_owner,d.user_id,'deposit',1000,d.id)
      on conflict do nothing returning id into reward_id;
      if reward_id is not null then
        update public.wallets set balance = balance + 1000, updated_at = now()
        where user_id = referral_owner;
        insert into public.notifications(user_id,title,body)
        values(referral_owner,'Bonus deposit teman','Bonus Rp1.000 diterima karena teman undanganmu berhasil deposit.');
      end if;
    end if;
  end if;
  insert into public.notifications(user_id,title,body)
  values(d.user_id,
    case when p_approve then 'Deposit disetujui' else 'Deposit ditolak' end,
    case when p_approve then 'Saldo bertambah Rp'||d.amount
         else 'Deposit ditolak. '||coalesce(p_note,'') end);
end;
$$;

create or replace function public.admin_update_order_status(
  p_order_id uuid, p_status text
) returns void language plpgsql security definer set search_path = public
as $$
declare o public.orders%rowtype;
begin
  if auth.uid() is null or not public.is_admin() then
    raise exception 'Akses admin diperlukan';
  end if;
  if p_status not in ('processing','completed','failed') then
    raise exception 'Status salah';
  end if;
  select * into o from public.orders where id = p_order_id for update;
  if not found then raise exception 'Pesanan tidak ditemukan'; end if;
  update public.orders set status = p_status where id = o.id;
  insert into public.notifications(user_id,title,body)
  values(o.user_id,'Status pesanan diperbarui',
    'Pesanan '||o.product_name||' sekarang: '||p_status);
end;
$$;

-- Aktifkan RLS.
alter table public.profiles enable row level security;
alter table public.wallets enable row level security;
alter table public.products enable row level security;
alter table public.deposits enable row level security;
alter table public.orders enable row level security;
alter table public.notifications enable row level security;
alter table public.support_messages enable row level security;
alter table public.payment_methods enable row level security;
alter table public.referral_rewards enable row level security;

-- Hapus policy dengan nama yang digunakan versi sebelumnya agar skrip idempotent.
drop policy if exists "profile self or admin read" on public.profiles;
drop policy if exists "profile self update display" on public.profiles;
drop policy if exists "wallet self or admin read" on public.wallets;
drop policy if exists "products visible" on public.products;
drop policy if exists "products public catalog" on public.products;
drop policy if exists "admin product control" on public.products;
drop policy if exists "deposits self/admin read" on public.deposits;
drop policy if exists "user deposit request" on public.deposits;
drop policy if exists "orders self/admin read" on public.orders;
drop policy if exists "notifications self read" on public.notifications;
drop policy if exists "chat self/admin read" on public.support_messages;
drop policy if exists "chat insert by participant" on public.support_messages;
drop policy if exists "payment methods visible" on public.payment_methods;
drop policy if exists "admin payment method control" on public.payment_methods;

create policy "profile self or admin read" on public.profiles
for select to authenticated using (id = auth.uid() or public.is_admin());
-- Hak update hanya diberikan untuk display_name; role dan username tidak bisa diubah dari frontend.
create policy "profile self update display" on public.profiles
for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy "wallet self or admin read" on public.wallets
for select to authenticated using (user_id = auth.uid() or public.is_admin());

create policy "products public catalog" on public.products
for select to anon, authenticated using (is_active or public.is_admin());
create policy "admin product control" on public.products
for all to authenticated using (public.is_admin()) with check (public.is_admin());

create policy "deposits self/admin read" on public.deposits
for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "user deposit request" on public.deposits
for insert to authenticated
with check (user_id = auth.uid() and status = 'pending' and reviewed_by is null);

create policy "orders self/admin read" on public.orders
for select to authenticated using (user_id = auth.uid() or public.is_admin());

create policy "notifications self read" on public.notifications
for select to authenticated using (user_id = auth.uid() or public.is_admin());

create policy "chat self/admin read" on public.support_messages
for select to authenticated using (user_id = auth.uid() or public.is_admin());
create policy "chat insert by participant" on public.support_messages
for insert to authenticated
with check (sender_id = auth.uid() and
  ((user_id = auth.uid() and not public.is_admin()) or public.is_admin()));

create policy "payment methods visible" on public.payment_methods
for select to authenticated using (is_active or public.is_admin());
create policy "admin payment method control" on public.payment_methods
for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- Hak minimum yang diperlukan oleh aplikasi.
grant usage on schema public to anon, authenticated;
grant select on public.products to anon, authenticated;
grant select on public.profiles, public.wallets, public.deposits, public.orders,
  public.notifications, public.support_messages, public.referral_rewards to authenticated;
grant insert on public.deposits, public.support_messages to authenticated;
grant update(display_name) on public.profiles to authenticated;
grant select on public.payment_methods to authenticated;
grant insert, update, delete on public.payment_methods to authenticated;
grant insert, update, delete on public.products to authenticated;

revoke all on function public.place_order(uuid,text,integer) from public, anon;
revoke all on function public.review_deposit(uuid,boolean,text) from public, anon;
revoke all on function public.admin_update_order_status(uuid,text) from public, anon;
grant execute on function public.place_order(uuid,text,integer) to authenticated;
grant execute on function public.review_deposit(uuid,boolean,text) to authenticated;
grant execute on function public.admin_update_order_status(uuid,text) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- Bucket bukti deposit bersifat PRIVATE.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('deposit-proofs','deposit-proofs',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public = false, file_size_limit = 5242880,
  allowed_mime_types = array['image/jpeg','image/png','image/webp'];

drop policy if exists "deposit proof upload own" on storage.objects;
drop policy if exists "deposit proof read own/admin" on storage.objects;
create policy "deposit proof upload own" on storage.objects
for insert to authenticated
with check (bucket_id = 'deposit-proofs' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "deposit proof read own/admin" on storage.objects
for select to authenticated
using (bucket_id = 'deposit-proofs' and
  ((storage.foldername(name))[1] = auth.uid()::text or public.is_admin()));

-- Data contoh hanya dimasukkan jika belum ada.
insert into public.products(platform,name,description,price)
select v.platform,v.name,v.description,v.price
from (values
 ('TikTok','TikTok Like','Layanan like TikTok',1000::bigint),
 ('TikTok','TikTok Followers','Layanan followers TikTok',5000::bigint),
 ('TikTok','TikTok Views','Layanan views TikTok',1000::bigint),
 ('Instagram','Instagram Like','Layanan like Instagram',1000::bigint),
 ('Instagram','Instagram Followers','Layanan followers Instagram',5000::bigint),
 ('Instagram','Instagram Views','Layanan views Instagram',1000::bigint),
 ('WhatsApp','Pengikut Saluran WhatsApp','Pengikut saluran',5000::bigint),
 ('WhatsApp','Reaction Saluran','Reaction saluran',1000::bigint)
) as v(platform,name,description,price)
where not exists (
  select 1 from public.products p where p.platform=v.platform and p.name=v.name
);

-- Setelah membuat akun admin, jalankan sekali dan ganti email:
-- update public.profiles set role='admin'
-- where id=(select id from auth.users where email='EMAIL_ADMIN_KAMU');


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


-- Statistik publik SEINPEDIA
-- Jalankan sekali di Supabase SQL Editor agar angka statistik di halaman utama
-- mengambil jumlah pengguna, pesanan, dan layanan aktif langsung dari database.
create or replace function public.get_public_site_stats()
returns table (
  total_users bigint,
  total_orders bigint,
  total_services bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select
    (select count(*) from public.profiles),
    (select count(*) from public.orders),
    (select count(*) from public.products where is_active = true);
$$;

revoke all on function public.get_public_site_stats() from public;
grant execute on function public.get_public_site_stats() to anon, authenticated;
