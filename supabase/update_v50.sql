-- ============================================================
-- سوق المشاريع · تحديث 50
-- البحث الذكي، التوصيل على العميل إذا المتجر ما حدد سعره، المتاجر اللي ما استلمها أصحابها، تنبيه الإدارة عن الطلب المتأخر
-- شغّل update_v47.sql قبله. آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
create extension if not exists fuzzystrmatch with schema extensions;
begin;
do $$ begin
  if to_regprocedure('public.fin_view_store(bigint)') is null then raise exception 'شغّل update_v47.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v50'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v50-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v50-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost']), '{}') from public.stores s
  union all select 'v50-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v50-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'admin_told_at'), '{}') from public.orders o
  union all select 'v50-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v50-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;


-- ---------- 1) المتجر ما حدد سعر التوصيل: العميل يختار استلام من الفرع، أو التوصيل على العميل ----------
create or replace function public.delivery_unset(s public.stores) returns boolean language sql stable set search_path = public, pg_temp as $$
  select s.delivery_fees is null and s.fee_amount is null and (s.delivers or not s.pickup) $$;

-- ---------- 2) البحث ----------
-- الكلمة بشكل واحد: بدون همزات وتشكيل، والتاء المربوطة هاء، والألف المقصورة ياء، وبدون "ال"
create or replace function public.ar_norm(p text) returns text language sql immutable parallel safe set search_path = public, pg_temp as $$
  select trim(regexp_replace(regexp_replace(' ' || regexp_replace(translate(regexp_replace(regexp_replace(lower(coalesce(p, '')),
      '[\u064B-\u065F\u0670\u0640\u200c-\u200f]', '', 'g'), '[^\u0621-\u064A\u0671-\u06D30-9a-z٠-٩]+', ' ', 'g'),
      'أإآٱةىؤئگکیپچڤ٠١٢٣٤٥٦٧٨٩', 'ااااهيويككيبجف0123456789'), ' ', '  ', 'g') || ' ', ' (و?)ال(?=[^ ]{3,})', ' \1', 'g'), ' +', ' ', 'g')) $$;

-- الكلمات اللي لها نفس المعنى (عربي وإنجليزي وطرق الكتابة)
create table if not exists public.search_syn (id int primary key, words text not null);
alter table public.search_syn enable row level security;
revoke all on public.search_syn from public, anon, authenticated;
insert into public.search_syn (id, words) values
  (1, 'ماتشا matcha ماتشي'),
  (2, 'رامن ramen رامين'),
  (3, 'سوشي sushi'),
  (4, 'نودلز noodles نودل شعيريه اندومي'),
  (5, 'ادامامي edamame ايدامامي'),
  (6, 'تمبورا tempura تيمبورا'),
  (7, 'قهوه coffee كوفي cafe'),
  (8, 'لاتيه latte لاتي'),
  (9, 'موكا mocha'),
  (10, 'شاي tea كرك karak'),
  (11, 'كيك cake كيكه كعك تورته'),
  (12, 'كوكيز cookies cookie كوكي بسكويت بسكوت biscuit'),
  (13, 'حلويات حلا حلى حلو sweets sweet dessert desserts ديزرت'),
  (14, 'شوكولاته chocolate شوكولا شوكلاته شوكلت شوكليت جوكلت كاكاو'),
  (15, 'فراوله strawberry'),
  (16, 'فانيلا vanilla فانيليا'),
  (17, 'كراميل caramel'),
  (18, 'عطر عطور perfume perfumes بارفان fragrance'),
  (19, 'بخور دخون incense bakhoor bukhoor دخن'),
  (20, 'عود oud oudh'),
  (21, 'لبان frankincense'),
  (22, 'هديه هدايا gift gifts'),
  (23, 'ورد زهور flowers flower roses'),
  (24, 'عبايه عبايات عبي abaya abayas'),
  (25, 'كولا cola coke كوكاكولا كوكاكولا'),
  (26, 'سبرايت sprite'),
  (27, 'فانتا fanta'),
  (28, 'ماء مويه water'),
  (29, 'عصير عصاير عصيرات juice'),
  (30, 'مشروبات مشروب drinks drink'),
  (31, 'برجر burger برغر همبرجر همبرغر'),
  (32, 'بيتزا pizza'),
  (33, 'رز ارز عيش rice'),
  (34, 'دجاج chicken'),
  (35, 'لحم meat beef'),
  (36, 'سمك fish'),
  (37, 'سلمون salmon سالمون'),
  (38, 'تونه tuna'),
  (39, 'كراب crab سلطعون'),
  (40, 'ربيان روبيان shrimp shrimps جمبري قريدس'),
  (41, 'سلطه salad سلطات'),
  (42, 'شوربه soup سوب'),
  (43, 'خيار cucumber'),
  (44, 'عسل honey'),
  (45, 'تمر تمور dates'),
  (46, 'مكسرات nuts'),
  (47, 'بهارات توابل spices'),
  (48, 'تان tan tanning تسمير سمره برونزاج'),
  (49, 'كريم cream لوشن lotion'),
  (50, 'زيت زيوت oil'),
  (51, 'صابون soap'),
  (52, 'شمع شموع candle candles'),
  (53, 'عنايه care skincare بشره'),
  (54, 'العاب لعبه لعب games game toys toy'),
  (55, 'ورق كروت بطاقات cards'),
  (56, 'ملابس لبس clothes fashion ازياء'),
  (57, 'فستان فساتين dress dresses'),
  (58, 'شنطه شنط bag bags حقيبه حقايب'),
  (59, 'نبات نباتات زرع plants plant'),
  (60, 'كوب اكواب cup mug')
