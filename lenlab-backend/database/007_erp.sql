-- ERP extensions. Does not change checkout, payment status or payment webhooks.
BEGIN;
CREATE TABLE IF NOT EXISTS public.erp_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  entity_type text NOT NULL CHECK(entity_type IN ('review','customer','order')),
  entity_id uuid NOT NULL,
  body text NOT NULL CHECK(length(trim(body)) BETWEEN 1 AND 4000),
  flagged boolean NOT NULL DEFAULT false,
  status text NOT NULL DEFAULT 'open' CHECK(status IN ('open','resolved')),
  admin_id uuid NOT NULL REFERENCES public.users(id),
  resolved_by uuid REFERENCES public.users(id),resolved_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS erp_notes_entity ON public.erp_notes(entity_type,entity_id,created_at DESC);
CREATE TABLE IF NOT EXISTS public.erp_stock_movements (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  variant_id uuid REFERENCES public.product_variants(id) ON DELETE SET NULL,
  product_id uuid REFERENCES public.products(id) ON DELETE SET NULL,
  product_name text NOT NULL,variant_name text NOT NULL,sku text,
  quantity integer NOT NULL, before_stock integer NOT NULL, after_stock integer NOT NULL,
  reason text NOT NULL,admin_id uuid REFERENCES public.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS erp_stock_movements_created ON public.erp_stock_movements(created_at DESC);
CREATE TABLE IF NOT EXISTS public.erp_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),admin_id uuid REFERENCES public.users(id),
  action text NOT NULL,entity_type text NOT NULL,entity_id uuid,details jsonb NOT NULL DEFAULT '{}',
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.erp_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.erp_stock_movements ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.erp_audit ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.erp_notes,public.erp_stock_movements,public.erp_audit FROM anon,authenticated;
GRANT ALL ON public.erp_notes,public.erp_stock_movements,public.erp_audit TO service_role;

CREATE OR REPLACE FUNCTION public.erp_record_audit() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
BEGIN
  IF TG_TABLE_NAME='erp_notes' THEN
    INSERT INTO public.erp_audit(admin_id,action,entity_type,entity_id)
    VALUES(coalesce(NEW.resolved_by,NEW.admin_id),CASE WHEN TG_OP='INSERT' THEN 'Thêm ghi chú CSKH' ELSE 'Cập nhật ghi chú CSKH' END,NEW.entity_type,NEW.entity_id);
  ELSE
    INSERT INTO public.erp_audit(admin_id,action,entity_type,entity_id,details)
    VALUES(NEW.admin_id,'Biến động tồn kho','variant',NEW.variant_id,jsonb_build_object('quantity',NEW.quantity,'reason',NEW.reason));
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS erp_note_audit ON public.erp_notes;
CREATE TRIGGER erp_note_audit AFTER INSERT OR UPDATE ON public.erp_notes FOR EACH ROW EXECUTE FUNCTION public.erp_record_audit();
DROP TRIGGER IF EXISTS erp_stock_audit ON public.erp_stock_movements;
CREATE TRIGGER erp_stock_audit AFTER INSERT ON public.erp_stock_movements FOR EACH ROW EXECUTE FUNCTION public.erp_record_audit();

CREATE OR REPLACE FUNCTION public.erp_log_stock() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE old_stock integer:=0; product_name text; actor uuid; note text;
BEGIN
  IF TG_OP='UPDATE' THEN old_stock:=OLD.stock; END IF;
  IF NEW.stock=old_stock THEN RETURN NEW; END IF;
  SELECT name INTO product_name FROM public.products WHERE id=NEW.product_id;
  actor:=nullif(current_setting('lenlab.erp_actor',true),'')::uuid;
  note:=coalesce(nullif(current_setting('lenlab.erp_reason',true),''),
    CASE WHEN TG_OP='INSERT' THEN 'Tồn kho khởi tạo' ELSE 'Thay đổi tồn từ đơn hàng hoặc hệ thống' END);
  INSERT INTO public.erp_stock_movements(variant_id,product_id,product_name,variant_name,sku,quantity,before_stock,after_stock,reason,admin_id)
  VALUES(NEW.id,NEW.product_id,coalesce(product_name,''),NEW.name,NEW.sku,NEW.stock-old_stock,old_stock,NEW.stock,note,actor);
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS erp_stock_log ON public.product_variants;
CREATE TRIGGER erp_stock_log AFTER INSERT OR UPDATE OF stock ON public.product_variants
FOR EACH ROW EXECUTE FUNCTION public.erp_log_stock();

