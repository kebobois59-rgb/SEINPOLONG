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
