BEGIN;

-- Keep historical orders readable and prevent new purchases of digital stock.
CREATE OR REPLACE FUNCTION public.require_physical_order_item()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public
AS $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.products
    WHERE id = NEW.product_id
      AND coalesce(type, 'physical') <> 'physical'
  ) THEN
    RAISE EXCEPTION 'Sản phẩm này không còn được hỗ trợ trong thanh toán'
      USING ERRCODE = 'P0001';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS require_physical_order_item ON public.order_items;
CREATE TRIGGER require_physical_order_item
BEFORE INSERT ON public.order_items
FOR EACH ROW EXECUTE FUNCTION public.require_physical_order_item();

COMMIT;
