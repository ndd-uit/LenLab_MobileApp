BEGIN;

-- Existing orders keep their original payment terms.
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_expires_at timestamptz;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS payment_review_required boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public.set_bank_payment_deadline()
RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
BEGIN
  NEW.payment_expires_at := CASE WHEN NEW.payment_method = 'bankTransfer'
    THEN clock_timestamp() + interval '15 minutes' ELSE NULL END;
  RETURN NEW;
END;
$$;
REVOKE ALL ON FUNCTION public.set_bank_payment_deadline() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.set_bank_payment_deadline() TO service_role;
DROP TRIGGER IF EXISTS set_bank_payment_deadline ON public.orders;
CREATE TRIGGER set_bank_payment_deadline BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.set_bank_payment_deadline();

CREATE INDEX IF NOT EXISTS orders_unpaid_bank_deadline_idx
ON public.orders (payment_expires_at)
WHERE payment_method='bankTransfer' AND status='pending' AND payment_status='pending';

CREATE OR REPLACE FUNCTION public.expire_bank_order(p_order uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE o public.orders%ROWTYPE;
BEGIN
  SELECT * INTO o FROM public.orders WHERE id=p_order FOR UPDATE;
  IF NOT FOUND OR o.payment_method <> 'bankTransfer' OR o.status <> 'pending'
    OR o.payment_status <> 'pending' OR o.payment_expires_at IS NULL
    OR o.payment_expires_at > clock_timestamp() THEN RETURN false; END IF;
  PERFORM public.cancel_order(o.user_id, o.id, 'Quá hạn thanh toán 15 phút');
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.expire_bank_order(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_bank_order(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.expire_unpaid_bank_orders()
RETURNS integer LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE o record; expired integer := 0;
BEGIN
  FOR o IN SELECT id FROM public.orders
    WHERE payment_method='bankTransfer' AND status='pending' AND payment_status='pending'
      AND payment_expires_at <= clock_timestamp()
    ORDER BY payment_expires_at, id LIMIT 100 FOR UPDATE SKIP LOCKED
  LOOP
    IF public.expire_bank_order(o.id) THEN expired := expired + 1; END IF;
  END LOOP;
  RETURN expired;
END;
$$;
REVOKE ALL ON FUNCTION public.expire_unpaid_bank_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.expire_unpaid_bank_orders() TO service_role;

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
    ELSIF o.status='cancelled' AND o.payment_expires_at <= clock_timestamp() THEN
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

-- Scheduler remains active when the application server or browser is closed.
CREATE EXTENSION IF NOT EXISTS pg_cron;
SELECT cron.schedule('lenlab-expire-bank-orders', '* * * * *',
  'SELECT public.expire_unpaid_bank_orders()');

NOTIFY pgrst, 'reload schema';
COMMIT;
