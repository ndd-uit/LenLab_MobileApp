-- Apply once after schema.sql and seed.sql. Existing carts and orders are retained.
BEGIN;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS inventory_reserved boolean NOT NULL DEFAULT false;
CREATE UNIQUE INDEX IF NOT EXISTS product_variants_product_name_unique ON public.product_variants(product_id, name);
INSERT INTO public.product_variants (product_id, name, sku, price, stock)
SELECT id, 'Tiêu chuẩn', 'DEMO-' || id::text, price, 20 FROM public.products
WHERE id IN ('20000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002')
ON CONFLICT (product_id, name) DO NOTHING;

CREATE OR REPLACE FUNCTION public.checkout_order(p_user uuid, p_code text, p_name text, p_phone text, p_address text, p_method text, p_voucher text, p_note text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE c record; v public.vouchers%ROWTYPE; o public.orders%ROWTYPE; subtotal numeric := 0; discount numeric := 0; shipping numeric := 30000; n integer := 0; stock_count integer; variant_price numeric; cart_ids uuid[];
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended(p_user::text, 0));
  SELECT array_agg(id) INTO cart_ids FROM (
    SELECT id FROM public.cart_items WHERE user_id=p_user ORDER BY id FOR UPDATE
  ) locked_cart;
  IF p_method NOT IN ('cod', 'bankTransfer', 'vnpay') THEN RAISE EXCEPTION 'invalid payment method' USING ERRCODE='P0001'; END IF;
  FOR c IN SELECT ci.product_id, ci.variant_id, sum(ci.quantity)::integer AS quantity
    FROM public.cart_items ci WHERE ci.user_id=p_user AND ci.id=ANY(cart_ids) GROUP BY ci.product_id, ci.variant_id ORDER BY ci.product_id, ci.variant_id
  LOOP
    IF c.quantity <= 0 THEN RAISE EXCEPTION 'invalid quantity' USING ERRCODE='P0001'; END IF;
    SELECT pv.stock, pv.price INTO stock_count, variant_price FROM public.product_variants pv
      JOIN public.products p ON p.id=pv.product_id AND p.status='active'
      WHERE pv.product_id=c.product_id AND pv.name=c.variant_id FOR UPDATE OF pv;
    IF NOT FOUND OR stock_count < c.quantity THEN RAISE EXCEPTION 'Sản phẩm hoặc biến thể không đủ tồn kho' USING ERRCODE='P0001'; END IF;
    subtotal := subtotal + variant_price*c.quantity; n := n + 1;
  END LOOP;
  IF n=0 THEN RAISE EXCEPTION 'Giỏ hàng đang trống' USING ERRCODE='P0001'; END IF;
  IF nullif(trim(p_voucher),'') IS NOT NULL THEN
    SELECT * INTO v FROM public.vouchers WHERE upper(code)=upper(trim(p_voucher)) FOR UPDATE;
    IF NOT FOUND OR v.status <> 'active' OR now() < v.start_date OR now() > v.end_date OR v.used_count >= v.usage_limit OR subtotal < coalesce(v.min_order_amount,0) OR v.discount_value < 0 OR v.discount_type NOT IN ('fixed','percent') THEN
      RAISE EXCEPTION 'Mã giảm giá không hợp lệ hoặc không đủ điều kiện' USING ERRCODE='P0001';
    END IF;
    discount := CASE WHEN v.discount_type='percent' THEN round(subtotal*v.discount_value/100, 2) ELSE v.discount_value END;
    discount := least(subtotal, discount, coalesce(v.max_discount, discount));
    UPDATE public.vouchers SET used_count=used_count+1 WHERE id=v.id;
  END IF;
  INSERT INTO public.orders(user_id,order_code,recipient_name,phone,address,payment_method,shipping_fee,discount,subtotal,total_amount,status,payment_status,note,voucher_code,inventory_reserved)
  VALUES(p_user,p_code,p_name,p_phone,p_address,p_method,shipping,discount,subtotal,subtotal+shipping-discount,'pending',CASE WHEN p_method='cod' THEN 'cod' ELSE 'pending' END,coalesce(p_note,''),v.code,true)
  RETURNING * INTO o;
  FOR c IN SELECT ci.product_id, ci.variant_id, sum(ci.quantity)::integer AS quantity
    FROM public.cart_items ci WHERE ci.user_id=p_user AND ci.id=ANY(cart_ids) GROUP BY ci.product_id, ci.variant_id ORDER BY ci.product_id,ci.variant_id
  LOOP
    UPDATE public.product_variants SET stock=stock-c.quantity WHERE product_id=c.product_id AND name=c.variant_id RETURNING price INTO variant_price;
    INSERT INTO public.order_items(order_id,product_id,variant,quantity,unit_price) VALUES(o.id,c.product_id,c.variant_id,c.quantity,variant_price);
  END LOOP;
  DELETE FROM public.cart_items WHERE user_id=p_user AND id=ANY(cart_ids);
  RETURN to_jsonb(o);
END $$;
REVOKE ALL ON FUNCTION public.checkout_order(uuid,text,text,text,text,text,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.checkout_order(uuid,text,text,text,text,text,text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.cancel_order(p_user uuid, p_order uuid, p_reason text)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE o public.orders%ROWTYPE; i record;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order AND user_id=p_user FOR UPDATE;
  IF NOT FOUND OR o.status <> 'pending' OR o.payment_status NOT IN ('pending','cod','failed') THEN
    RAISE EXCEPTION 'Không thể hủy đơn hàng này' USING ERRCODE='P0001';
  END IF;
  IF o.inventory_reserved THEN
    FOR i IN SELECT product_id, variant, sum(quantity)::integer AS quantity FROM public.order_items WHERE order_id=o.id GROUP BY product_id,variant ORDER BY product_id,variant LOOP
      UPDATE public.product_variants SET stock=stock+i.quantity WHERE product_id=i.product_id AND name=i.variant;
      IF NOT FOUND THEN RAISE EXCEPTION 'Không thể hoàn tồn kho' USING ERRCODE='P0001'; END IF;
    END LOOP;
    IF o.voucher_code IS NOT NULL THEN UPDATE public.vouchers SET used_count=greatest(0,used_count-1) WHERE code=o.voucher_code; END IF;
  END IF;
  UPDATE public.orders SET status='cancelled', inventory_reserved=false, cancel_reason=p_reason, updated_at=now() WHERE id=o.id RETURNING * INTO o;
  RETURN to_jsonb(o);
END $$;
REVOKE ALL ON FUNCTION public.cancel_order(uuid,uuid,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_order(uuid,uuid,text) TO service_role;
COMMIT;
