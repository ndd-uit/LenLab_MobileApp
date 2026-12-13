-- Direct purchase is a single transaction. No cart row is read, inserted or deleted.
begin;
-- Separate signature keeps previous APK requests compatible.
create or replace function public.checkout_direct_order(
 p_user uuid,p_code text,p_name text,p_phone text,p_address text,p_method text,
 p_note text,p_variant uuid,p_quantity integer,p_price numeric,p_voucher text,p_expected_discount numeric
) returns jsonb language plpgsql security invoker set search_path='' as $$
declare
 v public.product_variants%rowtype;
 o public.orders%rowtype;
 coupon public.vouchers%rowtype;
 discount numeric := 0;
 amount numeric;
 shipping constant numeric := 30000;
begin
 if p_user is null or nullif(trim(p_code),'') is null or p_quantity is null or p_quantity < 1
    or p_method is null or p_method not in ('cod','bankTransfer') then
   raise exception 'Thông tin đặt hàng không hợp lệ';
 end if;
 perform pg_advisory_xact_lock(hashtextextended(p_user::text,0));
 select * into o from public.orders where user_id=p_user and order_code=p_code;
 if found then return to_jsonb(o); end if;
 select pv.* into v from public.product_variants pv
 join public.products p on p.id=pv.product_id
 where pv.id=p_variant and pv.is_sellable and p.status='active'
 and coalesce(p.type,'physical')='physical' for update of pv for share of p;
 if not found or v.stock < p_quantity then raise exception 'Phân loại không còn bán hoặc không đủ tồn kho'; end if;
 if v.price is distinct from p_price or v.price is null then raise exception 'Giá đã thay đổi. Vui lòng xem lại sản phẩm.'; end if;
 amount := v.price*p_quantity;
  IF nullif(trim(p_voucher),'') IS NOT NULL THEN
    SELECT * INTO coupon FROM public.vouchers WHERE upper(code)=upper(trim(p_voucher)) FOR UPDATE;
    IF NOT FOUND OR coupon.status IS DISTINCT FROM 'active' OR coupon.publication IS DISTINCT FROM 'public' OR now() < coupon.start_date OR now() > coupon.end_date OR coupon.used_count >= coupon.usage_limit OR amount < coalesce(coupon.min_order_amount,0) OR coupon.max_discount < 0 OR coupon.discount_value < 0 OR coupon.discount_type NOT IN ('fixed','percent') THEN
      RAISE EXCEPTION 'Mã giảm giá không hợp lệ hoặc không đủ điều kiện' USING ERRCODE='P0001';
    END IF;
    discount := CASE WHEN coupon.discount_type='percent' THEN amount*coupon.discount_value/100 ELSE coupon.discount_value END;
    discount := round(least(amount, discount, coalesce(coupon.max_discount, discount)));

  END IF;
  IF discount IS DISTINCT FROM p_expected_discount THEN RAISE EXCEPTION 'Ưu đãi đã thay đổi, vui lòng kiểm tra lại' USING ERRCODE='P0001'; END IF;
  IF coupon.id IS NOT NULL THEN UPDATE public.vouchers SET used_count=used_count+1 WHERE id=coupon.id; END IF;
 insert into public.orders(user_id,order_code,recipient_name,phone,address,payment_method,shipping_fee,discount,subtotal,total_amount,status,payment_status,note,voucher_code,inventory_reserved)
 values(p_user,p_code,p_name,p_phone,p_address,p_method,shipping,discount,amount,amount+shipping-discount,'pending',case when p_method='cod' then 'cod' else 'pending' end,coalesce(p_note,''),coupon.code,true)
 returning * into o;
 update public.product_variants set stock=stock-p_quantity where id=v.id;
 insert into public.order_items(order_id,product_id,product_variant_id,variant,quantity,unit_price)
 values(o.id,v.product_id,v.id,v.name,p_quantity,v.price);
 return to_jsonb(o);
end $$;
revoke execute on function public.checkout_direct_order(uuid,text,text,text,text,text,text,uuid,integer,numeric,text,numeric) from public,anon,authenticated;
grant execute on function public.checkout_direct_order(uuid,text,text,text,text,text,text,uuid,integer,numeric,text,numeric) to service_role;
notify pgrst, 'reload schema';
commit;
