-- =====================================================================
--  سوق المشاريع — لوحة المشرف الجديدة
-- ---------------------------------------------------------------------
--  1) الدعم الفني صار محادثة (جدول support_messages):
--     - التاجر يرد مرة وحدة، وبعدها ينتظر رد الإدارة، وهكذا.
--     - التذكرة المغلقة ما ينرد عليها (يفتح تذكرة جديدة).
--     - الرسائل والردود القديمة تنتقل للمحادثة تلقائياً.
--  2) بحث المشرف: بالاسم، رقم المشروع، رقم الهاتف، إيميل صاحبه،
--     اسم منتج، أو رقم طلب.
--  3) بيانات صاحب المشروع (إيميله، متى سجل، آخر دخول) للمشرف بس.
--  4) ملاحظات المشرف الخاصة على كل مشروع (التاجر ما يشوفها).
--  5) أرقام لوحة المعلومات والمهام في طلب واحد.
--
--  ما يحذف أي بيانات. شغّله كامل مرة وحدة، وأرسل لي نتيجة آخر استعلام.
-- =====================================================================
BEGIN;

-- ---------------------------------------------------------------------
--  1) محادثة الدعم
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.support_messages (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  ticket_id   bigint NOT NULL REFERENCES public.support_tickets(id) ON DELETE CASCADE,
  sender      text   NOT NULL CHECK (sender IN ('merchant', 'admin')),
  body        text   NOT NULL CHECK (length(btrim(body)) BETWEEN 1 AND 4000),
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS support_messages_ticket_idx ON public.support_messages (ticket_id, created_at);

ALTER TABLE public.support_tickets ADD COLUMN IF NOT EXISTS last_sender text;
ALTER TABLE public.support_tickets ADD COLUMN IF NOT EXISTS last_message_at timestamptz;

ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS support_messages_read ON public.support_messages;
CREATE POLICY support_messages_read ON public.support_messages
  FOR SELECT TO authenticated
  USING (
    public.is_admin()
    OR EXISTS (SELECT 1 FROM public.support_tickets t JOIN public.projects p ON p.id = t.project_id
                WHERE t.id = support_messages.ticket_id AND p.owner_user_id = auth.uid())
  );
-- الكتابة من الدوال تحت بس
REVOKE INSERT, UPDATE, DELETE ON public.support_messages FROM anon, authenticated;
GRANT SELECT ON public.support_messages TO authenticated;

-- نقل الرسائل والردود القديمة (مرة وحدة)
INSERT INTO public.support_messages (ticket_id, sender, body, created_at)
SELECT t.id, 'merchant', left(t.message, 4000), coalesce(t.created_at, now())
  FROM public.support_tickets t
 WHERE btrim(coalesce(t.message, '')) <> ''
   AND NOT EXISTS (SELECT 1 FROM public.support_messages m WHERE m.ticket_id = t.id);

INSERT INTO public.support_messages (ticket_id, sender, body, created_at)
SELECT t.id, 'admin', left(t.admin_reply, 4000), greatest(coalesce(t.updated_at, t.created_at, now()), coalesce(t.created_at, now()) + interval '1 second')
  FROM public.support_tickets t
 WHERE btrim(coalesce(t.admin_reply, '')) <> ''
   AND NOT EXISTS (SELECT 1 FROM public.support_messages m WHERE m.ticket_id = t.id AND m.sender = 'admin');

UPDATE public.support_tickets t
   SET last_sender = x.sender, last_message_at = x.created_at
  FROM (SELECT DISTINCT ON (ticket_id) ticket_id, sender, created_at
          FROM public.support_messages ORDER BY ticket_id, created_at DESC, id DESC) x
 WHERE x.ticket_id = t.id AND t.last_sender IS NULL;

-- تذكرة جديدة من التاجر: رسالتها الأولى تدخل المحادثة
CREATE OR REPLACE FUNCTION public.support_ticket_before_insert()
RETURNS trigger LANGUAGE plpgsql SET search_path = public, pg_temp AS $$
BEGIN
  NEW.last_sender := 'merchant';
  NEW.last_message_at := now();
  NEW.status := 'open';
  NEW.admin_reply := NULL;
  RETURN NEW;
END; $$;

CREATE OR REPLACE FUNCTION public.support_ticket_after_insert()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF btrim(coalesce(NEW.message, '')) <> '' THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (NEW.id, 'merchant', left(NEW.message, 4000));
  END IF;
  RETURN NULL;
END; $$;

DROP TRIGGER IF EXISTS support_ticket_before_insert ON public.support_tickets;
CREATE TRIGGER support_ticket_before_insert BEFORE INSERT ON public.support_tickets
  FOR EACH ROW EXECUTE FUNCTION public.support_ticket_before_insert();
DROP TRIGGER IF EXISTS support_ticket_after_insert ON public.support_tickets;
CREATE TRIGGER support_ticket_after_insert AFTER INSERT ON public.support_tickets
  FOR EACH ROW EXECUTE FUNCTION public.support_ticket_after_insert();

-- رد التاجر: مرة وحدة لين ترد الإدارة
CREATE OR REPLACE FUNCTION public.merchant_reply_ticket(p_ticket bigint, p_body text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  t record;
BEGIN
  SELECT st.id, st.status, st.last_sender, p.owner_user_id INTO t
    FROM public.support_tickets st JOIN public.projects p ON p.id = st.project_id
   WHERE st.id = p_ticket;
  IF NOT FOUND OR t.owner_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF t.status = 'closed' THEN
    RAISE EXCEPTION 'ticket_closed' USING ERRCODE = 'P0001';
  END IF;
  IF t.last_sender = 'merchant' THEN
    RAISE EXCEPTION 'wait_for_admin' USING ERRCODE = 'P0001';
  END IF;
  IF btrim(coalesce(p_body, '')) = '' THEN
    RAISE EXCEPTION 'empty_message' USING ERRCODE = 'P0001';
  END IF;
  INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'merchant', left(btrim(p_body), 4000));
  UPDATE public.support_tickets
     SET last_sender = 'merchant', last_message_at = now(), updated_at = now(), status = 'open'
   WHERE id = p_ticket;
END; $$;
REVOKE ALL ON FUNCTION public.merchant_reply_ticket(bigint, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.merchant_reply_ticket(bigint, text) TO authenticated;

-- رد المشرف (والحالة)
CREATE OR REPLACE FUNCTION public.admin_reply_ticket(p_ticket bigint, p_body text, p_status text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  has_body boolean := btrim(coalesce(p_body, '')) <> '';
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF p_status IS NOT NULL AND p_status NOT IN ('open', 'in_progress', 'closed') THEN
    RAISE EXCEPTION 'bad_status' USING ERRCODE = 'P0001';
  END IF;
  IF has_body THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'admin', left(btrim(p_body), 4000));
  END IF;
  UPDATE public.support_tickets
     SET last_sender     = CASE WHEN has_body THEN 'admin' ELSE last_sender END,
         last_message_at = CASE WHEN has_body THEN now() ELSE last_message_at END,
         admin_reply     = CASE WHEN has_body THEN left(btrim(p_body), 4000) ELSE admin_reply END,
         status          = coalesce(p_status, CASE WHEN has_body THEN 'in_progress' ELSE status END),
         updated_at      = now()
   WHERE id = p_ticket;
END; $$;
REVOKE ALL ON FUNCTION public.admin_reply_ticket(bigint, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reply_ticket(bigint, text, text) TO authenticated;

-- ---------------------------------------------------------------------
--  2) بحث المشرف
-- ---------------------------------------------------------------------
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
    SELECT p.id, 'الاسم', 2 FROM public.projects p
     WHERE p.name_ar ILIKE pat OR p.name_en ILIKE pat
    UNION ALL
    SELECT c.project_id, 'رقم الهاتف', 3 FROM public.contacts c
     WHERE length(digs) >= 4
       AND (regexp_replace(coalesce(c.whatsapp, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%'
         OR regexp_replace(coalesce(c.phone, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%')
    UNION ALL
    SELECT p.id, 'إيميل صاحب المشروع', 4 FROM public.projects p JOIN auth.users u ON u.id = p.owner_user_id
     WHERE u.email ILIKE pat
    UNION ALL
    SELECT c.project_id, 'بيانات التواصل', 5 FROM public.contacts c
     WHERE c.email ILIKE pat OR c.instagram ILIKE pat OR c.website ILIKE pat OR c.tiktok ILIKE pat OR c.snapchat ILIKE pat
    UNION ALL
    SELECT pr.project_id, 'منتج: ' || pr.name_ar, 6 FROM public.products pr
     WHERE pr.name_ar ILIKE pat OR pr.name_en ILIKE pat
    UNION ALL
    SELECT o.project_id, 'طلب ' || o.order_number, 7 FROM public.admin_order_logs o
     WHERE o.order_number ILIKE pat
        OR (length(digs) >= 4 AND regexp_replace(coalesce(o.customer_whatsapp, ''), '[^0-9]', '', 'g') LIKE '%' || digs || '%')
  ) x
  WHERE x.pid IS NOT NULL
  ORDER BY x.pid, x.rank
  LIMIT 200;
END; $$;
REVOKE ALL ON FUNCTION public.admin_search_projects(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_search_projects(text) TO authenticated;

-- ---------------------------------------------------------------------
--  3) بيانات صاحب المشروع
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_project_owner(p_id bigint)
RETURNS TABLE (email text, signed_up_at timestamptz, email_confirmed_at timestamptz, last_sign_in_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  SELECT u.email::text, u.created_at, u.email_confirmed_at, u.last_sign_in_at
    FROM public.projects p JOIN auth.users u ON u.id = p.owner_user_id
   WHERE p.id = p_id;
END; $$;
REVOKE ALL ON FUNCTION public.admin_project_owner(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_project_owner(bigint) TO authenticated;

-- ---------------------------------------------------------------------
--  4) ملاحظات المشرف
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.project_admin_notes (
  project_id bigint PRIMARY KEY REFERENCES public.projects(id) ON DELETE CASCADE,
  notes      text,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.project_admin_notes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS project_admin_notes_admin ON public.project_admin_notes;
CREATE POLICY project_admin_notes_admin ON public.project_admin_notes
  FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());
GRANT SELECT, INSERT, UPDATE, DELETE ON public.project_admin_notes TO authenticated;

-- ---------------------------------------------------------------------
--  5) لوحة المعلومات: الأرقام والمهام وآخر النشاط
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_overview()
RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  r jsonb;
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;

  SELECT jsonb_build_object(
    'now', now(),
    'stats', jsonb_build_object(
      'projects_total',    (SELECT count(*) FROM projects WHERE status <> 'deleted'),
      'projects_live',     (SELECT count(*) FROM projects WHERE status = 'active'),
      'projects_new_7d',   (SELECT count(*) FROM projects WHERE created_at > now() - interval '7 days'),
      'projects_new_prev', (SELECT count(*) FROM projects WHERE created_at > now() - interval '14 days' AND created_at <= now() - interval '7 days'),
      'in_trial',          (SELECT count(*) FROM projects WHERE approved_at IS NULL AND trial_end_date IS NOT NULL AND status <> 'deleted'),
      'approved',          (SELECT count(*) FROM projects WHERE approved_at IS NOT NULL AND status <> 'deleted'),
      'licensed',          (SELECT count(*) FROM projects WHERE license_status = 'license_approved' AND status <> 'deleted'),
      'featured',          (SELECT count(*) FROM projects WHERE is_featured AND status = 'active'),
      'suspended',         (SELECT count(*) FROM projects WHERE status = 'suspended'),
      'hidden_deleted',    (SELECT count(*) FROM projects WHERE status = 'deleted'),
      'products',          (SELECT count(*) FROM products pr JOIN projects p ON p.id = pr.project_id WHERE p.status = 'active'),
      'deals',             (SELECT count(*) FROM deals d JOIN projects p ON p.id = d.project_id WHERE p.status = 'active'),
      'orders_7d',         (SELECT count(*) FROM admin_order_logs WHERE created_at > now() - interval '7 days'),
      'orders_prev',       (SELECT count(*) FROM admin_order_logs WHERE created_at > now() - interval '14 days' AND created_at <= now() - interval '7 days'),
      'orders_30d',        (SELECT count(*) FROM admin_order_logs WHERE created_at > now() - interval '30 days'),
      'orders_open',       (SELECT count(*) FROM admin_order_logs WHERE coalesce(status, 'جديد') IN ('جديد', 'قيد التجهيز')),
      'tickets_waiting',   (SELECT count(*) FROM support_tickets WHERE status <> 'closed' AND last_sender = 'merchant'),
      'tickets_open',      (SELECT count(*) FROM support_tickets WHERE status <> 'closed'),
      'licenses_pending',  (SELECT count(*) FROM projects WHERE license_status = 'license_uploaded' AND status <> 'deleted'),
      'feedback_pending',  (SELECT count(*) FROM feedbacks WHERE status = 'pending'),
      'expired_30d',       (SELECT count(*) FROM expired_projects_log WHERE deleted_at > now() - interval '30 days'),
      'avg_reply_hours',   (SELECT round(avg(extract(epoch FROM (a.first_admin - t.created_at)) / 3600)::numeric, 1)
                              FROM support_tickets t
                              JOIN LATERAL (SELECT min(m.created_at) AS first_admin FROM support_messages m
                                             WHERE m.ticket_id = t.id AND m.sender = 'admin') a ON a.first_admin IS NOT NULL
                             WHERE t.created_at > now() - interval '30 days')
    ),
    'orders_by_status', (SELECT coalesce(jsonb_object_agg(s, n), '{}'::jsonb) FROM (
        SELECT coalesce(status, 'جديد') AS s, count(*) AS n FROM admin_order_logs
         WHERE created_at > now() - interval '30 days' GROUP BY 1) z),
    'weekly_projects', (SELECT jsonb_agg(jsonb_build_object('week', w::date, 'n',
        (SELECT count(*) FROM projects p WHERE p.created_at >= w AND p.created_at < w + interval '7 days')) ORDER BY w)
        FROM generate_series(date_trunc('week', now()) - interval '7 weeks', date_trunc('week', now()), interval '1 week') w),
    'daily_orders', (SELECT jsonb_agg(jsonb_build_object('day', d::date, 'n',
        (SELECT count(*) FROM admin_order_logs o WHERE o.created_at >= d AND o.created_at < d + interval '1 day')) ORDER BY d)
        FROM generate_series(date_trunc('day', now()) - interval '13 days', date_trunc('day', now()), interval '1 day') d),
    'top_projects', (SELECT coalesce(jsonb_agg(z ORDER BY z.n DESC), '[]'::jsonb) FROM (
        SELECT o.project_id AS id, max(p.name_ar) AS name, count(*) AS n
          FROM admin_order_logs o JOIN projects p ON p.id = o.project_id
         WHERE o.created_at > now() - interval '30 days'
         GROUP BY o.project_id ORDER BY count(*) DESC LIMIT 5) z),
    'tasks', jsonb_build_object(
      'licenses', (SELECT coalesce(jsonb_agg(z ORDER BY z.at), '[]'::jsonb) FROM (
          SELECT p.id, p.name_ar AS name, p.license_uploaded_at AS at, p.trial_end_date AS trial_end,
                 (SELECT r.id FROM project_license_requests r WHERE r.project_id = p.id ORDER BY r.created_at DESC LIMIT 1) AS request_id
            FROM projects p WHERE p.license_status = 'license_uploaded' AND p.status <> 'deleted') z),
      'trials', (SELECT coalesce(jsonb_agg(z ORDER BY z.trial_end), '[]'::jsonb) FROM (
          SELECT p.id, p.name_ar AS name, p.trial_end_date AS trial_end, p.license_status AS license,
                 (SELECT count(*) FROM products pr WHERE pr.project_id = p.id) AS products
            FROM projects p WHERE p.approved_at IS NULL AND p.trial_end_date IS NOT NULL
             AND p.trial_end_date < now() + interval '3 days' AND p.status <> 'deleted') z),
      'tickets', (SELECT coalesce(jsonb_agg(z ORDER BY z.at), '[]'::jsonb) FROM (
          SELECT t.id, t.project_id, p.name_ar AS name, t.subject, t.last_message_at AS at,
                 (SELECT left(m.body, 120) FROM support_messages m WHERE m.ticket_id = t.id ORDER BY m.created_at DESC, m.id DESC LIMIT 1) AS preview,
                 (SELECT count(*) FROM support_messages m WHERE m.ticket_id = t.id) AS messages
            FROM support_tickets t JOIN projects p ON p.id = t.project_id
           WHERE t.status <> 'closed' AND t.last_sender = 'merchant') z),
      'new_projects', (SELECT coalesce(jsonb_agg(z ORDER BY z.at DESC), '[]'::jsonb) FROM (
          SELECT p.id, p.name_ar AS name, p.created_at AS at, p.emirate, p.category_ar AS category,
                 (SELECT count(*) FROM products pr WHERE pr.project_id = p.id) AS products
            FROM projects p WHERE p.created_at > now() - interval '7 days' AND p.status <> 'deleted') z),
      'feedbacks', (SELECT coalesce(jsonb_agg(z ORDER BY z.at), '[]'::jsonb) FROM (
          SELECT f.id, f.type, left(f.message, 140) AS message, f.created_at AS at, f.target_type, f.target_id
            FROM feedbacks f WHERE f.status = 'pending' LIMIT 20) z),
      'empty_stores', (SELECT coalesce(jsonb_agg(z ORDER BY z.at), '[]'::jsonb) FROM (
          SELECT p.id, p.name_ar AS name, p.created_at AS at
            FROM projects p
           WHERE p.status = 'active' AND p.created_at < now() - interval '2 days'
             AND NOT EXISTS (SELECT 1 FROM products pr WHERE pr.project_id = p.id) LIMIT 20) z)
    ),
    'activity', (SELECT coalesce(jsonb_agg(z ORDER BY z.at DESC), '[]'::jsonb) FROM (
        (SELECT 'project' AS kind, p.id AS project_id, p.name_ar AS name, p.created_at AS at, NULL::text AS extra
           FROM projects p WHERE p.created_at IS NOT NULL ORDER BY p.created_at DESC LIMIT 8)
        UNION ALL
        (SELECT 'order', o.project_id, o.project_name, o.created_at, o.order_number
           FROM admin_order_logs o ORDER BY o.created_at DESC LIMIT 8)
        UNION ALL
        (SELECT 'license', p.id, p.name_ar, p.license_uploaded_at, p.license_status
           FROM projects p WHERE p.license_uploaded_at IS NOT NULL ORDER BY p.license_uploaded_at DESC LIMIT 6)
        UNION ALL
        (SELECT 'message_' || m.sender, t.project_id, p.name_ar, m.created_at, t.subject
           FROM support_messages m JOIN support_tickets t ON t.id = m.ticket_id JOIN projects p ON p.id = t.project_id
          ORDER BY m.created_at DESC LIMIT 8)
        UNION ALL
        (SELECT 'removed', e.project_id, e.name_ar, e.deleted_at, e.reason
           FROM expired_projects_log e ORDER BY e.deleted_at DESC LIMIT 5)
        ORDER BY at DESC LIMIT 20) z)
  ) INTO r;
  RETURN r;
END; $$;
REVOKE ALL ON FUNCTION public.admin_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_overview() TO authenticated;

NOTIFY pgrst, 'reload schema';

-- التقرير
SELECT
  (SELECT count(*) FROM public.support_messages)                         AS messages_moved,
  (SELECT count(*) FROM public.support_tickets WHERE last_sender IS NULL) AS tickets_without_messages,
  (SELECT count(*) FROM pg_proc WHERE proname IN ('merchant_reply_ticket', 'admin_reply_ticket', 'admin_search_projects',
                                                  'admin_project_owner', 'admin_overview'))  AS new_functions_should_be_5;

COMMIT;
