-- Additive migration for the current Flutter models. Apply after 001_checkout.sql.
-- It preserves existing rows and does not create demo customers or orders.
BEGIN;

ALTER TABLE public.products ADD COLUMN IF NOT EXISTS old_price numeric(12,2);
ALTER TABLE public.products ADD COLUMN IF NOT EXISTS detail text NOT NULL DEFAULT '';
ALTER TABLE public.product_variants ADD COLUMN IF NOT EXISTS color text;
ALTER TABLE public.product_variants ADD COLUMN IF NOT EXISTS size text;
ALTER TABLE public.product_images ADD COLUMN IF NOT EXISTS alt_text text;
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS delivery_estimate text;
ALTER TABLE public.order_items ADD COLUMN IF NOT EXISTS product_name_snapshot text;
ALTER TABLE public.order_items ADD COLUMN IF NOT EXISTS image_snapshot text;
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS variant_snapshot text;
ALTER TABLE public.reviews ADD COLUMN IF NOT EXISTS helpful_count integer NOT NULL DEFAULT 0;

-- Campaign display metadata is independent of eligibility/pricing rules.
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS title text;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS label text;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS description text;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS campaign_kind text;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS publication text NOT NULL DEFAULT 'draft';
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS is_new boolean NOT NULL DEFAULT false;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS version integer NOT NULL DEFAULT 1;
ALTER TABLE public.vouchers ADD COLUMN IF NOT EXISTS per_customer_limit integer;

-- Each redemption is tied to a real order, not inferred from presentation text.
CREATE TABLE IF NOT EXISTS public.voucher_redemptions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  voucher_id uuid NOT NULL REFERENCES public.vouchers(id),
  user_id uuid NOT NULL REFERENCES public.users(id),
  order_id uuid NOT NULL REFERENCES public.orders(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (voucher_id, order_id)
);
ALTER TABLE public.voucher_redemptions ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.voucher_redemptions FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.voucher_redemptions TO service_role;

COMMIT;
