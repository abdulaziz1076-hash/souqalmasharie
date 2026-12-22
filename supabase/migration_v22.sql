-- =====================================================================
--  تحديث 2.2: تصحيح فلاتر السوق
--  1) كل منتج له قسم خاص فيه (كيكة عند مطعم تطلع في الحلويات، مشروب في المشروبات)
--     وإذا التاجر ما حدد، ياخذ قسم المتجر.
--  2) فلتر الإمارة: المتاجر اللي في الإمارة نفسها، أو اللي التاجر حددها في "يوصل لـ".
--     (قبل كان أي متجر "يخدم كل الإمارات" يطلع في كل إمارة)
--  آمن تعيد تشغيله.
-- =====================================================================

alter table public.products add column if not exists category text references public.categories(slug) on update cascade on delete set null;
create index if not exists products_category_idx on public.products (category);

-- تعبئة أولى من أقسام التجار الموجودة
update public.products set category = 'sweets'
  where category is null and (section ilike '%حلو%' or section ilike '%كيك%' or section ilike '%حلا%');
update public.products set category = 'drinks'
  where category is null and (section ilike '%مشروب%' or section ilike '%عصير%' or section ilike '%قهو%');

create or replace function public.browse_products(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_store bigint default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or p_emirate = any(coalesce(s.delivery_emirates, '{}')))
      and (p_filter is null
           or (p_filter = 'today' and p.prep_days = 0 and s.mode <> 'closed')
           or (p_filter = 'preorder' and p.prep_days > 0)
           or (p_filter = 'offers' and (p.old_price > p.price or p.section in ('عروض','عرض','العروض')))
           or (p_filter = 'licensed' and s.license_status = 'approved')
           or (p_filter = 'pickup' and s.pickup))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when p_emirate is not null then (s.emirate = p_emirate)::int end desc,
      case when p_sort = 'top' then public.store_rank(s) + greatest(0, 6 * (1 - extract(epoch from (now() - p.created_at)) / (14 * 86400))) end desc nulls last,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

create or replace function public.browse_stores(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (p_emirate is null or s.emirate = p_emirate or p_emirate = any(coalesce(s.delivery_emirates, '{}')))
      and (p_filter is null or (p_filter = 'licensed' and s.license_status = 'approved') or (p_filter = 'pickup' and s.pickup)
           or (p_filter = 'today' and s.mode = 'open') or p_filter in ('preorder','offers'))
    order by case when p_emirate is not null then (s.emirate = p_emirate)::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

grant execute on function public.browse_products(text, text, text, text, text, integer, integer, bigint) to anon, authenticated;
grant execute on function public.browse_stores(text, text, text, text, text, integer, integer) to anon, authenticated;
notify pgrst, 'reload schema';

select
  (select count(*) from public.products where category = 'sweets') as sweets_products,
  (select count(*) from public.products where category = 'drinks') as drinks_products,
  'ok' as migration_v22;
