BEGIN;
CREATE TABLE public.customer_favorites (
  user_id uuid NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
  product_id uuid NOT NULL REFERENCES public.products(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, product_id)
);
CREATE INDEX customer_favorites_product_idx ON public.customer_favorites(product_id);
ALTER TABLE public.customer_favorites ENABLE ROW LEVEL SECURITY;
-- App uses Nest JWTs, not Supabase Auth. Only the backend service role accesses this table.
REVOKE ALL ON public.customer_favorites FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.customer_favorites TO service_role;
COMMIT;
