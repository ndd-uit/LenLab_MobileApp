BEGIN;

CREATE INDEX IF NOT EXISTS cart_items_variant_reference
  ON public.cart_items (product_id, variant_id);
CREATE INDEX IF NOT EXISTS order_items_variant_reference
  ON public.order_items (product_id, variant);

-- Enforce new references and protect matching historical rows without requiring
-- a rewrite of legacy cart or order snapshots that already have no match.
ALTER TABLE public.cart_items ADD CONSTRAINT cart_items_variant_reference_fk
  FOREIGN KEY (product_id, variant_id)
  REFERENCES public.product_variants (product_id, name) NOT VALID;
ALTER TABLE public.order_items ADD CONSTRAINT order_items_variant_reference_fk
  FOREIGN KEY (product_id, variant)
  REFERENCES public.product_variants (product_id, name) NOT VALID;

CREATE FUNCTION public.admin_delete_variant(p_id uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = ''
AS $$
DECLARE
  target_product uuid;
  target_name text;
BEGIN
  SELECT product_id INTO target_product
  FROM public.product_variants WHERE id = p_id;
  IF NOT FOUND THEN
    RETURN 'missing';
  END IF;

  -- Serialize admin deletions for a product. Lock in product → variant order,
  -- as in admin_save_product.
  PERFORM 1 FROM public.products WHERE id = target_product FOR NO KEY UPDATE;
  SELECT name INTO target_name
  FROM public.product_variants
  WHERE id = p_id AND product_id IS NOT DISTINCT FROM target_product
  FOR UPDATE;
  IF NOT FOUND THEN
    RETURN 'missing';
  END IF;

  -- The product editor updates base pricing and stock through this variant.
  IF target_name = 'Tiêu chuẩn' THEN
    RETURN 'default_variant';
  END IF;
  IF target_product IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.product_variants
    WHERE product_id = target_product AND id <> p_id
      AND nullif(btrim(name), '') IS NOT NULL
  ) THEN
    RETURN 'last_variant';
  END IF;

  DELETE FROM public.product_variants WHERE id = p_id;
  RETURN 'deleted';
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_variant(uuid)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_delete_variant(uuid) TO service_role;

NOTIFY pgrst, 'reload schema';
COMMIT;
