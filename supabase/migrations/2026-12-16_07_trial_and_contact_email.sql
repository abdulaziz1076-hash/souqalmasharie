-- =====================================================================
--  سوق المشاريع — الفترة التجريبية + إيميل التواصل
-- ---------------------------------------------------------------------
--  القواعد:
--   1) المشروع الجديد يظهر على طول بعد تأكيد الإيميل (مثل الحين).
--   2) عنده 7 أيام. إذا ما وافق عليه المشرف خلالها، ينحذف تلقائياً
--      (هو ومنتجاته وعروضه وطلباته)، ويُسجَّل اسمه في سجل المحذوفات.
--      الموافقة = اعتماد الرخصة، أو صح "موافقة المشرف" في تعديل المشروع.
--   3) إيميل صاحب المشروع ما يُضاف تلقائياً لبيانات التواصل.
--      يظهر للزوار بس إذا صاحب المشروع كتبه بنفسه في "بيانات التواصل".
--
--  قبل التشغيل: Database ← Extensions ← فعّل pg_cron (لو مو مفعّل).
--  شغّله كامل مرة وحدة في SQL Editor، وأرسل لي نتيجة آخر استعلام.
-- =====================================================================
BEGIN;

-- ---------------------------------------------------------------------
--  1) عمود موافقة المشرف
-- ---------------------------------------------------------------------
ALTER TABLE public.projects ADD COLUMN IF NOT EXISTS approved_at timestamptz;

-- المشاريع القديمة والمعتمدة رخصتها = موافق عليها (ما تنحذف أبداً)
UPDATE public.projects
   SET approved_at = coalesce(license_reviewed_at, created_at, now())
 WHERE approved_at IS NULL
   AND (license_status = 'license_approved' OR trial_end_date IS NULL OR owner_user_id IS NULL);

-- القاعدة جديدة: اللي خلصت فترته من قبل ياخذ 7 أيام من اليوم (ما ينحذف فجأة)
CREATE TEMP TABLE extended_trials ON COMMIT DROP AS
WITH upd AS (
  UPDATE public.projects
     SET trial_end_date = now() + interval '7 days'
   WHERE approved_at IS NULL AND trial_end_date IS NOT NULL AND trial_end_date < now()
  RETURNING id
)
SELECT id FROM upd;

-- لما المشرف يعتمد الرخصة، تنحسب موافقة تلقائياً
CREATE OR REPLACE FUNCTION public.set_approved_on_license()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.license_status = 'license_approved' AND NEW.approved_at IS NULL THEN
    NEW.approved_at := now();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS set_approved_on_license ON public.projects;
CREATE TRIGGER set_approved_on_license
  BEFORE INSERT OR UPDATE OF license_status ON public.projects
  FOR EACH ROW EXECUTE FUNCTION public.set_approved_on_license();

-- الحارس: نفس السابق + approved_at (المشرف بس يغيرها)
CREATE OR REPLACE FUNCTION public.guard_project_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_admin() THEN
    RETURN NEW;
  END IF;

  IF NEW.id                  IS DISTINCT FROM OLD.id
  OR NEW.owner_user_id       IS DISTINCT FROM OLD.owner_user_id
  OR NEW.is_featured         IS DISTINCT FROM OLD.is_featured
  OR NEW.is_paid             IS DISTINCT FROM OLD.is_paid
  OR NEW.display_order       IS DISTINCT FROM OLD.display_order
  OR NEW.is_email_verified   IS DISTINCT FROM OLD.is_email_verified
  OR NEW.trial_end_date      IS DISTINCT FROM OLD.trial_end_date
  OR NEW.created_at          IS DISTINCT FROM OLD.created_at
  OR NEW.license_reviewed_at IS DISTINCT FROM OLD.license_reviewed_at
  OR NEW.rejection_reason    IS DISTINCT FROM OLD.rejection_reason
  OR NEW.status_reason       IS DISTINCT FROM OLD.status_reason
  OR NEW.adra_license        IS DISTINCT FROM OLD.adra_license
  OR NEW.approved_at         IS DISTINCT FROM OLD.approved_at
  THEN
    RAISE EXCEPTION 'غير مسموح بتعديل هذه البيانات' USING ERRCODE = '42501';
  END IF;

  IF NEW.license_status IS DISTINCT FROM OLD.license_status THEN
    IF NOT (NEW.license_status = 'license_uploaded'
            AND OLD.license_status IN ('pending_license', 'license_rejected', 'license_uploaded')) THEN
      RAISE EXCEPTION 'اعتماد الرخصة من صلاحية الإدارة' USING ERRCODE = '42501';
    END IF;
    NEW.license_uploaded_at := now();
  ELSE
    NEW.license_uploaded_at := OLD.license_uploaded_at;
  END IF;

  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT (OLD.status IN ('active', 'disabled')
            AND NEW.status IN ('active', 'disabled', 'deleted')) THEN
      RAISE EXCEPTION 'لا يمكن تغيير حالة المشروع، تواصل مع الإدارة' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

