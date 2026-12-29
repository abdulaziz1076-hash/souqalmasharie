-- ============================================================
-- سوق المشاريع · تحديث 57
-- الاسم الإنجليزي مربوط برقم المتجر أو المنتج، مب بالنص. قبله متجر كان يقدر يغير اسم متجر ثاني عند الزائر الإنجليزي
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.en_texts()') is null or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'products' and column_name = 'name_en') then raise exception 'القاعدة ناقصها تحديث 56. ما تغير شي، كلم مهندس البرمجيات'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v57'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v57-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v57-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v57-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v57-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v57-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v57-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;



-- ---------- 1) الأسماء الإنجليزية برقم المتجر والمنتج والمقال ----------
-- s: رقم المتجر [الاسم، الوصف القصير، الرابط]. p: رقم المنتج واسمه. t: رقم المقال [العنوان، المقتطف]
create or replace function public.en_texts() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('v', 2,
    's', (select coalesce(jsonb_object_agg(s.id::text, jsonb_build_array(nullif(trim(s.name_en), ''), nullif(trim(s.tagline_en), ''), s.slug)), '{}') from public.stores s
          where s.status = 'active' and coalesce(nullif(trim(s.name_en), ''), nullif(trim(s.tagline_en), '')) is not null),
    'p', (select coalesce(jsonb_object_agg(p.id::text, trim(p.name_en)), '{}') from public.products p join public.stores s on s.id = p.store_id
          where s.status = 'active' and p.is_available and coalesce(trim(p.name_en), '') <> ''),
    't', (select coalesce(jsonb_object_agg(o.id::text, jsonb_build_array(nullif(trim(o.title_en), ''), nullif(trim(o.excerpt_en), ''))), '{}') from public.posts o
          where o.status = 'published' and coalesce(nullif(trim(o.title_en), ''), nullif(trim(o.excerpt_en), '')) is not null)) $$;
revoke all on function public.en_texts() from public;
grant execute on function public.en_texts() to anon, authenticated;

-- ---------- 2) رقم المتجر مع اسمه في "طلباتي" واقتراحات البحث ----------
CREATE OR REPLACE FUNCTION public.my_orders()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('token', o.token, 'number', o.number, 'status', o.status, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
           'created_at', o.created_at, 'store_name', s.name, 'store_id', s.id, 'items', jsonb_array_length(o.items)) order by o.created_at desc), '[]'::jsonb)
  from (select * from public.orders where customer_user = auth.uid() order by created_at desc limit 50) o
  join public.stores s on s.id = o.store_id
$function$;
CREATE OR REPLACE FUNCTION public.search_suggest(p_q text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ws text[] := public.search_words(p_q); pr jsonb; st jsonb; ct jsonb; n int; nr boolean;
begin
  if cardinality(ws) = 0 or char_length(public.ar_norm(p_q)) < 2 then return '{}'::jsonb; end if;
  with h as materialized (select * from public.search_products_hits(p_q)),
  t as (select p.id, p.name, p.price, p.images[1] img, s.name store, s.id sid, h.score, p.created_at from h join public.products p on p.id = h.id join public.stores s on s.id = p.store_id order by h.score desc, p.created_at desc limit 5)
  select (select count(*) from h), (select coalesce(bool_or(near), false) from h), (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price', t.price, 'img', t.img, 'store', t.store, 'store_id', t.sid) order by t.score desc, t.created_at desc) from t) into n, nr, pr;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'logo', logo_url) order by score desc) into st from (
    select s.slug, s.name, s.logo_url, sum(x.pt) score from public.stores s cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w, true), public.ar_norm(s.name), '', public.ar_norm(concat_ws(' ', s.slug, s.name_en)), '', true) pt) x
    where s.status = 'active' and x.pt > 0 group by s.id having count(*) = cardinality(ws) order by 4 desc limit 3) q;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name)) into ct from (
    select c.slug, c.name from public.categories c cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w), '', public.ar_norm(c.name), '', '', false) pt) x
    where x.pt > 0 and exists (select 1 from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available and coalesce(p.category, s.category) = c.slug)
    group by c.slug, c.name, c.sort having count(*) = cardinality(ws) order by c.sort limit 2) q;
  return jsonb_build_object('n', n, 'near', nr, 'products', coalesce(pr, '[]'), 'stores', coalesce(st, '[]'), 'cats', coalesce(ct, '[]'));
end $function$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v57-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v57-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v57 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
  case when s.owner_id is null then 'ما استلمه صاحبه' else coalesce('آخر دخول ' || to_char(u.last_sign_in_at at time zone 'Asia/Dubai', 'MM/DD HH24:MI'), 'مستلم') end as "الصاحب",
  p.n as "المنتجات", p.bad as "ناقصة", (select count(*) from public.orders o where o.store_id = s.id) as "الطلبات",
  coalesce(nullif(concat_ws('، ', case when coalesce(trim(concat(s.whatsapp, s.phone, s.instagram, s.tiktok, s.snapchat, s.website, s.public_email)), '') = '' then 'قناة تواصل' end, case when s.logo_url is null then 'الشعار' end, case when p.n = 0 then 'منتجات' end,
    case when p.bad > 0 then 'بيانات منتجات (' || p.miss || ')' end, case when cardinality(s.pay_methods) = 0 then 'طرق الدفع' end,
    case when not s.pickup and (not s.delivers or s.delivery_plan is null) then 'التوصيل ومواعيده' end, case when s.license_status not in ('approved', 'pending') then 'الرخصة' end), ''), 'كامل ✓') as "وش ناقصه"
from public.stores s left join auth.users u on u.id = s.owner_id
cross join lateral (select count(*) n, count(*) filter (where m <> '') bad, string_agg(distinct nullif(m, ''), ' / ') miss from (
  select concat_ws('، ', case when coalesce(cardinality(x.images), 0) = 0 then 'صورة' end, case when char_length(trim(coalesce(x.description, ''))) < 20 then 'وصف' end, case when x.price is null then 'سعر' end,
    case when coalesce(x.category, s.category) in ('food','sweets','drinks','perfume','care','spices','crafts','gifts','fashion','art','kids') and char_length(trim(coalesce(x.ingredients, ''))) < 3 then 'مكونات' end) m
  from public.products x where x.store_id = s.id and x.is_available) y) p
where s.status <> 'deleted' order by s.owner_id is null, s.id;
notify pgrst, 'reload schema';
