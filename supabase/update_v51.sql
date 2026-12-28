-- ============================================================
-- سوق المشاريع · تحديث 51
-- سعر لكل اختيار (مثل الحجم)، حد يومي للطلبات، وصورة توضح الطلب
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.order_ref(text,boolean)') is null then raise exception 'شغّل update_v502.sql أول، وبعدها هذا الملف'; end if;
end $$;

-- ---------- المتاجر شغالة: نسخة قبل التغيير، وفي الآخر فحص إن بيانات كل متجر ما تغيرت ----------
set local lock_timeout = '15s';
lock table public.stores, public.products, public.orders in share row exclusive mode;   -- ثواني، والعملاء يتصفحون عادي
create schema if not exists backup;
revoke all on schema backup from public, anon, authenticated;
create table if not exists backup.pre (ver text, tbl text, n int, data jsonb, at timestamptz not null default now(), primary key (ver, tbl));
alter table backup.pre enable row level security;
revoke all on backup.pre from public, anon, authenticated;
do $$ declare t text; begin
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r' and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'push_log', 'post_views') loop
    -- أول تشغيل بس: لو انعاد الملف، النسخة الأصلية ما تنمسح
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v51'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v51-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v51-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v51-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v51-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'refs'), '{}') from public.orders o
  union all select 'v51-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v51-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;




-- ---------- 1) الخانات الجديدة ----------
alter table public.stores add column if not exists day_cap int;      -- فاضي = بدون حد
alter table public.stores add column if not exists ref_ok boolean;   -- فاضي = حسب التصنيف
alter table public.orders add column if not exists refs text[] not null default '{}';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'stores_day_cap_ok') then alter table public.stores add constraint stores_day_cap_ok check (day_cap is null or day_cap between 1 and 500); end if;
end $$;

-- ---------- 2) سعر لكل اختيار ----------
create or replace function public.price_from(p_groups jsonb) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_groups) = 'array' then p_groups else '[]'::jsonb end) g
    where jsonb_typeof(g->'p') = 'object' and (select count(distinct v) from jsonb_each_text(g->'p') e(k, v)) > 1) $$;
