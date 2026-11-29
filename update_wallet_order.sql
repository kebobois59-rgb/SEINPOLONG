-- Jalankan di Supabase SQL Editor jika hanya memperbarui fungsi pemesanan.
-- Fungsi ini memakai saldo dompet user yang sedang login dan mengunci baris dompet.
create or replace function public.place_order(
  p_product_id uuid, p_target text, p_quantity integer
) returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  p public.products%rowtype;
  w public.wallets%rowtype;
  total_numeric numeric;
  t bigint;
  oid uuid;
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
revoke all on function public.place_order(uuid,text,integer) from public, anon;
grant execute on function public.place_order(uuid,text,integer) to authenticated;
