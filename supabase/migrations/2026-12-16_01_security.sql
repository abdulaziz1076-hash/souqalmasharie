-- =====================================================================
--  سوق المشاريع — المرحلة 1: إصلاح قاعدة البيانات
-- ---------------------------------------------------------------------
--  طريقة التشغيل:
--  شغّل كل جزء لحاله في SQL Editor (انسخ من سطر "الجزء" إلى آخر COMMIT).
--  كل جزء داخل BEGIN/COMMIT: لو صار فيه خطأ، ما يتغير شي من هالجزء.
--  ولو طلع خطأ، وقف وأرسل لي رسالة الخطأ كما هي.
--
--  هالملف ما يحذف أي بيانات (مشاريع، منتجات، طلبات، ملفات).
--  يغيّر القواعد والصلاحيات، ويصحح روابط صور خربانة في الجزء 7.
-- =====================================================================


-- =====================================================================
--  الجزء 1: تنظيف الدوال الزايدة وتأمين دالة المشرف
-- =====================================================================
BEGIN;

-- نسخة ثانية من is_admin فيها خطأ ولا تستخدمها أي قاعدة
DROP FUNCTION IF EXISTS public.is_admin(uuid);

-- دالة فاضية ما لها استخدام
DROP FUNCTION IF EXISTS public.handle_email_confirmation();

-- نفس دالة المشرف الحالية بالضبط، مع إضافة search_path (توصية أمان من Supabase)
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT EXISTS (SELECT 1 FROM public.admin_users WHERE user_id = auth.uid());
$$;

-- فهرس مكرر على نفس العمود (في نسخة ثانية منه اسمها idx_projects_owner_user_id)
DROP INDEX IF EXISTS public.projects_owner_user_id_idx;

-- جدول المشرفين: بدل ما يقدر أي أحد يقراه، كل مستخدم يشوف صفّه هو بس
-- (المشرف يظل يشوف الكل من القاعدة الموجودة admin_manage_admin_users)
DROP POLICY IF EXISTS view_admin_users ON public.admin_users;
DROP POLICY IF EXISTS view_own_admin_row ON public.admin_users;
CREATE POLICY view_own_admin_row ON public.admin_users
  FOR SELECT TO authenticated
  USING (user_id = auth.uid());

COMMIT;


-- =====================================================================
--  الجزء 2: حماية جدول المشاريع
--  - الزوار يشوفون المشاريع الفعّالة بس
--  - صاحب المشروع يشوف مشروعه ويعدل بياناته العادية بس
--  - التمييز والدفع والرخصة والترتيب = للمشرف بس
-- =====================================================================
BEGIN;

-- القيم المسموحة لحالة المشروع
-- suspended = موقوف من المشرف (صاحب المشروع ما يقدر يرجعه)
-- disabled  = عطّله صاحب المشروع بنفسه (يقدر يرجعه)
ALTER TABLE public.projects DROP CONSTRAINT IF EXISTS projects_status_check;
ALTER TABLE public.projects ADD CONSTRAINT projects_status_check
  CHECK (status IN ('pending', 'active', 'disabled', 'suspended', 'deleted'));

-- الحارس: يشتغل قبل أي تعديل على مشروع
CREATE OR REPLACE FUNCTION public.guard_project_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  -- المشرف، أو تعديل من SQL Editor نفسه: مسموح كل شي
  IF auth.uid() IS NULL OR public.is_admin() THEN
    RETURN NEW;
  END IF;

  -- أعمدة يعدلها المشرف بس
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
  THEN
    RAISE EXCEPTION 'غير مسموح بتعديل هذه البيانات' USING ERRCODE = '42501';
  END IF;

  -- الرخصة: صاحب المشروع يقدر بس يقول "رفعت الرخصة"، والاعتماد للمشرف
  IF NEW.license_status IS DISTINCT FROM OLD.license_status THEN
    IF NOT (NEW.license_status = 'license_uploaded'
            AND OLD.license_status IN ('pending_license', 'license_rejected', 'license_uploaded')) THEN
      RAISE EXCEPTION 'اعتماد الرخصة من صلاحية الإدارة' USING ERRCODE = '42501';
    END IF;
    NEW.license_uploaded_at := now();
  ELSE
    NEW.license_uploaded_at := OLD.license_uploaded_at;
  END IF;

  -- الحالة: صاحب المشروع يفعّل أو يعطّل أو يحذف مشروعه،
  -- بس ما يقدر يرجّع مشروع موقوف من الإدارة أو معلّق أو محذوف
  IF NEW.status IS DISTINCT FROM OLD.status THEN
    IF NOT (OLD.status IN ('active', 'disabled')
            AND NEW.status IN ('active', 'disabled', 'deleted')) THEN
      RAISE EXCEPTION 'لا يمكن تغيير حالة المشروع، تواصل مع الإدارة' USING ERRCODE = '42501';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_project_update ON public.projects;
