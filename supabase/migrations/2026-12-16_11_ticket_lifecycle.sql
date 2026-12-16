-- =====================================================================
--  سوق المشاريع — دورة التذكرة (مراجعة كاملة)
-- ---------------------------------------------------------------------
--  الحالة صارت تتغير تلقائياً حسب مين كتب آخر رسالة، مو يدوي:
--    open         = التاجر كتب آخر شي ← تنتظر رد الدعم
--    in_progress  = الدعم رد ← تنتظر رد التاجر (يقدر يرد)
--    closed       = مغلقة (المشرف أغلقها، أو التاجر قال انحلت،
--                   أو ما رد التاجر 7 أيام بعد رد الدعم)
--  - كل تغيير (إغلاق، إعادة فتح) ينكتب في المحادثة كسطر من النظام.
--  - أي تعديل قديم على التذكرة (من صفحة قديمة محفوظة في المتصفح)
--    يتحول لرسالة صحيحة بدل ما يخرب الحالة.
--  - التاجر ما يقدر يعدل التذكرة مباشرة، بس من الدوال.
--  ما يحذف أي بيانات. شغّله كامل مرة وحدة، وأرسل لي نتيجة آخر استعلام.
-- =====================================================================
BEGIN;

-- رسائل النظام
ALTER TABLE public.support_messages DROP CONSTRAINT IF EXISTS support_messages_sender_check;
ALTER TABLE public.support_messages ADD CONSTRAINT support_messages_sender_check
  CHECK (sender IN ('merchant', 'admin', 'system'));

-- ترتيب الحالات الحالية: المفتوحة تتبع مين كتب آخر شي
UPDATE public.support_tickets
   SET status = CASE WHEN last_sender = 'admin' THEN 'in_progress' ELSE 'open' END
 WHERE status <> 'closed'
   AND status IS DISTINCT FROM (CASE WHEN last_sender = 'admin' THEN 'in_progress' ELSE 'open' END);

-- ---------------------------------------------------------------------
--  حارس التذكرة: التعديل من الدوال بس، والتعديل القديم يتحول لرسالة
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.support_ticket_before_update()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
BEGIN
  IF current_setting('souq.ticket_rpc', true) = 'on' THEN
    RETURN NEW;  -- من دوال التذاكر نفسها
  END IF;
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  -- مشرف من صفحة قديمة: الرد يدخل المحادثة والحالة تمشي صح
  IF NEW.admin_reply IS DISTINCT FROM OLD.admin_reply AND btrim(coalesce(NEW.admin_reply, '')) <> '' THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (NEW.id, 'admin', left(btrim(NEW.admin_reply), 4000));
    NEW.last_sender := 'admin';
    NEW.last_message_at := now();
    IF NEW.status <> 'closed' THEN NEW.status := 'in_progress'; END IF;
  ELSIF NEW.status IS DISTINCT FROM OLD.status AND NEW.status <> 'closed' THEN
    NEW.status := CASE WHEN NEW.last_sender = 'admin' THEN 'in_progress' ELSE 'open' END;
  END IF;
  IF NEW.status = 'closed' AND OLD.status <> 'closed' THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (NEW.id, 'system', 'closed_by_admin');
  END IF;
  NEW.updated_at := now();
  RETURN NEW;
END; $$;
DROP TRIGGER IF EXISTS support_ticket_before_update ON public.support_tickets;
CREATE TRIGGER support_ticket_before_update BEFORE UPDATE ON public.support_tickets
  FOR EACH ROW EXECUTE FUNCTION public.support_ticket_before_update();

-- ---------------------------------------------------------------------
--  رد التاجر: مرة وحدة لين يرد الدعم
-- ---------------------------------------------------------------------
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
  PERFORM set_config('souq.ticket_rpc', 'on', true);
  INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'merchant', left(btrim(p_body), 4000));
  UPDATE public.support_tickets
     SET last_sender = 'merchant', last_message_at = now(), updated_at = now(), status = 'open'
   WHERE id = p_ticket;
  PERFORM set_config('souq.ticket_rpc', 'off', true);
END; $$;
REVOKE ALL ON FUNCTION public.merchant_reply_ticket(bigint, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.merchant_reply_ticket(bigint, text) TO authenticated;

-- التاجر يقفل تذكرته بنفسه (انحلت مشكلته)
CREATE OR REPLACE FUNCTION public.merchant_close_ticket(p_ticket bigint)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  t record;
BEGIN
  SELECT st.id, st.status, p.owner_user_id INTO t
    FROM public.support_tickets st JOIN public.projects p ON p.id = st.project_id
   WHERE st.id = p_ticket;
  IF NOT FOUND OR t.owner_user_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  IF t.status = 'closed' THEN RETURN; END IF;
  PERFORM set_config('souq.ticket_rpc', 'on', true);
  INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'system', 'closed_by_merchant');
  UPDATE public.support_tickets SET status = 'closed', updated_at = now() WHERE id = p_ticket;
  PERFORM set_config('souq.ticket_rpc', 'off', true);