CREATE OR REPLACE FUNCTION public.products_quality()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_p jsonb; v_min numeric; g jsonb; v_groups jsonb := '[]'::jsonb; v_vals text[]; v_all text[] := '{}'; v_cat text; v_kind text; v_miss text[] := '{}';
begin
  -- لو جات خيارات بالطريقة القديمة (اسم + قيم) نحولها لمجموعة وحدة
  if jsonb_typeof(new.option_groups) is distinct from 'array' then new.option_groups := '[]'::jsonb; end if;
  if new.option_groups = '[]'::jsonb and cardinality(new.option_values) > 0
     and (tg_op = 'INSERT' or new.option_values is distinct from old.option_values or new.option_name is distinct from old.option_name) then
    new.option_groups := jsonb_build_array(jsonb_build_object('n', coalesce(nullif(trim(new.option_name), ''), 'النوع'), 'v', to_jsonb(new.option_values)));
  end if;
  for g in select * from jsonb_array_elements(new.option_groups) loop
    select array_agg(x order by o) into v_vals from (
      select x, min(o) o from jsonb_array_elements_text(case when jsonb_typeof(g->'v') = 'array' then g->'v' else '[]'::jsonb end) with ordinality as t(x0, o),
             lateral (select left(trim(x0), 40) x) l
      where trim(x0) <> '' group by x) s;
    if coalesce(cardinality(v_vals), 0) = 0 then continue; end if;
    if cardinality(v_vals) > 12 then raise exception 'too_many_options'; end if;
    -- سعر لكل اختيار: خيار واحد بس يحدد السعر، ولازم كل اختيار له سعر
    v_p := null;
    if jsonb_typeof(g->'p') = 'object' and g->'p' <> '{}'::jsonb then
      if v_min is not null then raise exception 'one_priced_option'; end if;
      if exists (select 1 from unnest(v_vals) x where not coalesce((g->'p')->>x ~ '^[0-9]{1,6}([.][0-9]+)?$' and round(((g->'p')->>x)::numeric, 2) >= 0.01, false)) then raise exception 'bad_option_price'; end if;
      select jsonb_object_agg(x, round(((g->'p')->>x)::numeric, 2)), min(round(((g->'p')->>x)::numeric, 2)) into v_p, v_min from unnest(v_vals) x;
    end if;
    v_groups := v_groups || (jsonb_build_object('n', left(coalesce(nullif(trim(g->>'n'), ''), 'النوع'), 30), 'v', to_jsonb(v_vals)) || case when v_p is null then '{}'::jsonb else jsonb_build_object('p', v_p) end);
    v_all := v_all || v_vals;
  end loop;
  new.option_groups := v_groups;
  if v_min is not null then new.price := v_min; new.old_price := null; end if;   -- سعر المنتج = أقل سعر، ويطلع "من"
  new.option_values := v_all;
  new.option_name := case when jsonb_array_length(v_groups) > 0 then v_groups->0->>'n' end;

  -- فحص البيانات: للمنتج الجديد، أو لما يتعدل محتواه وهو متوفر
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  if new.is_available and (tg_op = 'INSERT' or not old.is_available
       or new.name is distinct from old.name or new.description is distinct from old.description
       or new.images is distinct from old.images or new.price is distinct from old.price
       or new.ingredients is distinct from old.ingredients or new.option_groups is distinct from old.option_groups) then
    select coalesce(new.category, s.category) into v_cat from public.stores s where s.id = new.store_id;
    v_kind := case when v_cat in ('food','sweets','drinks') then 'food'
                   when v_cat in ('perfume','care','spices') then 'care'
                   when v_cat in ('crafts','gifts','fashion','art','kids') then 'made' else 'other' end;
    if coalesce(cardinality(new.images), 0) = 0 then v_miss := v_miss || 'صورة'::text; end if;
    if char_length(trim(coalesce(new.description, ''))) < 20 then v_miss := v_miss || 'وصف واضح'::text; end if;
    if new.price is null then v_miss := v_miss || 'السعر'::text; end if;
    if v_kind <> 'other' and char_length(trim(coalesce(new.ingredients, ''))) < 3 then
      v_miss := v_miss || (case when v_kind = 'made' then 'الخامات' else 'المكونات' end)::text;
    end if;
    if cardinality(v_miss) > 0 then raise exception 'product_incomplete:%', array_to_string(v_miss, '، '); end if;
  end if;
  return new;
end $function$;

-- ---------- 3) الحد اليومي ----------
create or replace function public.day_orders(p_store bigint, p_day date) returns int language sql stable security definer set search_path = public, pg_temp as $$
  select count(*)::int from public.orders where store_id = p_store and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired')
    and coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) = p_day $$;