CREATE OR REPLACE FUNCTION public.erp_adjust_stock(p_variant uuid,p_delta integer,p_expected integer,p_reason text,p_admin uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE v public.product_variants%ROWTYPE;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.users WHERE id=p_admin AND role='admin' AND status='active') THEN
    RAISE EXCEPTION 'Không có quyền quản trị' USING ERRCODE='P0001'; END IF;
  IF p_delta=0 OR p_delta IS NULL OR length(trim(p_reason)) NOT BETWEEN 3 AND 1000 THEN
    RAISE EXCEPTION 'Cần số lượng thay đổi và lý do hợp lệ' USING ERRCODE='P0001'; END IF;
  SELECT * INTO v FROM public.product_variants WHERE id=p_variant FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Biến thể không tồn tại' USING ERRCODE='P0001'; END IF;
  IF v.stock<>p_expected THEN RAISE EXCEPTION 'Tồn kho đã thay đổi, hãy tải lại' USING ERRCODE='P0001'; END IF;
  IF v.stock::bigint+p_delta<0 OR v.stock::bigint+p_delta>2147483647 THEN
    RAISE EXCEPTION 'Tồn kho sau điều chỉnh không hợp lệ' USING ERRCODE='P0001'; END IF;
  PERFORM set_config('lenlab.erp_actor',p_admin::text,true);
  PERFORM set_config('lenlab.erp_reason',trim(p_reason),true);
  UPDATE public.product_variants SET stock=stock+p_delta WHERE id=p_variant RETURNING * INTO v;
  RETURN to_jsonb(v);
END $$;
REVOKE ALL ON FUNCTION public.erp_adjust_stock(uuid,integer,integer,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.erp_adjust_stock(uuid,integer,integer,text,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.erp_advance_order(p_id uuid,p_status text,p_expected text,p_admin uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE o public.orders%ROWTYPE;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.users WHERE id=p_admin AND role='admin' AND status='active') THEN
    RAISE EXCEPTION 'Không có quyền quản trị' USING ERRCODE='P0001'; END IF;
  SELECT * INTO o FROM public.orders WHERE id=p_id FOR UPDATE;
  IF NOT FOUND OR o.status<>p_expected THEN RAISE EXCEPTION 'Đơn hàng đã thay đổi, hãy tải lại' USING ERRCODE='P0001'; END IF;
  IF NOT ((o.status IN ('pending','confirmed') AND p_status='processing') OR (o.status IN ('processing','confirmed') AND p_status='shipping') OR (o.status='shipping' AND p_status='delivered')) THEN
    RAISE EXCEPTION 'Không thể chuyển trạng thái theo thứ tự này' USING ERRCODE='P0001'; END IF;
  UPDATE public.orders SET status=p_status,updated_at=now() WHERE id=p_id RETURNING * INTO o;
  INSERT INTO public.erp_audit(admin_id,action,entity_type,entity_id,details)
  VALUES(p_admin,'Cập nhật trạng thái đơn hàng','order',p_id,jsonb_build_object('from',p_expected,'to',p_status));
  RETURN to_jsonb(o);
END $$;
REVOKE ALL ON FUNCTION public.erp_advance_order(uuid,text,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.erp_advance_order(uuid,text,text,uuid) TO service_role;

-- Keep verified customer feedback intact, including when using service-role APIs.
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS verified_purchase boolean NOT NULL DEFAULT false;
DROP TRIGGER IF EXISTS erp_review_protection ON public.reviews;
UPDATE public.reviews r SET verified_purchase=true WHERE EXISTS(
  SELECT 1 FROM public.orders o JOIN public.order_items i ON i.order_id=o.id
  WHERE o.id=r.order_id AND o.user_id=r.user_id AND i.product_id=r.product_id AND o.status IN ('delivered','completed')
);
CREATE OR REPLACE FUNCTION public.erp_preserve_review() RETURNS trigger
LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE verified boolean;
BEGIN
  IF TG_OP='INSERT' THEN
    NEW.verified_purchase:=EXISTS(SELECT 1 FROM public.orders o JOIN public.order_items i ON i.order_id=o.id
      WHERE o.id=NEW.order_id AND o.user_id=NEW.user_id AND i.product_id=NEW.product_id AND o.status IN ('delivered','completed'));
    RETURN NEW;
  END IF;
  SELECT EXISTS(SELECT 1 FROM public.orders o JOIN public.order_items i ON i.order_id=o.id
    WHERE o.id=OLD.order_id AND o.user_id=OLD.user_id AND i.product_id=OLD.product_id
      AND o.status IN ('delivered','completed')) INTO verified;
  verified:=verified OR OLD.verified_purchase;
  IF TG_OP='DELETE' THEN
    IF verified THEN RAISE EXCEPTION 'Không được xóa đánh giá đã xác minh mua hàng' USING ERRCODE='P0001'; END IF;
    RETURN OLD;
  END IF;
  IF verified AND (NEW.user_id IS DISTINCT FROM OLD.user_id OR NEW.order_id IS DISTINCT FROM OLD.order_id
    OR NEW.product_id IS DISTINCT FROM OLD.product_id OR NEW.rating IS DISTINCT FROM OLD.rating
    OR NEW.comment IS DISTINCT FROM OLD.comment OR NEW.photos IS DISTINCT FROM OLD.photos
    OR NEW.is_visible IS DISTINCT FROM OLD.is_visible OR NEW.verified_purchase IS DISTINCT FROM OLD.verified_purchase) THEN
    RAISE EXCEPTION 'Không được thay đổi hoặc ẩn đánh giá đã xác minh mua hàng' USING ERRCODE='P0001';
  END IF;
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS erp_review_protection ON public.reviews;
CREATE TRIGGER erp_review_protection BEFORE INSERT OR UPDATE OR DELETE ON public.reviews
FOR EACH ROW EXECUTE FUNCTION public.erp_preserve_review();
COMMIT;
