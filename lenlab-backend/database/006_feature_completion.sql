-- Additive migration. Does not modify orders, checkout or payment functions.
BEGIN;
CREATE OR REPLACE FUNCTION public.save_customer_address(p_user uuid, p_id uuid, p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE a public.addresses%ROWTYPE; make_default boolean;
BEGIN
  PERFORM 1 FROM public.users WHERE id=p_user FOR UPDATE;
  IF p_id IS NOT NULL THEN
    SELECT * INTO a FROM public.addresses WHERE id=p_id AND user_id=p_user FOR UPDATE;
    IF NOT FOUND THEN RAISE EXCEPTION 'Địa chỉ không tồn tại' USING ERRCODE='P0001'; END IF;
  END IF;
  make_default := coalesce((p_data->>'isDefault')::boolean,false) OR coalesce(a.is_default,false)
    OR NOT EXISTS(SELECT 1 FROM public.addresses WHERE user_id=p_user AND is_default);
  IF make_default THEN UPDATE public.addresses SET is_default=false WHERE user_id=p_user; END IF;
  IF p_id IS NULL THEN
    INSERT INTO public.addresses(user_id,recipient_name,phone,province,district,ward,address_detail,is_default)
    VALUES(p_user,p_data->>'name',p_data->>'phone',p_data->>'city',p_data->>'district',p_data->>'ward',p_data->>'street',make_default) RETURNING * INTO a;
  ELSE
    UPDATE public.addresses SET recipient_name=p_data->>'name',phone=p_data->>'phone',province=p_data->>'city',district=p_data->>'district',ward=p_data->>'ward',address_detail=p_data->>'street',is_default=make_default
    WHERE id=p_id AND user_id=p_user RETURNING * INTO a;
  END IF;
  RETURN to_jsonb(a);
END $$;
REVOKE ALL ON FUNCTION public.save_customer_address(uuid,uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.save_customer_address(uuid,uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.set_customer_default_address(p_user uuid,p_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
BEGIN
  PERFORM 1 FROM public.users WHERE id=p_user FOR UPDATE;
  IF NOT EXISTS(SELECT 1 FROM public.addresses WHERE id=p_id AND user_id=p_user) THEN
    RAISE EXCEPTION 'Địa chỉ không tồn tại' USING ERRCODE='P0001';
  END IF;
  UPDATE public.addresses SET is_default=(id=p_id) WHERE user_id=p_user;
END $$;
REVOKE ALL ON FUNCTION public.set_customer_default_address(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.set_customer_default_address(uuid,uuid) TO service_role;

CREATE TABLE IF NOT EXISTS public.password_resets (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  token_hash text UNIQUE NOT NULL, expires_at timestamptz NOT NULL, used_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.download_grants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  file_id uuid NOT NULL REFERENCES public.digital_product_files(id) ON DELETE CASCADE,
  token_hash text UNIQUE NOT NULL, expires_at timestamptz NOT NULL, used_at timestamptz
);
CREATE TABLE IF NOT EXISTS public.banners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), title text NOT NULL, image text NOT NULL,
  link text, is_active boolean NOT NULL DEFAULT true, sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS public.return_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(), user_id uuid NOT NULL REFERENCES public.users(id),
  order_id uuid NOT NULL UNIQUE REFERENCES public.orders(id), reason text NOT NULL,
  status text NOT NULL DEFAULT 'requested' CHECK(status IN ('requested','reviewing','accepted','rejected','completed')),
  admin_note text,created_at timestamptz NOT NULL DEFAULT now(),updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.custom_product_requests ADD COLUMN IF NOT EXISTS estimated_days integer;
ALTER TABLE public.custom_product_requests ADD COLUMN IF NOT EXISTS customer_note text;
ALTER TABLE public.digital_product_files ADD COLUMN IF NOT EXISTS storage_path text;

CREATE OR REPLACE FUNCTION public.reset_customer_password(p_hash text,p_password text)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE target uuid;
BEGIN
  UPDATE public.password_resets SET used_at=now() WHERE token_hash=p_hash AND used_at IS NULL AND expires_at>now() RETURNING user_id INTO target;
  IF target IS NULL THEN RETURN false; END IF;
  UPDATE public.users SET password=p_password,updated_at=now() WHERE id=target AND status='active';
  IF NOT FOUND THEN RETURN false; END IF;
  UPDATE public.password_resets SET used_at=now() WHERE user_id=target AND used_at IS NULL;
  RETURN true;
END $$;
REVOKE ALL ON FUNCTION public.reset_customer_password(text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.reset_customer_password(text,text) TO service_role;

CREATE OR REPLACE FUNCTION public.refresh_product_rating() RETURNS trigger LANGUAGE plpgsql SET search_path=public AS $$
BEGIN
  UPDATE public.products SET avg_rating=coalesce((SELECT round(avg(rating)::numeric,1) FROM public.reviews WHERE product_id=coalesce(NEW.product_id,OLD.product_id) AND is_visible),0)
  WHERE id=coalesce(NEW.product_id,OLD.product_id);
  RETURN NULL;
END $$;
DROP TRIGGER IF EXISTS reviews_refresh_rating ON public.reviews;
CREATE TRIGGER reviews_refresh_rating AFTER INSERT OR UPDATE OR DELETE ON public.reviews FOR EACH ROW EXECUTE FUNCTION public.refresh_product_rating();
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['password_resets','download_grants','banners','return_requests'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY',t);
    EXECUTE format('REVOKE ALL ON public.%I FROM anon, authenticated',t);
    EXECUTE format('GRANT SELECT,INSERT,UPDATE,DELETE ON public.%I TO service_role',t);
  END LOOP;
END $$;
INSERT INTO storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
VALUES ('lenlab-images','lenlab-images',true,5242880,ARRAY['image/jpeg','image/png','image/webp']),
 ('lenlab-private','lenlab-private',false,52428800,ARRAY['image/jpeg','image/png','image/webp','application/pdf','video/mp4'])
ON CONFLICT(id) DO NOTHING;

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
    VALUES(p.id,'Tiêu chuẩn',coalesce(p_data->>'sku','LL-'||p.id::text),p.price,coalesce((p_data->>'stock')::int,0));
  END IF;
  UPDATE public.product_variants SET price=CASE WHEN p_data?'price' THEN p.price ELSE price END,
    stock=coalesce((p_data->>'stock')::int,stock),sku=coalesce(p_data->>'sku',sku)
    WHERE product_id=p.id AND name='Tiêu chuẩn';
  IF p_data?'cover_url' THEN
    DELETE FROM public.product_images WHERE product_id=p.id AND is_primary;
    IF nullif(p_data->>'cover_url','') IS NOT NULL THEN
      INSERT INTO public.product_images(product_id,url,is_primary) VALUES(p.id,p_data->>'cover_url',true);
    END IF;
  END IF;
  RETURN to_jsonb(p);
END $$;
REVOKE ALL ON FUNCTION public.admin_save_product(uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_save_product(uuid,jsonb) TO service_role;
CREATE UNIQUE INDEX IF NOT EXISTS product_variants_product_name_unique ON public.product_variants(product_id,name);

WITH ranked AS (
  SELECT id,row_number() OVER(PARTITION BY product_id ORDER BY sort_order,id) AS position
  FROM public.product_images WHERE is_primary
)
UPDATE public.product_images SET is_primary=false WHERE id IN(SELECT id FROM ranked WHERE position>1);
CREATE UNIQUE INDEX IF NOT EXISTS product_images_single_primary ON public.product_images(product_id) WHERE is_primary;
CREATE OR REPLACE FUNCTION public.admin_save_product_image(p_id uuid,p_data jsonb)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE image public.product_images%ROWTYPE; target uuid;
BEGIN
  IF p_id IS NOT NULL THEN
    SELECT * INTO image FROM public.product_images WHERE id=p_id;
    IF NOT FOUND THEN RAISE EXCEPTION 'Ảnh không tồn tại' USING ERRCODE='P0001'; END IF;
  END IF;
  target:=coalesce((p_data->>'product_id')::uuid,image.product_id);
  PERFORM 1 FROM public.products WHERE id=target FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Sản phẩm không tồn tại' USING ERRCODE='P0001'; END IF;
  IF coalesce((p_data->>'is_primary')::boolean,image.is_primary,false) THEN
    UPDATE public.product_images SET is_primary=false WHERE product_id=target AND id IS DISTINCT FROM p_id;
  END IF;
  IF p_id IS NULL THEN
    INSERT INTO public.product_images(product_id,url,is_primary,sort_order)
    VALUES(target,p_data->>'url',coalesce((p_data->>'is_primary')::boolean,false),coalesce((p_data->>'sort_order')::int,0)) RETURNING * INTO image;
  ELSE
    UPDATE public.product_images SET product_id=target,url=coalesce(p_data->>'url',image.url),
      is_primary=coalesce((p_data->>'is_primary')::boolean,image.is_primary),sort_order=coalesce((p_data->>'sort_order')::int,image.sort_order)
      WHERE id=p_id RETURNING * INTO image;
  END IF;
  RETURN to_jsonb(image);
END $$;
REVOKE ALL ON FUNCTION public.admin_save_product_image(uuid,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_save_product_image(uuid,jsonb) TO service_role;

CREATE OR REPLACE FUNCTION public.lenlab_dashboard() RETURNS jsonb LANGUAGE sql SECURITY INVOKER SET search_path=public AS $$
SELECT jsonb_build_object(
  'totalProducts',(SELECT count(*) FROM public.products WHERE status='active'),
  'activeOrders',(SELECT count(*) FROM public.orders WHERE status IN ('pending','confirmed','processing','shipping')),
  'pendingCustomRequests',(SELECT count(*) FROM public.custom_product_requests WHERE state='waiting'),
  'totalRevenue',(SELECT coalesce(sum(total_amount),0) FROM public.orders WHERE status<>'cancelled' AND (payment_status IN ('paid','confirmed','vnpay_paid') OR (payment_method='cod' AND status IN ('delivered','completed')))),
  'lowStock',(SELECT count(*) FROM public.product_variants WHERE stock<5),
  'totalCustomers',(SELECT count(*) FROM public.users WHERE role='customer')
);
$$;
REVOKE ALL ON FUNCTION public.lenlab_dashboard() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.lenlab_dashboard() TO service_role;
COMMIT;
