-- =====================================================================
--  سوق المشاريع — رقم التذكرة وربطها بتذكرة سابقة
-- ---------------------------------------------------------------------
--  - التاجر يشوف رقم كل تذكرة (#12)، ولما يفتح تذكرة جديدة يقدر يختار
--    "متابعة لتذكرة سابقة" من تذاكره هو بس.
--  - المشرف يشوف "متابعة للتذكرة #12" ويفتحها بضغطة.
--  - بحث المشرف يلقى المشروع برقم التذكرة بعد.
--  ما يحذف أي بيانات. شغّله كامل مرة وحدة.
-- =====================================================================
BEGIN;

ALTER TABLE public.support_tickets
  ADD COLUMN IF NOT EXISTS related_ticket_id bigint REFERENCES public.support_tickets(id) ON DELETE SET NULL;

-- التذكرة الجديدة: نفس السابق + التذكرة المرتبطة لازم تكون من نفس المشروع
CREATE OR REPLACE FUNCTION public.support_ticket_before_insert()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  NEW.last_sender := 'merchant';
  NEW.last_message_at := now();
  NEW.status := 'open';
  NEW.admin_reply := NULL;
  IF NEW.related_ticket_id IS NOT NULL AND NOT EXISTS (
       SELECT 1 FROM public.support_tickets t
        WHERE t.id = NEW.related_ticket_id AND t.project_id = NEW.project_id) THEN
    NEW.related_ticket_id := NULL;
  END IF;
  RETURN NEW;
END; $$;

-- البحث: نفس السابق + رقم التذكرة
CREATE OR REPLACE FUNCTION public.admin_search_projects(q text)
RETURNS TABLE (project_id bigint, matched text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  s    text := btrim(coalesce(q, ''));
  pat  text;
  digs text;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF s = '' THEN RETURN; END IF;
  pat  := '%' || replace(replace(replace(s, '\', '\\'), '%', '\%'), '_', '\_') || '%';
  digs := regexp_replace(s, '[^0-9]', '', 'g');

  RETURN QUERY
  SELECT DISTINCT ON (x.pid) x.pid, x.why FROM (
    SELECT p.id AS pid, 'رقم المشروع'::text AS why, 1 AS rank FROM public.projects p
     WHERE s ~ '^#?[0-9]{1,15}$' AND p.id = digs::bigint
    UNION ALL
    SELECT t.project_id, 'تذكرة #' || t.id, 2 FROM public.support_tickets t
     WHERE s ~ '^(#|تذكرة\s*#?)?[0-9]{1,15}$' AND t.id = digs::bigint
    UNION ALL
    SELECT p.id, 'الاسم', 3 FROM public.projects p
     WHERE p.name_ar ILIKE pat OR p.name_en ILIKE pat
    UNION ALL
    SELECT c.project_id, 'رقم الهاتف', 4 FROM public.contacts c
     WHERE length(digs) >= 4
       AND (regexp_replace(coalesce(c.whatsapp, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%'
         OR regexp_replace(coalesce(c.phone, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%')
    UNION ALL
    SELECT p.id, 'إيميل صاحب المشروع', 5 FROM public.projects p JOIN auth.users u ON u.id = p.owner_user_id
     WHERE u.email ILIKE pat
    UNION ALL
    SELECT c.project_id, 'بيانات التواصل', 6 FROM public.contacts c
     WHERE c.email ILIKE pat OR c.instagram ILIKE pat OR c.website ILIKE pat OR c.tiktok ILIKE pat OR c.snapchat ILIKE pat
    UNION ALL
    SELECT pr.project_id, 'منتج: ' || pr.name_ar, 7 FROM public.products pr
     WHERE pr.name_ar ILIKE pat OR pr.name_en ILIKE pat
    UNION ALL
    SELECT o.project_id, 'طلب ' || o.order_number, 8 FROM public.admin_order_logs o
     WHERE o.order_number ILIKE pat
        OR (length(digs) >= 4 AND regexp_replace(coalesce(o.customer_whatsapp, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%')
  ) x
  WHERE x.pid IS NOT NULL
  ORDER BY x.pid, x.rank
  LIMIT 200;
END; $$;
REVOKE ALL ON FUNCTION public.admin_search_projects(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_search_projects(text) TO authenticated;

NOTIFY pgrst, 'reload schema';

SELECT
  (SELECT count(*) FROM information_schema.columns
    WHERE table_name = 'support_tickets' AND column_name = 'related_ticket_id') AS related_column_ok,
  (SELECT max(id) FROM public.support_tickets) AS last_ticket_number;

COMMIT;
