-- =====================================================================
--  ربط النسخة الجديدة ببيانات النسخة الأصلية
-- =====================================================================

-- 1) المشرفين القدامى يصيرون مشرفين في النسخة الجديدة
do $$ begin
  if to_regclass('v1.admin_users') is not null then
    insert into public.admin_users (user_id)
    select a.user_id from v1.admin_users a where exists (select 1 from auth.users u where u.id = a.user_id)
    on conflict do nothing;
  end if;
end $$;

-- 2) كل تاجر قديم يستلم متجره تلقائياً بحسابه القديم
--    (رقم المشروع القديم ← رابط المتجر الجديد)
do $$
declare m record; v_owner uuid;
begin
  if to_regclass('v1.projects') is null then return; end if;
  perform set_config('souq.sys', 'on', true);
  for m in select * from (values (11, 'sushi-crave'), (1, 'motcha'), (6, 'dukhon-hajar'), (8, 'glow-tan'), (2, 'cards-play-qs')) x(old_id, slug)
  loop
    execute 'select owner_user_id from v1.projects where id = $1' into v_owner using m.old_id;
    if v_owner is not null and exists (select 1 from auth.users where id = v_owner)
       and not exists (select 1 from public.stores where owner_id = v_owner) then
      update public.stores set owner_id = v_owner where slug = m.slug and owner_id is null;
    end if;
  end loop;
end $$;

-- 3) مجلد الرخص خاص، وحجمه يكفي ملف PDF (كان عام في النسخة الأولى)
update storage.buckets set public = false, file_size_limit = 5242880,
  allowed_mime_types = array['image/webp','image/jpeg','image/png','application/pdf'] where id = 'licenses';
update storage.buckets set public = true where id = 'media';

-- 4) تحديث ذاكرة الـ API
notify pgrst, 'reload schema';

-- النتيجة
select
  (select count(*) from public.stores) as stores,
  (select count(*) from public.stores where owner_id is not null) as stores_with_owner,
  (select count(*) from public.products) as products,
  (select count(*) from public.admin_users) as admins,
  (select count(*) from public.posts) as posts,
  (select count(*) from information_schema.tables where table_schema = 'v1') as old_tables_kept_in_v1,
  'ok' as install;