-- ---------------------------------------------------------------------
--  2) سجل المشاريع المحذوفة بعد الفترة التجريبية (للمشرف بس)
-- ---------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.expired_projects_log (
  id             bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  project_id     bigint NOT NULL,
  name_ar        text,
  owner_user_id  uuid,
  owner_email    text,
  created_at     timestamptz,
  trial_end_date timestamptz,
  deleted_at     timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.expired_projects_log ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS expired_log_admin_select ON public.expired_projects_log;
CREATE POLICY expired_log_admin_select ON public.expired_projects_log
  FOR SELECT TO authenticated USING (public.is_admin());
DROP POLICY IF EXISTS expired_log_admin_delete ON public.expired_projects_log;
CREATE POLICY expired_log_admin_delete ON public.expired_projects_log
  FOR DELETE TO authenticated USING (public.is_admin());

-- ---------------------------------------------------------------------
--  3) الحذف التلقائي
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_expired_trials()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  n integer;
BEGIN
  WITH gone AS (
    DELETE FROM public.projects p
     WHERE p.approved_at IS NULL
       AND p.trial_end_date IS NOT NULL
       AND p.trial_end_date < now()
       AND coalesce(p.is_paid, false) = false
    RETURNING p.id, p.name_ar, p.owner_user_id, p.created_at, p.trial_end_date
  )
  INSERT INTO public.expired_projects_log (project_id, name_ar, owner_user_id, owner_email, created_at, trial_end_date)
  SELECT g.id, g.name_ar, g.owner_user_id, u.email, g.created_at, g.trial_end_date
    FROM gone g LEFT JOIN auth.users u ON u.id = g.owner_user_id;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;