on conflict (id) do update set words = excluded.words;

-- كل أشكال كلمة وحدة. p_fuzzy: نقبل غلطة كتابة
create or replace function public.search_alts(w text, p_fuzzy boolean default false) returns text[] language sql stable set search_path = public, extensions, pg_temp as $$
  select array_agg(distinct a) from (
    select w a
    union select left(w, -1) where length(w) >= 4 and w ~ '[هيا]$' and w !~ '[a-z]'
    union select left(w, -2) where length(w) >= 5 and w ~ '(ات|يه|ين)$'
    union select x from public.search_syn s cross join lateral (select string_to_array(public.ar_norm(s.words), ' ') g) z cross join lateral unnest(z.g) x
      where w = any(z.g) or (length(w) >= 4 and exists (select 1 from unnest(z.g) y where length(y) >= 4 and regexp_replace(y, '[هيا]$', '') = regexp_replace(w, '[هيا]$', ''))) or (p_fuzzy and length(w) >= 4 and exists (select 1 from unnest(z.g) y where length(y) >= 4 and levenshtein(left(y, 40), left(w, 40)) <= case when length(w) >= 6 then 2 else 1 end))
  ) q where a <> '' $$;

-- نقاط كلمة وحدة في منتج أو متجر: الاسم أهم شي، وبعده القسم والمتجر، وآخر شي الوصف
create or replace function public.search_points(w text, alts text[], n text, se text, st text, rest text, p_fuzzy boolean) returns real language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare a text; r real := 0; lim int;
begin
  foreach a in array alts loop
    if n = a then r := greatest(r, 20);
    elsif n like '% ' || a || ' %' or n like a || ' %' or n like '% ' || a then r := greatest(r, 15); end if;
    continue when length(a) < 3 and a <> w;                       -- كلمة قصيرة: لازم تطابق بالكامل
    if length(a) >= 3 and (' ' || n) like '% ' || a || '%' then r := greatest(r, 11);
    elsif length(a) < 3 and (' ' || n) like '% ' || a || '%' then r := greatest(r, 5); end if;
    if length(a) >= 3 then
      if (' ' || se) like '% ' || a || '%' or (' ' || se) like '% و' || a || '%' then r := greatest(r, 6); end if;
      if (' ' || st) like '% ' || a || '%' then r := greatest(r, 7); end if;
      if (' ' || rest) like '% ' || a || '%' then r := greatest(r, 2); end if;
    end if;
  end loop;
  if r = 0 and length(w) >= 4 and n like '%' || w || '%' then r := 4; end if;
  if r = 0 and length(w) >= 5 and replace(n || ' ' || st, ' ', '') like '%' || w || '%' then r := 4; end if;  -- "قلوتان" = "قلو تان"
  if r = 0 and p_fuzzy and length(w) >= 4 then
    lim := case when length(w) >= 6 then 2 else 1 end;
    if exists (select 1 from unnest(string_to_array(n || ' ' || se || ' ' || st, ' ')) x where length(x) >= 3 and abs(length(x) - length(w)) <= lim and levenshtein(left(x, 40), left(w, 40)) <= lim) then r := 3; end if;
  end if;
  return r;
end $$;

create or replace function public.search_words(p_q text) returns text[] language sql stable set search_path = public, pg_temp as $$
  with a as (select w, o from unnest(string_to_array(public.ar_norm(left(p_q, 80)), ' ')) with ordinality u(w, o) where w <> ''),
  b as (select w, o from a where w not in ('في','من','مع','عن','على','ابي','ابغي','ابا','اريد','عندكم','the','a','an','and','of','for','with','متجر','محل','منتج','منتجات','store','shop'))
  select coalesce((select array_agg(w order by o) from (select w, min(o) o from b group by w order by 2 limit 6) x), (select array_agg(w order by o) from (select * from a order by o limit 6) y), '{}') $$;

