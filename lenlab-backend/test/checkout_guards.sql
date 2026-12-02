-- Run on a disposable database after schema, seed and migrations 001–009.
BEGIN;
DO $test$
DECLARE
  buyer uuid; admin_id uuid; product uuid; line uuid; selected jsonb; placed jsonb;
  bank uuid; outcome text;
BEGIN
  INSERT INTO users(email,full_name) VALUES ('buyer-guards@example.test','Buyer') RETURNING id INTO buyer;
  INSERT INTO users(email,full_name,role) VALUES ('admin-guards@example.test','Admin','admin') RETURNING id INTO admin_id;
  INSERT INTO products(name,slug,price) VALUES ('Guard test','guard-test',10001) RETURNING id INTO product;
  INSERT INTO product_variants(product_id,name,price,stock) VALUES(product,'V',10001,2);
  INSERT INTO cart_items(user_id,product_id,variant_id) VALUES(buyer,product,'V') RETURNING id INTO line;
  selected := jsonb_build_array(jsonb_build_object('id',line,'unitPrice',10001,'quantity',1));
  INSERT INTO vouchers(code,discount_type,discount_value,usage_limit,start_date,end_date)
    VALUES ('TEST-GUARDS','percent',33,10,now()-interval '1 day',now()+interval '1 day');
  BEGIN
    PERFORM checkout_order(buyer,'OLD','N','P','A','cod','TEST-GUARDS','');
    RAISE EXCEPTION 'legacy accepted draft' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN ASSERT SQLERRM LIKE 'Mã giảm giá%'; END;
  BEGIN
    PERFORM checkout_selected_order(buyer,'NEW','N','P','A','cod','TEST-GUARDS','',selected,3300);
    RAISE EXCEPTION 'selected accepted draft' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN ASSERT SQLERRM LIKE 'Mã giảm giá%'; END;
  UPDATE vouchers SET publication='public',discount_type='shipping' WHERE code='TEST-GUARDS';
  BEGIN
    PERFORM checkout_selected_order(buyer,'NEW','N','P','A','cod','TEST-GUARDS','',selected,3300);
    RAISE EXCEPTION 'selected accepted shipping' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN ASSERT SQLERRM LIKE 'Mã giảm giá%'; END;
  UPDATE vouchers SET discount_type='percent' WHERE code='TEST-GUARDS';
  placed := checkout_selected_order(buyer,'TEST-BANK','N','P','A','bankTransfer','TEST-GUARDS','',selected,3300);
  bank := (placed->>'id')::uuid;
  ASSERT (placed->>'discount')::numeric=3300 AND (placed->>'total_amount')::numeric=36701;
  BEGIN
    UPDATE orders SET status='processing' WHERE id=bank;
    RAISE EXCEPTION 'admin advanced unpaid bank order' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN ASSERT SQLERRM LIKE 'Cần xác nhận%'; END;
  BEGIN
    PERFORM erp_advance_order(bank,'processing','pending',admin_id);
    RAISE EXCEPTION 'ERP advanced unpaid bank order' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN ASSERT SQLERRM LIKE 'Cần xác nhận%'; END;
  outcome := confirm_sepay_payment('TEST-EVENT','TEST-BANK',36701);
  ASSERT outcome='confirmed';
  PERFORM erp_advance_order(bank,'shipping','processing',admin_id);
  ASSERT (SELECT payment_status='confirmed' AND status='shipping' FROM orders WHERE id=bank);
END $test$;

DO $physical_scope$
DECLARE
  buyer uuid;
  digital_product uuid;
  existing_line uuid;
BEGIN
  INSERT INTO users(email,full_name)
    VALUES ('buyer-physical-scope@example.test','Buyer') RETURNING id INTO buyer;
  INSERT INTO products(name,slug,price,type)
    VALUES ('Digital fixture','digital-scope-test',10000,'digital')
    RETURNING id INTO digital_product;
  INSERT INTO product_variants(product_id,name,price,stock)
    VALUES (digital_product,'V',10000,2);
  INSERT INTO cart_items(user_id,product_id,variant_id)
    VALUES (buyer,digital_product,'V') RETURNING id INTO existing_line;

  BEGIN
    PERFORM checkout_selected_order(
      buyer,'TEST-DIGITAL','N','P','A','cod',null,'',
      jsonb_build_array(jsonb_build_object('id',existing_line,'unitPrice',10000,'quantity',1)),
      0
    );
    RAISE EXCEPTION 'selected checkout accepted digital items' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    ASSERT SQLERRM = 'Sản phẩm này không còn được hỗ trợ trong thanh toán';
  END;

  BEGIN
    PERFORM checkout_order(buyer,'TEST-DIGITAL-OLD','N','P','A','cod',null,'');
    RAISE EXCEPTION 'legacy checkout accepted digital items' USING ERRCODE='XX000';
  EXCEPTION WHEN SQLSTATE 'P0001' THEN
    ASSERT SQLERRM = 'Sản phẩm này không còn được hỗ trợ trong thanh toán';
  END;

  ASSERT NOT EXISTS (SELECT 1 FROM orders WHERE user_id=buyer);
  ASSERT EXISTS (SELECT 1 FROM cart_items WHERE id=existing_line);
  ASSERT (SELECT stock=2 FROM product_variants WHERE product_id=digital_product);
END $physical_scope$;
ROLLBACK;
