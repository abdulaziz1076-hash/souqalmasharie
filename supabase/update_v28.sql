-- مهم: إصلاح حفظ إعدادات المتجر + تصنيف الأدوات (آمن تعيده)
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

notify pgrst, 'reload schema';
select 'إصلاح v27 تمام ✓' as result;

-- =====================================================================
-- سوق المشاريع v2.8: تصنيف "أدوات ومستلزمات" للمنتجات غير الغذائية (آمن تعيده)
-- =====================================================================
insert into public.categories (slug, name, sort) values ('tools', 'أدوات ومستلزمات', 13)
on conflict (slug) do update set name = excluded.name;

-- أدوات موتشا (كوب، ملعقة، عدة) مو مشروبات: ما يطلع عليها تنبيه المكونات والحساسية
update public.products p set category = 'tools'
from public.stores s
where s.id = p.store_id and s.slug = 'motcha' and p.section = 'أدوات' and p.category is distinct from 'tools';

notify pgrst, 'reload schema';
select p.name, p.section, p.category from public.products p join public.stores s on s.id = p.store_id where s.slug = 'motcha' order by p.section;
