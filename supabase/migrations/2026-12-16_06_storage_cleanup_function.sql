-- =====================================================================
--  سوق المشاريع — المرحلة 4 (ب): أداة تنظيف ملفات التخزين
-- ---------------------------------------------------------------------
--  يضيف دالة للمشرف بس، تعطي قائمة الملفات اللي ما لها أي استخدام:
--  صور مشاريع ومنتجات وعروض قديمة، ومحاولات رفع فاشلة، ورخص قديمة.
--  الدالة نفسها ما تحذف شي. الحذف يصير من زر في لوحة المشرف بعد تأكيدك.
--  ملفات آخر 24 ساعة ما تنحسب (احتياط لو أحد في نص رفع منتج).
--  شغّله كامل مرة وحدة.
-- =====================================================================
BEGIN;

CREATE OR REPLACE FUNCTION public.admin_unused_storage_files()
RETURNS TABLE (bucket text, path text, size_bytes bigint, uploaded_at timestamptz)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT public.is_admin() THEN
    RAISE EXCEPTION 'admins only' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  WITH refs AS (
    SELECT p.image AS v FROM public.projects p
    UNION ALL SELECT pr.main_image FROM public.products pr
    UNION ALL SELECT unnest(pr.images) FROM public.products pr
    UNION ALL SELECT d.image FROM public.deals d
    UNION ALL SELECT unnest(d.images) FROM public.deals d
    UNION ALL SELECT r.license_file_url FROM public.project_license_requests r
  ),
  used AS (
    -- الرابط الكامل ← مسار الملف داخل المجلد (بدون أي ?...)
    SELECT DISTINCT regexp_replace(regexp_replace(v, '\?.*$', ''),
                                   '^.*/storage/v1/object/(public|sign|authenticated)/[^/]+/', '') AS path
    FROM refs WHERE v IS NOT NULL AND btrim(v) <> ''
  )
  SELECT o.bucket_id::text, o.name::text,
         coalesce((o.metadata ->> 'size')::bigint, 0),
         o.created_at
  FROM storage.objects o
  WHERE o.bucket_id IN ('project-logos', 'licenses')
    AND o.created_at < now() - interval '1 day'
    AND NOT EXISTS (SELECT 1 FROM used u
                    WHERE u.path = o.name OR u.path = replace(o.name, ' ', '%20'))
  ORDER BY o.created_at;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_unused_storage_files() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_unused_storage_files() TO authenticated;

COMMIT;

-- تأكيد (ما يغير شي): عدد الملفات في كل مجلد وحجمها
SELECT bucket_id, count(*) AS files, pg_size_pretty(sum(coalesce((metadata ->> 'size')::bigint, 0))) AS size
FROM storage.objects GROUP BY bucket_id ORDER BY bucket_id;
