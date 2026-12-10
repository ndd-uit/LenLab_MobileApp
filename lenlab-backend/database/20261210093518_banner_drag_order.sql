-- Save the complete banner order atomically. Do not overwrite a newer order.
CREATE OR REPLACE FUNCTION public.admin_reorder_banners(p_ids uuid[], p_expected jsonb)
RETURNS text LANGUAGE plpgsql SECURITY INVOKER SET search_path = '' AS $$
DECLARE
  actual jsonb;
  expected jsonb;
  count_ids integer := cardinality(p_ids);
BEGIN
  IF count_ids IS NULL OR count_ids < 1 OR count_ids > 1000
     OR array_position(p_ids, NULL) IS NOT NULL
     OR (SELECT count(DISTINCT id) FROM unnest(p_ids) AS id) <> count_ids THEN
    RAISE EXCEPTION 'Invalid banner ids' USING ERRCODE = '22023';
  END IF;
  IF jsonb_typeof(p_expected) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'Invalid banner snapshot' USING ERRCODE = '22023';
  END IF;
  IF jsonb_array_length(p_expected) <> count_ids THEN
    RAISE EXCEPTION 'Invalid banner snapshot' USING ERRCODE = '22023';
  END IF;

  -- Block concurrent inserts/deletes/edits while validating this small list.
  LOCK TABLE public.banners IN SHARE ROW EXCLUSIVE MODE;
  IF (SELECT count(*) FROM public.banners) <> count_ids
     OR EXISTS (SELECT id FROM public.banners EXCEPT SELECT unnest(p_ids)) THEN
    RETURN 'changed';
  END IF;

  SELECT jsonb_agg(jsonb_build_object('id', b.id, 'sort_order', b.sort_order) ORDER BY b.id)
    INTO actual FROM public.banners AS b;
  SELECT jsonb_agg(jsonb_build_object('id', e.id, 'sort_order', e.sort_order) ORDER BY e.id)
    INTO expected FROM jsonb_to_recordset(p_expected) AS e(id uuid, sort_order integer);
  IF actual IS DISTINCT FROM expected THEN RETURN 'changed'; END IF;

  UPDATE public.banners AS b SET sort_order = (position.ordinality - 1)::integer
    FROM unnest(p_ids) WITH ORDINALITY AS position(id, ordinality)
    WHERE b.id = position.id;
  RETURN 'updated';
END;
$$;
REVOKE ALL ON FUNCTION public.admin_reorder_banners(uuid[], jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reorder_banners(uuid[], jsonb) TO service_role;
