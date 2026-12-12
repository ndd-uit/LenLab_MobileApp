alter table public.chat_support_logs
  add column if not exists customer_read_at timestamptz;

create index if not exists chat_support_customer_unread_idx
  on public.chat_support_logs (user_id, created_at)
  where sender_type = 'admin' and customer_read_at is null;
