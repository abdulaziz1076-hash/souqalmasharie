-- ============================================================
-- سوق المشاريع · تحديث 44
-- 1) منع الطلب المكرر   2) المتجر الناقص ما يطلع في الواجهة
-- 3) تحميل أخف (نداء واحد لكل صفحة)   4) نسخ احتياطي يومي
-- آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
begin;

-- يتأكد إن تحديث 41 مركب قبل
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'stores' and column_name = 'delivery_plan') then
    raise exception 'شغّل update_v41.sql أول، وبعدها هذا الملف';
  end if;
end $$;

-- ---------- 1) منع الطلب المكرر ----------
alter table public.orders add column if not exists req_hash text;
create index if not exists orders_req_idx on public.orders (customer_whatsapp, store_id, created_at desc);

CREATE OR REPLACE FUNCTION public.place_order(p_store bigint, p_items jsonb, p_phone text, p_name text, p_area text DEFAULT NULL::text, p_fulfillment text DEFAULT 'delivery'::text, p_preferred text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_location text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text, p_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.stores; v_lines jsonb := '[]'::jsonb; v_total numeric := 0; it jsonb; pr public.products; q int;
        v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v_num text; v_priced boolean := true;
        v_opt text; v_picks jsonb; v_parts text[]; i int; v_val text;
        v_prep int := 0; v_fee numeric; v_level text; v_noshow int; o public.orders; v_prof public.customer_profiles; v_plan jsonb; v_hash text;
begin
  select * into s from public.stores where id = p_store and status = 'active';
  if not found then raise exception 'store_unavailable'; end if;
  if s.mode = 'closed' then raise exception 'store_closed'; end if;
  if v_ph like '00%' then v_ph := substr(v_ph, 3); end if;
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2);
  elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if length(v_ph) < 9 or length(v_ph) > 15 then raise exception 'bad_whatsapp'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'name_required'; end if;
  if p_fulfillment not in ('delivery','pickup','courier') then raise exception 'bad_fulfillment'; end if;
  if p_fulfillment = 'delivery' and not s.delivers then raise exception 'no_delivery'; end if;
  if p_fulfillment = 'pickup' and not s.pickup then raise exception 'no_pickup'; end if;
  if p_fulfillment = 'courier' then raise exception 'no_courier'; end if;
  -- طلبات نفس الرقم تمشي وحدة وحدة، ونفس الطلب خلال 3 دقائق يرجع نفس الرقم بدل ما يتكرر
  perform pg_advisory_xact_lock(hashtext('order:' || v_ph));
  v_hash := md5(concat_ws('|', p_items::text, p_fulfillment, trim(p_name), p_area, p_emirate, p_date, p_preferred, p_note, p_location));
  select * into o from public.orders where customer_whatsapp = v_ph and store_id = p_store and req_hash = v_hash
     and created_at > clock_timestamp() - interval '3 minutes' and status in ('new','confirmed') order by created_at desc limit 1;
  if found then
    return jsonb_build_object('number', o.number, 'token', o.token, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
      'priced', not exists (select 1 from jsonb_array_elements(o.items) x where x->>'price' is null),
      'lines', o.items, 'fulfillment', o.fulfillment, 'earliest_date', o.earliest_date,
      'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug, 'duplicate', true);
  end if;
  if exists (select 1 from public.store_blocks where store_id = s.id and phone = v_ph) then raise exception 'blocked'; end if;
  select count(*) into v_noshow from public.orders where customer_whatsapp = v_ph and status = 'no_show' and created_at > now() - interval '180 days';
  if v_noshow >= 3 then raise exception 'too_many_noshows'; end if;
  if (select count(*) from public.orders where customer_whatsapp = v_ph and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_many_orders';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'bad_items'; end if;

  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(coalesce((it->>'qty')::int, 1), 50));
    select * into pr from public.products where id = (it->>'id')::uuid and store_id = p_store and is_available for update;
    if not found then raise exception 'product_unavailable'; end if;
    if pr.stock is not null and pr.stock < q then raise exception 'out_of_stock:%', pr.name; end if;
    v_opt := null;
    if jsonb_array_length(pr.option_groups) > 0 then
      v_picks := it->'opts';
      -- سلة قديمة فيها اختيار واحد
      if (v_picks is null or jsonb_typeof(v_picks) <> 'array') and jsonb_array_length(pr.option_groups) = 1 then
        v_picks := jsonb_build_array(nullif(trim(coalesce(it->>'opt', '')), ''));
      end if;
      if v_picks is null or jsonb_typeof(v_picks) <> 'array' or jsonb_array_length(v_picks) <> jsonb_array_length(pr.option_groups) then
        raise exception 'option_required:%', pr.name;
      end if;
      v_parts := '{}';
      for i in 0 .. jsonb_array_length(pr.option_groups) - 1 loop
        v_val := trim(coalesce(v_picks->>i, ''));
        if v_val = '' or not (pr.option_groups->i->'v') ? v_val then raise exception 'option_required:%', pr.name; end if;
        v_parts := v_parts || ((pr.option_groups->i->>'n') || ': ' || v_val);
      end loop;
      v_opt := array_to_string(v_parts, ' · ');
    end if;
    if pr.stock is not null then update public.products set stock = stock - q where id = pr.id; end if;
    if pr.price is null then v_priced := false; end if;
    v_prep := greatest(v_prep, pr.prep_days);
    v_total := v_total + coalesce(pr.price, 0) * q;
    v_lines := v_lines || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', pr.price, 'opt', v_opt,
                                             'allergens', to_jsonb(pr.allergens));
  end loop;

  if s.min_order is not null and v_priced and v_total < s.min_order then raise exception 'below_min'; end if;
  v_fee := case when p_fulfillment = 'delivery' then
             public.delivery_fee_for(s, nullif(trim(coalesce(p_emirate, '')), ''), v_total, v_priced)
           else 0 end;
  if p_fulfillment = 'delivery' then
    v_plan := s.delivery_plan->trim(coalesce(p_emirate, ''));
    if p_date is not null and not public.delivery_date_ok(s, trim(coalesce(p_emirate, '')), p_date, v_prep) then raise exception 'bad_delivery_date'; end if;
  end if;
  if auth.uid() is not null then select * into v_prof from public.customer_profiles where user_id = auth.uid(); end if;
  v_level := coalesce(v_prof.level, public.phone_level(v_ph));

  v_num := 'SQ-' || nextval('public.order_number_seq');
  insert into public.orders (number, store_id, items, subtotal, customer_whatsapp, customer_name, customer_area, customer_note,
                             customer_location, customer_emirate, opens_at, customer_user, customer_level, customer_noshows, fulfillment, delivery_fee,
                             preferred_time, earliest_date, delivery_date, delivery_info, req_hash)
  values (v_num, p_store, v_lines, v_total, v_ph, left(trim(p_name), 60), left(nullif(trim(coalesce(p_area, '')), ''), 80),
          left(nullif(trim(coalesce(p_note, '')), ''), 300), left(nullif(trim(coalesce(p_location, '')), ''), 200),
          left(nullif(trim(coalesce(p_emirate, '')), ''), 40), nullif(public.store_open_at(s.hours), now()),
          auth.uid(), v_level, v_noshow, p_fulfillment, v_fee, left(nullif(trim(coalesce(p_preferred, '')), ''), 80),
          case when v_prep > 0 then current_date + v_prep end,
          case when p_fulfillment = 'delivery' then p_date end, v_plan, v_hash)
  returning * into o;
  return jsonb_build_object('number', o.number, 'token', o.token, 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;

-- ---------- 2) جاهزية المتجر للواجهة: شعار + منتج واحد متوفر بصورة وسعر ----------
create or replace function public.store_ready(s public.stores) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select s.logo_url is not null and (s.delivers or s.pickup)
     and exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.price is not null and p.images[1] is not null)
