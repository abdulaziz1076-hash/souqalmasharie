-- =====================================================================
--  سوق المشاريع — حذف المشروع من المشرف
-- ---------------------------------------------------------------------
--  المشكلة: المشرف يحذف المشروع، وصاحبه يسجل دخول، فينشأ له مشروع جديد
--  تلقائياً من بيانات التسجيل وكأنه سجل من أول.
--
--  الحل:
--   1) "حذف" من لوحة المشرف = يختفي من الموقع وبياناته تبقى محفوظة
--      (status = deleted + السبب). صاحبه يدخل لوحته ويشوف السبب،
--      ويقدر يفتح تذكرة دعم. المشرف يرجعه بزر التفعيل.
--   2) "حذف نهائي" (للمحذوف بس) = يمسح المشروع وبياناته، وينسجل في
--      السجل مع السبب، وصاحبه ما يقدر يفتح متجر جديد بنفس الحساب
--      إلا إذا المشرف ضغط "سماح يسجل من جديد".
--
--  شغّله كامل مرة وحدة في SQL Editor، وأرسل لي نتيجة آخر استعلام.
-- =====================================================================
BEGIN;

-- سبب الحذف في السجل
ALTER TABLE public.expired_projects_log ADD COLUMN IF NOT EXISTS reason text;
UPDATE public.expired_projects_log SET reason = 'trial_expired' WHERE reason IS NULL;

-- الحذف التلقائي بعد الفترة التجريبية: نفس السابق + السبب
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
  INSERT INTO public.expired_projects_log (project_id, name_ar, owner_user_id, owner_email, created_at, trial_end_date, reason)
  SELECT g.id, g.name_ar, g.owner_user_id, u.email, g.created_at, g.trial_end_date, 'trial_expired'
    FROM gone g LEFT JOIN auth.users u ON u.id = g.owner_user_id;
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n;
END;
$$;
REVOKE ALL ON FUNCTION public.delete_expired_trials() FROM PUBLIC, anon, authenticated;

-- الحذف النهائي من المشرف (يسجل ويمسح)
CREATE OR REPLACE FUNCTION public.admin_delete_project(p_id bigint, p_reason text DEFAULT NULL)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'غير مسموح' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.expired_projects_log (project_id, name_ar, owner_user_id, owner_email, created_at, trial_end_date, reason)
  SELECT p.id, p.name_ar, p.owner_user_id, u.email, p.created_at, p.trial_end_date,
         coalesce(nullif(btrim(p_reason), ''), nullif(btrim(p.status_reason), ''), 'removed_by_admin')
    FROM public.projects p LEFT JOIN auth.users u ON u.id = p.owner_user_id
   WHERE p.id = p_id AND p.owner_user_id IS NOT NULL;

  DELETE FROM public.projects WHERE id = p_id;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_delete_project(bigint, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_delete_project(bigint, text) TO authenticated;

-- إنشاء المشروع: اللي في السجل ما يرجع ينشأ له مشروع، ويوصله السبب
CREATE OR REPLACE FUNCTION public.create_project_for_user(p_user_id uuid, p_email text, p jsonb)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  new_id bigint;
  why    text;
BEGIN
  SELECT id INTO new_id FROM public.projects WHERE owner_user_id = p_user_id LIMIT 1;
  IF new_id IS NOT NULL THEN
    RETURN new_id;  -- عنده مشروع من قبل (حتى لو محذوف من الموقع)
  END IF;

  SELECT coalesce(reason, 'removed_by_admin') INTO why
    FROM public.expired_projects_log WHERE owner_user_id = p_user_id
   ORDER BY deleted_at DESC LIMIT 1;
  IF FOUND THEN
    IF why = 'trial_expired' THEN
      RAISE EXCEPTION 'trial_expired' USING ERRCODE = 'P0003';
    END IF;
    RAISE EXCEPTION 'project_removed' USING ERRCODE = 'P0003',
      DETAIL = CASE WHEN why = 'removed_by_admin' THEN '' ELSE why END;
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

-- الحسابات اللي انحذف مشروعها من قبل بالطريقة القديمة (حذف مباشر بدون سجل)
-- وانشأ لها مشروع جديد تلقائياً بعدها: ما نقدر نعرفها، فنعرض المشاريع
-- اللي انشأت اليوم عشان تشوفها بنفسك في التقرير.

NOTIFY pgrst, 'reload schema';

SELECT
  (SELECT count(*) FROM public.expired_projects_log)                                   AS log_rows,
  (SELECT count(*) FROM pg_proc WHERE proname = 'admin_delete_project')                  AS delete_fn_ok,
  (SELECT count(*) FROM public.projects WHERE status = 'deleted')                       AS hidden_deleted_projects,
  (SELECT string_agg(id || ' ' || name_ar || ' (' || to_char(created_at AT TIME ZONE 'Asia/Dubai', 'MM-DD HH24:MI') || ')', ' | ' ORDER BY id)
     FROM public.projects WHERE owner_user_id IS NOT NULL AND created_at > now() - interval '3 days') AS recently_created;

COMMIT;