create or replace function public.full_days(s public.stores) returns date[] language sql stable security definer set search_path = public, pg_temp as $$
  select case when s.day_cap is null then '{}'::date[] else coalesce((select array_agg(d order by d) from (
    select coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) d from public.orders
    where store_id = s.id and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired') group by 1 having count(*) >= s.day_cap) x where d >= public.dubai_today()), '{}') end $$;
create or replace function public.day_full(s public.stores) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select s.day_cap is not null and public.day_orders(s.id, public.dubai_today()) >= s.day_cap $$;
-- للمتجر: كم وصله اليوم
create or replace function public.my_day(p_store bigint) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('n', public.day_orders(s.id, public.dubai_today()), 'cap', s.day_cap) from public.stores s where s.id = p_store and (public.can(s.id, 'any') or public.admin_can('any')) $$;
revoke execute on function public.day_orders(bigint, date), public.full_days(public.stores), public.day_full(public.stores), public.my_day(bigint) from public, anon, authenticated;
grant execute on function public.my_day(bigint) to authenticated;

-- ---------- 4) صورة توضح الطلب: مخزن خاص، والرفع بتذكرة ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('refs', 'refs', false, 1048576, array['image/webp', 'image/jpeg'])
  on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
create table if not exists public.ref_files (path text primary key, store_id bigint not null references public.stores(id) on delete cascade, order_id uuid references public.orders(id) on delete set null, at timestamptz not null default now(), gone boolean not null default false);
create index if not exists ref_files_order on public.ref_files (order_id);
alter table public.ref_files enable row level security;
revoke all on public.ref_files from public, anon, authenticated;
-- التصاميم والكيك مفعّلة من البداية، والباقي يفعّلها المتجر إذا يبي
create or replace function public.store_refs(s public.stores) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(s.ref_ok, s.category in ('sweets', 'gifts', 'crafts', 'fashion', 'art', 'digital')) $$;
create or replace function public.ref_ticket(p_store bigint, p_n int) returns text[] language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v text[] := '{}'; i int; p text;
begin
  select * into s from public.stores where id = p_store and status = 'active' and owner_id is not null;
  if not found or s.mode = 'closed' then raise exception 'store_unavailable'; end if;
  if not public.store_refs(s) then raise exception 'refs_off'; end if;
  if p_n is null or p_n not between 1 and 3 then raise exception 'bad_ref'; end if;
  delete from public.find_tries where at < now() - interval '1 hour';
  if (select count(*) from public.find_tries where k = 'r' || coalesce(public.req_ip(), '-')) >= 20
     or (select count(*) from public.ref_files where store_id = p_store and order_id is null and at > now() - interval '1 hour') >= 150 then raise exception 'too_many_tries'; end if;
  insert into public.find_tries (k) values ('r' || coalesce(public.req_ip(), '-'));
  for i in 1 .. p_n loop
    p := p_store || '/' || replace(gen_random_uuid()::text, '-', ''); insert into public.ref_files (path, store_id) values (p, p_store); v := v || p;
  end loop;
  return v;
end $$;
-- الرفع: للتذكرة الجديدة بس. والمشاهدة: موظف الطلبات في المتجر، والعميل بحسابه، والإدارة
create or replace function public.ref_up(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.ref_files where path = p_name and order_id is null and not gone and at > now() - interval '1 hour') $$;
create or replace function public.ref_read(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select public.admin_can('support') or exists (select 1 from public.ref_files r join public.orders o on o.id = r.order_id where r.path = p_name and not r.gone
    and (public.can(o.store_id, 'orders') or (o.customer_user is not null and o.customer_user = auth.uid()))) $$;
create or replace function public.ref_due(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.ref_files r left join public.orders o on o.id = r.order_id where r.path = p_name and (r.gone or (o.id is null and r.at < now() - interval '1 day')
    or coalesce(o.delivered_at, o.closed_at) < now() - interval '60 days')) $$;
-- التنظيف: لما المشرف يفتح لوحته، الموقع يحذف الصور اللي خلصت مدتها
create or replace function public.refs_old() returns text[] language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.admin_can('support') then coalesce((select array_agg(path) from (select path from public.ref_files where public.ref_due(path) order by at limit 100) x), '{}') else '{}' end $$;
create or replace function public.refs_done(p_paths text[]) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  p_paths := array(select r.path from public.ref_files r where r.path = any(p_paths) and public.ref_due(r.path) and not exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path));
  update public.orders o set refs = '{}' where o.id in (select order_id from public.ref_files where path = any(p_paths));
  delete from public.ref_files where path = any(p_paths);
end $$;
revoke execute on function public.ref_ticket(bigint, int), public.ref_up(text), public.ref_read(text), public.ref_due(text), public.refs_old(), public.refs_done(text[]) from public, anon, authenticated;
grant execute on function public.ref_ticket(bigint, int), public.ref_up(text) to anon, authenticated;
grant execute on function public.ref_read(text), public.ref_due(text), public.refs_old(), public.refs_done(text[]) to authenticated;
drop policy if exists refs_up on storage.objects;
create policy refs_up on storage.objects for insert to anon, authenticated with check (bucket_id = 'refs' and public.ref_up(name));
drop policy if exists refs_read on storage.objects;
create policy refs_read on storage.objects for select to authenticated using (bucket_id = 'refs' and public.ref_read(name));
drop policy if exists refs_del on storage.objects;
create policy refs_del on storage.objects for delete to authenticated using (bucket_id = 'refs' and public.admin_can('support') and public.ref_due(name));

-- ---------- 5) الطلب والصفحات ----------
drop function if exists public.place_order(bigint, jsonb, text, text, text, text, text, text, text, text, date);
CREATE OR REPLACE FUNCTION public.place_order(p_store bigint, p_items jsonb, p_phone text, p_name text, p_area text DEFAULT NULL::text, p_fulfillment text DEFAULT 'delivery'::text, p_preferred text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_location text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text, p_date date DEFAULT NULL::date, p_refs text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_price numeric; v_refs text[] := '{}'; v_day date; v_n int; s public.stores; v_lines jsonb := '[]'::jsonb; v_total numeric := 0; it jsonb; pr public.products; q int;
        v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v_num text; v_priced boolean := true;
        v_opt text; v_picks jsonb; v_parts text[]; i int; v_val text;
        v_prep int := 0; v_fee numeric; v_level text; v_noshow int; o public.orders; v_prof public.customer_profiles; v_plan jsonb; v_hash text;
begin
  select * into s from public.stores where id = p_store and status = 'active';
  if not found then raise exception 'store_unavailable'; end if;
  perform set_config('souq.stock', 'طلب من الموقع', true); perform set_config('souq.stock_ref', '', true);
  if s.mode = 'closed' then raise exception 'store_closed'; end if;
  if v_ph like '00%' then v_ph := substr(v_ph, 3); end if;
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2);
  elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if length(v_ph) < 9 or length(v_ph) > 15 then raise exception 'bad_whatsapp'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'name_required'; end if;
  if p_fulfillment not in ('delivery','pickup','courier') then raise exception 'bad_fulfillment'; end if;
  -- المتجر اللي ما استلمه صاحبه: ما فيه أحد يشوف الطلب، فالعميل يكلمه على الواتساب
  if s.owner_id is null then raise exception 'store_unclaimed'; end if;
  if p_fulfillment = 'delivery' and not s.delivers and not public.delivery_unset(s) then raise exception 'no_delivery'; end if;
  if p_fulfillment = 'pickup' and not s.pickup and not public.delivery_unset(s) then raise exception 'no_pickup'; end if;
  if p_fulfillment = 'delivery' and coalesce(trim(p_emirate), '') = '' then raise exception 'emirate_required'; end if;
  if p_fulfillment = 'delivery' and coalesce(trim(p_area), '') = '' and coalesce(trim(p_location), '') = '' then raise exception 'address_required'; end if;
  if p_fulfillment = 'courier' then raise exception 'no_courier'; end if;
  -- طلبات نفس الرقم تمشي وحدة وحدة، ونفس الطلب خلال 3 دقائق يرجع نفس الرقم بدل ما يتكرر
  perform pg_advisory_xact_lock(hashtext('order:' || v_ph));
  v_hash := md5(concat_ws('|', p_items::text, p_fulfillment, trim(p_name), p_area, p_emirate, p_date, p_preferred, p_note, p_location));
  select * into o from public.orders where customer_whatsapp = v_ph and store_id = p_store and req_hash = v_hash
     and created_at > clock_timestamp() - interval '3 minutes' and status in ('new','confirmed') order by created_at desc limit 1;
  if found then
    return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id and (ip is not distinct from public.req_ip() or o.customer_user = auth.uid())), 'subtotal', o.subtotal, 'fee', o.delivery_fee,
      'priced', not exists (select 1 from jsonb_array_elements(o.items) x where x->>'price' is null),
      'lines', o.items, 'fulfillment', o.fulfillment, 'earliest_date', o.earliest_date,
      'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug, 'duplicate', true);
  end if;
  if exists (select 1 from public.store_blocks where store_id = s.id and phone = v_ph) then raise exception 'blocked'; end if;
  -- "ما استلم": 3 مرات عند نفس المتجر توقفه عنده بس، ومن كل السوق إذا كانت من متجرين مختلفين أو أكثر
  select count(*) into v_noshow from public.noshows(v_ph);
  if v_noshow >= 3 and (select count(distinct store_id) from public.noshows(v_ph)) >= 2 then raise exception 'too_many_noshows'; end if;
  if (select count(*) from public.noshows(v_ph) where store_id = s.id) >= 3 then raise exception 'too_many_noshows'; end if;
  if (select count(*) from public.orders where customer_whatsapp = v_ph and store_id = s.id and status = 'new') >= 3 then raise exception 'too_many_open'; end if;
  if public.req_ip() is not null and (select count(*) from public.find_tries where k = 'o' || public.req_ip() and at > now() - interval '1 hour') >= 30 then raise exception 'too_many_orders'; end if;
  if not public.map_link_ok(p_location) then raise exception 'bad_location'; end if;
  if (select count(*) from public.orders where customer_whatsapp = v_ph and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_many_orders';
  end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'bad_items'; end if;

  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(coalesce((it->>'qty')::int, 1), 50));
    select * into pr from public.products where id = (it->>'id')::uuid and store_id = p_store and is_available for update;
    if not found then raise exception 'product_unavailable'; end if;
    if pr.stock is not null and pr.stock < q then raise exception 'out_of_stock:%', pr.name; end if;
    v_opt := null; v_price := pr.price;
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
        if (pr.option_groups->i) ? 'p' then v_price := (pr.option_groups->i->'p'->>v_val)::numeric; end if;
      end loop;
      v_opt := array_to_string(v_parts, ' · ');
    end if;
    if pr.stock is not null then update public.products set stock = stock - q where id = pr.id; end if;
    if v_price is null then v_priced := false; end if;
    v_prep := greatest(v_prep, pr.prep_days);
    v_total := v_total + coalesce(v_price, 0) * q;
    v_lines := v_lines || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', v_price, 'opt', v_opt,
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
  -- الحد اليومي: يوم التوصيل اللي اختاره العميل، وإذا ما اختار فاليوم نفسه
  if s.day_cap is not null then
    v_day := case when p_fulfillment = 'delivery' and p_date is not null then p_date else public.dubai_today() end;
    perform pg_advisory_xact_lock(hashtext('cap:' || s.id));
    v_n := public.day_orders(s.id, v_day);
    if v_n >= s.day_cap then raise exception '%', case when v_day = public.dubai_today() then 'day_full' else 'date_full' end; end if;
  end if;
  -- الصور: لازم تكون مرفوعة بتذكرة لنفس المتجر وما انستخدمت
  if coalesce(cardinality(p_refs), 0) > 0 then
    if not public.store_refs(s) then raise exception 'refs_off'; end if;
    select array_agg(path) into v_refs from public.ref_files r where r.path = any(p_refs) and r.store_id = s.id and r.order_id is null and r.at > now() - interval '3 hours'
      and exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path);
    if coalesce(cardinality(v_refs), 0) <> cardinality(p_refs) or cardinality(p_refs) > 3 then raise exception 'bad_ref'; end if;
  end if;
  if auth.uid() is not null then select * into v_prof from public.customer_profiles where user_id = auth.uid(); end if;
  v_level := coalesce(v_prof.level, public.phone_level(v_ph));

  v_num := 'SQ-' || nextval('public.order_number_seq');
  insert into public.orders (number, store_id, items, subtotal, customer_whatsapp, customer_name, customer_area, customer_note,
                             customer_location, customer_emirate, opens_at, customer_user, customer_level, customer_noshows, fulfillment, delivery_fee,
                             preferred_time, earliest_date, delivery_date, delivery_info, req_hash, refs)
  values (v_num, p_store, v_lines, v_total, v_ph, left(trim(p_name), 60), left(nullif(trim(coalesce(p_area, '')), ''), 80),
          left(nullif(trim(coalesce(p_note, '')), ''), 300), left(nullif(trim(coalesce(p_location, '')), ''), 200),
          left(nullif(trim(coalesce(p_emirate, '')), ''), 40), nullif(public.store_open_at(s.hours), now()),
          auth.uid(), v_level, v_noshow, p_fulfillment, v_fee, left(nullif(trim(coalesce(p_preferred, '')), ''), 80),
          case when v_prep > 0 then current_date + v_prep end,
          case when p_fulfillment = 'delivery' then p_date end, v_plan, v_hash, coalesce(v_refs, '{}'))
  returning * into o;
  if public.req_ip() is not null then insert into public.find_tries (k) values ('o' || public.req_ip()); end if;
  if cardinality(o.refs) > 0 then update public.ref_files set order_id = o.id where path = any(o.refs); end if;
  if s.day_cap is not null and v_n + 1 = s.day_cap then
    perform public.notify('store', s.id::text, 'اكتمل حد الطلبات ' || case when v_day = public.dubai_today() then 'اليوم' else 'ليوم ' || to_char(v_day, 'DD/MM') end,
      'وصلك ' || s.day_cap || '، وما نستقبل غيرها لهذا اليوم. تقدر تزيد الحد من الحالة وساعات العمل', '/dashboard/status', 'cap-' || v_day);
  end if;
  update public.stock_moves set ref = o.number where store_id = p_store and reason = 'طلب من الموقع' and ref is null and at = now();
  return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id), 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;