$$;

CREATE OR REPLACE FUNCTION public.browse_products(p_q text DEFAULT NULL::text, p_cat text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text, p_filter text DEFAULT NULL::text, p_sort text DEFAULT 'top'::text, p_limit integer DEFAULT 24, p_offset integer DEFAULT 0, p_store bigint DEFAULT NULL::bigint, p_ids text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
        and (not 'pickup' = any(fl) or s.pickup)
        and (not 'front' = any(fl) or (p.price is not null and p.images[1] is not null and s.logo_url is not null))))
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
end $function$;

CREATE OR REPLACE FUNCTION public.browse_stores(p_q text DEFAULT NULL::text, p_cat text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text, p_filter text DEFAULT NULL::text, p_sort text DEFAULT 'top'::text, p_limit integer DEFAULT 24, p_offset integer DEFAULT 0, p_ids text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
        and (not 'today' = any(fl) or s.mode = 'open')
        and (not 'front' = any(fl) or public.store_ready(s))))
    order by case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $function$;

-- ---------- 3) نداء واحد لكل صفحة ----------
create or replace function public.home_feed() returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare nw jsonb; st jsonb;
begin
  nw := public.browse_products(p_filter => 'front', p_sort => 'new', p_limit => 10);
  if jsonb_array_length(nw) < 4 then nw := public.browse_products(p_sort => 'new', p_limit => 10); end if;
  st := public.browse_stores(p_filter => 'front', p_limit => 10);
  if jsonb_array_length(st) < 2 then st := public.browse_stores(p_limit => 10); end if;
  return jsonb_build_object(
    'cats', (select coalesce(jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'sort', sort) order by sort), '[]') from public.categories),
    'newest', nw, 'stores', st,
    'offer', public.browse_products(p_filter => 'offers,front', p_limit => 1)->0,
    'today', public.browse_products(p_filter => 'today,front', p_sort => 'top', p_limit => 5));
