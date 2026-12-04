BEGIN;

CREATE INDEX IF NOT EXISTS admin_orders_created_idx
  ON public.orders (created_at DESC NULLS LAST, id DESC);
CREATE INDEX IF NOT EXISTS admin_orders_user_idx ON public.orders (user_id);
CREATE INDEX IF NOT EXISTS admin_users_created_idx
  ON public.users (created_at DESC NULLS LAST, id DESC);
CREATE INDEX IF NOT EXISTS admin_support_latest_idx
  ON public.chat_support_logs (user_id, created_at DESC NULLS LAST, id DESC);
CREATE INDEX IF NOT EXISTS admin_support_latest_customer_idx
  ON public.chat_support_logs (user_id, created_at DESC NULLS LAST, id DESC)
  WHERE sender_type = 'user';

CREATE OR REPLACE FUNCTION public.admin_list_orders(
  p_page integer, p_search text, p_status text, p_payment text
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $$
  WITH matched AS MATERIALIZED (
    SELECT o.id, o.created_at FROM public.orders AS o
    WHERE (p_search = ''
      OR strpos(lower('#' || o.order_code), lower(p_search)) > 0
      OR strpos(lower(o.recipient_name), lower(p_search)) > 0)
    AND (p_status IS NULL OR o.status = p_status
      OR (p_status = 'pending' AND o.status = 'confirmed')
      OR (p_status = 'delivered' AND o.status = 'completed'))
    AND (p_payment IS NULL OR (p_payment = 'cod' AND o.payment_method = 'cod')
      OR (p_payment = 'bankTransfer' AND o.payment_method <> 'cod'))
  ), totals AS (
    SELECT count(*) AS total, greatest(1, least(p_page, (count(*) + 4) / 5)) AS page
    FROM matched
  ), picked AS (
    SELECT id FROM matched ORDER BY created_at DESC NULLS LAST, id DESC
    LIMIT 5 OFFSET (SELECT (page - 1) * 5 FROM totals)
  ), items AS (
    SELECT o.id, o.order_code, o.recipient_name, o.phone, o.created_at,
           o.total_amount, o.payment_method, o.payment_status, o.status, o.note
    FROM picked JOIN public.orders AS o USING (id)
  )
  SELECT jsonb_build_object('total', total, 'page', page, 'data', coalesce(
    (SELECT jsonb_agg(items ORDER BY items.created_at DESC NULLS LAST, items.id DESC) FROM items),
    '[]'::jsonb
  )) FROM totals;
$$;

CREATE OR REPLACE FUNCTION public.admin_list_users(
  p_page integer, p_search text, p_role text, p_status text
) RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $$
  WITH search AS (
    SELECT lower(p_search) AS term, regexp_replace(p_search, '[[:space:]().+-]', '', 'g') AS phone
  ), matched AS MATERIALIZED (
    SELECT u.id, u.created_at FROM public.users AS u CROSS JOIN search AS s
    WHERE (p_role IS NULL OR u.role = p_role)
    AND (p_status IS NULL OR u.status = p_status)
    AND (s.term = '' OR strpos(lower(u.full_name), s.term) > 0
      OR strpos(lower(u.email), s.term) > 0
      OR (s.phone ~ '^[0-9]+$'
        AND strpos(regexp_replace(coalesce(u.phone, ''), '[^0-9]', '', 'g'), s.phone) > 0))
  ), totals AS (
    SELECT count(*) AS total, greatest(1, least(p_page, (count(*) + 3) / 4)) AS page
    FROM matched
  ), picked AS (
    SELECT id FROM matched ORDER BY created_at DESC NULLS LAST, id DESC
    LIMIT 4 OFFSET (SELECT (page - 1) * 4 FROM totals)
  ), items AS (
    SELECT u.id, u.full_name, u.email, u.phone, u.role, u.status, u.created_at,
           (SELECT count(*) FROM public.orders AS o WHERE o.user_id = u.id) AS order_count
    FROM picked JOIN public.users AS u USING (id)
  )
  SELECT jsonb_build_object('total', total, 'page', page, 'data', coalesce(
    (SELECT jsonb_agg(items ORDER BY items.created_at DESC NULLS LAST, items.id DESC) FROM items),
    '[]'::jsonb
  )) FROM totals;
$$;

CREATE OR REPLACE FUNCTION public.admin_list_support(p_page integer, p_search text)
RETURNS jsonb
LANGUAGE sql STABLE SECURITY INVOKER SET search_path = ''
AS $$
  WITH matched AS MATERIALIZED (
    SELECT u.id, latest.id AS message_id, latest.created_at FROM public.users AS u
    JOIN LATERAL (
      SELECT m.id, m.created_at FROM public.chat_support_logs AS m WHERE m.user_id = u.id
      ORDER BY m.created_at DESC NULLS LAST, m.id DESC LIMIT 1
    ) AS latest ON true
    WHERE p_search = '' OR strpos(lower(u.full_name), lower(p_search)) > 0
      OR strpos(lower(u.email), lower(p_search)) > 0
  ), totals AS (
    SELECT count(*) AS total, greatest(1, least(p_page, (count(*) + 19) / 20)) AS page
    FROM matched
  ), picked AS (
    SELECT * FROM matched ORDER BY created_at DESC NULLS LAST, id
    LIMIT 20 OFFSET (SELECT (page - 1) * 20 FROM totals)
  ), items AS (
    SELECT picked.id, u.full_name, u.email, m.message AS preview, picked.created_at,
           (buyer.admin_resolved_at IS NOT NULL) AS resolved
    FROM picked
    JOIN public.users AS u ON u.id = picked.id
    JOIN public.chat_support_logs AS m ON m.id = picked.message_id
    LEFT JOIN LATERAL (
      SELECT c.admin_resolved_at FROM public.chat_support_logs AS c
      WHERE c.user_id = picked.id AND c.sender_type = 'user'
      ORDER BY c.created_at DESC NULLS LAST, c.id DESC LIMIT 1
    ) AS buyer ON true
  )
  SELECT jsonb_build_object('total', total, 'page', page, 'data', coalesce(
    (SELECT jsonb_agg(items ORDER BY items.created_at DESC NULLS LAST, items.id) FROM items),
    '[]'::jsonb
  )) FROM totals;
$$;

REVOKE ALL ON FUNCTION public.admin_list_orders(integer,text,text,text),
  public.admin_list_users(integer,text,text,text), public.admin_list_support(integer,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_orders(integer,text,text,text),
  public.admin_list_users(integer,text,text,text), public.admin_list_support(integer,text)
  TO service_role;
NOTIFY pgrst, 'reload schema';

COMMIT;