REVOKE ALL ON FUNCTION public.delete_expired_trials() FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------
--  4) إنشاء المشروع: بدون إيميل تلقائي في التواصل،
--     واللي انحذف مشروعه بعد الفترة التجريبية ما يقدر ينشئ واحد جديد
--     بنفس الحساب إلا إذا المشرف شال اسمه من السجل.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_project_for_user(p_user_id uuid, p_email text, p jsonb)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  new_id bigint;
BEGIN
  SELECT id INTO new_id FROM public.projects WHERE owner_user_id = p_user_id LIMIT 1;
  IF new_id IS NOT NULL THEN
    RETURN new_id;  -- عنده مشروع من قبل
  END IF;

  IF EXISTS (SELECT 1 FROM public.expired_projects_log WHERE owner_user_id = p_user_id) THEN
    RAISE EXCEPTION 'trial_expired' USING ERRCODE = 'P0003';
  END IF;

  IF p IS NULL OR jsonb_typeof(p) <> 'object' OR btrim(coalesce(p ->> 'name_ar', '')) = '' THEN
    RAISE EXCEPTION 'missing project data' USING ERRCODE = 'P0002';
  END IF;

  INSERT INTO public.projects (
    owner_user_id, name_ar, name_en, emirate,
    description_ar, description_en, long_description_ar, long_description_en,
    category_ar, category_en, coverage, image,
    status, license_status, is_email_verified, trial_end_date,
    is_featured, is_paid, display_order
  ) VALUES (
    p_user_id,
    left(btrim(p ->> 'name_ar'), 120),
    left(btrim(coalesce(nullif(p ->> 'name_en', ''), p ->> 'name_ar')), 120),
    left(btrim(coalesce(p ->> 'emirate', '')), 60),
    left(p ->> 'description_ar', 500),
    left(p ->> 'description_en', 500),
    left(p ->> 'long_description_ar', 3000),
    left(p ->> 'long_description_en', 3000),
    left(p ->> 'category_ar', 60),
    left(p ->> 'category_en', 60),
    coalesce(nullif(left(p ->> 'coverage', 60), ''), 'الإمارة فقط'),
    'images/default.png',
    'active', 'pending_license', true, now() + interval '7 days',
    false, false, 0
  )
  RETURNING id INTO new_id;

  -- الإيميل ما ينضاف هنا: صاحب المشروع يضيفه بنفسه لو يبي يظهر للزوار
  INSERT INTO public.contacts (project_id, whatsapp, instagram)
  VALUES (
    new_id,
    nullif(left(regexp_replace(coalesce(p ->> 'whatsapp', ''), '[^0-9]', '', 'g'), 20), ''),
    nullif(left(btrim(coalesce(p ->> 'instagram', '')), 100), '')
  )
  ON CONFLICT (project_id) DO NOTHING;

  RETURN new_id;
END;
$$;
REVOKE ALL ON FUNCTION public.create_project_for_user(uuid, text, jsonb) FROM PUBLIC, anon, authenticated;

-- الإيميلات اللي انضافت تلقائياً من قبل (نفس إيميل حساب صاحب المشروع) تنشال
CREATE TEMP TABLE cleared_emails ON COMMIT DROP AS
WITH upd AS (
  UPDATE public.contacts c
     SET email = NULL
    FROM public.projects p
    JOIN auth.users u ON u.id = p.owner_user_id
   WHERE c.project_id = p.id
     AND c.email IS NOT NULL
     AND lower(btrim(c.email)) = lower(u.email)
  RETURNING c.project_id
)
SELECT project_id FROM upd;

-- ---------------------------------------------------------------------
--  5) جدولة الحذف: كل ساعة (الدقيقة 17)
-- ---------------------------------------------------------------------
CREATE EXTENSION IF NOT EXISTS pg_cron;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'delete-expired-trials';
SELECT cron.schedule('delete-expired-trials', '17 * * * *', 'SELECT public.delete_expired_trials()');

NOTIFY pgrst, 'reload schema';

-- ---------------------------------------------------------------------
--  التقرير
-- ---------------------------------------------------------------------
SELECT
  (SELECT count(*) FROM public.projects WHERE approved_at IS NOT NULL)                      AS approved_projects,
  (SELECT count(*) FROM public.projects WHERE approved_at IS NULL AND trial_end_date IS NOT NULL) AS in_trial,
  (SELECT string_agg(id || ' ' || name_ar || ' → ' || to_char(trial_end_date AT TIME ZONE 'Asia/Dubai', 'YYYY-MM-DD HH24:MI'), ' | ' ORDER BY trial_end_date)
     FROM public.projects WHERE approved_at IS NULL AND trial_end_date IS NOT NULL)          AS trial_ends_dubai_time,
  (SELECT count(*) FROM extended_trials)                                                    AS old_trials_given_7_more_days,
  (SELECT count(*) FROM cleared_emails)                                                     AS auto_emails_removed,
  (SELECT count(*) FROM cron.job WHERE jobname = 'delete-expired-trials')                   AS cron_job_ok;

COMMIT;
