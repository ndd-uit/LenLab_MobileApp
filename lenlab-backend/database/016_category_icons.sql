BEGIN;
ALTER TABLE public.categories ADD COLUMN IF NOT EXISTS icon text NOT NULL DEFAULT 'default'
  CHECK (icon IN ('default', 'materials', 'decor', 'fashion', 'combo', 'toys'));
NOTIFY pgrst, 'reload schema';
COMMIT;
