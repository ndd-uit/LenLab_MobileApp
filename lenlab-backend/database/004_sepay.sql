BEGIN;
CREATE TABLE IF NOT EXISTS public.sepay_events (
  transaction_id text PRIMARY KEY,
  order_code text,
  amount numeric NOT NULL,
  result text NOT NULL,
  received_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON public.sepay_events FROM PUBLIC, anon, authenticated;
GRANT ALL ON public.sepay_events TO service_role;

CREATE OR REPLACE FUNCTION public.confirm_sepay_payment(p_transaction_id text, p_order_code text, p_amount numeric)
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path=public AS $$
DECLARE o public.orders%ROWTYPE; result text;
BEGIN
  PERFORM pg_advisory_xact_lock(hashtextextended('sepay:' || p_transaction_id, 0));
  SELECT e.result INTO result FROM public.sepay_events e WHERE transaction_id=p_transaction_id;
  IF FOUND THEN RETURN result; END IF;
  SELECT * INTO o FROM public.orders WHERE order_code=p_order_code FOR UPDATE;
  IF NOT FOUND THEN result := 'order_not_found';
  ELSIF o.payment_method <> 'bankTransfer' OR o.status <> 'pending' OR o.payment_status <> 'pending' THEN result := 'order_not_pending';
  ELSIF o.total_amount <> p_amount THEN result := 'amount_mismatch';
  ELSE
    UPDATE public.orders SET payment_status='confirmed', status='processing', updated_at=now() WHERE id=o.id;
    result := 'confirmed';
  END IF;
  INSERT INTO public.sepay_events(transaction_id,order_code,amount,result) VALUES(p_transaction_id,p_order_code,p_amount,result);
  RETURN result;
END $$;
REVOKE ALL ON FUNCTION public.confirm_sepay_payment(text,text,numeric) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_sepay_payment(text,text,numeric) TO service_role;
COMMIT;
