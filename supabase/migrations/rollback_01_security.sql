-- =====================================================================
--  سوق المشاريع — التراجع عن المرحلة 1
-- ---------------------------------------------------------------------
--  شغّله فقط إذا تبي ترجع قاعدة البيانات لحالتها قبل المرحلة 1.
--  يرجع القواعد والدوال القديمة كما كانت بالضبط (حسب اللي أرسلته).
--  ما يحذف أي بيانات. تصحيح روابط الصور ما يتراجع (كان تصحيح أخطاء).
--  شغّله كامل مرة وحدة.
-- =====================================================================
BEGIN;

-- ===== الجزء 6: التخزين =====
DROP POLICY IF EXISTS logos_owner_select ON storage.objects;
DROP POLICY IF EXISTS logos_owner_insert ON storage.objects;
DROP POLICY IF EXISTS logos_owner_update ON storage.objects;
DROP POLICY IF EXISTS logos_owner_delete ON storage.objects;
DROP POLICY IF EXISTS storage_admin_all  ON storage.objects;

DROP POLICY IF EXISTS "Allow public uploads vq53sk_0" ON storage.objects;
CREATE POLICY "Allow public uploads vq53sk_0" ON storage.objects
  FOR INSERT TO public WITH CHECK (bucket_id = 'project-logos');
DROP POLICY IF EXISTS "Project owners delete logos" ON storage.objects;
CREATE POLICY "Project owners delete logos" ON storage.objects
  FOR DELETE TO public USING (bucket_id = 'project-logos' AND auth.role() = 'authenticated');
DROP POLICY IF EXISTS "Project owners upload logos" ON storage.objects;
CREATE POLICY "Project owners upload logos" ON storage.objects
  FOR INSERT TO public WITH CHECK (bucket_id = 'project-logos' AND auth.role() = 'authenticated');
DROP POLICY IF EXISTS "Admin full access licenses" ON storage.objects;
CREATE POLICY "Admin full access licenses" ON storage.objects
  FOR ALL TO public USING (bucket_id = 'licenses' AND auth.role() = 'service_role');

UPDATE storage.buckets SET public = true, file_size_limit = 1048576, allowed_mime_types = NULL WHERE id = 'licenses';
UPDATE storage.buckets SET file_size_limit = NULL, allowed_mime_types = NULL WHERE id = 'project-logos';

-- ===== الجزء 5: جدول المهتمين بالتوصيل =====
-- الجدول يبقى (عشان ما تضيع أي بيانات انحفظت فيه). احذفه يدوياً إذا تبي.

-- ===== الجزء 4: الطلبات =====
DROP TRIGGER  IF EXISTS guard_order_update ON public.admin_order_logs;
DROP FUNCTION IF EXISTS public.guard_order_update();
DROP POLICY   IF EXISTS public_insert_orders ON public.admin_order_logs;
DROP POLICY   IF EXISTS owner_update_orders  ON public.admin_order_logs;

-- ===== الجزء 3: التسجيل التلقائي =====
DROP TRIGGER  IF EXISTS on_auth_user_confirmed ON auth.users;
DROP FUNCTION IF EXISTS public.create_project_on_email_confirm();

-- ===== الجزء 2: المشاريع والمنتجات =====
DROP TRIGGER  IF EXISTS guard_project_update ON public.projects;
DROP FUNCTION IF EXISTS public.guard_project_update();
ALTER TABLE public.projects DROP CONSTRAINT IF EXISTS projects_status_check;

DROP POLICY IF EXISTS public_view_active_projects ON public.projects;
DROP POLICY IF EXISTS owner_view_own_project      ON public.projects;
DROP POLICY IF EXISTS owner_update_own_project    ON public.projects;
DROP POLICY IF EXISTS owner_all_projects          ON public.projects;
CREATE POLICY owner_all_projects ON public.projects
  FOR ALL TO authenticated USING (owner_user_id = auth.uid()) WITH CHECK (owner_user_id = auth.uid());
DROP POLICY IF EXISTS view_public_projects ON public.projects;
CREATE POLICY view_public_projects ON public.projects FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS public_view_products ON public.products;
DROP POLICY IF EXISTS view_public_products ON public.products;
CREATE POLICY view_public_products ON public.products FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS public_view_deals ON public.deals;
DROP POLICY IF EXISTS view_public_deals ON public.deals;
CREATE POLICY view_public_deals ON public.deals FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS public_view_contacts ON public.contacts;
DROP POLICY IF EXISTS view_public_contacts ON public.contacts;
CREATE POLICY view_public_contacts ON public.contacts FOR SELECT TO public USING (true);

DROP POLICY IF EXISTS public_view_variants ON public.product_variants;
DROP POLICY IF EXISTS view_public_variants ON public.product_variants;
CREATE POLICY view_public_variants ON public.product_variants
  FOR SELECT TO anon, authenticated
  USING (EXISTS (SELECT 1 FROM public.products pr JOIN public.projects p ON p.id = pr.project_id
                 WHERE pr.id = product_variants.product_id AND p.is_email_verified = true
                   AND (p.license_status = 'license_approved'
                        OR (p.trial_end_date IS NOT NULL AND p.trial_end_date > now()))));

-- ===== الجزء 1: الدوال وجدول المشرفين =====
DROP POLICY IF EXISTS view_own_admin_row ON public.admin_users;
DROP POLICY IF EXISTS view_admin_users ON public.admin_users;
CREATE POLICY view_admin_users ON public.admin_users FOR SELECT TO anon, authenticated USING (true);

CREATE INDEX IF NOT EXISTS projects_owner_user_id_idx ON public.projects USING btree (owner_user_id);

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS boolean LANGUAGE sql SECURITY DEFINER AS $$
  SELECT EXISTS (SELECT 1 FROM public.admin_users WHERE user_id = auth.uid());
$$;
ALTER FUNCTION public.is_admin() VOLATILE;
ALTER FUNCTION public.is_admin() RESET search_path;

CREATE OR REPLACE FUNCTION public.is_admin(user_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp' AS $$
BEGIN
  RETURN EXISTS (SELECT 1 FROM public.admin_users WHERE admin_users.user_id = user_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_email_confirmation()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp' AS $$
BEGIN
  RAISE EXCEPTION 'هذه الدالة غير متاحة عبر API';
END;
$$;

COMMIT;
