-- ============================================================
-- سوق المشاريع · تحديث 50.2
-- إصلاحات الفحص: قفل الوظائف الداخلية، حد لمحاولات البحث عن طلب، إخفاء الخانات الداخلية، رمز تحقق اختياري للإدارة،
-- التنبيهات الناقصة، والحسابات في النسخة الاحتياطية
-- ارفع ملفات الموقع أول، وبعدها شغّل هذا الملف. آمن تشغله أكثر من مرة. ما يلمس بيانات أي متجر حقيقي.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.delivery_unset(public.stores)') is null then raise exception 'شغّل update_v50.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v502'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v502-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v502-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost']), '{}') from public.stores s
  union all select 'v502-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v502-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'token'), '{}') from public.orders o
  union all select 'v502-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v502-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;



-- ---------- 1) الوظائف الداخلية: الجدولة تشغلها بس، مب الزوار ----------
revoke execute on function public.push_daily() from public, anon, authenticated;
revoke execute on function public.push_prune() from public, anon, authenticated;
revoke execute on function public.returns_tick() from public, anon, authenticated;
-- المبلغ المدفوع لطلب: للمتجر وموظفينه والمالية بس
create or replace function public.order_paid(p_order uuid) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(sum(amount), 0) from public.fin_entries where order_id = p_order and kind = 'receipt' and status = 'ok'
    and (public.can(store_id, 'any') or public.admin_can('finance')) $$;
revoke execute on function public.order_paid(uuid) from public, anon;
grant execute on function public.order_paid(uuid) to authenticated;

-- ---------- 2) البحث عن طلب: 10 محاولات غلط بالساعة لكل رقم جوال، و30 لكل جهاز ----------
create table if not exists public.find_tries (k text not null, at timestamptz not null default now());
create index if not exists find_tries_k on public.find_tries (k, at);
alter table public.find_tries enable row level security;
revoke all on public.find_tries from public, anon, authenticated;
create or replace function public.find_order(p_number text, p_phone text) returns text language plpgsql volatile security definer set search_path = public, pg_temp as $$
declare v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v text;
        v_num text := upper(trim(coalesce(p_number, ''))); h jsonb; v_ip text;
begin
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2); elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if v_num ~ '^[0-9]+$' then v_num := 'SQ-' || v_num; end if;
  begin h := nullif(current_setting('request.headers', true), '')::jsonb; exception when others then h := null; end;
  v_ip := md5('souq' || coalesce(h->>'cf-connecting-ip', trim(split_part(h->>'x-forwarded-for', ',', 1)), ''));   -- ما نحفظ العنوان نفسه
  delete from public.find_tries where at < now() - interval '1 hour';
  if (select count(*) from public.find_tries where k = 'p' || md5(v_ph)) >= 10
     or (h is not null and (select count(*) from public.find_tries where k = 'i' || v_ip) >= 30) then raise exception 'too_many_tries'; end if;
  select token into v from public.orders where number = v_num and customer_whatsapp = v_ph;
  -- المحاولة الغلط لازم تنحفظ، عشان كذا نرجع فاضي بدل خطأ (الخطأ يلغي التسجيل)
  if v is null then insert into public.find_tries (k) values ('p' || md5(v_ph)), ('i' || v_ip); end if;
  return v;
end $$;

-- ---------- 3) بيانات المتجر العامة: الخانات اللي يحتاجها العميل بس ----------
create or replace function public.store_open(p_id bigint) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.stores where id = p_id and status = 'active') $$;
create or replace function public.pub_store(s public.stores) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select jsonb_object_agg(e.key, e.value) || jsonb_build_object('claimed', s.owner_id is not null)
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $$;
create or replace function public.pub_product(p public.products) returns jsonb language sql stable set search_path = public, pg_temp as $$
  select to_jsonb(p) - 'blocked_reason' || jsonb_build_object('stock', least(p.stock, 50)) $$;
revoke execute on function public.pub_store(public.stores), public.pub_product(public.products) from public, anon, authenticated;

create or replace function public.store_page(p_slug text default null, p_id bigint default null) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('s', public.pub_store(s),
    'products', public.browse_products(p_store => s.id, p_sort => 'top', p_limit => 60),
    'loc', (select jsonb_build_object('lat', l.lat, 'lng', l.lng, 'note', l.note) from public.store_locations l where l.store_id = s.id and l.is_public limit 1),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at from public.reviews where store_id = s.id and not hidden order by created_at desc limit 20) r))
  from public.stores s where ((p_slug is not null and (s.slug = p_slug or s.id = (select store_id from public.store_slugs where slug = p_slug))) or (p_slug is null and s.id = p_id))
    and (s.status = 'active' or public.can(s.id, 'any') or public.admin_can('any')) limit 1 $$;
create or replace function public.product_page(p_id uuid) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('p', public.pub_product(p), 's', public.pub_store(s),
    'more', public.browse_products(p_store => s.id, p_sort => 'new', p_limit => 9),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at, product_ids from public.reviews where store_id = s.id and not hidden order by created_at desc limit 40) r))
  from public.products p join public.stores s on s.id = p.store_id
  where p.id = p_id and (s.status = 'active' or public.can(s.id, 'any') or public.admin_can('any')) $$;
-- السلة والمفضلة وخريطة الموقع
create or replace function public.stores_public(p_ids bigint[] default null) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(public.pub_store(s) order by s.id), '[]') from public.stores s where s.status = 'active' and (p_ids is null or s.id = any(p_ids)) $$;
create or replace function public.products_public(p_ids uuid[] default null) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(public.pub_product(p) order by p.created_at), '[]') from public.products p join public.stores s on s.id = p.store_id
  where s.status = 'active' and (p_ids is null and p.is_available or p.id = any(p_ids)) $$;
grant execute on function public.store_open(bigint), public.store_page(text, bigint), public.product_page(uuid), public.stores_public(bigint[]), public.products_public(uuid[]) to anon, authenticated;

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
      'prep_days', p.prep_days, 'stock', least(p.stock, 50), 'available', p.is_available, 'section', p.section,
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

-- الجدول نفسه: لصاحبه وموظفينه والإدارة بس
drop policy if exists stores_public_read on public.stores;
drop policy if exists products_public_read on public.products;
drop policy if exists reviews_public on public.reviews;
create policy reviews_public on public.reviews for select to anon, authenticated using (not hidden and public.store_open(store_id));
drop policy if exists loc_public on public.store_locations;
create policy loc_public on public.store_locations for select to anon, authenticated using (is_public and public.store_open(store_id));

-- ---------- 4) رمز التحقق للإدارة: اختياري. اللي يفعّله من لوحته ما ينفتح حسابه بكلمة المرور بس ----------
-- إذا ضاع جوالك: SQL Editor، واكتب إيميلك بدل EMAIL، وشغّل السطر هذا (بدون الشرطتين):
-- delete from auth.mfa_factors where user_id = (select id from auth.users where email = 'EMAIL');
create or replace function public.admin_requires_mfa() returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from auth.mfa_factors where user_id = auth.uid() and status = 'verified') $$;