end $$;

-- الدالتين هذي تمشي بصلاحيات الزائر نفسه (RLS)، يعني ما تكشف شي زيادة
create or replace function public.product_page(p_id uuid) returns jsonb
language sql stable security invoker set search_path = public, pg_temp as $$
  select jsonb_build_object('p', to_jsonb(p), 's', to_jsonb(s),
    'more', public.browse_products(p_store => s.id, p_sort => 'new', p_limit => 9),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at, product_ids from public.reviews where store_id = s.id order by created_at desc limit 40) r))
  from public.products p join public.stores s on s.id = p.store_id where p.id = p_id
$$;
create or replace function public.store_page(p_slug text default null, p_id bigint default null) returns jsonb
language sql stable security invoker set search_path = public, pg_temp as $$
  select jsonb_build_object('s', to_jsonb(s),
    'products', public.browse_products(p_store => s.id, p_sort => 'top', p_limit => 60),
    'loc', (select jsonb_build_object('lat', l.lat, 'lng', l.lng, 'note', l.note) from public.store_locations l where l.store_id = s.id limit 1),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at from public.reviews where store_id = s.id order by created_at desc limit 20) r))
  from public.stores s where (p_slug is not null and s.slug = p_slug) or (p_slug is null and s.id = p_id) limit 1
$$;
grant execute on function public.home_feed(), public.product_page(uuid), public.store_page(text, bigint) to anon, authenticated;
revoke execute on function public.store_ready(public.stores) from public, anon;
grant execute on function public.store_ready(public.stores) to authenticated;

-- ---------- 4) النسخ الاحتياطي ----------
-- سكيما خاصة ما يوصلها الموقع ولا المفتاح العام
create schema if not exists backup;
revoke all on schema backup from public, anon, authenticated;
create table if not exists backup.snaps (day date not null, tbl text not null, n int not null, data jsonb not null, at timestamptz not null default now(), primary key (day, tbl));
alter table backup.snaps enable row level security;
revoke all on all tables in schema backup from public, anon, authenticated;

