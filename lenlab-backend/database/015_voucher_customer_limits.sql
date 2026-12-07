BEGIN;

-- Pair the backfill and trigger installation so new orders cannot miss the ledger.
LOCK TABLE public.vouchers, public.orders IN SHARE ROW EXCLUSIVE MODE;

CREATE INDEX IF NOT EXISTS voucher_redemptions_voucher_customer_idx
  ON public.voucher_redemptions (voucher_id, user_id);

INSERT INTO public.voucher_redemptions (voucher_id, user_id, order_id, created_at)
SELECT voucher.id, orders.user_id, orders.id, coalesce(orders.created_at, now())
FROM public.orders
JOIN public.vouchers AS voucher ON voucher.code = orders.voucher_code
WHERE orders.user_id IS NOT NULL
ON CONFLICT (voucher_id, order_id) DO NOTHING;

UPDATE public.vouchers
SET per_customer_limit = 1
WHERE upper(code) = 'LENLAB50' AND per_customer_limit IS DISTINCT FROM 1;

CREATE OR REPLACE FUNCTION public.record_order_voucher_redemption()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  voucher public.vouchers%ROWTYPE;
  prior_uses integer;
BEGIN
  -- Checkout already locks this same voucher before inserting the order.
  SELECT * INTO voucher FROM public.vouchers WHERE code = NEW.voucher_code FOR UPDATE;
  IF NOT FOUND THEN
    RETURN NEW;
  END IF;

  IF NEW.user_id IS NULL THEN
    IF voucher.per_customer_limit IS NOT NULL THEN
      RAISE EXCEPTION 'Vui lòng đăng nhập để dùng mã giảm giá' USING ERRCODE = 'P0001';
    END IF;
    RETURN NEW;
  END IF;

  IF voucher.per_customer_limit IS NOT NULL THEN
    SELECT count(*) INTO prior_uses
    FROM public.voucher_redemptions
    WHERE voucher_id = voucher.id AND user_id = NEW.user_id;

    IF prior_uses >= voucher.per_customer_limit THEN
      RAISE EXCEPTION 'Bạn đã hết lượt sử dụng mã giảm giá này' USING ERRCODE = 'P0001';
    END IF;
  END IF;

  INSERT INTO public.voucher_redemptions (voucher_id, user_id, order_id)
  VALUES (voucher.id, NEW.user_id, NEW.id);
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.record_order_voucher_redemption() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_order_voucher_redemption() TO service_role;

DROP TRIGGER IF EXISTS record_order_voucher_redemption ON public.orders;
CREATE TRIGGER record_order_voucher_redemption
AFTER INSERT ON public.orders
FOR EACH ROW WHEN (NEW.voucher_code IS NOT NULL)
EXECUTE FUNCTION public.record_order_voucher_redemption();

COMMIT;