CREATE TRIGGER guard_project_update
  BEFORE UPDATE ON public.projects
  FOR EACH ROW EXECUTE FUNCTION public.guard_project_update();

-- القواعد: نشيل "صاحب المشروع يسوي كل شي" و"الكل يقرا كل شي"
DROP POLICY IF EXISTS owner_all_projects   ON public.projects;
DROP POLICY IF EXISTS view_public_projects ON public.projects;

-- الزوار: المشاريع الفعّالة بس
DROP POLICY IF EXISTS public_view_active_projects ON public.projects;
CREATE POLICY public_view_active_projects ON public.projects
  FOR SELECT TO anon, authenticated
  USING (status = 'active');

-- صاحب المشروع: يشوف مشروعه حتى لو معطل
DROP POLICY IF EXISTS owner_view_own_project ON public.projects;
CREATE POLICY owner_view_own_project ON public.projects
  FOR SELECT TO authenticated
  USING (owner_user_id = auth.uid());

-- صاحب المشروع: يعدل مشروعه (والحارس فوق يحدد وش يعدل)
-- ما في إضافة ولا حذف لصاحب المشروع: الإضافة تصير تلقائياً بعد تأكيد الإيميل (الجزء 3)
DROP POLICY IF EXISTS owner_update_own_project ON public.projects;
CREATE POLICY owner_update_own_project ON public.projects
  FOR UPDATE TO authenticated
  USING (owner_user_id = auth.uid())
  WITH CHECK (owner_user_id = auth.uid());

-- (القاعدة admin_all_projects تبقى كما هي)

-- المنتجات والعروض والتواصل والخيارات: الزوار يشوفون اللي تابع لمشروع فعّال بس
DROP POLICY IF EXISTS view_public_products ON public.products;
DROP POLICY IF EXISTS public_view_products ON public.products;
CREATE POLICY public_view_products ON public.products
  FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.projects p
                 WHERE p.id = products.project_id AND p.status = 'active'));

DROP POLICY IF EXISTS view_public_deals ON public.deals;
DROP POLICY IF EXISTS public_view_deals ON public.deals;
CREATE POLICY public_view_deals ON public.deals
  FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.projects p
                 WHERE p.id = deals.project_id AND p.status = 'active'));

DROP POLICY IF EXISTS view_public_contacts ON public.contacts;
DROP POLICY IF EXISTS public_view_contacts ON public.contacts;
CREATE POLICY public_view_contacts ON public.contacts
  FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.projects p
                 WHERE p.id = contacts.project_id AND p.status = 'active'));

-- الخيارات كانت تظهر بس للمرخص أو اللي عنده تجربة، والمنتج نفسه يظهر للكل.
-- وحّدناها: تظهر مع منتجها
DROP POLICY IF EXISTS view_public_variants ON public.product_variants;
DROP POLICY IF EXISTS public_view_variants ON public.product_variants;
CREATE POLICY public_view_variants ON public.product_variants
  FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.products pr
                 JOIN public.projects p ON p.id = pr.project_id
                 WHERE pr.id = product_variants.product_id AND p.status = 'active'));

COMMIT;


