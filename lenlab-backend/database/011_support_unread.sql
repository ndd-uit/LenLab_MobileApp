BEGIN;

ALTER TABLE public.chat_support_logs
  ADD COLUMN IF NOT EXISTS admin_read_at timestamptz;

CREATE INDEX IF NOT EXISTS chat_support_unread_user_idx
  ON public.chat_support_logs (user_id, id)
  WHERE sender_type = 'user' AND admin_read_at IS NULL;

COMMIT;
