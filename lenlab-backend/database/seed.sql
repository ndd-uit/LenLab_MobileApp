-- Sample data for a new development database. Run after schema.sql.
INSERT INTO public.categories (id, name, slug) VALUES
  ('10000000-0000-4000-8000-000000000001', 'Sản phẩm len', 'san-pham-len');

INSERT INTO public.products (id, category_id, name, slug, description, price) VALUES
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001',
   'Thú bông len mẫu', 'thu-bong-len-mau', 'Sản phẩm mẫu để kiểm tra hệ thống', 180000),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001',
   'Túi len mẫu', 'tui-len-mau', 'Sản phẩm mẫu để kiểm tra hệ thống', 260000);

INSERT INTO public.vouchers (code, discount_type, discount_value, min_order_amount, usage_limit, start_date, end_date) VALUES
  ('LENLAB50', 'fixed', 50000, 300000, 100, '2020-01-01', '2099-12-31');