-- =====================================================================
--  الجزء 3: تسجيل المشاريع الجديدة (بدل جدول pending_projects الناقص)
--  صفحة التسجيل بتحفظ بيانات المشروع مع الحساب نفسه،
--  وأول ما يأكد صاحبه الإيميل، قاعدة البيانات تنشئ المشروع تلقائياً
--  بقيم آمنة (هو ما يقدر يحدد التمييز ولا الرخصة).
--  ملاحظة: يحتاج تعديل صفحة التسجيل في المرحلة 2 عشان يشتغل.
-- =====================================================================
BEGIN;

CREATE OR REPLACE FUNCTION public.create_project_on_email_confirm()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  p      jsonb := NEW.raw_user_meta_data -> 'project';
  new_id bigint;
BEGIN
  -- نكمل بس إذا: في بيانات مشروع + الإيميل تأكد للتو + ما عنده مشروع قبل
  IF p IS NULL OR jsonb_typeof(p) <> 'object' THEN RETURN NEW; END IF;
  IF NEW.email_confirmed_at IS NULL THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND OLD.email_confirmed_at IS NOT NULL THEN RETURN NEW; END IF;
  IF EXISTS (SELECT 1 FROM public.projects WHERE owner_user_id = NEW.id) THEN RETURN NEW; END IF;
  IF btrim(coalesce(p ->> 'name_ar', '')) = '' THEN RETURN NEW; END IF;

  INSERT INTO public.projects (
    owner_user_id, name_ar, name_en, emirate,
    description_ar, description_en, long_description_ar, long_description_en,
    category_ar, category_en, coverage, image,
    status, license_status, is_email_verified, trial_end_date,
    is_featured, is_paid, display_order
  ) VALUES (
    NEW.id,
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
    NEW.email
  );

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  -- أي خطأ هنا ما يمنع تأكيد الإيميل، ينكتب في سجل Supabase بس
  RAISE WARNING 'create_project_on_email_confirm failed for user %: %', NEW.id, SQLERRM;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_confirmed ON auth.users;
CREATE TRIGGER on_auth_user_confirmed
  AFTER INSERT OR UPDATE OF email_confirmed_at ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.create_project_on_email_confirm();

COMMIT;


-- =====================================================================
--  الجزء 4: الطلبات
--  - الزائر يقدر يسجل طلب (بشروط) عشان يوصل للمشرف ولصاحب المشروع
--  - صاحب المشروع يغيّر "حالة" طلبات مشروعه بس
-- =====================================================================
BEGIN;

DROP POLICY IF EXISTS public_insert_orders ON public.admin_order_logs;
CREATE POLICY public_insert_orders ON public.admin_order_logs
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    status = 'جديد'
    AND customer_whatsapp ~ '^\+[0-9]{7,15}$'
    AND jsonb_typeof(items) = 'array'
    AND jsonb_array_length(items) BETWEEN 1 AND 100
    AND EXISTS (SELECT 1 FROM public.projects p
                WHERE p.id = admin_order_logs.project_id AND p.status = 'active')
  );

DROP POLICY IF EXISTS owner_update_orders ON public.admin_order_logs;
CREATE POLICY owner_update_orders ON public.admin_order_logs
  FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.projects p
                 WHERE p.id = admin_order_logs.project_id AND p.owner_user_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM public.projects p
                 WHERE p.id = admin_order_logs.project_id AND p.owner_user_id = auth.uid()));

-- حارس: صاحب المشروع يغير عمود الحالة بس، ما يلمس بيانات العميل
CREATE OR REPLACE FUNCTION public.guard_order_update()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL OR public.is_admin() THEN
    RETURN NEW;
  END IF;
  IF (to_jsonb(NEW) - 'status') IS DISTINCT FROM (to_jsonb(OLD) - 'status') THEN
    RAISE EXCEPTION 'مسموح تغيير حالة الطلب فقط' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS guard_order_update ON public.admin_order_logs;
CREATE TRIGGER guard_order_update
  BEFORE UPDATE ON public.admin_order_logs
  FOR EACH ROW EXECUTE FUNCTION public.guard_order_update();

COMMIT;


-- =====================================================================
--  الجزء 5: جدول المهتمين بشركات التوصيل (صفحة div.html)
-- =====================================================================
BEGIN;

