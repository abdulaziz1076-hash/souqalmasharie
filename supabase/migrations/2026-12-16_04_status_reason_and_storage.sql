-- =====================================================================
--  سوق المشاريع — المرحلة 3 (ب)
--  شغّله كامل مرة وحدة في SQL Editor، وأرسل لي نتيجة آخر استعلام.
--  ما يحذف أي بيانات.
-- =====================================================================

-- ---------------------------------------------------------------------
--  الجزء 1: سبب الإيقاف + حماية شارة (مرخص)
-- ---------------------------------------------------------------------
BEGIN;

-- سبب إيقاف المتجر (يكتبه المشرف ويظهر لصاحب المشروع في لوحته)
ALTER TABLE public.projects ADD COLUMN IF NOT EXISTS status_reason text;

-- نفس الحارس السابق + عمودين جديدين للمشرف بس:
--   status_reason (سبب الإيقاف) و adra_license (شارة مرخص في الموقع)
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

-- صفحة "طلبات التسجيل" القديمة انشالت من لوحة المشرف.
-- نقفل الإضافة فيها عشان ما ينملي الجدول بطلبات وهمية (البيانات القديمة تبقى).
DROP POLICY IF EXISTS insert_registration ON public.project_registrations;

COMMIT;


-- ---------------------------------------------------------------------
--  الجزء 2: صلاحيات ملفات التخزين (هذا سبب "Object not found" في الرخص)
--  نفس الجزء 6 من المرحلة 1. لو طلع خطأ هنا، أرسله لي كما هو.
-- ---------------------------------------------------------------------
BEGIN;

UPDATE storage.buckets
   SET public = false,
       file_size_limit = 5242880,
       allowed_mime_types = ARRAY['application/pdf', 'image/jpeg', 'image/png', 'image/webp']
 WHERE id = 'licenses';

UPDATE storage.buckets
   SET file_size_limit = 2097152,
       allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
 WHERE id = 'project-logos';

DROP POLICY IF EXISTS "Allow public uploads vq53sk_0"  ON storage.objects;
DROP POLICY IF EXISTS "Project owners delete logos"    ON storage.objects;
DROP POLICY IF EXISTS "Project owners upload logos"    ON storage.objects;
DROP POLICY IF EXISTS "Admin full access licenses"     ON storage.objects;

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

DROP POLICY IF EXISTS storage_admin_all ON storage.objects;
CREATE POLICY storage_admin_all ON storage.objects
  FOR ALL TO authenticated
  USING (bucket_id IN ('project-logos', 'licenses') AND public.is_admin())
  WITH CHECK (bucket_id IN ('project-logos', 'licenses') AND public.is_admin());

COMMIT;


-- ---------------------------------------------------------------------
--  الجزء 3: تأكيد (ما يغير شي) — أرسل لي النتيجة
-- ---------------------------------------------------------------------
SELECT jsonb_pretty(jsonb_build_object(
  'storage_policies', (SELECT jsonb_agg(policyname ORDER BY policyname) FROM pg_policies
                       WHERE schemaname = 'storage' AND tablename = 'objects'),
  'buckets', (SELECT jsonb_agg(jsonb_build_object('id', id, 'public', public, 'limit', file_size_limit) ORDER BY id)
              FROM storage.buckets),
  'license_files', (SELECT jsonb_agg(jsonb_build_object('bucket', bucket_id, 'name', name) ORDER BY created_at DESC)
                    FROM (SELECT bucket_id, name, created_at FROM storage.objects
                          WHERE name LIKE '%license%' ORDER BY created_at DESC LIMIT 5) x),
  'license_requests', (SELECT jsonb_agg(jsonb_build_object('id', id, 'file', license_file_url, 'status', status) ORDER BY id DESC)
                       FROM (SELECT id, license_file_url, status FROM public.project_license_requests ORDER BY id DESC LIMIT 5) y),
  'status_reason_column', (SELECT count(*) FROM information_schema.columns
                           WHERE table_name = 'projects' AND column_name = 'status_reason')
)) AS report;
