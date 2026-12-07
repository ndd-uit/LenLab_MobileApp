BEGIN;
ALTER TABLE public.categories DROP CONSTRAINT IF EXISTS categories_icon_check;
ALTER TABLE public.categories ADD CONSTRAINT categories_icon_check CHECK (
  icon IN (
    'default', 'materials', 'decor', 'fashion', 'combo', 'toys',
    'yarn', 'thread', 'needles', 'crochet', 'scissors', 'ruler',
    'buttons', 'sewing', 'handmade', 'bags', 'gifts', 'flowers',
    'hearts', 'keychains', 'clothes', 'baby', 'blankets', 'accessories'
  )
);
NOTIFY pgrst, 'reload schema';
COMMIT;