create or replace function backup.run() returns int
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare t text; d date := (now() at time zone 'Asia/Dubai')::date; c int := 0;
begin
  -- الزيارات وطابور التنبيهات واشتراكات الأجهزة ما تنحفظ: كثيرة وما ترجع بفايدة
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views') order by 1 loop
    execute format('insert into backup.snaps(day, tbl, n, data) select %L, %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x
                    on conflict (day, tbl) do update set n = excluded.n, data = excluded.data, at = now()', d, t, t);
    c := c + 1;
  end loop;
  delete from backup.snaps where day < d - 7;
  return c;
end $$;

-- الاسترجاع: يرجّع الصفوف المحذوفة والربط اللي انقطع بس، وما يغيّر الموجود. يشتغل من SQL Editor فقط
create or replace function backup.restore(p_day date, p_tbl text) returns int
language plpgsql set search_path = pg_catalog, pg_temp as $$
declare cols text; pk text; col text; k int; j int;
begin
  if not exists (select 1 from backup.snaps where day = p_day and tbl = p_tbl) then raise exception 'ما فيه نسخة لجدول % بتاريخ %', p_tbl, p_day; end if;
  select string_agg(quote_ident(attname), ', ' order by attnum) into cols from pg_attribute
   where attrelid = format('public.%I', p_tbl)::regclass and attnum > 0 and not attisdropped and attgenerated = '';
  execute format('alter table public.%I disable trigger user', p_tbl);
  execute format('insert into public.%1$I (%2$s) overriding system value
     select %2$s from jsonb_populate_recordset(null::public.%1$I, (select data from backup.snaps where day = $1 and tbl = $2)) on conflict do nothing', p_tbl, cols)
    using p_day, p_tbl;
  get diagnostics k = row_count;
  -- صفوف موجودة بس انقطع ربطها لما انحذف الأصل (مثل فاتورة طلبها انحذف): نرجّع الربط
  select string_agg(format('t.%1$I = s.%1$I', a.attname), ' and ') into pk from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
   where i.indrelid = format('public.%I', p_tbl)::regclass and i.indisprimary;
  for col in select distinct a.attname from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
             where c.conrelid = format('public.%I', p_tbl)::regclass and c.contype = 'f' and not a.attnotnull and c.confdeltype = 'n' loop
    execute format('update public.%1$I t set %2$I = s.%2$I from jsonb_populate_recordset(null::public.%1$I, (select data from backup.snaps where day = $1 and tbl = $2)) s
       where %3$s and t.%2$I is null and s.%2$I is not null', p_tbl, col, pk) using p_day, p_tbl;
    get diagnostics j = row_count; k := k + j;
  end loop;
  execute format('alter table public.%I enable trigger user', p_tbl);
  return k;
end $$;
revoke all on function backup.run(), backup.restore(date, text) from public, anon, authenticated;

-- للإدارة: قائمة النسخ، ونسخة الحين، وتنزيل نسخة على جهازك
create or replace function public.admin_backups() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return (select coalesce(jsonb_agg(x order by x.day desc), '[]') from (
    select day, max(at) as at, count(*) as tables, sum(n) as rows, pg_size_pretty(sum(pg_column_size(data))::bigint) as size,
           max(n) filter (where tbl = 'orders') as orders, max(n) filter (where tbl = 'stores') as stores, max(n) filter (where tbl = 'products') as products
    from backup.snaps group by day) x);
end $$;
create or replace function public.admin_backup_now() returns int
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return backup.run();
end $$;
create or replace function public.admin_backup_get(p_day date) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return (select jsonb_build_object('day', p_day, 'tables', jsonb_object_agg(tbl, data)) from backup.snaps where day = p_day);
end $$;
revoke execute on function public.admin_backups(), public.admin_backup_now(), public.admin_backup_get(date) from public, anon;
grant execute on function public.admin_backups(), public.admin_backup_now(), public.admin_backup_get(date) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') or to_regclass('cron.job') is not null then
    perform cron.unschedule(jobid) from cron.job where jobname = 'souq-backup';
    perform cron.schedule('souq-backup', '10 23 * * *', 'select backup.run()');
  end if;
end $$;
commit;

-- أول نسخة الحين، وتحديث المخطط
select backup.run() as "عدد الجداول اللي انحفظت";
notify pgrst, 'reload schema';