END; $$;
REVOKE ALL ON FUNCTION public.merchant_close_ticket(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.merchant_close_ticket(bigint) TO authenticated;

-- ---------------------------------------------------------------------
--  المشرف: رد، إغلاق، أو إعادة فتح (الحالة تتحدد تلقائياً)
--  p_action: 'reply' (رد) | 'close' (إغلاق، ومعه رد اختياري) | 'reopen'
-- ---------------------------------------------------------------------
DROP FUNCTION IF EXISTS public.admin_reply_ticket(bigint, text, text);
CREATE OR REPLACE FUNCTION public.admin_reply_ticket(p_ticket bigint, p_body text, p_action text DEFAULT 'reply')
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  has_body boolean := btrim(coalesce(p_body, '')) <> '';
  cur      text;
  act      text := coalesce(p_action, 'reply');
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'not_allowed' USING ERRCODE = '42501';
  END IF;
  -- الأسماء القديمة للحالات (من صفحة قديمة)
  act := CASE act WHEN 'closed' THEN 'close' WHEN 'open' THEN 'reopen' WHEN 'in_progress' THEN 'reply' ELSE act END;
  IF act NOT IN ('reply', 'close', 'reopen') THEN
    RAISE EXCEPTION 'bad_action' USING ERRCODE = 'P0001';
  END IF;
  IF act = 'reply' AND NOT has_body THEN
    RAISE EXCEPTION 'empty_message' USING ERRCODE = 'P0001';
  END IF;
  SELECT status INTO cur FROM public.support_tickets WHERE id = p_ticket FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'not_found' USING ERRCODE = 'P0002';
  END IF;

  PERFORM set_config('souq.ticket_rpc', 'on', true);
  IF cur = 'closed' AND act <> 'close' THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'system', 'reopened_by_admin');
  END IF;
  IF has_body THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'admin', left(btrim(p_body), 4000));
  END IF;
  IF act = 'close' AND cur <> 'closed' THEN
    INSERT INTO public.support_messages (ticket_id, sender, body) VALUES (p_ticket, 'system', 'closed_by_admin');
  END IF;

  UPDATE public.support_tickets
     SET last_sender     = CASE WHEN has_body THEN 'admin' ELSE last_sender END,
         last_message_at = CASE WHEN has_body THEN now() ELSE last_message_at END,
         admin_reply     = CASE WHEN has_body THEN left(btrim(p_body), 4000) ELSE admin_reply END,
         status          = CASE
                             WHEN act = 'close' THEN 'closed'
                             WHEN (CASE WHEN has_body THEN 'admin' ELSE last_sender END) = 'admin' THEN 'in_progress'
                             ELSE 'open'
                           END,
         updated_at      = now()
   WHERE id = p_ticket;
  PERFORM set_config('souq.ticket_rpc', 'off', true);
END; $$;
REVOKE ALL ON FUNCTION public.admin_reply_ticket(bigint, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_reply_ticket(bigint, text, text) TO authenticated;

-- ---------------------------------------------------------------------
--  إغلاق تلقائي: الدعم رد والتاجر ما رد 7 أيام
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.close_stale_tickets()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE
  n integer;
BEGIN
  PERFORM set_config('souq.ticket_rpc', 'on', true);
  WITH stale AS (
    UPDATE public.support_tickets
       SET status = 'closed', updated_at = now()
     WHERE status = 'in_progress' AND last_sender = 'admin'
       AND last_message_at < now() - interval '7 days'
    RETURNING id
  )
  INSERT INTO public.support_messages (ticket_id, sender, body)
  SELECT id, 'system', 'closed_no_reply' FROM stale;
  GET DIAGNOSTICS n = ROW_COUNT;
  PERFORM set_config('souq.ticket_rpc', 'off', true);
  RETURN n;
END; $$;
REVOKE ALL ON FUNCTION public.close_stale_tickets() FROM PUBLIC, anon, authenticated;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'close-stale-tickets';
SELECT cron.schedule('close-stale-tickets', '41 * * * *', 'SELECT public.close_stale_tickets()');

NOTIFY pgrst, 'reload schema';

SELECT
  (SELECT count(*) FILTER (WHERE status = 'open')        FROM public.support_tickets) AS waiting_for_support,
  (SELECT count(*) FILTER (WHERE status = 'in_progress') FROM public.support_tickets) AS waiting_for_merchant,
  (SELECT count(*) FILTER (WHERE status = 'closed')      FROM public.support_tickets) AS closed,
  (SELECT count(*) FROM cron.job WHERE jobname = 'close-stale-tickets')                AS auto_close_job_ok;

COMMIT;