-- ---------- 5) التنبيهات الناقصة ----------
CREATE OR REPLACE FUNCTION public.trg_orders_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare t text; num text := new.number;
begin
  if tg_op = 'INSERT' then
    perform public.notify('store', new.store_id::text, 'طلب جديد ' || num,
      coalesce(new.customer_name, 'عميل') || ' · ' || new.subtotal || ' درهم', '/dashboard/orders', 'order-' || new.id);
    return null;
  end if;
  if new.status is distinct from old.status then
    if new.status = 'cancelled' and not public.can(new.store_id, 'orders') then
      perform public.notify('store', new.store_id::text, 'العميل ألغى الطلب ' || num, null, '/dashboard/orders', 'order-' || new.id);
    else
      t := case new.status
        when 'confirmed' then 'المتجر قبل طلبك'
        when 'preparing' then 'طلبك قيد التجهيز'
        when 'ready' then case when new.fulfillment = 'pickup' then 'طلبك جاهز للاستلام' else 'طلبك جاهز' end
        when 'out' then 'طلبك في الطريق'
        when 'delivered' then 'تم تسليم طلبك، قيّم التجربة'
        when 'declined' then 'المتجر اعتذر عن طلبك'
        when 'cancelled' then 'المتجر ألغى طلبك'
        when 'expired' then 'انتهت مهلة طلبك' end;
      if t is not null then
        perform public.notify('order', new.id::text, t || ' ' || num, null, '/track?t=' || new.token, 'order-' || new.id);
      end if;
      if new.status = 'expired' then
        perform public.notify('store', new.store_id::text, 'انتهت مهلة الطلب ' || num, case when new.proposal_status = 'pending' then 'العميل ما رد على التعديل خلال 24 ساعة، فانلغى بروحه' else 'ما انرد عليه خلال 24 ساعة، فانلغى بروحه. كلم العميل إذا تقدر تجهزه' end, '/dashboard/orders', 'order-' || new.id);
      end if;
    end if;
  end if;
  if new.proposal_status is distinct from old.proposal_status then
    if new.proposal_status = 'pending' then
      perform public.notify('order', new.id::text, 'المتجر اقترح تعديل على طلبك ' || num, 'افتح الطلب ووافق أو ارفض', '/track?t=' || new.token, 'order-' || new.id);
    elsif new.proposal_status = 'accepted' and new.proposal->>'by' = 'store' then
      perform public.notify('order', new.id::text, 'المتجر سجّل موافقتك على تعديل ' || num, 'إذا ما وافقت، كلم المتجر أو افتح مشكلة من صفحة الطلب', '/track?t=' || new.token, 'order-' || new.id);
    elsif new.proposal_status in ('accepted','rejected') then
      perform public.notify('store', new.store_id::text,
        case when new.proposal_status = 'accepted' then 'العميل وافق على التعديل ' else 'العميل رفض التعديل ' end || num,
        null, '/dashboard/orders', 'order-' || new.id);
    end if;
  end if;
  if new.edited_at is distinct from old.edited_at and new.edited_at is not null then
    perform public.notify('store', new.store_id::text, 'العميل عدّل الطلب ' || num, null, '/dashboard/orders', 'order-' || new.id);
  end if;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.trg_misc_notify()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare tk public.tickets; who text; n int;
begin
  if tg_table_name = 'order_cases' then
    if tg_op = 'INSERT' then
      perform public.notify('store', new.store_id::text, 'مشكلة على طلب', left(new.details, 120), '/dashboard/reviews', 'case-' || new.id);
      perform public.notify('admins', null, 'مشكلة جديدة على طلب', left(new.details, 120), '/admin/cases', 'case-' || new.id);
    elsif new.status is distinct from old.status and new.status = 'escalated' then
      perform public.notify('admins', null, 'مشكلة تصعّدت للإدارة', left(new.details, 120), '/admin/cases', 'case-' || new.id);
      perform public.notify('store', new.store_id::text, 'العميل حوّل المشكلة للإدارة', left(new.details, 120), '/dashboard/reviews', 'case-' || new.id);
    elsif new.outcome is distinct from old.outcome and new.outcome is not null and new.outcome <> 'انحلت مع المتجر' then
      perform public.notify('order', new.order_id::text, 'الإدارة ردت على مشكلتك', left(new.outcome, 120),
        '/track?t=' || (select token from public.orders where id = new.order_id), 'case-' || new.id);
      perform public.notify('store', new.store_id::text, 'قرار الإدارة في مشكلة طلب', left(new.outcome, 120), '/dashboard/reviews', 'case-' || new.id);
    elsif new.status is distinct from old.status and new.status = 'resolved' and new.outcome = 'انحلت مع المتجر' then
      perform public.notify('store', new.store_id::text, 'العميل قال إن المشكلة انحلت ✓', left(new.details, 120), '/dashboard/reviews', 'case-' || new.id);
    elsif new.merchant_reply is distinct from old.merchant_reply and new.merchant_reply is not null then
      perform public.notify('order', new.order_id::text, 'المتجر رد على مشكلتك', left(new.merchant_reply, 120),
        '/track?t=' || (select token from public.orders where id = new.order_id), 'case-' || new.id);
    end if;
  elsif tg_table_name = 'ticket_messages' then
    select * into tk from public.tickets where id = new.ticket_id;
    if new.sender = 'admin' then
      if tk.user_id is not null then
        perform public.notify('user', tk.user_id::text, 'الدعم رد على تذكرتك', left(new.body, 120),
          case when tk.store_id is not null then '/dashboard/support' else '/account' end, 'ticket-' || tk.id);
      elsif tk.store_id is not null then
        perform public.notify('store', tk.store_id::text, 'الدعم رد على تذكرتك', left(new.body, 120), '/dashboard/support', 'ticket-' || tk.id);
      end if;
    elsif new.sender <> 'system' then
      select count(*) into n from public.ticket_messages where ticket_id = tk.id and sender <> 'system';
      perform public.notify('admins', null, case when n <= 1 then 'تذكرة دعم جديدة' else 'رد جديد على تذكرة' end,
        coalesce(tk.subject, '') || ' · ' || left(new.body, 100), '/admin/tickets', 'ticket-' || tk.id);
    end if;
  elsif tg_table_name = 'reports' then
    perform public.notify('admins', null,
      case when new.store_id is null and new.reason = 'suggestion' then 'اقتراح جديد'
           when new.store_id is null then 'شكوى جديدة' else 'بلاغ جديد' end,
      left(coalesce(new.details, new.reason), 120), '/admin/reports', 'report-' || new.id);
  elsif tg_table_name = 'license_requests' then
    if tg_op = 'INSERT' then
      perform public.notify('admins', null, 'رخصة جديدة للمراجعة', (select name from public.stores where id = new.store_id), '/admin/licenses', 'lic-' || new.id);
    elsif new.status is distinct from old.status and new.status in ('approved','rejected') then
      perform public.notify('store', new.store_id::text,
        case when new.status = 'approved' then 'انقبلت رخصتك ✓' else 'رخصتك تحتاج تعديل' end, new.note, '/dashboard/license', 'lic-' || new.id);
    end if;
  elsif tg_table_name = 'partner_applications' then
    perform public.notify('admins', null, 'طلب شراكة جديد', new.org_name, '/admin/partners', 'partner-' || new.id);
  elsif tg_table_name = 'deletion_requests' then
    perform public.notify('admins', null, 'طلب حذف حساب', new.email, '/admin/deletions', 'del-' || new.id);
  elsif tg_table_name = 'stores' then
    if new.status is distinct from old.status and new.status = 'suspended' and new.owner_id is not null then
      perform public.notify('store', new.id::text, 'متجرك انوقف من الإدارة', new.status_reason, '/dashboard', 'store-' || new.id);
    elsif old.status = 'suspended' and new.status = 'active' and new.owner_id is not null then
      perform public.notify('store', new.id::text, 'متجرك رجع للسوق ✓', 'العملاء يشوفونه من الحين', '/dashboard', 'store-' || new.id);
    end if;
  elsif tg_table_name = 'reviews' then
    perform public.notify('store', new.store_id::text, 'تقييم جديد: ' || new.rating || ' من 5', coalesce(new.author, 'عميل') || coalesce(' · ' || left(new.comment, 100), ''), '/dashboard/reviews', 'rev-' || new.id);
  elsif tg_table_name = 'products' then
    if new.blocked_reason is distinct from old.blocked_reason then
      perform public.notify('store', new.store_id::text, case when new.blocked_reason is null then 'تقدر ترجّع المنتج: ' else 'الإدارة أخفت منتج: ' end || new.name,
        coalesce(new.blocked_reason, 'انشال الإيقاف. خله متوفر من صفحة المنتجات'), '/dashboard/products', 'block-' || new.id);
    end if;
  end if;
  return null;