-- المنتجات المطابقة. نبدأ بالمطابق، وإذا ما لقينا نقبل غلطة كتابة، وإذا ما لقينا نكتفي ببعض الكلمات (near = أقرب شي)
create or replace function public.search_products_hits(p_q text, p_store bigint default null) returns table (id uuid, score real, near boolean) language plpgsql stable security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); stage int; need int;
begin
  if cardinality(ws) = 0 then return; end if;
  for stage in 1 .. 3 loop
    continue when stage = 3 and cardinality(ws) < 2;
    need := case when stage = 3 then 1 else cardinality(ws) end;
    return query
      with d as materialized (
        select p.id, public.ar_norm(p.name) n, public.ar_norm(concat_ws(' ', p.section, c.name)) se, public.ar_norm(s.name || ' ' || s.slug) st,
               public.ar_norm(concat_ws(' ', left(p.description, 600), left(p.ingredients, 300), p.option_values::text, s.tagline)) rest
        from public.products p join public.stores s on s.id = p.store_id left join public.categories c on c.slug = coalesce(p.category, s.category)
        where s.status = 'active' and p.is_available and (p_store is null or s.id = p_store)),
      w as materialized (select u.w, public.search_alts(u.w, stage > 1) a from unnest(ws) u(w))
      select d.id, (sum(x.pt) + max(case when d.n like public.ar_norm(p_q) || '%' then 4 else 0 end))::real, stage > 1
      from d cross join w cross join lateral (select public.search_points(w.w, w.a, d.n, d.se, d.st, d.rest, stage > 1) pt) x
      where x.pt > 0 group by d.id having count(*) >= need;
    if found then return; end if;
  end loop;
end $$;

-- المتاجر: اسمها ووصفها ومنطقتها وقسمها، أو عندها منتج يطابق
create or replace function public.search_stores_hits(p_q text) returns table (id bigint, score real, near boolean) language plpgsql stable security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); fz boolean;
begin
  if cardinality(ws) = 0 then return; end if;
  foreach fz in array array[false, true] loop
    return query
      with w as materialized (select u.w, public.search_alts(u.w, fz) a from unnest(ws) u(w)),
      own as (
        select s.id, sum(x.pt)::real + 10 sc from public.stores s left join public.categories c on c.slug = s.category cross join w
        cross join lateral (select public.search_points(w.w, w.a, public.ar_norm(s.name), public.ar_norm(c.name), public.ar_norm(s.slug), public.ar_norm(concat_ws(' ', s.tagline, s.emirate, s.area)), fz) pt) x
        where s.status = 'active' and x.pt > 0 group by s.id having count(*) >= cardinality(ws)),
      byp as (select p.store_id id, max(h.score) sc, bool_and(h.near) nr from public.search_products_hits(p_q) h join public.products p on p.id = h.id where fz or not h.near group by p.store_id)
      select coalesce(own.id, byp.id), greatest(coalesce(own.sc, 0), coalesce(byp.sc, 0))::real, fz from own full join byp on byp.id = own.id;
    if found then return; end if;
  end loop;
end $$;

-- الاقتراحات وأنت تكتب
create or replace function public.search_suggest(p_q text) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare ws text[] := public.search_words(p_q); pr jsonb; st jsonb; ct jsonb; n int; nr boolean;
begin
  if cardinality(ws) = 0 or char_length(public.ar_norm(p_q)) < 2 then return '{}'::jsonb; end if;
  with h as materialized (select * from public.search_products_hits(p_q)),
  t as (select p.id, p.name, p.price, p.images[1] img, s.name store, h.score, p.created_at from h join public.products p on p.id = h.id join public.stores s on s.id = p.store_id order by h.score desc, p.created_at desc limit 5)
  select (select count(*) from h), (select coalesce(bool_or(near), false) from h), (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price', t.price, 'img', t.img, 'store', t.store) order by t.score desc, t.created_at desc) from t) into n, nr, pr;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'logo', logo_url) order by score desc) into st from (
    select s.slug, s.name, s.logo_url, sum(x.pt) score from public.stores s cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w, true), public.ar_norm(s.name), '', public.ar_norm(s.slug), '', true) pt) x
    where s.status = 'active' and x.pt > 0 group by s.id having count(*) = cardinality(ws) order by 4 desc limit 3) q;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name)) into ct from (
    select c.slug, c.name from public.categories c cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w), '', public.ar_norm(c.name), '', '', false) pt) x
    where x.pt > 0 and exists (select 1 from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available and coalesce(p.category, s.category) = c.slug)
    group by c.slug, c.name, c.sort having count(*) = cardinality(ws) order by c.sort limit 2) q;
  return jsonb_build_object('n', n, 'near', nr, 'products', coalesce(pr, '[]'), 'stores', coalesce(st, '[]'), 'cats', coalesce(ct, '[]'));
