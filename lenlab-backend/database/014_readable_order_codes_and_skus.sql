BEGIN;

CREATE SEQUENCE IF NOT EXISTS public.order_display_number_seq AS bigint;
REVOKE ALL ON SEQUENCE public.order_display_number_seq FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SEQUENCE public.order_display_number_seq TO service_role;

CREATE OR REPLACE FUNCTION public.lenlab_pad_code_number(p_number bigint, p_width integer)
RETURNS text LANGUAGE sql IMMUTABLE STRICT SECURITY INVOKER SET search_path = ''
AS $$
  SELECT lpad(p_number::text, greatest(p_width, length(p_number::text)), '0');
$$;
REVOKE ALL ON FUNCTION public.lenlab_pad_code_number(bigint,integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.lenlab_pad_code_number(bigint,integer) TO service_role;

ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS display_code text;
ALTER SEQUENCE public.order_display_number_seq OWNED BY public.orders.display_code;
ALTER TABLE public.orders ALTER COLUMN display_code SET DEFAULT
  'LEN-' || public.lenlab_pad_code_number(nextval('public.order_display_number_seq'), 6);
WITH numbered AS MATERIALIZED (
  SELECT ordered.id,
         'LEN-' || public.lenlab_pad_code_number(nextval('public.order_display_number_seq'), 6) AS code
  FROM (
    SELECT id FROM public.orders WHERE display_code IS NULL
    ORDER BY created_at ASC NULLS LAST, id
  ) AS ordered
)
UPDATE public.orders AS o SET display_code = numbered.code
FROM numbered WHERE o.id = numbered.id;
ALTER TABLE public.orders ALTER COLUMN display_code SET NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS orders_display_code_unique ON public.orders (display_code);

CREATE TABLE IF NOT EXISTS public.product_sku_counters (
  prefix text PRIMARY KEY,
  last_number bigint NOT NULL CHECK (last_number > 0)
);
ALTER TABLE public.product_sku_counters ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.product_sku_counters FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.product_sku_counters TO service_role;

CREATE OR REPLACE FUNCTION public.assign_product_variant_sku()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $$
DECLARE
  product_name text;
  sku_prefix text;
  sku_number bigint;
BEGIN
  IF nullif(btrim(NEW.sku), '') IS NOT NULL THEN RETURN NEW; END IF;
  SELECT p.name INTO STRICT product_name FROM public.products AS p WHERE p.id = NEW.product_id;
  sku_prefix := coalesce(nullif(btrim(left(upper(regexp_replace(
    translate(lower(normalize(product_name, NFC)), 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ', 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'),
    '[^a-z0-9]+', '-', 'g'
  )), 28), '-'), ''), 'SP');
  LOOP
    INSERT INTO public.product_sku_counters AS counters(prefix, last_number)
    VALUES (sku_prefix, 1)
    ON CONFLICT (prefix) DO UPDATE SET last_number = counters.last_number + 1
    RETURNING last_number INTO sku_number;
    NEW.sku := sku_prefix || '-' || public.lenlab_pad_code_number(sku_number, 3);
    EXIT WHEN NOT EXISTS (SELECT 1 FROM public.product_variants v WHERE v.sku = NEW.sku);
  END LOOP;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.assign_product_variant_sku() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.assign_product_variant_sku() TO service_role;
DROP TRIGGER IF EXISTS auto_product_variant_sku ON public.product_variants;
CREATE TRIGGER auto_product_variant_sku BEFORE INSERT ON public.product_variants
  FOR EACH ROW EXECUTE FUNCTION public.assign_product_variant_sku();

CREATE OR REPLACE FUNCTION public.admin_save_product(p_id uuid,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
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
    INSERT INTO public.product_variants(product_id,name,sku,price,stock)
    VALUES(p.id,'Tiêu chuẩn',nullif(btrim(p_data->>'sku'),''),p.price,coalesce((p_data->>'stock')::int,0));
  END IF;
  UPDATE public.product_variants SET price=CASE WHEN p_data?'price' THEN p.price ELSE price END,
    stock=coalesce((p_data->>'stock')::int,stock),sku=coalesce(nullif(btrim(p_data->>'sku'),''),sku)
    WHERE product_id=p.id AND name='Tiêu chuẩn';
  IF p_data?'cover_url' THEN
    DELETE FROM public.product_images WHERE product_id=p.id AND is_primary;
    IF nullif(p_data->>'cover_url','') IS NOT NULL THEN
      INSERT INTO public.product_images(product_id,url,is_primary) VALUES(p.id,p_data->>'cover_url',true);
    END IF;
  END IF;
  RETURN to_jsonb(p);
END $$;

CREATE OR REPLACE FUNCTION public.admin_list_orders(
  p_page integer, p_search text, p_status text, p_payment text
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $$
  WITH matched AS MATERIALIZED (
    SELECT o.id, o.created_at FROM public.orders AS o
    WHERE (p_search = ''
      OR strpos(lower('#' || o.display_code), lower(p_search)) > 0
      OR strpos(lower('#' || o.order_code), lower(p_search)) > 0
      OR strpos(lower(o.recipient_name), lower(p_search)) > 0)
    AND (p_status IS NULL OR o.status = p_status
      OR (p_status = 'pending' AND o.status = 'confirmed')
      OR (p_status = 'delivered' AND o.status = 'completed'))
    AND (p_payment IS NULL OR (p_payment = 'cod' AND o.payment_method = 'cod')
      OR (p_payment = 'bankTransfer' AND o.payment_method <> 'cod'))
  ), totals AS (
    SELECT count(*) AS total, greatest(1, least(p_page, (count(*) + 4) / 5)) AS page
    FROM matched
  ), picked AS (
    SELECT id FROM matched ORDER BY created_at DESC NULLS LAST, id DESC
    LIMIT 5 OFFSET (SELECT (page - 1) * 5 FROM totals)
  ), items AS (
    SELECT o.id, o.order_code, o.display_code, o.recipient_name, o.phone, o.created_at,
           o.total_amount, o.payment_method, o.payment_status, o.status, o.note
    FROM picked JOIN public.orders AS o USING (id)
  )
  SELECT jsonb_build_object('total', total, 'page', page, 'data', coalesce(
    (SELECT jsonb_agg(items ORDER BY items.created_at DESC NULLS LAST, items.id DESC) FROM items),
    '[]'::jsonb
  )) FROM totals;
$$;

NOTIFY pgrst, 'reload schema';
COMMIT;
