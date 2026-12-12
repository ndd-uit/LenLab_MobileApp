-- price remains the payable price used by cart, vouchers and orders.
alter table public.product_variants add column if not exists old_price numeric(12,2);
update public.product_variants v set old_price = p.old_price
from public.products p where p.id=v.product_id and v.name='Tiêu chuẩn'
  and v.old_price is null and p.old_price > v.price;
alter table public.product_variants add constraint variant_original_price_above_payable
  check (old_price is null or (old_price > price and old_price <= 9999999999));
alter table public.products add constraint product_original_price_above_payable
  check (old_price is null or (old_price > price and old_price <= 9999999999));
CREATE OR REPLACE FUNCTION public.admin_save_product(p_id uuid, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
DECLARE p public.products%ROWTYPE;
BEGIN
  IF p_id IS NOT NULL THEN
    SELECT * INTO p FROM public.products WHERE id=p_id FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Sản phẩm không tồn tại' USING ERRCODE='P0001'; END IF;
    UPDATE public.products SET
      name=coalesce(p_data->>'name',p.name),category_id=coalesce((p_data->>'category_id')::uuid,p.category_id),
      price=coalesce((p_data->>'price')::numeric,p.price),old_price=CASE WHEN p_data?'old_price' THEN (p_data->>'old_price')::numeric ELSE p.old_price END,
      description=CASE WHEN p_data?'description' THEN p_data->>'description' ELSE p.description END,
      detail=CASE WHEN p_data?'detail' THEN coalesce(p_data->>'detail','') ELSE p.detail END,
      type=coalesce(p_data->>'type',p.type),status=coalesce(p_data->>'status',p.status),updated_at=now()
    WHERE id=p_id RETURNING * INTO p;
  ELSE
    INSERT INTO public.products(name,slug,category_id,price,old_price,description,detail,type,status)
    VALUES(p_data->>'name',gen_random_uuid()::text,(p_data->>'category_id')::uuid,(p_data->>'price')::numeric,(p_data->>'old_price')::numeric,
      p_data->>'description',coalesce(p_data->>'detail',''),coalesce(p_data->>'type','physical'),coalesce(p_data->>'status','active')) RETURNING * INTO p;
    INSERT INTO public.product_variants(product_id,name,sku,price,old_price,stock)
    VALUES(p.id,'Tiêu chuẩn',nullif(btrim(p_data->>'sku'),''),p.price,p.old_price,coalesce((p_data->>'stock')::int,0));
  END IF;
  UPDATE public.product_variants SET price=CASE WHEN p_data?'price' THEN p.price ELSE price END,
    old_price=CASE WHEN p_data?'old_price' THEN p.old_price ELSE old_price END,
    stock=coalesce((p_data->>'stock')::int,stock),sku=coalesce(nullif(btrim(p_data->>'sku'),''),sku)
    WHERE product_id=p.id AND name='Tiêu chuẩn';
  IF p_data?'cover_url' THEN
    DELETE FROM public.product_images WHERE product_id=p.id AND is_primary;
    IF nullif(p_data->>'cover_url','') IS NOT NULL THEN
      INSERT INTO public.product_images(product_id,url,is_primary) VALUES(p.id,p_data->>'cover_url',true);
    END IF;
  END IF;
  RETURN to_jsonb(p);
END $function$;

revoke all on function public.admin_save_product(uuid,jsonb) from public, anon, authenticated;
grant execute on function public.admin_save_product(uuid,jsonb) to service_role;
