BEGIN;

ALTER TABLE public.chat_support_logs
  ADD COLUMN IF NOT EXISTS admin_resolved_at timestamptz;

CREATE INDEX IF NOT EXISTS orders_voucher_code_idx
  ON public.orders (voucher_code) WHERE voucher_code IS NOT NULL;

CREATE OR REPLACE FUNCTION public.admin_delete_unused_voucher(
  p_id uuid,
  p_expected_version integer
) RETURNS text
LANGUAGE plpgsql SECURITY INVOKER SET search_path = ''
AS $$
DECLARE
  voucher public.vouchers%ROWTYPE;
BEGIN
  SELECT * INTO voucher FROM public.vouchers WHERE id = p_id FOR UPDATE;
  IF NOT FOUND THEN RETURN 'missing'; END IF;
  IF voucher.version IS DISTINCT FROM p_expected_version THEN
    RETURN 'changed';
  END IF;
  IF coalesce(voucher.used_count, 0) > 0
    OR EXISTS (SELECT 1 FROM public.orders WHERE voucher_code = voucher.code)
    OR EXISTS (
      SELECT 1 FROM public.voucher_redemptions WHERE voucher_id = voucher.id
    ) THEN
    RETURN 'used';
  END IF;
  DELETE FROM public.vouchers WHERE id = voucher.id;
  RETURN 'deleted';
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_unused_voucher(uuid, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_delete_unused_voucher(uuid, integer)
  TO service_role;
NOTIFY pgrst, 'reload schema';

COMMIT;
