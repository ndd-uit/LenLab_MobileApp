-- A Google identity must map to at most one existing LENLAB user.
CREATE UNIQUE INDEX IF NOT EXISTS users_google_id_unique ON public.users(google_id) WHERE google_id IS NOT NULL;
