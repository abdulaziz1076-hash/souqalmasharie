-- ============================================================
-- سوق المشاريع · تحديث 59
-- خانة إنجليزي لكل نص يكتبه المتجر، ومعها مكان لعلامة "ترجمة تلقائية"
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.en_texts()') is null or public.en_texts()->>'v' is distinct from '2' then raise exception 'القاعدة ناقصها تحديث 57. ما تغير شي، كلم مهندس البرمجيات'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v59'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v59-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v59-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','en','en_auto']), '{}') from public.stores s
  union all select 'v59-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p) - array['en','en_auto']), '{}') from public.products p
  union all select 'v59-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v59-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v59-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;

-- ---------- 1) الخانات ----------
-- en: النصوص بالإنجليزي، مثل {"about":"…","opts":{"كبير":"Large"}}. الأسماء والأوصاف باقية في أعمدتها (name_en وأخواتها)
-- en_auto: أسماء الخانات اللي ترجمها النظام مب صاحب المتجر، مثل {about,name,"opts:كبير"}. إذا عدلها المتجر تنشال العلامة
alter table public.stores add column if not exists en jsonb not null default '{}', add column if not exists en_auto text[] not null default '{}';
alter table public.products add column if not exists en jsonb not null default '{}', add column if not exists en_auto text[] not null default '{}';
alter table public.store_locations add column if not exists note_en text;
-- المسموح: خانات معروفة بس، وكل وحدة لها طول. opts وco: النص العربي ومقابله
create or replace function public.en_ok(e jsonb, lim jsonb) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select case when jsonb_typeof(e) is distinct from 'object' then false else not exists (
    select 1 from jsonb_each(e) x where not coalesce(case
      when not lim ? x.key then false
      when x.key in ('opts', 'co') then case when jsonb_typeof(x.value) <> 'object' then false else (select count(*) <= 60 and coalesce(bool_and(jsonb_typeof(y.value) = 'string' and char_length(y.key) <= 40 and char_length(y.value #>> '{}') between 1 and (lim->>x.key)::int), true) from jsonb_each(x.value) y) end
      else jsonb_typeof(x.value) = 'string' and char_length(x.value #>> '{}') between 1 and (lim->>x.key)::int end, false)) end $$;
revoke all on function public.en_ok(jsonb, jsonb) from public;
grant execute on function public.en_ok(jsonb, jsonb) to anon, authenticated, service_role;
do $$ begin
  -- رقم الحساب ممنوع في ملاحظة الدفع، بالعربي والإنجليزي
  if not exists (select 1 from pg_constraint where conname = 'stores_en_ok') then alter table public.stores add constraint stores_en_ok check (
    public.en_ok(en, '{"about":2000,"area":80,"notice":200,"prep_time":60,"pickup_note":240,"delivery_note":240,"pay_note":180,"deposit_note":300,"return_terms":300,"policy_cancel":600,"policy_return":600,"co":60}')
    and regexp_replace(coalesce(en->>'pay_note', ''), '[\s-]', '', 'g') !~ '\d{8,}' and cardinality(en_auto) <= 80); end if;
  if not exists (select 1 from pg_constraint where conname = 'products_en_ok') then alter table public.products add constraint products_en_ok check (
    public.en_ok(en, '{"section":60,"ingredients":900,"opts":60}') and cardinality(en_auto) <= 80); end if;
  if not exists (select 1 from pg_constraint where conname = 'store_locations_en_len') then alter table public.store_locations add constraint store_locations_en_len check (char_length(note_en) <= 240); end if;
end $$;

-- ---------- 2) الموقع يقراها ----------
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || case when public.store_off(s) then jsonb_build_object('mode', 'closed', 'no_wa', true) else '{}'::jsonb end || jsonb_build_object('phone', case when coalesce(s.whatsapp, '') = '' then s.phone end, 'claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','name_en','tagline_en','en','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $function$;

CREATE OR REPLACE FUNCTION public.store_page(p_slug text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('s', public.pub_store(s),
    'products', public.browse_products(p_store => s.id, p_sort => 'top', p_limit => 60),
    'loc', (select jsonb_build_object('lat', l.lat, 'lng', l.lng, 'note', l.note, 'note_en', l.note_en) from public.store_locations l where l.store_id = s.id and l.is_public limit 1),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at from public.reviews where store_id = s.id and not hidden order by created_at desc limit 20) r))
  from public.stores s where ((p_slug is not null and (s.slug = p_slug or s.id = (select store_id from public.store_slugs where slug = p_slug))) or (p_slug is null and s.id = p_id))
    and (s.status = 'active' or public.can(s.id, 'any') or public.admin_can('any')) limit 1 $function$;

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
    'token', o.token, 'can_act', public.order_can_act(p_token), 'number', o.number, 'status', o.status, 'items', o.items, 'units', case when o.status = 'delivered' then to_jsonb(public.agreed_units(o.items, o.subtotal)) end, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
    'fulfillment', o.fulfillment, 'created_at', o.created_at, 'confirmed_at', o.confirmed_at, 'ready_at', o.ready_at,
    'out_at', o.out_at, 'delivered_at', o.delivered_at, 'closed_at', o.closed_at, 'due_at', o.due_at,
    'earliest_date', o.earliest_date, 'preferred_time', o.preferred_time, 'reason', o.decline_reason,
    'ship', (select jsonb_build_object('co', p.name, 'driver', h.driver_name, 'phone', h.driver_phone) from public.shipments h join public.partners p on p.id = h.partner_id where h.order_id = o.id and h.status = 'picked'),
    'refs_n', cardinality(o.refs), 'refs', case when o.customer_user is not null and o.customer_user = auth.uid() then to_jsonb(o.refs) else '[]'::jsonb end,
    'customer_name', o.customer_name, 'proposal', o.proposal, 'proposal_status', o.proposal_status,
    'store', jsonb_build_object('name', s.name, 'slug', s.slug, 'whatsapp', s.whatsapp, 'phone', s.phone, 'instagram', s.instagram, 'tiktok', s.tiktok, 'snapchat', s.snapchat, 'website', s.website, 'public_email', s.public_email, 'logo_url', s.logo_url,
                                'policy_cancel', s.policy_cancel, 'policy_return', s.policy_return, 'pay_methods', s.pay_methods, 'pay_note', s.pay_note, 'en', s.en),
    'pickup_location', case when loc.store_id is not null then jsonb_build_object('lat', loc.lat, 'lng', loc.lng, 'note', loc.note, 'note_en', loc.note_en) end,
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

CREATE OR REPLACE FUNCTION public.en_texts()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('v', 2,
    's', (select coalesce(jsonb_object_agg(s.id::text, jsonb_build_array(nullif(trim(s.name_en), ''), nullif(trim(s.tagline_en), ''), s.slug)), '{}') from public.stores s
          where s.status = 'active' and coalesce(nullif(trim(s.name_en), ''), nullif(trim(s.tagline_en), '')) is not null),
    'p', (select coalesce(jsonb_object_agg(p.id::text, trim(p.name_en)), '{}') from public.products p join public.stores s on s.id = p.store_id
          where s.status = 'active' and p.is_available and coalesce(trim(p.name_en), '') <> ''),
    -- قسم المنتج وخياراته: للبطاقات والسلة والطلبات
    'x', (select coalesce(jsonb_object_agg(p.id::text, jsonb_strip_nulls(jsonb_build_object('s', p.en->'section', 'o', p.en->'opts'))), '{}') from public.products p join public.stores s on s.id = p.store_id
          where s.status = 'active' and p.is_available and (p.en ? 'section' or p.en ? 'opts')),
    't', (select coalesce(jsonb_object_agg(o.id::text, jsonb_build_array(nullif(trim(o.title_en), ''), nullif(trim(o.excerpt_en), ''))), '{}') from public.posts o
          where o.status = 'published' and coalesce(nullif(trim(o.title_en), ''), nullif(trim(o.excerpt_en), '')) is not null)) $function$;

-- ---------- 3) موظف المتجر اللي معه "الطلبات" يعدل رسالة العملاء بالإنجليزي مثل العربي، بس هي ----------
CREATE OR REPLACE FUNCTION public.stores_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare allowed text[] := array['status','status_reason','is_featured','license_status','license_note','license_expires','approved_at',
                                'trial_ends_at','plan','plan_until','owner_id','updated_at','support_until','boost','level'];
begin
  new.updated_at := now();
  if new.mode <> 'closed' then new.closed_until := null; end if;
  if auth.uid() is null or current_setting('souq.sys', true) = 'on' then return new; end if;
  if public.is_admin() and new.owner_id is distinct from auth.uid() then
    -- المشرف: الإدارة نعم، محتوى المتجر بإذن صاحبه بس
    if (to_jsonb(new) - allowed) is distinct from (to_jsonb(old) - allowed) and not coalesce(old.support_until > now(), false) then
      raise exception 'support_access_required' using errcode = '42501';
    end if;
    return new;
  end if;
  if public.is_admin() then return new; end if;
  -- موظف المنصة (المتاجر): مراجعة الرخصة والحالة بس، بدون محتوى المتجر ولا حذفه ولا تغيير صاحبه
  if public.admin_can('stores') and not public.can(old.id, 'any') then
    if (to_jsonb(new) - array['status','status_reason','license_status','license_note','license_expires','approved_at','trial_ends_at','updated_at','level','boost'])
       is distinct from (to_jsonb(old) - array['status','status_reason','license_status','license_note','license_expires','approved_at','trial_ends_at','updated_at','level','boost'])
       or (new.status = 'deleted' and old.status <> 'deleted') then raise exception 'not_allowed' using errcode = '42501'; end if;
    return new;
  end if;
  -- موظف المتجر: اللي معه "بيانات المتجر" يعدلها بدون الحالة والرابط، واللي معه "الطلبات" يوقف الاستقبال ويفتحه بس
  if new.owner_id is distinct from auth.uid() then
    if public.can(old.id, 'store') then
      if new.status is distinct from old.status or new.slug is distinct from old.slug or new.whatsapp is distinct from old.whatsapp then raise exception 'owner_only' using errcode = '42501'; end if;
    elsif (to_jsonb(new) - array['mode','closed_until','notice','updated_at','level','boost','en','en_auto']) is distinct from (to_jsonb(old) - array['mode','closed_until','notice','updated_at','level','boost','en','en_auto'])
          or (new.en - 'notice') is distinct from (old.en - 'notice') then
      raise exception 'not_allowed' using errcode = '42501';
    end if;
  end if;
  if new.support_until is distinct from old.support_until then raise exception 'not_allowed' using errcode = '42501'; end if;
  if new.id is distinct from old.id or new.owner_id is distinct from old.owner_id
     or new.status_reason is distinct from old.status_reason
     or new.license_status is distinct from old.license_status
     or new.license_note is distinct from old.license_note
     or new.license_expires is distinct from old.license_expires
     or new.approved_at is distinct from old.approved_at
     or new.vat_trn is distinct from old.vat_trn
     or new.vat_name is distinct from old.vat_name
     or new.vat_address is distinct from old.vat_address
     or new.vat_status is distinct from old.vat_status
     or new.vat_note is distinct from old.vat_note
     or new.vat_since is distinct from old.vat_since
     or new.vat_requested_at is distinct from old.vat_requested_at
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
end $function$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','en','en_auto'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) - array['en','en_auto'] from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v59-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v59-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v59 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
