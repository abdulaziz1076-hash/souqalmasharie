-- =====================================================================
--  تحديث 2.3: اختيار أكثر من فلتر مع بعض
--  (أكثر من إمارة، وأكثر من خيار مثل العروض + مرخص فقط + المفضلة)
--  آمن تعيد تشغيله.
-- =====================================================================

drop function if exists public.browse_products(text, text, text, text, text, integer, integer, bigint);
drop function if exists public.browse_products(text, text, text, text, text, integer, integer, bigint, text[]);
drop function if exists public.browse_stores(text, text, text, text, text, integer, integer);
drop function if exists public.browse_stores(text, text, text, text, text, integer, integer, text[]);

create or replace function public.browse_products(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_store bigint default null,
  p_ids text[] default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t  text   := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), '');
  em text[] := nullif(array_remove(string_to_array(coalesce(p_emirate, ''), ','), ''), '{}');
  fl text[] := nullif(array_remove(string_to_array(coalesce(p_filter, ''), ','), ''), '{}');
  r  jsonb;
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
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed'))
        and (not 'preorder' = any(fl) or p.prep_days > 0)
        and (not 'offers' = any(fl) or p.old_price > p.price or p.section in ('عروض','عرض','العروض'))
        and (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when em is not null then (s.emirate = any(em))::int end desc,
      case when p_sort = 'top' then public.store_rank(s) + greatest(0, 6 * (1 - extract(epoch from (now() - p.created_at)) / (14 * 86400))) end desc nulls last,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

create or replace function public.browse_stores(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_ids text[] default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t  text   := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), '');
  em text[] := nullif(array_remove(string_to_array(coalesce(p_emirate, ''), ','), ''), '{}');
  fl text[] := nullif(array_remove(string_to_array(coalesce(p_filter, ''), ','), ''), '{}');
  r  jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (p_ids is null or s.id::text = any(p_ids))
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)
        and (not 'today' = any(fl) or s.mode = 'open')))
    order by case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

grant execute on function public.browse_products(text, text, text, text, text, integer, integer, bigint, text[]) to anon, authenticated;
grant execute on function public.browse_stores(text, text, text, text, text, integer, integer, text[]) to anon, authenticated;
notify pgrst, 'reload schema';

select 'ok' as migration_v23;