end $function$;
drop trigger if exists misc_notify on public.reviews;
create trigger misc_notify after insert on public.reviews for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.products;
create trigger misc_notify after update of blocked_reason on public.products for each row execute function public.trg_misc_notify();
-- المالية: الإدارة راجعت معاملة المتجر علّم عليها خطأ
create or replace function public.trg_fin_notify() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.store_id is not null then
    perform public.notify('store', new.store_id::text, 'الإدارة راجعت معاملة في ماليتك', case when new.status = 'void' then 'انلغت' else 'انعتمدت' end || coalesce(': ' || nullif(left(new.resolution, 100), ''), ''), '/dashboard/finance', 'finr-' || new.store_id);
  end if;
  return null;
end $$;
revoke execute on function public.trg_fin_notify() from public, anon, authenticated;
do $$ declare t text; begin
  foreach t in array array['invoices', 'fin_entries', 'fin_counts'] loop
    execute format('drop trigger if exists fin_notify on public.%I', t);
    execute format('create trigger fin_notify after update of status on public.%I for each row when (old.status = ''error'' and new.status <> ''error'') execute function public.trg_fin_notify()', t);
  end loop;
end $$;

-- ---------- 6) الحسابات في النسخة الاحتياطية ----------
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
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views', 'find_tries', 'order_keys') order by 1 loop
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

-- ---------- 7) المتجر ما يقدر يتصرف كأنه العميل ----------
-- كل طلب له رقمين: token للمشاهدة (يشوفه المتجر ويشاركه)، و key للعميل بس: يوافق ويلغي ويعدل ويقيّم. ما أحد يقدر يقرا جدول المفاتيح
create table if not exists public.order_keys (order_id uuid primary key references public.orders(id) on delete cascade, key text not null unique default encode(extensions.gen_random_bytes(16), 'hex'), ip text);   -- ip: بصمة الجهاز اللي طلب، عشان محد يعيد نفس الطلب وياخذ مفتاح العميل
alter table public.order_keys enable row level security;
revoke all on public.order_keys from public, anon, authenticated;
-- الطلبات القديمة: الرابط اللي عند العميل يبقى مفتاحه، والمتجر ياخذ رابط مشاهدة جديد
alter table public.orders disable trigger user;
with k as (insert into public.order_keys (order_id, key) select id, token from public.orders o where not exists (select 1 from public.order_keys z where z.order_id = o.id) on conflict do nothing returning order_id)
  update public.orders o set token = encode(extensions.gen_random_bytes(12), 'hex') from k where k.order_id = o.id;
alter table public.orders enable trigger user;
create or replace function public.req_ip() returns text language plpgsql stable set search_path = public, pg_temp as $$
declare h jsonb; v text;
begin
  h := nullif(current_setting('request.headers', true), '')::jsonb;
  v := coalesce(h->>'cf-connecting-ip', nullif(trim(split_part(h->>'x-forwarded-for', ',', 1)), ''));
  return case when v is not null then md5('souq' || v) end;   -- ما نحفظ العنوان نفسه
exception when others then return null; end $$;
create or replace function public.trg_order_key() returns trigger language plpgsql security definer set search_path = public, extensions, pg_temp as $$
begin insert into public.order_keys (order_id, ip) values (new.id, public.req_ip()) on conflict do nothing; return null; end $$;
revoke execute on function public.trg_order_key() from public, anon, authenticated;
drop trigger if exists order_key on public.orders;
create trigger order_key after insert on public.orders for each row execute function public.trg_order_key();

create or replace function public.order_id_of(p_token text) returns uuid language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select order_id from public.order_keys where key = p_token), (select id from public.orders where token = p_token)) $$;
create or replace function public.order_can_act(p_token text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.order_keys where key = p_token) or exists (select 1 from public.orders where token = p_token and customer_user = auth.uid()) $$;
create or replace function public.order_ref(p_token text, p_act boolean) returns uuid language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v uuid := public.order_id_of(p_token);
begin
  if v is null then raise exception 'order_not_found'; end if;
  if p_act and not public.order_can_act(p_token) then raise exception 'view_only'; end if;
  return v;
end $$;
revoke execute on function public.order_id_of(text), public.order_can_act(text), public.order_ref(text, boolean) from public, anon, authenticated;

-- السعر المتفق عليه: إذا فيه منتج واحد بدون سعر، ياخذ الباقي
create or replace function public.agreed_items(p_items jsonb, p_total numeric) returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare n int; q int; rest numeric; pr numeric;
begin
  if p_total is null then return p_items; end if;
  select count(*) filter (where i->>'price' is null), max((i->>'qty')::int) filter (where i->>'price' is null), p_total - coalesce(sum((i->>'price')::numeric * (i->>'qty')::int), 0)
    into n, q, rest from jsonb_array_elements(p_items) i;
  if n <> 1 or rest < 0 then return p_items; end if;
  pr := round(rest / greatest(q, 1), 2);
  if pr * greatest(q, 1) <> rest then return p_items; end if;
  return (select jsonb_agg(case when i->>'price' is null then jsonb_set(i, '{price}', to_jsonb(pr)) else i end order by k) from jsonb_array_elements(p_items) with ordinality x(i, k));
end $$;
-- أصناف الفاتورة: مجموعها يطلع نفس السعر المتفق عليه بالضبط
create or replace function public.agreed_lines(p_items jsonb, p_total numeric) returns jsonb language plpgsql immutable set search_path = public, pg_temp as $$
declare its jsonb := public.agreed_items(p_items, p_total); nulls boolean; diff numeric;
begin
  select bool_or(i->>'price' is null), p_total - coalesce(sum((i->>'price')::numeric * (i->>'qty')::int), 0) into nulls, diff from jsonb_array_elements(its) i;
  if nulls then its := (select jsonb_agg(case when i->>'price' is null then jsonb_set(i, '{price}', '0') else i end order by k) from jsonb_array_elements(its) with ordinality x(i, k)); end if;
  if diff <> 0 then its := its || jsonb_build_object('name', case when nulls then 'السعر المتفق عليه' else 'فرق السعر المتفق عليه' end, 'qty', 1, 'price', diff); end if;
  return its;