grant execute on function public.place_order(bigint, jsonb, text, text, text, text, text, text, text, text, date, text[]) to anon, authenticated;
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
  r  jsonb; hi uuid[]; hs real[]; nr boolean := false;
begin
  if t is not null then
    select coalesce(array_agg(h.id), '{}'), coalesce(array_agg(h.score), '{}'), coalesce(bool_or(h.near), false) into hi, hs, nr from public.search_products_hits(t, p_store) h;
  end if;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'near', nr, 'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', least(p.stock, 50), 'available', p.is_available, 'section', p.section, 'from', public.price_from(p.option_groups),
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url, 'full', public.day_full(s))) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.id = any(hi))
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed' and not public.day_full(s)))
        and (not 'preorder' = any(fl) or p.prep_days > 0)
        and (not 'offers' = any(fl) or p.old_price > p.price or p.section in ('عروض','عرض','العروض'))
        and (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup or public.delivery_unset(s))
        and (not 'front' = any(fl) or (p.price is not null and p.images[1] is not null and s.logo_url is not null))))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when t is not null and p_sort = 'top' then hs[array_position(hi, p.id)] end desc nulls last,
      case when em is not null then (s.emirate = any(em))::int end desc,
      case when p_sort = 'top' then public.store_rank(s) + greatest(0, 6 * (1 - extract(epoch from (now() - p.created_at)) / (14 * 86400))) end desc nulls last,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $function$;
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || jsonb_build_object('claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $function$;
CREATE OR REPLACE FUNCTION public.track_order(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; c public.order_cases; rv public.reviews; loc public.store_locations;
begin
  select * into o from public.orders where id = public.order_ref(p_token, false);
  if not found then raise exception 'order_not_found'; end if;
  select * into s from public.stores where id = o.store_id;
  select * into c from public.order_cases where order_id = o.id;
  select * into rv from public.reviews where order_id = o.id;
  if o.fulfillment = 'pickup' and o.status in ('confirmed','preparing','ready') then
    select * into loc from public.store_locations where store_id = s.id;
  end if;
  return jsonb_build_object(
    'token', o.token, 'can_act', public.order_can_act(p_token), 'number', o.number, 'status', o.status, 'items', o.items, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
    'fulfillment', o.fulfillment, 'created_at', o.created_at, 'confirmed_at', o.confirmed_at, 'ready_at', o.ready_at,
    'out_at', o.out_at, 'delivered_at', o.delivered_at, 'closed_at', o.closed_at, 'due_at', o.due_at,
    'earliest_date', o.earliest_date, 'preferred_time', o.preferred_time, 'reason', o.decline_reason,
    'refs_n', cardinality(o.refs), 'refs', case when o.customer_user is not null and o.customer_user = auth.uid() then to_jsonb(o.refs) else '[]'::jsonb end,
    'customer_name', o.customer_name, 'proposal', o.proposal, 'proposal_status', o.proposal_status,
    'store', jsonb_build_object('name', s.name, 'slug', s.slug, 'whatsapp', s.whatsapp, 'phone', s.phone, 'logo_url', s.logo_url,
                                'policy_cancel', s.policy_cancel, 'policy_return', s.policy_return, 'pay_methods', s.pay_methods, 'pay_note', s.pay_note),
    'pickup_location', case when loc.store_id is not null then jsonb_build_object('lat', loc.lat, 'lng', loc.lng, 'note', loc.note) end,
    'case', case when c.id is not null then jsonb_build_object('id', c.id, 'kind', c.kind, 'details', c.details, 'status', c.status,
              'merchant_reply', c.merchant_reply, 'outcome', c.outcome, 'created_at', c.created_at,
              'can_escalate', c.status = 'replied' or (c.status = 'open' and c.created_at < now() - interval '48 hours')) end,
    'review', case when rv.id is not null then jsonb_build_object('rating', rv.rating, 'comment', rv.comment, 'reply', rv.reply) end,
    'seen', o.seen_at is not null, 'nudge', o.status = 'new' and o.seen_at is null and coalesce(o.opens_at, o.created_at) < now() - interval '10 minutes', 'opens_at', o.opens_at, 'delivery_date', o.delivery_date, 'delivery_info', o.delivery_info, 'tracking_no', o.tracking_no, 'emirate', o.customer_emirate, 'return', (select jsonb_build_object('id', r.id, 'status', r.status, 'amount', r.amount, 'items', r.items, 'reason', r.reason, 'reject_reason', r.reject_reason, 'refunded_at', r.refunded_at, 'accepted_at', r.accepted_at) from public.returns r where r.order_id = o.id order by r.id desc limit 1),
       'return_policy', jsonb_build_object('ok', s.return_ok, 'days', s.return_days, 'refund_days', s.refund_days, 'terms', s.return_terms),
       'can_return', s.return_ok and o.status = 'delivered' and o.delivered_at > now() - make_interval(days => s.return_days) and not exists (select 1 from public.returns r2 where r2.order_id = o.id and r2.status not in ('rejected','closed')),
       'has_invoice', exists (select 1 from public.invoices v where v.order_id = o.id),
       'can_cancel', o.status = 'new',
    'can_review', o.status = 'delivered' and rv.id is null and o.delivered_at > now() - interval '14 days',
    'can_case', c.id is null and (
         (o.status = 'delivered' and o.delivered_at > now() - interval '48 hours')
      or (o.status in ('confirmed','preparing','ready','out') and o.due_at is not null and o.due_at < now())));
end $function$;
CREATE OR REPLACE FUNCTION public.purge_user(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_email text;
begin
  update public.ref_files set gone = true where order_id in (select id from public.orders where customer_user = p_user);   -- صور طلباته تنحذف
  select email into v_email from auth.users where id = p_user;
  perform set_config('souq.sys', 'on', true);
  update public.stores set status = 'deleted', owner_id = null, updated_at = now() where owner_id = p_user;
  delete from public.favorites where user_id = p_user;
  delete from public.customer_profiles where user_id = p_user;
  update public.orders set customer_user = null where customer_user = p_user;
  update public.tickets set user_id = null where user_id = p_user;
  delete from public.admin_users where user_id = p_user;
  update public.staff set status = 'stopped', stopped_at = now(), user_id = null where user_id = p_user;
  -- بقايا النسخة الأولى (إذا موجودة)
  begin execute 'update v1.projects set owner_user_id = null where owner_user_id = $1' using p_user; exception when others then null; end;
  begin execute 'delete from v1.admin_users where user_id = $1' using p_user; exception when others then null; end;
  insert into public.deletion_requests (user_id, email, done) values (p_user, v_email, true);
  update public.deletion_requests set done = true where user_id = p_user;
  delete from auth.users where id = p_user;
end $function$;
CREATE OR REPLACE FUNCTION backup.run()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog', 'pg_temp'
AS $function$
declare t text; d date := (now() at time zone 'Asia/Dubai')::date; c int := 0;
begin
  -- الزيارات وطابور التنبيهات واشتراكات الأجهزة ما تنحفظ: كثيرة وما ترجع بفايدة
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views', 'find_tries', 'order_keys', 'ref_files') order by 1 loop
    execute format('insert into backup.snaps(day, tbl, n, data) select %L, %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x
                    on conflict (day, tbl) do update set n = excluded.n, data = excluded.data, at = now()', d, t, t);
    c := c + 1;
  end loop;
  -- الحسابات: الإيميل بس (بدون كلمة المرور)، عشان نعرف كل متجر لمن إذا احتجنا نرجّع
  insert into backup.snaps(day, tbl, n, data)
    select d, 'accounts', count(*), coalesce(jsonb_agg(jsonb_build_object('id', u.id, 'email', u.email, 'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at)), '[]') from auth.users u
    on conflict (day, tbl) do update set n = excluded.n, data = excluded.data, at = now();
  c := c + 1;
  delete from backup.snaps where day < d - 7;
  return c;
end $function$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'refs' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v51-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v51-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v51 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
  case when s.owner_id is null then 'ما استلمه صاحبه' else coalesce('آخر دخول ' || to_char(u.last_sign_in_at at time zone 'Asia/Dubai', 'MM/DD HH24:MI'), 'مستلم') end as "الصاحب",
  p.n as "المنتجات", p.bad as "ناقصة", (select count(*) from public.orders o where o.store_id = s.id) as "الطلبات",
  coalesce(nullif(concat_ws('، ', case when coalesce(s.whatsapp, '') = '' then 'الواتساب' end, case when s.logo_url is null then 'الشعار' end, case when p.n = 0 then 'منتجات' end,
    case when p.bad > 0 then 'بيانات منتجات (' || p.miss || ')' end, case when cardinality(s.pay_methods) = 0 then 'طرق الدفع' end,
    case when not s.pickup and (not s.delivers or s.delivery_plan is null) then 'التوصيل ومواعيده' end, case when s.license_status not in ('approved', 'pending') then 'الرخصة' end), ''), 'كامل ✓') as "وش ناقصه"
from public.stores s left join auth.users u on u.id = s.owner_id
cross join lateral (select count(*) n, count(*) filter (where m <> '') bad, string_agg(distinct nullif(m, ''), ' / ') miss from (
  select concat_ws('، ', case when coalesce(cardinality(x.images), 0) = 0 then 'صورة' end, case when char_length(trim(coalesce(x.description, ''))) < 20 then 'وصف' end, case when x.price is null then 'سعر' end,
    case when coalesce(x.category, s.category) in ('food','sweets','drinks','perfume','care','spices','crafts','gifts','fashion','art','kids') and char_length(trim(coalesce(x.ingredients, ''))) < 3 then 'مكونات' end) m
  from public.products x where x.store_id = s.id and x.is_available) y) p
where s.status <> 'deleted' order by s.owner_id is null, s.id;
notify pgrst, 'reload schema';
