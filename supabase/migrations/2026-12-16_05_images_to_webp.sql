-- =====================================================================
--  سوق المشاريع — المرحلة 4 (أ): تحويل روابط الصور إلى WebP
-- ---------------------------------------------------------------------
--  شغّله بعد ما ترفع ملفات الصور الجديدة (.webp) وينشرها Render.
--  يغيّر الروابط من images/xxx.jpg أو .png إلى images/xxx.webp
--  ويحفظ نسخة من الروابط القديمة في جدول احتياطي (للرجوع لو احتجنا).
--  ما يلمس الصور المرفوعة في Supabase ولا images/default.png و logo.png.
--  شغّله كامل مرة وحدة.
-- =====================================================================
BEGIN;

-- 1) نسخة احتياطية من الروابط الحالية (مرة وحدة بس)
CREATE TABLE IF NOT EXISTS public.image_refs_backup_20261216 (
  tbl        text,
  row_id     text,
  col        text,
  old_value  jsonb,
  saved_at   timestamptz DEFAULT now()
);
ALTER TABLE public.image_refs_backup_20261216 ENABLE ROW LEVEL SECURITY;  -- بدون قواعد = ما أحد يقراه من الموقع

INSERT INTO public.image_refs_backup_20261216 (tbl, row_id, col, old_value)
SELECT 'projects', id::text, 'image', to_jsonb(image) FROM public.projects
 WHERE image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$'
   AND NOT EXISTS (SELECT 1 FROM public.image_refs_backup_20261216 b WHERE b.tbl = 'projects' AND b.row_id = projects.id::text)
UNION ALL
SELECT 'products', id, 'main_image+images', jsonb_build_object('main_image', main_image, 'images', images) FROM public.products
 WHERE (main_image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$' OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)')
   AND NOT EXISTS (SELECT 1 FROM public.image_refs_backup_20261216 b WHERE b.tbl = 'products' AND b.row_id = products.id)
UNION ALL
SELECT 'deals', id, 'image+images', jsonb_build_object('image', image, 'images', images) FROM public.deals
 WHERE (image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$' OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)')
   AND NOT EXISTS (SELECT 1 FROM public.image_refs_backup_20261216 b WHERE b.tbl = 'deals' AND b.row_id = deals.id);

-- 2) دالة صغيرة تبدّل الامتداد (للروابط المحلية اللي تبدأ بـ images/p أو images/P بس)
CREATE OR REPLACE FUNCTION pg_temp.to_webp(v text) RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT regexp_replace(v, '^(images/[pP][0-9][^/]*)\.(png|jpe?g)$', '\1.webp', 'i')
$$;
CREATE OR REPLACE FUNCTION pg_temp.to_webp_arr(a text[]) RETURNS text[] LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE WHEN a IS NULL THEN NULL
         ELSE ARRAY(SELECT pg_temp.to_webp(x) FROM unnest(a) WITH ORDINALITY AS u(x, n) ORDER BY n) END
$$;

-- 3) التحويل
UPDATE public.projects SET image = pg_temp.to_webp(image)
 WHERE image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$';

UPDATE public.products
   SET main_image = pg_temp.to_webp(main_image),
       images     = pg_temp.to_webp_arr(images)
 WHERE main_image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$'
    OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)';

UPDATE public.deals
   SET image  = pg_temp.to_webp(image),
       images = pg_temp.to_webp_arr(images)
 WHERE image ~ '^images/[pP][0-9][^/]*\.(png|jpe?g)$'
    OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)';

COMMIT;

-- 4) تأكيد (ما يغير شي): المفروض old_links_left = 0
SELECT
  (SELECT count(*) FROM public.image_refs_backup_20261216) AS backed_up_rows,
  (SELECT count(*) FROM public.projects WHERE image ~ '^images/[pP][0-9].*\.(png|jpe?g)$')
  + (SELECT count(*) FROM public.products WHERE main_image ~ '^images/[pP][0-9].*\.(png|jpe?g)$'
       OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)')
  + (SELECT count(*) FROM public.deals WHERE image ~ '^images/[pP][0-9].*\.(png|jpe?g)$'
       OR array_to_string(images, '|') ~ 'images/[pP][0-9][^/|]*\.(png|jpe?g)') AS old_links_left,
  (SELECT count(*) FROM public.products WHERE main_image LIKE 'images/%.webp') AS products_on_webp;