end $$;
revoke execute on function public.agreed_items(jsonb, numeric), public.agreed_lines(jsonb, numeric) from public, anon, authenticated;

-- ---------- 8) الحظر والحدود والرابط والمهلة ----------
create table if not exists public.phone_clear (phone text primary key, at timestamptz not null default now(), by_user uuid);
alter table public.phone_clear enable row level security;
revoke all on public.phone_clear from public, anon, authenticated;
create or replace function public.noshows(p_phone text) returns table (store_id bigint) language sql stable security definer set search_path = public, pg_temp as $$
  select o.store_id from public.orders o where o.customer_whatsapp = p_phone and o.status = 'no_show' and o.created_at > now() - interval '180 days'
    and o.created_at > coalesce((select at from public.phone_clear where phone = p_phone), '-infinity') $$;
create or replace function public.map_link_ok(p text) returns boolean language sql immutable as $$
  select nullif(trim(coalesce(p, '')), '') is null or trim(p) ~* '^https://(maps[.]app[.]goo[.]gl/|goo[.]gl/maps/|(www[.])?google[.](com|ae|com[.]sa)/maps|maps[.]google[.](com|ae|com[.]sa)/|maps[.]apple[.]com/|(www[.]|ul[.])?waze[.]com/)[^[:space:]<>"'']*$' $$;
revoke execute on function public.noshows(text), public.req_ip(), public.map_link_ok(text) from public, anon, authenticated;
create or replace function public.admin_clear_noshows(p_phone text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  insert into public.phone_clear (phone, by_user) values (regexp_replace(p_phone, '[^0-9]', '', 'g'), auth.uid()) on conflict (phone) do update set at = now(), by_user = excluded.by_user;
end $$;
revoke execute on function public.admin_clear_noshows(text) from public, anon;
grant execute on function public.admin_clear_noshows(text) to authenticated;
-- مهلة الرخصة على الحساب
create table if not exists public.trial_used (user_id uuid primary key references auth.users(id) on delete cascade, ends_at timestamptz not null);
alter table public.trial_used enable row level security;
revoke all on public.trial_used from public, anon, authenticated;
insert into public.trial_used (user_id, ends_at) select owner_id, min(trial_ends_at) from public.stores where owner_id is not null and trial_ends_at is not null group by 1 on conflict do nothing;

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
  if public.req_ip() is not null then insert into public.find_tries (k) values ('o' || public.req_ip()); end if;
  update public.stock_moves set ref = o.number where store_id = p_store and reason = 'طلب من الموقع' and ref is null and at = now();
  return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id), 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;
CREATE OR REPLACE FUNCTION public.order_action(p_order uuid, p_action text, p_due timestamp with time zone DEFAULT NULL::timestamp with time zone, p_text text DEFAULT NULL::text, p_total numeric DEFAULT NULL::numeric)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; v_txt text := nullif(left(trim(coalesce(p_text, '')), 300), '');
begin
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  select * into s from public.stores where id = o.store_id;
  if not public.can(s.id, 'orders') and not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  perform set_config('souq.sys', 'on', true);

  if p_action in ('preparing','ready','out','delivered') and o.proposal_status = 'pending' then raise exception 'proposal_pending'; end if;

  if p_action = 'confirm' then
    if o.status <> 'new' then raise exception 'bad_transition'; end if;
    if p_due is null or p_due < now() - interval '1 hour' then raise exception 'due_required'; end if;
    update public.orders set status = 'confirmed', due_at = p_due, confirmed_at = now(), updated_at = now() where id = o.id returning * into o;
    update public.stores set confirms_total = confirms_total + 1,
           confirms_fast = confirms_fast + case when now() - o.created_at <= interval '2 hours' then 1 else 0 end
    where id = s.id;
  elsif p_action = 'decline' then
    if o.status not in ('new','confirmed') then raise exception 'bad_transition'; end if;
    if v_txt is null then raise exception 'reason_required'; end if;
    update public.orders set status = 'declined', decline_reason = v_txt, closed_at = now(), updated_at = now() where id = o.id returning * into o;
    update public.stores set orders_declined = orders_declined + 1 where id = s.id;
    perform public.restock(o);
  elsif p_action = 'propose' then
    if o.status not in ('new','confirmed','preparing') then raise exception 'bad_transition'; end if;
    if v_txt is null then raise exception 'reason_required'; end if;
    if p_total is not null and p_total < 0 then raise exception 'bad_total'; end if;
    update public.orders set proposal = jsonb_build_object('note', v_txt, 'total', p_total, 'at', now()),
           proposal_status = 'pending', updated_at = now() where id = o.id returning * into o;
  elsif p_action = 'accept_wa' then   -- العميل وافق على الواتساب: ينكتب إن المتجر هو اللي سجلها، والعميل يوصله تنبيه
    if o.proposal_status is distinct from 'pending' or o.status not in ('new','confirmed','preparing') then raise exception 'no_proposal'; end if;
    update public.orders set proposal_status = 'accepted', proposal = proposal || jsonb_build_object('by', 'store', 'done_at', now()), updated_at = now(),
           subtotal = coalesce((o.proposal->>'total')::numeric, subtotal), items = public.agreed_items(items, (o.proposal->>'total')::numeric)
    where id = o.id returning * into o;
  elsif p_action = 'preparing' then
    if o.status <> 'confirmed' then raise exception 'bad_transition'; end if;
    update public.orders set status = 'preparing', updated_at = now() where id = o.id returning * into o;
  elsif p_action = 'ready' then
    if o.status not in ('confirmed','preparing') then raise exception 'bad_transition'; end if;
    update public.orders set status = 'ready', ready_at = now(), updated_at = now() where id = o.id returning * into o;
  elsif p_action = 'out' then
    if o.status not in ('preparing','ready') or o.fulfillment = 'pickup' then raise exception 'bad_transition'; end if;
    update public.orders set status = 'out', out_at = now(), updated_at = now() where id = o.id returning * into o;
  elsif p_action = 'delivered' then
    if o.status not in ('confirmed','preparing','ready','out') then raise exception 'bad_transition'; end if;
    update public.orders set status = 'delivered', delivered_at = now(), closed_at = now(), updated_at = now() where id = o.id returning * into o;
    update public.stores set orders_done = orders_done + 1,
           points = points + 10 + case when o.confirmed_at - o.created_at <= interval '1 hour' then 5 else 0 end
    where id = s.id;
    if o.customer_user is not null then
      insert into public.customer_profiles (user_id, orders_done, points) values (o.customer_user, 1, 10)
      on conflict (user_id) do update set orders_done = customer_profiles.orders_done + 1, points = customer_profiles.points + 10;
    end if;
  elsif p_action in ('no_show', 'no_show_restock') then
    if o.status not in ('ready','out') then raise exception 'bad_transition'; end if;
    update public.orders set status = 'no_show', decline_reason = coalesce(v_txt, 'العميل ما استلم'), closed_at = now(), updated_at = now()
    where id = o.id returning * into o;
    if o.customer_user is not null then
      update public.customer_profiles set no_shows = no_shows + 1 where user_id = o.customer_user;
    end if;
    -- التاجر قال إن البضاعة رجعت له وتنباع مرة ثانية
    if p_action = 'no_show_restock' then perform public.restock(o); end if;
  elsif p_action = 'cancel' then
    if o.status not in ('confirmed','preparing','ready','out') then raise exception 'bad_transition'; end if;
    if v_txt is null then raise exception 'reason_required'; end if;
    update public.orders set status = 'cancelled', decline_reason = v_txt, closed_at = now(), updated_at = now() where id = o.id returning * into o;
    perform public.restock(o);
  else
    raise exception 'bad_action';
  end if;
  return o;
