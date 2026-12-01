CREATE OR REPLACE FUNCTION public.checkout_selected_order(p_user uuid, p_code text, p_name text, p_phone text, p_address text, p_method text, p_voucher text, p_note text, p_items jsonb, p_expected_discount numeric)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE c record; v public.vouchers%ROWTYPE; o public.orders%ROWTYPE; subtotal numeric := 0; discount numeric := 0; shipping numeric := 30000; n integer := 0; stock_count integer; variant_price numeric; cart_ids uuid[];
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended(p_user::text, 0));
  SELECT * INTO o FROM public.orders WHERE user_id=p_user AND order_code=p_code;
  IF FOUND THEN RETURN to_jsonb(o); END IF;
  IF jsonb_typeof(p_items) IS DISTINCT FROM 'array' OR jsonb_array_length(p_items) = 0 THEN RAISE EXCEPTION 'Chưa chọn sản phẩm' USING ERRCODE='P0001'; END IF;
  SELECT array_agg(id) INTO cart_ids FROM (
    SELECT id FROM public.cart_items WHERE user_id=p_user AND id IN (SELECT (item->>'id')::uuid FROM jsonb_array_elements(p_items) item) ORDER BY id FOR UPDATE
  ) locked_cart;
  IF jsonb_typeof(p_items) <> 'array' OR jsonb_array_length(p_items) = 0 OR cardinality(cart_ids) IS DISTINCT FROM jsonb_array_length(p_items) THEN RAISE EXCEPTION 'Giỏ hàng đã thay đổi, vui lòng tải lại' USING ERRCODE='P0001'; END IF;
  IF EXISTS (SELECT 1 FROM jsonb_array_elements(p_items) item LEFT JOIN public.cart_items ci ON ci.id=(item->>'id')::uuid AND ci.user_id=p_user LEFT JOIN public.product_variants pv ON pv.product_id=ci.product_id AND pv.name=ci.variant_id WHERE ci.id IS NULL OR ci.quantity IS DISTINCT FROM (item->>'quantity')::int OR pv.price IS DISTINCT FROM (item->>'unitPrice')::numeric) THEN RAISE EXCEPTION 'Giá hoặc giỏ hàng đã thay đổi, vui lòng tải lại' USING ERRCODE='P0001'; END IF;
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

  END IF;
  IF discount IS DISTINCT FROM p_expected_discount THEN RAISE EXCEPTION 'Ưu đãi đã thay đổi, vui lòng kiểm tra lại' USING ERRCODE='P0001'; END IF;
  IF v.id IS NOT NULL THEN UPDATE public.vouchers SET used_count=used_count+1 WHERE id=v.id; END IF;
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
REVOKE ALL ON FUNCTION public.checkout_selected_order(uuid,text,text,text,text,text,text,text,jsonb,numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.checkout_selected_order(uuid,text,text,text,text,text,text,text,jsonb,numeric) TO service_role;



