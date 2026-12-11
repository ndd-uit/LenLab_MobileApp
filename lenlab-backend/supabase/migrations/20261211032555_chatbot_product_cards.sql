-- Store references only; names, images, price and stock are refreshed on every read.
ALTER TABLE public.chat_messages
  ADD COLUMN IF NOT EXISTS product_ids uuid[] NOT NULL DEFAULT '{}';

ALTER TABLE public.chat_messages
  ADD CONSTRAINT chat_messages_product_ids_limit CHECK (cardinality(product_ids) <= 3);

CREATE INDEX IF NOT EXISTS chat_messages_user_history_idx
  ON public.chat_messages (user_id, created_at DESC, id DESC);

-- RLS remains enabled. Nest JWT ownership checks and service_role access are unchanged.