end $function$;
CREATE OR REPLACE FUNCTION public.expire_orders()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; n int := 0;
begin
  delete from public.find_tries where at < now() - interval '1 hour';
  update public.order_keys k set ip = null from public.orders x where k.ip is not null and x.id = k.order_id and x.created_at < now() - interval '1 hour';
  perform set_config('souq.sys', 'on', true);
  for o in select * from public.orders where status = 'new' and greatest(coalesce(opens_at, created_at), case when proposal_status = 'pending' then (proposal->>'at')::timestamptz end) < now() - interval '24 hours' for update skip locked loop
    update public.orders set status = 'expired', closed_at = now(), updated_at = now(),
           decline_reason = case when o.proposal_status = 'pending' then 'ما وصل رد العميل على تعديل المتجر خلال 24 ساعة' else 'ما رد المتجر خلال 24 ساعة' end where id = o.id;
    if o.proposal_status is distinct from 'pending' then update public.stores set orders_declined = orders_declined + 1 where id = o.store_id; end if;
    perform public.restock(o);
    n := n + 1;
  end loop;
  update public.stores set license_status = 'expired'
  where license_status = 'approved' and license_expires is not null and license_expires < current_date;
  return n;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_orders_invoice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_items jsonb := new.items; v_priced boolean; v_total numeric; v_paid numeric; v_prev numeric; v_method text;
begin
  if new.status = 'delivered' and old.status is distinct from 'delivered' and not exists (select 1 from public.invoices where order_id = new.id) then
    -- سعر متفق عليه: الفاتورة تنحسب عليه، حتى لو المنتج بدون سعر
    if (new.proposal_status = 'accepted' and new.proposal->>'total' is not null) or new.subtotal <> (select coalesce(sum((zz.v->>'price')::numeric * (zz.v->>'qty')::int), 0) from jsonb_array_elements(new.items) zz(v)) then v_items := public.agreed_lines(new.items, new.subtotal); end if;
    v_priced := not exists (select 1 from jsonb_array_elements(v_items) i where i->>'price' is null);
    v_total := coalesce(new.subtotal, 0) + coalesce(new.delivery_fee, 0);
    v_prev := public.order_paid(new.id);
    v_paid := nullif(current_setting('souq.paid', true), '')::numeric;
    if v_paid is null then v_paid := greatest(v_total - v_prev, 0); end if;   -- مسار قديم: نعتبره دفع الباقي
    v_method := coalesce(nullif(current_setting('souq.method', true), ''), 'كاش');
    insert into public.invoices (store_id, number, order_id, customer_name, customer_whatsapp, items, subtotal, delivery_fee, total, priced, status, error_reason, error_amount, error_at)
    values (new.store_id, public.fin_next(new.store_id, 'invoice'), new.id, new.customer_name, new.customer_whatsapp, v_items,
            coalesce(new.subtotal, 0), coalesce(new.delivery_fee, 0), v_total, v_priced,
            case when v_priced and v_total > 0 then 'issued' else 'error' end,
            case when not v_priced then 'فيه أصناف بدون سعر' when v_total <= 0 then 'مجموع الفاتورة صفر' end,
            case when not v_priced or v_total <= 0 then v_total end,
            case when not v_priced or v_total <= 0 then now() end);
    if v_paid > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
      values (new.store_id, 'receipt', public.fin_next(new.store_id, 'receipt'), v_paid, new.customer_name, 'مبيعات طلب', v_method,
              'تحصيل طلب ' || new.number, new.id, true);
    end if;
  end if;
  return null;
