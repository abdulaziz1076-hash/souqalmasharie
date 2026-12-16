-- =====================================================================
--  سوق المشاريع — إنشاء المشروع بدون trigger على جدول الحسابات
-- ---------------------------------------------------------------------
--  بدل ما قاعدة البيانات تنشئ المشروع تلقائياً (هذا يحتاج trigger على
--  auth.users، وما انضاف)، الصفحة نفسها تطلب إنشاء المشروع بعد الدخول
--  أو تأكيد الإيميل. المشروع ينشأ بنفس القيم الآمنة (بدون تمييز ولا رخصة).
--  شغّله كامل مرة وحدة.
-- =====================================================================
BEGIN;

-- الدالة القديمة اللي كانت للـ trigger (ما لها استخدام)
DROP FUNCTION IF EXISTS public.create_project_on_email_confirm();

-- 1) دالة داخلية: تنشئ المشروع وبيانات التواصل لحساب معيّن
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

  INSERT INTO public.contacts (project_id, whatsapp, instagram, email)
  VALUES (
    new_id,
    nullif(left(regexp_replace(coalesce(p ->> 'whatsapp', ''), '[^0-9]', '', 'g'), 20), ''),
    nullif(left(btrim(coalesce(p ->> 'instagram', '')), 100), ''),
    p_email
  )
  ON CONFLICT (project_id) DO NOTHING;

  RETURN new_id;
END;
$$;

-- الدالة الداخلية ما ينادِيها أحد من الموقع مباشرة
REVOKE ALL ON FUNCTION public.create_project_for_user(uuid, text, jsonb) FROM PUBLIC, anon, authenticated;

-- 2) الدالة اللي تناديها الصفحات: تنشئ مشروع "المستخدم المسجل دخوله" بس
--    p = بيانات المشروع من صفحة "أكمل بيانات مشروعك" (اختياري)
--    بدونها تستخدم البيانات المحفوظة وقت التسجيل
CREATE OR REPLACE FUNCTION public.complete_my_project(p jsonb DEFAULT NULL)
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  uid uuid := auth.uid();
  u   record;
BEGIN
  IF uid IS NULL THEN
    RAISE EXCEPTION 'not signed in' USING ERRCODE = '42501';
  END IF;

  SELECT id, email, email_confirmed_at, raw_user_meta_data INTO u FROM auth.users WHERE id = uid;
  IF u.email_confirmed_at IS NULL THEN
    RAISE EXCEPTION 'email not confirmed' USING ERRCODE = '42501';
  END IF;

  RETURN public.create_project_for_user(uid, u.email, coalesce(p, u.raw_user_meta_data -> 'project'));
END;
$$;

REVOKE ALL ON FUNCTION public.complete_my_project(jsonb) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.complete_my_project(jsonb) TO authenticated;

-- 3) إصلاح فوري: الحسابات المؤكدة اللي عندها بيانات مشروع وما انشأ لها مشروع
SELECT u.email, public.create_project_for_user(u.id, u.email, u.raw_user_meta_data -> 'project') AS project_id
FROM auth.users u
WHERE u.email_confirmed_at IS NOT NULL
  AND u.raw_user_meta_data ? 'project'
  AND NOT EXISTS (SELECT 1 FROM public.projects p WHERE p.owner_user_id = u.id);

COMMIT;