CREATE TABLE IF NOT EXISTS public.delivery_interests (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  email      text,
  phone      text,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT delivery_interests_has_contact
    CHECK (coalesce(email, '') <> '' OR coalesce(phone, '') <> '')
);

ALTER TABLE public.delivery_interests ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS insert_delivery_interest ON public.delivery_interests;
CREATE POLICY insert_delivery_interest ON public.delivery_interests
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    (coalesce(email, '') = '' OR email ~ '^[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}$')
    AND length(coalesce(email, '')) <= 200
    AND length(coalesce(phone, '')) <= 20
  );

DROP POLICY IF EXISTS admin_all_delivery_interests ON public.delivery_interests;
CREATE POLICY admin_all_delivery_interests ON public.delivery_interests
  FOR ALL TO authenticated
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

COMMIT;


-- =====================================================================
--  الجزء 6: ملفات التخزين (Storage)
--  - مجلد الرخص يصير خاص (ما ينفتح إلا لصاحبه وللمشرف)
--  - مجلد الشعارات: صور بس، وحد أقصى 2 ميجا
--  - صاحب المشروع يرفع ويحذف داخل مجلد مشروعه بس
--  - نشيل الرفع بدون تسجيل، والحذف المفتوح لأي مستخدم
-- =====================================================================
BEGIN;

UPDATE storage.buckets
   SET public = false,
       file_size_limit = 5242880,  -- 5 ميجا
       allowed_mime_types = ARRAY['application/pdf', 'image/jpeg', 'image/png', 'image/webp']
 WHERE id = 'licenses';

UPDATE storage.buckets
   SET file_size_limit = 2097152,  -- 2 ميجا
       allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
 WHERE id = 'project-logos';

DROP POLICY IF EXISTS "Allow public uploads vq53sk_0"  ON storage.objects;
DROP POLICY IF EXISTS "Project owners delete logos"    ON storage.objects;
DROP POLICY IF EXISTS "Project owners upload logos"    ON storage.objects;
DROP POLICY IF EXISTS "Admin full access licenses"     ON storage.objects;

-- صاحب المشروع: داخل مجلد رقم مشروعه بس (مثال: 12/logo.png)
DROP POLICY IF EXISTS logos_owner_select ON storage.objects;
CREATE POLICY logos_owner_select ON storage.objects
  FOR SELECT TO authenticated
  USING (bucket_id = 'project-logos' AND EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.owner_user_id = auth.uid() AND p.id::text = (storage.foldername(name))[1]));

DROP POLICY IF EXISTS logos_owner_insert ON storage.objects;
CREATE POLICY logos_owner_insert ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'project-logos' AND EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.owner_user_id = auth.uid() AND p.id::text = (storage.foldername(name))[1]));

DROP POLICY IF EXISTS logos_owner_update ON storage.objects;
CREATE POLICY logos_owner_update ON storage.objects
  FOR UPDATE TO authenticated
  USING (bucket_id = 'project-logos' AND EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.owner_user_id = auth.uid() AND p.id::text = (storage.foldername(name))[1]))
  WITH CHECK (bucket_id = 'project-logos' AND EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.owner_user_id = auth.uid() AND p.id::text = (storage.foldername(name))[1]));

DROP POLICY IF EXISTS logos_owner_delete ON storage.objects;
CREATE POLICY logos_owner_delete ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'project-logos' AND EXISTS (
    SELECT 1 FROM public.projects p
    WHERE p.owner_user_id = auth.uid() AND p.id::text = (storage.foldername(name))[1]));

-- المشرف: صلاحية كاملة على الشعارات والرخص
DROP POLICY IF EXISTS storage_admin_all ON storage.objects;
CREATE POLICY storage_admin_all ON storage.objects
  FOR ALL TO authenticated
  USING (bucket_id IN ('project-logos', 'licenses') AND public.is_admin())
  WITH CHECK (bucket_id IN ('project-logos', 'licenses') AND public.is_admin());

-- (قواعد رفع وقراءة الرخص لصاحب المشروع موجودة من قبل وتبقى)

COMMIT;