end $function$;
CREATE OR REPLACE FUNCTION public.respond_proposal(p_token text, p_accept boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders;
begin
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.proposal_status is distinct from 'pending' then raise exception 'no_proposal'; end if;
  if p_accept then
    update public.orders set proposal_status = 'accepted', updated_at = now(),
           subtotal = coalesce((o.proposal->>'total')::numeric, subtotal),
           items = public.agreed_items(items, (o.proposal->>'total')::numeric)
    where id = o.id;
  else
    update public.orders set proposal_status = 'rejected', updated_at = now() where id = o.id;
  end if;
end $function$;
CREATE OR REPLACE FUNCTION public.customer_edit_order(p_token text, p_qty integer[], p_note text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; it jsonb; i int := 0; q int; oq int; d int;
        v_lines jsonb := '[]'::jsonb; v_total numeric := 0; v_priced boolean := true; v_fee numeric;
begin
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status <> 'new' then raise exception 'cannot_edit'; end if;
  if o.proposal_status = 'pending' then raise exception 'cannot_edit'; end if;
  if (o.proposal_status = 'accepted' and o.proposal->>'total' is not null) or o.subtotal <> (select coalesce(sum((zz.v->>'price')::numeric * (zz.v->>'qty')::int), 0) from jsonb_array_elements(o.items) zz(v)) then raise exception 'agreed_price'; end if;   -- السعر المتفق عليه ما يرجع للقديم
  if coalesce(array_length(p_qty, 1), 0) <> jsonb_array_length(o.items) then raise exception 'bad_items'; end if;
  select * into s from public.stores where id = o.store_id;
  perform set_config('souq.stock', 'العميل عدّل طلبه', true); perform set_config('souq.stock_ref', o.number, true);
  for it in select * from jsonb_array_elements(o.items) loop
    q := greatest(0, least(coalesce(p_qty[i + 1], 0), 50)); oq := greatest(1, (it->>'qty')::int); d := q - oq;
    if d > 0 then
      update public.products set stock = stock - d where id = (it->>'id')::uuid and stock is not null and stock >= d;
      if not found and exists (select 1 from public.products where id = (it->>'id')::uuid and stock is not null) then
        raise exception 'out_of_stock:%', it->>'name';
      end if;
    elsif d < 0 then
      update public.products set stock = stock - d where id = (it->>'id')::uuid and stock is not null;
    end if;
    if q > 0 then
      v_lines := v_lines || jsonb_set(it, '{qty}', to_jsonb(q));
      if it->'price' is null or jsonb_typeof(it->'price') = 'null' then v_priced := false; end if;
      v_total := v_total + coalesce((it->>'price')::numeric, 0) * q;
    end if;
    i := i + 1;
  end loop;
  if jsonb_array_length(v_lines) = 0 then raise exception 'empty_order'; end if;
  if s.min_order is not null and v_priced and v_total < s.min_order then raise exception 'below_min'; end if;
  v_fee := case when o.fulfillment = 'delivery' then
             public.delivery_fee_for(s, o.customer_emirate, v_total, v_priced)
           else 0 end;
  update public.orders set items = v_lines, subtotal = v_total, delivery_fee = v_fee, edited_at = now(), updated_at = now(),
         customer_note = case when p_note is null then customer_note else left(nullif(trim(p_note), ''), 300) end
  where id = o.id;
  return jsonb_build_object('subtotal', v_total, 'fee', v_fee);
end $function$;
CREATE OR REPLACE FUNCTION public.customer_cancel(p_token text, p_reason text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders;
begin
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status <> 'new' then raise exception 'cannot_cancel'; end if;
  update public.orders set status = 'cancelled', closed_at = now(), updated_at = now(),
         decline_reason = left('ألغى العميل' || coalesce(': ' || nullif(trim(p_reason), ''), ''), 300)
  where id = o.id;
  perform public.restock(o);
end $function$;
CREATE OR REPLACE FUNCTION public.open_case(p_token text, p_kind text, p_details text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; v bigint; ok boolean;
begin
  select * into o from public.orders where id = public.order_ref(p_token, false);
  if not found then raise exception 'order_not_found'; end if;
  if exists (select 1 from public.order_cases where order_id = o.id) then raise exception 'case_exists'; end if;
  ok := (o.status = 'delivered' and o.delivered_at > now() - interval '48 hours')
     or (o.status in ('confirmed','preparing','ready','out') and o.due_at is not null and o.due_at < now());
  if not ok then raise exception 'cannot_open_case'; end if;
  if p_kind not in ('not_as_described','damaged','late','not_received','other') then raise exception 'bad_kind'; end if;
  if char_length(trim(coalesce(p_details, ''))) < 5 then raise exception 'details_required'; end if;
  insert into public.order_cases (order_id, store_id, kind, details) values (o.id, o.store_id, p_kind, left(trim(p_details), 1000))
  returning id into v;
  return v;
end $function$;
CREATE OR REPLACE FUNCTION public.case_customer(p_token text, p_action text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c public.order_cases;
begin
  select c2.* into c from public.order_cases c2 join public.orders o on o.id = c2.order_id where o.id = public.order_ref(p_token, p_action = 'resolved') for update of c2;
  if not found then raise exception 'not_found'; end if;
  if p_action = 'resolved' then
    if c.status in ('resolved','closed') then return; end if;
    update public.order_cases set status = 'resolved', resolved_at = now(), updated_at = now(), outcome = coalesce(outcome, 'انحلت مع المتجر') where id = c.id;
  elsif p_action = 'escalate' then
    if not (c.status = 'replied' or (c.status = 'open' and c.created_at < now() - interval '48 hours')) then raise exception 'cannot_escalate'; end if;
    update public.order_cases set status = 'escalated', updated_at = now() where id = c.id;
  else raise exception 'bad_action'; end if;
end $function$;
CREATE OR REPLACE FUNCTION public.request_return(p_token text, p_qty integer[], p_reason text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; it jsonb; i int := 0; q int; v_items jsonb := '[]'; v_amt numeric := 0; r bigint;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  select * into s from public.stores where id = o.store_id;
  if not s.return_ok then raise exception 'returns_not_allowed'; end if;
  if o.status <> 'delivered' then raise exception 'return_not_delivered'; end if;
  if o.delivered_at < now() - make_interval(days => s.return_days) then raise exception 'return_expired'; end if;
  if exists (select 1 from public.returns where order_id = o.id and status not in ('rejected','closed')) then raise exception 'return_exists'; end if;
  if o.customer_user is null then update public.orders set customer_user = auth.uid() where id = o.id; o.customer_user := auth.uid(); end if;
  if o.customer_user <> auth.uid() then raise exception 'not_allowed'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  for it in select * from jsonb_array_elements(o.items) loop
    i := i + 1;
    q := least(greatest(coalesce(p_qty[i], 0), 0), coalesce((it->>'qty')::int, 0));
    if q > 0 then
      v_items := v_items || jsonb_build_object('name', it->>'name', 'opt', it->>'opt', 'qty', q, 'price', (it->>'price')::numeric);
      v_amt := v_amt + coalesce((it->>'price')::numeric, 0) * q;
    end if;
  end loop;
  if jsonb_array_length(v_items) = 0 then raise exception 'bad_items'; end if;
  insert into public.returns (store_id, order_id, customer_user, items, amount, reason)
  values (o.store_id, o.id, auth.uid(), v_items, v_amt, left(trim(p_reason), 300)) returning id into r;
  perform public.notify('store', o.store_id::text, 'طلب إرجاع على ' || o.number, left(p_reason, 100), '/dashboard/finance', 'ret-' || r);
  return r;
end $function$;
CREATE OR REPLACE FUNCTION public.submit_review(p_token text, p_rating integer, p_comment text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; v_ids uuid[];
begin
  if auth.uid() is null then raise exception 'login_required'; end if;   -- التقييم للي عنده حساب بس
  select * into o from public.orders where id = public.order_ref(p_token, true);
  if public.can(o.store_id, 'any') then raise exception 'own_store'; end if;
  if o.customer_user is not null and o.customer_user <> auth.uid() then raise exception 'not_allowed'; end if;
  if exists (select 1 from public.reviews r join public.orders x on x.id = r.order_id where x.customer_user = auth.uid() and r.store_id = o.store_id and r.created_at > now() - interval '1 day') then raise exception 'review_limit'; end if;
  if o.customer_user is null then update public.orders set customer_user = auth.uid() where id = o.id; o.customer_user := auth.uid(); end if;
  if o.status <> 'delivered' or o.delivered_at < now() - interval '14 days' then raise exception 'cannot_review'; end if;
  if p_rating not between 1 and 5 then raise exception 'bad_rating'; end if;
  if exists (select 1 from public.reviews where order_id = o.id) then raise exception 'already_reviewed'; end if;
  select coalesce(array_agg((e->>'id')::uuid), '{}') into v_ids from jsonb_array_elements(o.items) e;
  insert into public.reviews (order_id, store_id, product_ids, rating, comment, author)
  values (o.id, o.store_id, v_ids, p_rating, left(nullif(trim(coalesce(p_comment, '')), ''), 500),
          left(split_part(coalesce(nullif(trim(o.customer_name), ''), 'عميل'), ' ', 1), 30));
  perform set_config('souq.sys', 'on', true);
  update public.stores set rating_sum = rating_sum + p_rating, rating_count = rating_count + 1 where id = o.store_id;
  if o.customer_user is not null then
    update public.customer_profiles set points = points + 5 where user_id = o.customer_user;
  end if;
end $function$;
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
CREATE OR REPLACE FUNCTION public.invoice_by_token(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; v public.invoices; s public.stores;
begin
  select * into o from public.orders where id = public.order_id_of(p_token);
  if found then select * into v from public.invoices where order_id = o.id;
    if not found then raise exception 'invoice_not_ready'; end if;
  else select * into v from public.invoices where token = p_token;
    if not found then raise exception 'order_not_found'; end if;
  end if;
  select * into s from public.stores where id = v.store_id;
  return jsonb_build_object('number', v.number, 'issued_at', v.issued_at, 'supply_date', v.supply_date, 'due_date', v.due_date, 'items', v.items, 'subtotal', v.subtotal, 'discount', v.discount, 'fee', v.delivery_fee,
    'total', v.total, 'paid', public.invoice_paid(v), 'status', v.status, 'source', v.source, 'channel', v.channel, 'note', v.note, 'order_number', o.number, 'order_token', o.token,
    'customer_name', v.customer_name, 'customer_trn', v.customer_trn, 'customer_address', v.customer_address, 'fulfillment', o.fulfillment,
    'methods', (select coalesce(jsonb_agg(distinct e.method), '[]') from public.fin_entries e where e.kind = 'receipt' and e.status = 'ok' and (e.invoice_id = v.id or (v.order_id is not null and e.order_id = v.order_id))),
    'tax_mode', v.tax_mode, 'trn', v.trn, 'seller_name', v.seller_name, 'seller_address', v.seller_address, 'vat_rate', v.vat_rate, 'vat_amount', v.vat_amount,
    'prefs', coalesce(s.inv_prefs, '{}') - 'channels',
    'store', jsonb_build_object('name', coalesce(s.name, v.store_name), 'slug', case when s.status = 'active' then s.slug end, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'emirate', s.emirate, 'area', s.area,
             'whatsapp', s.whatsapp, 'instagram', s.instagram, 'license_status', s.license_status, 'pay_methods', s.pay_methods, 'pay_note', s.pay_note),
    'returns', (select coalesce(jsonb_agg(jsonb_build_object('amount', r.amount, 'status', r.status, 'at', r.refunded_at)), '[]') from public.returns r where r.order_id = o.id and r.status in ('refunded','done')),
    'credit_notes', (select coalesce(jsonb_agg(jsonb_build_object('number', c.number, 'amount', c.amount, 'vat', c.vat_amount, 'at', c.issued_at, 'reason', c.reason) order by c.number), '[]') from public.credit_notes c where c.invoice_id = v.id));
end $function$;
CREATE OR REPLACE FUNCTION public.save_push(p_endpoint text, p_p256dh text, p_auth text, p_order_token text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare oid uuid;
begin
  if coalesce(p_endpoint,'') !~ '^https://' or length(p_endpoint) > 1000 then raise exception 'bad_input'; end if;
  if p_order_token is not null then oid := public.order_id_of(p_order_token); end if;
  if auth.uid() is null and oid is null then raise exception 'bad_input'; end if;
  insert into public.push_subs (endpoint, p256dh, auth, user_id, order_id)
  values (p_endpoint, p_p256dh, p_auth, auth.uid(), oid)
  on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth,
    user_id = coalesce(excluded.user_id, push_subs.user_id), order_id = coalesce(excluded.order_id, push_subs.order_id);
end $function$;
CREATE OR REPLACE FUNCTION public.create_my_store(p_name text, p_category text, p_emirate text, p_whatsapp text)
 RETURNS stores
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.stores; v_end timestamptz; v_plan text; v_wa text := regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') then raise exception 'staff_busy'; end if;
  -- متجره القديم انحذف: نفكه عن حسابه عشان يقدر يفتح أو يستلم متجر ثاني
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = null, slug = 'x-' || id where owner_id = auth.uid() and status = 'deleted';
  delete from public.store_slugs k using public.stores z where z.id = k.store_id and z.status = 'deleted' and z.slug = 'x-' || z.id;   -- رابطه القديم يرجع متاح له
  perform set_config('souq.sys', '', true);
  select * into s from public.stores where owner_id = auth.uid();
  if found then return s; end if;
  if v_wa like '05%' then v_wa := '971' || substr(v_wa, 2);
  elsif v_wa like '5%' and length(v_wa) = 9 then v_wa := '971' || v_wa; end if;
  v_plan := case when (select count(*) from public.stores where plan = 'founder') < 50 then 'founder' else 'free' end;
  insert into public.stores (owner_id, slug, name, category, emirate, whatsapp, plan, plan_until)
  values (auth.uid(), 'tmp-' || substr(md5(random()::text), 1, 10), trim(p_name), p_category, p_emirate,
          nullif(v_wa, ''), v_plan, case when v_plan = 'founder' then (now() + interval '3 months')::date end)
  returning * into s;
  -- مهلة الرخصة على الحساب: اللي يحذف متجره ويفتح غيره يكمل نفس المهلة
  insert into public.trial_used (user_id, ends_at) values (auth.uid(), s.trial_ends_at) on conflict (user_id) do nothing;
  select ends_at into v_end from public.trial_used where user_id = auth.uid();
  if v_end < s.trial_ends_at then
    perform set_config('souq.sys', 'on', true);
    update public.stores set trial_ends_at = v_end, status = case when v_end < now() then 'expired' else status end,
           status_reason = case when v_end < now() then 'خلصت أيام التجربة على حسابك. ارفع رخصتك ويرجع متجرك يظهر' end where id = s.id;
    perform set_config('souq.sys', '', true);
  end if;
  update public.stores set slug = 'store-' || s.id where id = s.id returning * into s;
  return s;
end $function$;
CREATE OR REPLACE FUNCTION public.claim_store(p_code text)
 RETURNS stores
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare cl public.store_claims; s public.stores;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if (select count(*) from public.find_tries where k = 'c' || auth.uid() and at > now() - interval '1 hour') >= 10 then raise exception 'too_many_tries'; end if;
  if exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') then raise exception 'staff_busy'; end if;
  -- متجره القديم انحذف: نفكه عن حسابه عشان يقدر يفتح أو يستلم متجر ثاني
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = null, slug = 'x-' || id where owner_id = auth.uid() and status = 'deleted';
  delete from public.store_slugs k using public.stores z where z.id = k.store_id and z.status = 'deleted' and z.slug = 'x-' || z.id;   -- رابطه القديم يرجع متاح له
  perform set_config('souq.sys', '', true);
  if exists (select 1 from public.stores where owner_id = auth.uid()) then raise exception 'has_store'; end if;
  select * into cl from public.store_claims where code = upper(trim(p_code));
  -- المحاولة الغلط لازم تنحفظ، عشان كذا نرجع فاضي بدل خطأ
  if not found then insert into public.find_tries (k) values ('c' || auth.uid()); return null; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = auth.uid() where id = cl.store_id and owner_id is null returning * into s;
  if not found then raise exception 'already_claimed'; end if;
  delete from public.store_claims where store_id = cl.store_id;
  return s;
end $function$;
CREATE OR REPLACE FUNCTION public.admin_customer_info(p_user uuid DEFAULT NULL::uuid, p_phone text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_ph text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), ''); u uuid := p_user; r jsonb;
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if v_ph like '00%' then v_ph := substr(v_ph, 3); end if;
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2); elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if u is null and v_ph is not null then select user_id into u from public.customer_profiles where phone = v_ph limit 1; end if;
  if v_ph is null and u is not null then select phone into v_ph from public.customer_profiles where user_id = u; end if;
  select jsonb_build_object(
    'account', (select jsonb_build_object('id', x.id, 'email', x.email, 'joined', x.created_at, 'last_login', to_jsonb(x)->>'last_sign_in_at') from auth.users x where x.id = u),
    'profile', (select to_jsonb(p) - 'user_id' from public.customer_profiles p where p.user_id = u),
    'phone', v_ph,
    'store', (select jsonb_build_object('id', id, 'name', name, 'slug', slug, 'status', status) from public.stores where owner_id = u and u is not null limit 1),
    'orders', jsonb_build_object(
       'total', (select count(*) from public.orders where (u is not null and customer_user = u) or (v_ph is not null and customer_whatsapp = v_ph)),
       'by_status', (select coalesce(jsonb_object_agg(status, c), '{}'::jsonb) from (select status, count(*) c from public.orders
                      where (u is not null and customer_user = u) or (v_ph is not null and customer_whatsapp = v_ph) group by status) t),
       'stores', (select count(distinct store_id) from public.orders where (u is not null and customer_user = u) or (v_ph is not null and customer_whatsapp = v_ph))),
    'recent', (select coalesce(jsonb_agg(x order by x->>'at' desc), '[]'::jsonb) from (
                 select jsonb_build_object('number', o.number, 'status', o.status, 'total', o.subtotal, 'at', o.created_at, 'store', s.name, 'name', o.customer_name) x
                 from public.orders o join public.stores s on s.id = o.store_id
                 where (u is not null and o.customer_user = u) or (v_ph is not null and o.customer_whatsapp = v_ph)
                 order by o.created_at desc limit 8) t),
    'noshow_stop', (v_ph is not null and (select count(*) >= 3 and count(distinct store_id) >= 2 from public.noshows(v_ph))), 'noshows_now', (select count(*) from public.noshows(v_ph)),
    'blocked_by', (select count(*) from public.store_blocks where v_ph is not null and phone = v_ph),
    'cases', (select count(*) from public.order_cases c join public.orders o on o.id = c.order_id
              where (u is not null and o.customer_user = u) or (v_ph is not null and o.customer_whatsapp = v_ph)),
    'tickets', (select count(*) from public.tickets where u is not null and user_id = u)
  ) into r;
  return r;
end $function$;

-- ---------- 9) الاسترجاع من النسخة الاحتياطية ----------
-- يرجّع الناقص بس، وما يمسح ولا يبدل شي موجود. من نسخة داخل القاعدة:   select * from backup.restore(backup.day('2026-12-28'));
-- ومن الملف اللي على جهازك:   select * from backup.restore($json$ محتوى الملف $json$);
create or replace function backup.day(p_day date) returns jsonb language sql stable set search_path = pg_catalog, pg_temp as $$
  select jsonb_build_object('day', p_day, 'tables', jsonb_object_agg(tbl, data)) from backup.snaps where day = p_day $$;
create or replace function backup.restore(p jsonb) returns table (tbl text, added bigint) language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare d jsonb := coalesce(p->'tables', p); m record; t text; c text; n bigint; s text; tx text;
begin
  if d is null or not d ? 'stores' then raise exception 'الملف مب نسخة سوق المشاريع'; end if;
  -- مشروع جديد: صاحب نفس الإيميل ياخذ متجره حتى لو رقم حسابه تغير
  tx := d::text;
  for m in select a->>'id' o, u.id::text n from jsonb_array_elements(coalesce(d->'accounts', '[]')) a join auth.users u on lower(u.email) = lower(a->>'email') where u.id::text <> a->>'id' loop tx := replace(tx, m.o, m.n); end loop;
  d := tx::jsonb;
  perform set_config('session_replication_role', 'replica', true);   -- بدون تنبيهات ولا فواتير جديدة وقت الاسترجاع
  for t in select k from jsonb_object_keys(d) k where to_regclass('public.' || quote_ident(k)) is not null and k <> 'accounts' order by 1 loop
    select string_agg(quote_ident(attname), ',' order by attnum) into c from pg_attribute where attrelid = to_regclass('public.' || quote_ident(t)) and attnum > 0 and not attisdropped and attgenerated = '' and (d->t->0) ? attname;
    if c is null then continue; end if;
    execute format('insert into public.%I (%s) overriding system value select %s from jsonb_populate_recordset(null::public.%I, $1) on conflict do nothing', t, c, c, t) using d->t;
    get diagnostics n = row_count; tbl := t; added := n; if n > 0 then return next; end if;
  end loop;
  -- حساب ما عاد موجود: المتجر يبقى بدون صاحب، ويستلمه برابط
  for m in select con.conrelid::regclass r, a.attname col, a.attnotnull nn from pg_constraint con join pg_attribute a on a.attrelid = con.conrelid and a.attnum = con.conkey[1]
           where con.contype = 'f' and con.confrelid = 'auth.users'::regclass and con.connamespace = 'public'::regnamespace loop
    if m.nn then execute format('delete from %s x where not exists (select 1 from auth.users u where u.id = x.%I)', m.r, m.col);
    else execute format('update %s x set %I = null where %I is not null and not exists (select 1 from auth.users u where u.id = x.%I)', m.r, m.col, m.col, m.col); end if;
  end loop;
  perform set_config('session_replication_role', 'origin', true);
  insert into public.order_keys (order_id) select id from public.orders on conflict do nothing;
  for m in select c2.oid::regclass r, a.attname col, pg_get_serial_sequence(c2.oid::regclass::text, a.attname) sq from pg_class c2 join pg_attribute a on a.attrelid = c2.oid and a.attnum > 0 and not a.attisdropped
           where c2.relnamespace = 'public'::regnamespace and c2.relkind = 'r' and pg_get_serial_sequence(c2.oid::regclass::text, a.attname) is not null loop
    execute format('select setval(%L, greatest((select coalesce(max(%I), 0) from %s), (select last_value from %s)))', m.sq, m.col, m.r, m.sq);
  end loop;
  perform setval('public.order_number_seq', greatest((select coalesce(max(substr(number, 4)::bigint), 0) from public.orders where number ~ '^SQ-[0-9]+$'), (select last_value from public.order_number_seq)));
end $$;
revoke execute on function backup.day(date), backup.restore(jsonb) from public;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'token' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v502-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v502-chk';
end $$;


-- ---------- 10) بقايا متاجر التجربة في المالية (وافقت على مسحها). نسخة منها تبقى في backup.pre ----------
insert into backup.pre (ver, tbl, data)
  select 'v502-old', t, d from (
    select 'invoices' t, jsonb_object_agg(id::text, to_jsonb(x)) d from public.invoices x where store_id is null and store_name in ('سسس', '321321')
    union all select 'fin_entries', jsonb_object_agg(id::text, to_jsonb(x)) from public.fin_entries x where store_id is null and store_name in ('سسس', '321321')
    union all select 'fin_counts', jsonb_object_agg(id::text, to_jsonb(x)) from public.fin_counts x where store_id is null and store_name in ('سسس', '321321')) z
  where d is not null on conflict do nothing;
delete from public.fin_entries where store_id is null and store_name in ('سسس', '321321');
delete from public.fin_counts where store_id is null and store_name in ('سسس', '321321');
delete from public.invoices where store_id is null and store_name in ('سسس', '321321');
commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v50.2 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
