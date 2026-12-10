BEGIN;

-- Caller identity is supplied by the authenticated backend, never by the body.
CREATE OR REPLACE FUNCTION public.cancel_customer_order(p_user uuid, p_order uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE o public.orders%ROWTYPE;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order AND user_id=p_user FOR UPDATE;
  IF NOT FOUND OR o.status IS DISTINCT FROM 'pending'
    OR coalesce(o.payment_method,'') NOT IN ('cod','bankTransfer')
    OR coalesce(o.payment_status,'') NOT IN ('pending','cod','failed')
    OR coalesce(o.payment_review_required,false) THEN
    RAISE EXCEPTION 'Chỉ có thể hủy đơn chờ xác nhận, chưa thanh toán. Vui lòng tải lại đơn hoặc liên hệ Hỗ trợ.' USING ERRCODE='P0001';
  END IF;
  RETURN public.cancel_order(p_user,p_order,'Khách hàng yêu cầu hủy đơn');
END;
$$;
REVOKE ALL ON FUNCTION public.cancel_customer_order(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_customer_order(uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.erp_advance_order(p_id uuid,p_status text,p_expected text,p_admin uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE o public.orders%ROWTYPE; result jsonb;
BEGIN
  IF NOT EXISTS(SELECT 1 FROM public.users WHERE id=p_admin AND role='admin' AND status='active') THEN
    RAISE EXCEPTION 'Không có quyền quản trị' USING ERRCODE='P0001'; END IF;
  SELECT * INTO o FROM public.orders WHERE id=p_id FOR UPDATE;
  IF NOT FOUND OR o.status IS DISTINCT FROM p_expected THEN RAISE EXCEPTION 'Đơn hàng đã thay đổi, hãy tải lại' USING ERRCODE='P0001'; END IF;
  IF p_status='cancelled' THEN
    IF o.status IS DISTINCT FROM 'pending' OR coalesce(o.payment_method,'') NOT IN ('cod','bankTransfer')
      OR coalesce(o.payment_status,'') NOT IN ('pending','cod','failed')
      OR coalesce(o.payment_review_required,false) THEN
      RAISE EXCEPTION 'Chỉ có thể hủy đơn chờ xác nhận, chưa thanh toán.' USING ERRCODE='P0001';
    END IF;
    result := public.cancel_order(o.user_id,o.id,'Quản trị viên hủy đơn');
  ELSE
    IF NOT ((o.status IN ('pending','confirmed') AND p_status='processing') OR (o.status IN ('processing','confirmed') AND p_status='shipping') OR (o.status='shipping' AND p_status='delivered')) THEN
      RAISE EXCEPTION 'Không thể chuyển trạng thái theo thứ tự này' USING ERRCODE='P0001'; END IF;
    UPDATE public.orders SET status=p_status,updated_at=now() WHERE id=p_id RETURNING * INTO o;
    result := to_jsonb(o);
  END IF;
  INSERT INTO public.erp_audit(admin_id,action,entity_type,entity_id,details)
  VALUES(p_admin,'Cập nhật trạng thái đơn hàng','order',p_id,jsonb_build_object('from',p_expected,'to',p_status));
  RETURN result;
END;
$$;
REVOKE ALL ON FUNCTION public.erp_advance_order(uuid,text,text,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.erp_advance_order(uuid,text,text,uuid) TO service_role;
-- Money arriving after manual cancellation also needs staff review; never revive the order.
CREATE OR REPLACE FUNCTION public.confirm_sepay_payment(
  p_transaction_id text, p_order_code text, p_amount numeric
) RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE o public.orders%ROWTYPE; result text;
BEGIN
  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('sepay:' || p_transaction_id, 0));
  SELECT e.result INTO result FROM public.sepay_events e WHERE transaction_id=p_transaction_id;
  IF FOUND THEN RETURN result; END IF;
  SELECT * INTO o FROM public.orders WHERE order_code=p_order_code FOR UPDATE;
  IF NOT FOUND THEN
    result := 'order_not_found';
  ELSE
    IF public.expire_bank_order(o.id) THEN
      SELECT * INTO o FROM public.orders WHERE id=o.id;
    END IF;
    IF o.payment_method <> 'bankTransfer' THEN result := 'order_not_pending';
    ELSIF o.status='cancelled' THEN
      UPDATE public.orders SET payment_review_required=true, updated_at=clock_timestamp() WHERE id=o.id;
      result := 'late_payment';
    ELSIF o.status <> 'pending' OR o.payment_status <> 'pending' THEN result := 'order_not_pending';
    ELSIF o.total_amount <> p_amount THEN result := 'amount_mismatch';
    ELSE
      UPDATE public.orders SET payment_status='confirmed', status='processing', updated_at=clock_timestamp()
      WHERE id=o.id;
      result := 'confirmed';
    END IF;
  END IF;
  INSERT INTO public.sepay_events(transaction_id,order_code,amount,result)
  VALUES(p_transaction_id,p_order_code,p_amount,result);
  RETURN result;
END;
$$;
REVOKE ALL ON FUNCTION public.confirm_sepay_payment(text,text,numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_sepay_payment(text,text,numeric) TO service_role;

NOTIFY pgrst,'reload schema';
COMMIT;
