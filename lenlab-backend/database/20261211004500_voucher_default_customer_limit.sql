BEGIN;

-- The one-use rule must also apply to new vouchers, not just LENLAB50.
ALTER TABLE public.vouchers ALTER COLUMN per_customer_limit SET DEFAULT 1;

-- Bump versions so an open Admin form cannot overwrite the corrected policy.
UPDATE public.vouchers
SET per_customer_limit = 1, version = version + 1
WHERE per_customer_limit IS NULL;

ALTER TABLE public.vouchers ALTER COLUMN per_customer_limit SET NOT NULL;

COMMIT;