end $$;
revoke execute on function public.search_products_hits(text, bigint), public.search_stores_hits(text), public.search_alts(text, boolean), public.search_points(text, text[], text, text, text, text, boolean), public.search_words(text) from public, anon, authenticated;
revoke execute on function public.search_suggest(text) from public;
grant execute on function public.search_suggest(text) to anon, authenticated;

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
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.id = any(hi))
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed'))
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
  r  jsonb; hi bigint[]; hs real[]; nr boolean := false;
begin
  if t is not null then
    select coalesce(array_agg(h.id), '{}'), coalesce(array_agg(h.score), '{}'), coalesce(bool_or(h.near), false) into hi, hs, nr from public.search_stores_hits(t) h;
  end if;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('near', nr, 'id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (p_ids is null or s.id::text = any(p_ids))
      and (t is null or s.id = any(hi))
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup or public.delivery_unset(s))
        and (not 'today' = any(fl) or s.mode = 'open')
        and (not 'front' = any(fl) or public.store_ready(s))))
    order by case when t is not null and p_sort = 'top' then hs[array_position(hi, s.id)] end desc nulls last,
             case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $function$;

-- ---------- 3) الطلب ----------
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
  update public.stock_moves set ref = o.number where store_id = p_store and reason = 'طلب من الموقع' and ref is null and at = now();
  return jsonb_build_object('number', o.number, 'token', o.token, 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;

-- ---------- 4) الإدارة تعرف إذا الطلب انتظر نص ساعة وما أحد شافه ----------
alter table public.orders add column if not exists admin_told_at timestamptz;
CREATE OR REPLACE FUNCTION public.push_tick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders;
begin
  begin perform public.reopen_stores(); exception when others then null; end;
  for o in select * from public.orders where status = 'new' and seen_at is null and reminded_at is null
             and coalesce(opens_at, created_at) < now() - interval '10 minutes' for update skip locked loop
    update public.orders set reminded_at = now() where id = o.id;
    perform public.notify('store', o.store_id::text, 'تذكير: طلب ' || o.number || ' ينتظرك',
      'الطلب ينتهي إذا ما رديت خلال 24 ساعة', '/dashboard/orders', 'order-' || o.id);
    perform public.notify('order', o.id::text, 'المتجر ما شاف طلبك للحين',
      'أرسل له الطلب على الواتساب من صفحة الطلب', '/track?t=' || o.token, 'order-' || o.id);
  end loop;
  -- المتجر ما شاف الطلب نص ساعة: الإدارة تعرف وتتصل فيه
  for o in select * from public.orders where status = 'new' and seen_at is null and admin_told_at is null
             and coalesce(opens_at, created_at) < now() - interval '30 minutes' and created_at > now() - interval '1 day' for update skip locked loop
    update public.orders set admin_told_at = now() where id = o.id;
    perform public.notify('admins', null, 'طلب ' || o.number || ' ما أحد شافه من نص ساعة',
      'المتجر: ' || coalesce((select name from public.stores where id = o.store_id), '') || '. كلمه على الواتساب', '/admin/orders', 'late-' || o.id);
  end loop;
  if exists (select 1 from public.notify_queue where sent_at is null and created_at < now() - interval '1 minute') then
    perform public.push_kick();
  end if;
end $function$;

-- ---------- 5) إذا الجوال ما قدر يفعّل التنبيه، نعرف وين وقف ----------
create table if not exists public.push_issues (id bigint generated always as identity primary key, user_id uuid, step text, error text, ua text, at timestamptz not null default now());
alter table public.push_issues enable row level security;
revoke all on public.push_issues from public, anon, authenticated;
create or replace function public.push_fail(p_step text, p_error text, p_ua text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null or (select count(*) from public.push_issues where user_id = auth.uid() and at > now() - interval '1 day') >= 20 then return; end if;
  insert into public.push_issues (user_id, step, error, ua) values (auth.uid(), left(p_step, 20), left(p_error, 200), left(p_ua, 220));
  delete from public.push_issues where at < now() - interval '30 days';
end $$;
revoke execute on function public.push_fail(text, text, text) from public, anon;
grant execute on function public.push_fail(text, text, text) to authenticated;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'admin_told_at' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v50-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v50-chk';
end $$;

commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v50 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