-- =====================================================================
--  الجزء 7: تصحيح روابط الصور الخربانة
--  أ) شغّل الاستعلام هذا أول عشان تشوف الصفوف المتأثرة (ما يغير شي)
-- =====================================================================
SELECT 'products' AS tbl, id::text, main_image AS single, images AS list FROM public.products
 WHERE main_image ~ '[\r\n]' OR array_to_string(images, '|') ~ '[\r\n]|\.(jpe?g|png)\.images/'
UNION ALL
SELECT 'deals', id::text, image, images FROM public.deals
 WHERE image ~ '[\r\n]' OR array_to_string(images, '|') ~ '[\r\n]|\.(jpe?g|png)\.images/'
UNION ALL
SELECT 'projects', id::text, image, NULL FROM public.projects
 WHERE image ~ '[\r\n]';

-- =====================================================================
--  ب) التصحيح: يشيل المسافات والأسطر الزايدة،
--     ويفصل الرابطين الملزوقين في بعض، ويشيل الصور المكررة في نفس المنتج
-- =====================================================================
BEGIN;

UPDATE public.projects SET image = btrim(image, E' \r\n\t') WHERE image ~ '[\r\n]';
UPDATE public.products SET main_image = btrim(main_image, E' \r\n\t') WHERE main_image ~ '[\r\n]';
UPDATE public.deals    SET image = btrim(image, E' \r\n\t') WHERE image ~ '[\r\n]';

UPDATE public.products SET images = (
  SELECT array_agg(part ORDER BY first_pos)
  FROM (
    SELECT part, min(o * 1000 + o2) AS first_pos   -- نحذف المكرر ونحافظ على الترتيب
    FROM unnest(images) WITH ORDINALITY AS u(img, o),
         unnest(string_to_array(
           regexp_replace(btrim(img, E' \r\n\t'), '\.(jpe?g|png)\.images/', '.\1,images/', 'g'), ','))
           WITH ORDINALITY AS s(part, o2)
    WHERE part <> ''
    GROUP BY part
  ) x)
WHERE array_to_string(images, '|') ~ '[\r\n]|\.(jpe?g|png)\.images/';

UPDATE public.deals SET images = (
  SELECT array_agg(part ORDER BY first_pos)
  FROM (
    SELECT part, min(o * 1000 + o2) AS first_pos   -- نحذف المكرر ونحافظ على الترتيب
    FROM unnest(images) WITH ORDINALITY AS u(img, o),
         unnest(string_to_array(
           regexp_replace(btrim(img, E' \r\n\t'), '\.(jpe?g|png)\.images/', '.\1,images/', 'g'), ','))
           WITH ORDINALITY AS s(part, o2)
    WHERE part <> ''
    GROUP BY part
  ) x)
WHERE array_to_string(images, '|') ~ '[\r\n]|\.(jpe?g|png)\.images/';

COMMIT;


-- =====================================================================
--  الجزء 8: تأكيد (ما يغير شي) — شغّله في الأخير وأرسل لي النتيجة
-- =====================================================================
SELECT jsonb_pretty(jsonb_build_object(
  'policies', (SELECT jsonb_agg(tablename || ' / ' || policyname || ' / ' || cmd ORDER BY tablename, policyname)
               FROM pg_policies WHERE schemaname IN ('public', 'storage')),
  'triggers', (SELECT jsonb_agg(DISTINCT event_object_schema || '.' || event_object_table || ' / ' || trigger_name)
               FROM information_schema.triggers WHERE event_object_schema IN ('public', 'auth')),
  'functions', (SELECT jsonb_agg(p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')')
                FROM pg_proc p WHERE p.pronamespace = 'public'::regnamespace AND p.prokind = 'f'),
  'buckets', (SELECT jsonb_agg(jsonb_build_object('id', id, 'public', public, 'limit', file_size_limit))
              FROM storage.buckets),
  'broken_images_left', (SELECT count(*) FROM public.products
                         WHERE main_image ~ '[\r\n]' OR array_to_string(images, '|') ~ '[\r\n]|\.(jpe?g|png)\.images/')
)) AS check_report;
