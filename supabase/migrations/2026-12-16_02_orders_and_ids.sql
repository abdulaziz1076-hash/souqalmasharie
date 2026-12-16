-- =====================================================================
--  سوق المشاريع — المرحلة 1 (إضافة صغيرة)
--  شغّله مرة وحدة كامل في SQL Editor.
--  ما يحذف ولا يغيّر أي بيانات موجودة.
-- =====================================================================
BEGIN;

-- 1) أرقام المنتجات والعروض: حروف إنجليزية وأرقام و - و _ بس
--    (NOT VALID = يطبق على الجديد بس، والموجود ما يتأثر)
ALTER TABLE public.products DROP CONSTRAINT IF EXISTS products_id_format;
ALTER TABLE public.products ADD CONSTRAINT products_id_format
  CHECK (id ~ '^[A-Za-z0-9_-]{1,64}$') NOT VALID;

ALTER TABLE public.deals DROP CONSTRAINT IF EXISTS deals_id_format;
ALTER TABLE public.deals ADD CONSTRAINT deals_id_format
  CHECK (id ~ '^[A-Za-z0-9_-]{1,64}$') NOT VALID;

-- 2) الطلبات من الزوار: شروط أدق على شكل البيانات وحجمها
DROP POLICY IF EXISTS public_insert_orders ON public.admin_order_logs;
CREATE POLICY public_insert_orders ON public.admin_order_logs
  FOR INSERT TO anon, authenticated
  WITH CHECK (
    status = 'جديد'
    AND order_number ~ '^ORD-[0-9]{1,20}$'
    AND customer_whatsapp ~ '^\+[0-9]{7,15}$'
    AND length(project_name) <= 200
    AND length(customer_session) <= 100
    AND (total_price IS NULL OR length(total_price) <= 50)
    AND jsonb_typeof(items) = 'array'
    AND jsonb_array_length(items) BETWEEN 1 AND 100
    AND pg_column_size(items) <= 20000
    AND EXISTS (SELECT 1 FROM public.projects p
                WHERE p.id = admin_order_logs.project_id AND p.status = 'active')
  );

COMMIT;

-- تأكيد (ما يغير شي): كم منتج أو عرض رقمه بشكل غير معتاد (المفروض 0)
SELECT
  (SELECT count(*) FROM public.products WHERE id !~ '^[A-Za-z0-9_-]{1,64}$') AS products_odd_ids,
  (SELECT count(*) FROM public.deals    WHERE id !~ '^[A-Za-z0-9_-]{1,64}$') AS deals_odd_ids;
