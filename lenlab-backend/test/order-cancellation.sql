-- Integration checks. All fixtures roll back, including inventory and audit.
BEGIN;
DO $$
DECLARE u uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); p uuid:=gen_random_uuid();
  o uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); c uuid:=gen_random_uuid();
  result jsonb; rejected boolean; n integer; code text:='CANCEL-TEST-'||left(gen_random_uuid()::text,20);
BEGIN
  INSERT INTO public.users(id,email,full_name,role,status) VALUES
    (u,u::text||'@example.test','Cancellation test','customer','active'),
    (a,a::text||'@example.test','Cancellation admin','admin','active');
  INSERT INTO public.products(id,name,price) VALUES(p,'Cancellation fixture',10000);
  INSERT INTO public.product_variants(product_id,name,sku,price,stock) VALUES(p,'Test',p::text,10000,3);
  INSERT INTO public.orders(id,user_id,order_code,display_code,payment_method,payment_status,subtotal,total_amount,recipient_name,phone,address,inventory_reserved)
    VALUES(o,u,code||'-COD',code||'-COD','cod','cod',20000,20000,'Test','0000000000','Test',true),
          (b,u,code||'-BANK',code||'-BANK','bankTransfer','pending',10000,10000,'Test','0000000000','Test',false),
          (c,u,code||'-PAID',code||'-PAID','bankTransfer','pending',10000,10000,'Test','0000000000','Test',false);
  INSERT INTO public.order_items(order_id,product_id,variant,quantity,unit_price) VALUES(o,p,'Test',2,10000);
  rejected:=false;
  BEGIN PERFORM public.cancel_customer_order(a,o); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'wrong owner accepted'; END IF;
  result:=public.cancel_customer_order(u,o);
  IF result->>'status'<>'cancelled' THEN RAISE EXCEPTION 'COD not cancelled'; END IF;
  SELECT stock INTO n FROM public.product_variants WHERE product_id=p;
  IF n<>5 THEN RAISE EXCEPTION 'stock not restored'; END IF;
  rejected:=false;
  BEGIN PERFORM public.cancel_customer_order(u,o); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  SELECT stock INTO n FROM public.product_variants WHERE product_id=p;
  IF NOT rejected OR n<>5 THEN RAISE EXCEPTION 'duplicate cancellation changed stock'; END IF;
  -- Admin rechecks status and payment under the same row lock.
  rejected:=false;
  BEGIN PERFORM public.erp_advance_order(b,'cancelled','pending',u); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'customer used admin command'; END IF;
  UPDATE public.orders SET status='processing' WHERE id=b;
  rejected:=false;
  BEGIN PERFORM public.erp_advance_order(b,'cancelled','pending',a); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'stale admin command accepted'; END IF;
  rejected:=false;
  BEGIN PERFORM public.cancel_customer_order(u,b); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'processing customer cancellation accepted'; END IF;
  UPDATE public.orders SET status='pending' WHERE id=b;
  result:=public.erp_advance_order(b,'cancelled','pending',a);
  IF result->>'status'<>'cancelled' THEN RAISE EXCEPTION 'admin cancellation failed'; END IF;
  SELECT count(*) INTO n FROM public.erp_audit WHERE entity_id=b AND details->>'to'='cancelled';
  IF n<>1 THEN RAISE EXCEPTION 'missing admin audit'; END IF;
  -- Payment was confirmed first: cancellation must fail for either actor.
  PERFORM public.confirm_sepay_payment(code||'-TX1',code||'-PAID',10000);
  rejected:=false;
  BEGIN PERFORM public.cancel_customer_order(u,c); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'confirmed payment cancelled by customer'; END IF;
  rejected:=false;
  BEGIN PERFORM public.erp_advance_order(c,'cancelled','processing',a); EXCEPTION WHEN SQLSTATE 'P0001' THEN rejected:=true; END;
  IF NOT rejected THEN RAISE EXCEPTION 'confirmed payment cancelled by admin'; END IF;
  -- Money arrived after cancellation: flag review, never revive the order.
  PERFORM public.confirm_sepay_payment(code||'-TX2',code||'-BANK',10000);
  IF NOT EXISTS(SELECT 1 FROM public.orders WHERE id=b AND status='cancelled' AND payment_review_required) THEN
    RAISE EXCEPTION 'post-cancellation payment not flagged'; END IF;
  IF has_function_privilege('anon','public.cancel_customer_order(uuid,uuid)','EXECUTE') OR
     has_function_privilege('authenticated','public.cancel_customer_order(uuid,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'cancellation exposed to public API role'; END IF;
END $$;
SELECT 'PASS: owner, status, payment, duplicate/stock, admin audit, post-cancellation payment, privileges' AS checks;
ROLLBACK;
