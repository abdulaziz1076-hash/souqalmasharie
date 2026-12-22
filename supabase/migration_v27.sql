-- =====================================================================
-- سوق المشاريع v2.7: سد ثغرات أمان صغيرة + فحص الأمان (آمن تعيده)
-- =====================================================================
-- 1) حماية أعمدة المتجر (الترتيب والمستوى محسوبة تلقائياً وما أحد يقدر يغيرها)
create or replace function public.stores_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if new.mode <> 'closed' then new.closed_until := null; end if;
  if auth.uid() is null or public.is_admin() or current_setting('souq.sys', true) = 'on' then
    return new;
  end if;
  if new.id is distinct from old.id or new.owner_id is distinct from old.owner_id
     or new.status_reason is distinct from old.status_reason
     or new.license_status is distinct from old.license_status
     or new.license_note is distinct from old.license_note
     or new.license_expires is distinct from old.license_expires
     or new.approved_at is distinct from old.approved_at
     or new.trial_ends_at is distinct from old.trial_ends_at
     or new.is_featured is distinct from old.is_featured
     or new.plan is distinct from old.plan
     or new.plan_until is distinct from old.plan_until
     or new.orders_done is distinct from old.orders_done
     or new.orders_declined is distinct from old.orders_declined
     or new.confirms_total is distinct from old.confirms_total
     or new.confirms_fast is distinct from old.confirms_fast
     or new.rating_sum is distinct from old.rating_sum
     or new.rating_count is distinct from old.rating_count
     or new.points is distinct from old.points
     or new.created_at is distinct from old.created_at then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  if new.status is distinct from old.status then
    if not (old.status in ('active','disabled') and new.status in ('active','disabled','deleted')) then
      raise exception 'status_locked' using errcode = '42501';
    end if;
  end if;
  return new;
end $$;

-- 2) حماية ملف العميل (المستوى محسوب تلقائياً)
create or replace function public.profile_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  new.user_id := old.user_id; new.points := old.points; new.orders_done := old.orders_done;
  new.no_shows := old.no_shows; new.created_at := old.created_at;
  return new;
end $$;

-- 3) جداول النسخة الأولى القديمة: مقفلة تماماً عن الموقع
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'v1') then
    execute 'revoke all on schema v1 from anon, authenticated';
    execute 'revoke all on all tables in schema v1 from anon, authenticated';
  end if;
end $$;

notify pgrst, 'reload schema';

-- 4) فحص الأمان
select 'جداول بدون حماية RLS' as "الفحص",
       coalesce(nullif(string_agg(c.relname, '، '), ''), 'ولا جدول ✓') as "النتيجة"
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity
union all
select 'مجلد الرخص (licenses)', case when public then '✗ عام! أي أحد يفتحه' else 'خاص ✓' end from storage.buckets where id = 'licenses'
union all
select 'مجلد الصور (media)', case when public then 'عام (صحيح: صور المتاجر)' else 'خاص' end from storage.buckets where id = 'media'
union all
select 'سياسات الملفات', string_agg(policyname, '، ' order by policyname) from pg_policies where schemaname = 'storage' and tablename = 'objects'
union all
select 'قراءة الرخص لأي أحد؟', case when exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
       and qual ilike '%licenses%' and roles::text ilike '%anon%') then '✗ فيه سياسة تسمح للزوار' else 'لا ✓ (صاحب المتجر والمشرف بس)' end
union all
select 'جداول النسخة القديمة v1', case when not exists (select 1 from pg_namespace where nspname = 'v1') then 'ما فيه ✓'
       when has_schema_privilege('anon', 'v1', 'USAGE') then '✗ مفتوحة' else 'مقفلة ✓' end
union all
select 'التحقق بخطوتين للمشرف', case when public.admin_requires_mfa() then 'مطلوب' else 'مطفي (بطلبك)' end;
