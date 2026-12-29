-- ============================================================
-- سوق المشاريع · تحديث 54
-- إصلاحات تقرير الجودة: الإرجاع، أرقام المحاسب، مبلغ السايق، إقفال الطلب مع الشركة، وتعديل السعر بعد الإرسال
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.acc_sum(bigint,date)') is null then raise exception 'شغّل update_v53.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v54'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v54-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v54-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v54-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v54-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v54-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v54-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;







-- ---------- 1) الخانات ----------
alter table public.returns add column if not exists value numeric;        -- قيمة البضاعة بالسعر المتفق عليه. و amount هو اللي يرجع للعميل
alter table public.shipments add column if not exists fixes jsonb not null default '[]';   -- سجل تصحيح مبلغ السايق
-- الطلبات القديمة انحجزت كمياتها وقت الإرسال، والجديدة تنحجز وقت التأكيد
alter table public.orders add column if not exists stock_held boolean not null default true;
alter table public.orders alter column stock_held set default false;
alter table public.fin_entries alter column entry_date set default public.dubai_today();

-- ---------- 2) حسابات مشتركة (داخلية) ----------
-- سعر كل قطعة حسب المبلغ المتفق عليه للمنتجات، بنفس ترتيب الأصناف
create or replace function public.agreed_units(p_items jsonb, p_total numeric) returns numeric[] language plpgsql immutable set search_path = public, pg_temp as $$
declare its jsonb := public.agreed_items(p_items, p_total); s numeric; nq int; qn int; fill numeric := 0; k numeric := 1; tot numeric := coalesce(p_total, 0);
begin
  select coalesce(sum((i->>'price')::numeric * (i->>'qty')::int), 0), coalesce(sum((i->>'qty')::int) filter (where i->>'price' is null), 0), coalesce(sum((i->>'qty')::int), 0) into s, nq, qn from jsonb_array_elements(its) i;
  if nq > 0 and tot > s then fill := (tot - s) / nq; s := tot; end if;      -- أصناف بدون سعر: الباقي ينقسم عليها
  if s > 0 then k := tot / s; elsif qn > 0 then return (select array_agg(tot / qn order by o) from jsonb_array_elements(its) with ordinality x(i, o)); end if;
  return (select array_agg(coalesce((i->>'price')::numeric, fill) * k order by o) from jsonb_array_elements(its) with ordinality x(i, o));
end $$;
-- المدفوع فعلاً ناقص اللي رجع
create or replace function public.order_net(p_order uuid) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select greatest(coalesce(sum(case when kind = 'receipt' then amount when category = 'مرتجعات' then -amount else 0 end), 0), 0) from public.fin_entries
  where status = 'ok' and (order_id = p_order or invoice_id = (select id from public.invoices where order_id = p_order)) $$;
-- كم يرجع للعميل: قيمة البضاعة، ناقص اللي ما دفعه للحين (باقي الأصناف والتوصيل)
create or replace function public.return_amt(p_order uuid, p_value numeric) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select round(least(p_value, greatest(public.order_net(p_order) - greatest(coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) - p_value, 0), 0)), 2) from public.orders o where o.id = p_order $$;
-- الباقي على العميل: الفاتورة ناقص البضاعة اللي رجعت ناقص اللي دفعه
create or replace function public.invoice_due(v public.invoices) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select case when v.order_id is null then v.total - coalesce((select sum(case kind when 'receipt' then amount else -amount end) from public.fin_entries where invoice_id = v.id and status = 'ok'), 0)
    else greatest(v.total - coalesce((select sum(coalesce(value, amount)) from public.returns where order_id = v.order_id and status in ('refunded', 'done')), 0) - public.order_net(v.order_id), 0) end $$;
-- أعلى مبلغ يحصّله السايق: الباقي على الطلب. وإذا الطلب بدون سعر، المبلغ اللي كتبه المتجر
create or replace function public.ship_max(p_order uuid, p_collect numeric) returns numeric language sql stable security definer set search_path = public, pg_temp as $$
  select case when coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) > 0 then greatest(coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0)
      - coalesce((select sum(amount) from public.fin_entries where order_id = o.id and kind = 'receipt' and status = 'ok' and method is distinct from 'مع شركة التوصيل'), 0), 0) else p_collect end from public.orders o where o.id = p_order $$;
-- الاستلام من الفرع: لازم المتجر يكون مشغّله. والمتجر اللي ما استلمه صاحبه للحين يبقى الخيارين، ويتفقون على الواتساب
create or replace function public.pickup_on(s public.stores) returns boolean language sql stable set search_path = public, pg_temp as $$ select s.pickup or (public.delivery_unset(s) and (s.owner_id is null or not s.delivers)) $$;
-- متجر مستلم وما كتب ولا قناة تواصل: ما يقدر العميل يوصل له، فما يستقبل طلبات. أي قناة تكفي
create or replace function public.no_contact(s public.stores) returns boolean language sql immutable set search_path = public, pg_temp as $$ select coalesce(trim(concat(s.whatsapp, s.phone, s.instagram, s.tiktok, s.snapchat, s.website, s.public_email)), '') = '' $$;
create or replace function public.store_off(s public.stores) returns boolean language sql immutable set search_path = public, pg_temp as $$ select s.owner_id is not null and public.no_contact(s) $$;
create or replace function public.known_phone(p_phone text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$ select exists (select 1 from public.orders where customer_whatsapp = p_phone and status = 'delivered') $$;

-- حجز الكمية وقت تأكيد المتجر: الطلبات الوهمية ما تخلّص المخزون
create or replace function public.hold_stock(p_order uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; it jsonb; q int;
begin
  select * into o from public.orders where id = p_order for update; if o.stock_held then return; end if;
  perform set_config('souq.stock', 'طلب من الموقع', true); perform set_config('souq.stock_ref', o.number, true);
  for it in select * from jsonb_array_elements(o.items) loop
    q := greatest(1, (it->>'qty')::int);
    update public.products set stock = stock - q where id = (it->>'id')::uuid and stock is not null and stock >= q;
    if not found and exists (select 1 from public.products where id = (it->>'id')::uuid and stock is not null) then raise exception 'stock_short:%', it->>'name'; end if;
  end loop;
  update public.orders set stock_held = true where id = o.id;
end $$;
-- تنبيه اكتمال الحد اليومي، مرة وحدة لكل يوم
create or replace function public.cap_note(o public.orders) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; d date := coalesce(o.delivery_date, (o.created_at at time zone 'Asia/Dubai')::date);
begin
  select * into s from public.stores where id = o.store_id;
  if s.day_cap is null or d < public.dubai_today() or public.day_orders(s.id, d) < s.day_cap or exists (select 1 from public.notify_queue where aud = 'store' and ref = s.id::text and tag = 'cap-' || d) then return; end if;
  perform public.notify('store', s.id::text, 'اكتمل حد الطلبات ' || case when d = public.dubai_today() then 'اليوم' else 'ليوم ' || to_char(d, 'DD/MM') end,
    'وصلك ' || s.day_cap || '، وما نستقبل غيرها لهذا اليوم. تقدر تزيد الحد من الحالة وساعات العمل', '/dashboard/status', 'cap-' || d);
end $$;

-- ---------- 3) الإرجاع ----------
CREATE OR REPLACE FUNCTION public.request_return(p_token text, p_qty integer[], p_reason text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; it jsonb; i int := 0; q int; v_items jsonb := '[]'; v_amt numeric := 0; v_un numeric[]; r bigint;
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
  v_un := public.agreed_units(o.items, o.subtotal);   -- السعر اللي اتفقوا عليه، مب سعر المنتج في الصفحة
  for it in select * from jsonb_array_elements(o.items) loop
    i := i + 1;
    q := least(greatest(coalesce(p_qty[i], 0), 0), coalesce((it->>'qty')::int, 0));
    if q > 0 then
      v_items := v_items || jsonb_build_object('name', it->>'name', 'opt', it->>'opt', 'qty', q, 'price', round(v_un[i], 2));
      v_amt := v_amt + v_un[i] * q;
    end if;
  end loop;
  if jsonb_array_length(v_items) = 0 then raise exception 'bad_items'; end if;
  v_amt := round(v_amt, 2);
  insert into public.returns (store_id, order_id, customer_user, items, value, amount, reason)
  values (o.store_id, o.id, auth.uid(), v_items, v_amt, public.return_amt(o.id, v_amt), left(trim(p_reason), 300)) returning id into r;
  perform public.notify('store', o.store_id::text, 'طلب إرجاع على ' || o.number, left(p_reason, 100), '/dashboard/finance', 'ret-' || r);
  return r;
end $function$;
CREATE OR REPLACE FUNCTION public.return_action(p_id bigint, p_action text, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r public.returns; o public.orders; mine boolean; cust boolean;
begin
  select * into r from public.returns where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  select * into o from public.orders where id = r.order_id;
  mine := public.can(r.store_id, 'finance');
  cust := r.customer_user = auth.uid();
  if p_action = 'accept' and mine and r.status = 'requested' then
    update public.returns set status = 'accepted', accepted_at = now(), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'المتجر قبل الإرجاع', 'رجّع المنتج للمتجر، وبعدها يرجّع لك المبلغ', '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'reject' and mine and r.status = 'requested' then
    if char_length(trim(coalesce(p_note,''))) < 3 then raise exception 'reason_required'; end if;
    update public.returns set status = 'rejected', reject_reason = left(trim(p_note),200), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'المتجر رفض الإرجاع', left(p_note, 100), '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'received' and mine and r.status = 'accepted' then
    update public.returns set status = 'received', received_at = now(), updated_at = now() where id = r.id;
  elsif p_action = 'refunded' and mine and r.status in ('accepted','received') then
    r.amount := public.return_amt(o.id, coalesce(r.value, r.amount));   -- ما يرجع أكثر من اللي دفعه
    update public.returns set amount = r.amount where id = r.id;
    update public.returns set status = 'refunded', refunded_at = now(), refund_method = case when p_note in ('كاش','تحويل بنكي','بطاقة') then p_note else 'كاش' end, updated_at = now() where id = r.id;
    if r.amount > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, return_id, auto)
      values (r.store_id, 'payment', public.fin_next(r.store_id, 'payment'), r.amount, o.customer_name, 'مرتجعات',
              case when p_note in ('كاش','تحويل بنكي','بطاقة') then p_note else 'كاش' end, 'استرجاع مبلغ طلب ' || o.number, o.id, r.id, true);
    end if;
    perform public.notify('order', o.id::text, case when r.amount > 0 then 'المتجر رجّع لك المبلغ' else 'المتجر أكمل الإرجاع' end, case when r.amount > 0 then 'أكد إنه وصلك من صفحة الطلب' else 'ما كان فيه مبلغ مدفوع يرجع' end, '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'confirm' and cust and r.status = 'refunded' then
    update public.returns set status = 'done', done_at = now(), updated_at = now() where id = r.id;
  elsif p_action = 'escalate' and cust and (r.status = 'rejected' or (r.status in ('accepted','received') and r.accepted_at < now() - make_interval(days => (select refund_days from public.stores where id = r.store_id)))) then
    update public.returns set status = 'escalated', admin_note = left(p_note, 300), updated_at = now() where id = r.id;
    perform public.notify('admins', null, 'مرتجع تصعّد للإدارة', o.number || ' · ' || coalesce(left(p_note, 80), ''), '/admin/finance', 'ret-' || r.id);
  elsif p_action = 'close' and public.admin_can('finance') and r.status = 'escalated' then
    update public.returns set status = 'closed', admin_note = left(p_note, 300), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'الإدارة ردت على المرتجع', left(p_note, 100), '/track?t=' || o.token, 'ret-' || r.id);
  else
    raise exception 'cannot_edit';
  end if;
end $function$;
CREATE OR REPLACE FUNCTION public.trg_returns_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v public.invoices; a numeric;
begin
  if new.status = 'refunded' and old.status is distinct from 'refunded' and coalesce(new.value, new.amount) > 0 then
    select * into v from public.invoices where order_id = new.order_id;
    -- الإشعار على قيمة البضاعة اللي رجعت، حتى لو العميل ما دفعها كلها
    a := least(coalesce(new.value, new.amount), v.total - coalesce((select sum(amount) from public.credit_notes where invoice_id = v.id), 0));
    if v.id is not null and v.tax_mode <> 'none' and v.status = 'issued' and a > 0 then
      insert into public.credit_notes (store_id, store_name, number, invoice_id, invoice_number, order_id, return_id, amount, vat_amount, reason)
      values (v.store_id, v.store_name, public.fin_next(v.store_id, 'credit'), v.id, v.number, v.order_id, new.id,
              a, round(a * v.vat_rate / (100 + v.vat_rate), 2), 'مرتجع: ' || left(coalesce(new.reason, ''), 150))
      on conflict do nothing;
    end if;
  end if;
  return null;
end $function$;
-- العميل دفع الباقي بعد ما طلب الإرجاع: المبلغ اللي يرجع يتحدث
create or replace function public.trg_return_sync() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare oid uuid := coalesce(new.order_id, (select order_id from public.invoices where id = new.invoice_id));
begin
  if oid is not null and new.return_id is null then update public.returns set amount = public.return_amt(oid, value) where order_id = oid and value is not null and status in ('requested', 'accepted', 'received'); end if;
  return null;
end $$;
drop trigger if exists return_sync on public.fin_entries;
create trigger return_sync after insert or update of status on public.fin_entries for each row execute function public.trg_return_sync();
CREATE OR REPLACE FUNCTION public.store_receivables(p_store bigint DEFAULT NULL::bigint)
 RETURNS TABLE(invoice_id bigint, number integer, order_number text, channel text, customer_name text, customer_whatsapp text, total numeric, paid numeric, due numeric, issued_at timestamp with time zone, due_date date, token text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select v.id, v.number, o.number, v.channel, v.customer_name, v.customer_whatsapp, v.total, public.invoice_paid(v), public.invoice_due(v), v.issued_at, v.due_date, coalesce(o.token, v.token)
  from public.invoices v left join public.orders o on o.id = v.order_id
  where v.store_id = public.fin_view_store(p_store) and v.status = 'issued' and public.invoice_due(v) > 0.009
  order by coalesce(v.due_date, v.issued_at::date);
$function$;
CREATE OR REPLACE FUNCTION public.store_invoices(p_filter text DEFAULT NULL::text, p_limit integer DEFAULT 60, p_offset integer DEFAULT 0, p_store bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare sid bigint := public.fin_view_store(p_store); mine boolean := false;
begin
  if sid is null then sid := public.staff_store('sell'); mine := true; end if;
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.number desc), '[]') from (
    select v.id, v.number, v.source, v.channel, v.status, v.issued_at, v.supply_date, v.due_date, v.customer_name, v.customer_whatsapp, v.items, v.subtotal, v.discount, v.delivery_fee, v.total,
           v.tax_mode, v.vat_amount, v.error_reason, v.resolution, v.order_id, o.number as order_number, coalesce(o.token, v.token) as token, public.invoice_paid(v) as paid, public.invoice_due(v) as due,
           exists (select 1 from public.fin_entries e where e.order_id = v.order_id and e.category = 'توصيل' and e.kind = 'payment') as courier_paid,
           (select name from public.staff f where f.store_id = v.store_id and f.user_id = v.created_by limit 1) as by_name
    from public.invoices v left join public.orders o on o.id = v.order_id
    where v.store_id = sid and (not mine or v.created_by = auth.uid())
      and (p_filter is null or v.source = p_filter or (p_filter = 'due' and v.status = 'issued' and public.invoice_due(v) > 0.009))
    order by v.number desc limit greatest(1, least(p_limit, 500)) offset greatest(p_offset, 0)) x);
end $function$;
CREATE OR REPLACE FUNCTION public.pay_invoice(p_id bigint, p_amount numeric, p_method text DEFAULT 'كاش'::text)
 RETURNS numeric
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v public.invoices; due numeric; a numeric := round(p_amount, 2); num text;
begin
  select * into v from public.invoices where id = p_id for update;
  if not found or not (public.can(v.store_id, 'finance') or (public.can(v.store_id, 'sell') and v.created_by = auth.uid())) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if v.status <> 'issued' then raise exception 'inv_closed'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  due := public.invoice_due(v);
  if a is null or a <= 0 then raise exception 'bad_amount'; end if;
  if a > due + 0.009 then raise exception 'over_paid'; end if;
  if v.order_id is not null then select number into num from public.orders where id = v.order_id; end if;
  insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note, order_id, invoice_id, auto)
  values (v.store_id, 'receipt', public.fin_next(v.store_id, 'receipt'), a, public.dubai_today(), v.customer_name, case when v.order_id is null then 'مبيعات خارج الموقع' else 'مبيعات طلب' end, p_method,
          'سداد فاتورة ' || v.number || coalesce(' · طلب ' || num, ''), v.order_id, v.id, true);
  return due - a;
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
    'total', v.total, 'paid', case when v.order_id is null then public.invoice_paid(v) else (select coalesce(sum(amount), 0) from public.fin_entries where order_id = v.order_id and kind = 'receipt' and status = 'ok') end, 'due', public.invoice_due(v), 'status', v.status, 'source', v.source, 'channel', v.channel, 'note', v.note, 'order_number', o.number, 'order_token', o.token,
    'customer_name', v.customer_name, 'customer_trn', v.customer_trn, 'customer_address', v.customer_address, 'fulfillment', o.fulfillment,
    'methods', (select coalesce(jsonb_agg(distinct e.method), '[]') from public.fin_entries e where e.kind = 'receipt' and e.status = 'ok' and (e.invoice_id = v.id or (v.order_id is not null and e.order_id = v.order_id))),
    'tax_mode', v.tax_mode, 'trn', v.trn, 'seller_name', v.seller_name, 'seller_address', v.seller_address, 'vat_rate', v.vat_rate, 'vat_amount', v.vat_amount,
    'prefs', coalesce(s.inv_prefs, '{}') - 'channels',
    'store', jsonb_build_object('name', coalesce(s.name, v.store_name), 'slug', case when s.status = 'active' then s.slug end, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'emirate', s.emirate, 'area', s.area,
             'whatsapp', s.whatsapp, 'instagram', s.instagram, 'license_status', s.license_status, 'pay_methods', s.pay_methods, 'pay_note', s.pay_note),
    'returns', (select coalesce(jsonb_agg(jsonb_build_object('amount', r.amount, 'value', coalesce(r.value, r.amount), 'status', r.status, 'at', r.refunded_at)), '[]') from public.returns r where r.order_id = o.id and r.status in ('refunded','done')),
    'credit_notes', (select coalesce(jsonb_agg(jsonb_build_object('number', c.number, 'amount', c.amount, 'vat', c.vat_amount, 'at', c.issued_at, 'reason', c.reason) order by c.number), '[]') from public.credit_notes c where c.invoice_id = v.id));
end $function$;
CREATE OR REPLACE FUNCTION public.my_orders()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('token', o.token, 'number', o.number, 'status', o.status, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
           'created_at', o.created_at, 'store_name', s.name, 'items', jsonb_array_length(o.items)) order by o.created_at desc), '[]'::jsonb)
  from (select * from public.orders where customer_user = auth.uid() order by created_at desc limit 50) o
  join public.stores s on s.id = o.store_id
$function$;

-- ---------- 4) أرقام المحاسب: نفس حسبة لوحة المتجر ----------
create or replace function public.acc_sum(p_store bigint, p_month date) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  with a as (select * from public.invoices where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= p_month and (issued_at at time zone 'Asia/Dubai')::date < p_month + interval '1 month'),
    -- الفاتورة الضريبية الملغاة تبقى، لأن إشعارها الدائن هو اللي ينقصها
    i as (select * from a where status <> 'void' or tax_mode <> 'none'),
    c as (select * from public.credit_notes where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= p_month and (issued_at at time zone 'Asia/Dubai')::date < p_month + interval '1 month'),
    -- المتجر غير المسجل ما يطلع له إشعار دائن، فننقص قيمة المرتجع نفسه
    b as (select coalesce(r.value, r.amount) v from public.returns r join public.invoices x on x.order_id = r.order_id and x.status <> 'void' where r.store_id = p_store and r.status in ('refunded', 'done') and (r.refunded_at at time zone 'Asia/Dubai')::date >= p_month
      and (r.refunded_at at time zone 'Asia/Dubai')::date < p_month + interval '1 month' and not exists (select 1 from public.credit_notes n where n.return_id = r.id)),
    e as (select * from public.fin_entries where store_id = p_store and entry_date >= p_month and entry_date < p_month + interval '1 month' and status = 'ok')
  select jsonb_build_object('sales', (select coalesce(sum(total), 0) from i), 'inv_n', (select count(*) from a where status <> 'void'), 'void_n', (select count(*) from a where status = 'void'), 'vat', (select coalesce(sum(vat_amount), 0) from i),
    'credit', (select coalesce(sum(amount), 0) from c) + (select coalesce(sum(v), 0) from b), 'back', (select coalesce(sum(v), 0) from b), 'credit_vat', (select coalesce(sum(vat_amount), 0) from c),
    'in', (select coalesce(sum(amount), 0) from e where kind = 'receipt'), 'out', (select coalesce(sum(amount), 0) from e where kind = 'payment'),
    'cats', (select coalesce(jsonb_object_agg(category, s), '{}') from (select coalesce(category, 'أخرى') category, sum(amount) s from e where kind = 'payment' group by 1) q),
    'methods', (select coalesce(jsonb_object_agg(method, s), '{}') from (select coalesce(method, 'أخرى') method, sum(case when kind = 'receipt' then amount else -amount end) s from e group by 1) q),
    'errors', (select count(*) from a where status = 'error') + (select count(*) from public.fin_entries where store_id = p_store and entry_date >= p_month and entry_date < p_month + interval '1 month' and status = 'error')) $$;
CREATE OR REPLACE FUNCTION public.acc_month(p_store bigint, p_month date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pid bigint := public.acc_ok(p_store); m date := date_trunc('month', p_month)::date; s jsonb;
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.acc_links set seen_at = now() where store_id = p_store and partner_id = pid and status = 'active';
  s := public.acc_sum(p_store, m);
  return jsonb_build_object('sum', s,
    'store', (select jsonb_build_object('id', id, 'name', name, 'slug', slug, 'legal', vat_name, 'trn', case when vat_status = 'ok' then vat_trn end, 'vat', vat_status, 'whatsapp', coalesce(whatsapp, phone), 'since', created_at) from public.stores where id = p_store),
    -- بدون جوال العميل ولا عنوانه
    'invoices', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'number', i.number, 'at', i.issued_at, 'customer', i.customer_name, 'customer_trn', i.customer_trn, 'subtotal', i.subtotal, 'discount', i.discount, 'delivery', i.delivery_fee, 'total', i.total, 'vat', i.vat_amount, 'tax', i.tax_mode, 'status', i.status, 'source', i.source, 'error', i.error_reason,
        'items', (select jsonb_agg(jsonb_build_object('name', x->>'name', 'qty', x->'qty', 'price', x->'price')) from jsonb_array_elements(i.items) x),
        'due', public.invoice_due(i), 'paid', (select coalesce(sum(e.amount), 0) from public.fin_entries e where e.store_id = p_store and e.kind = 'receipt' and e.status = 'ok' and (e.invoice_id = i.id or (e.invoice_id is null and e.order_id = i.order_id)))) order by i.issued_at desc, i.id desc), '[]')
      from (select * from public.invoices where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= m and (issued_at at time zone 'Asia/Dubai')::date < m + interval '1 month' order by id desc limit 3000) i),
    'credits', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'number', c.number, 'at', c.issued_at, 'invoice', c.invoice_number, 'amount', c.amount, 'vat', c.vat_amount, 'reason', c.reason) order by c.id desc), '[]') from public.credit_notes c where c.store_id = p_store and (c.issued_at at time zone 'Asia/Dubai')::date >= m and (c.issued_at at time zone 'Asia/Dubai')::date < m + interval '1 month'),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'number', e.number, 'date', e.entry_date, 'amount', e.amount, 'party', e.party, 'category', e.category, 'method', e.method, 'note', e.note, 'status', e.status, 'error', e.error_reason, 'auto', e.auto) order by e.entry_date desc, e.id desc), '[]')
      from (select * from public.fin_entries where store_id = p_store and entry_date >= m and entry_date < m + interval '1 month' order by id desc limit 5000) e),
    'notes', (select coalesce(jsonb_agg(to_jsonb(n) - 'partner_id' - 'store_id' order by n.id desc), '[]') from public.acc_notes n where n.store_id = p_store and n.partner_id = pid and (n.month = m or n.status <> 'closed')),
    'review', (select jsonb_build_object('at', r.at, 'note', r.note, 'changed', r.summary is distinct from s, 'mine', r.partner_id = pid) from public.acc_reviews r where r.store_id = p_store and r.month = m),
    'closed', m < date_trunc('month', now() at time zone 'Asia/Dubai')::date,
    'ask', m >= (select date_trunc('month', started_at at time zone 'Asia/Dubai')::date from public.acc_links where store_id = p_store and partner_id = pid and status = 'active'));   -- ما نطلب منه شهور قبل الربط
end $function$;
CREATE OR REPLACE FUNCTION public.acc_stores()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('link', l.id, 'status', l.status, 'id', s.id, 'name', s.name, 'logo', s.logo_url, 'emirate', s.emirate, 'category', s.category, 'slug', s.slug, 'note', l.note, 'fee', l.fee, 'reason', l.reason, 'asked_at', l.asked_at, 'since', l.started_at, 'ended_at', l.ended_at,
      'whatsapp', case when l.status in ('asked', 'active') then coalesce(s.whatsapp, s.phone) end, 'vat', case when l.status = 'active' then s.vat_status end)
    || case when l.status = 'active' then jsonb_build_object('sum', public.acc_sum(s.id, m.a), 'last', public.acc_sum(s.id, (m.a - interval '1 month')::date), 'open', (select count(*) from public.acc_notes n where n.store_id = s.id and n.partner_id = l.partner_id and n.status = 'open'),
      'answered', (select count(*) from public.acc_notes n where n.store_id = s.id and n.partner_id = l.partner_id and n.status = 'answered'), 'ask', l.started_at < m.a, 'reviewed', exists (select 1 from public.acc_reviews r where r.store_id = s.id and r.month = (m.a - interval '1 month')::date)) else '{}'::jsonb end
    order by case l.status when 'asked' then 0 when 'active' then 1 else 2 end, s.name), '[]')
  from (select * from public.acc_links where partner_id = public.my_partner('books') and (status in ('asked', 'active') or ended_at > now() - interval '60 days') order by id desc limit 300) l
    join public.stores s on s.id = l.store_id, lateral (select date_trunc('month', now() at time zone 'Asia/Dubai')::date a) m where exists (select 1 from public.partners where id = l.partner_id and is_active) $function$;
CREATE OR REPLACE FUNCTION public.partner_home()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('p', to_jsonb(p) - 'application_id', 'owner', public.partner_owner() is not distinct from p.id,
    'perms', (select to_jsonb(perms) from public.staff where scope = 'partner' and user_id = auth.uid() and status = 'active' and partner_id = p.id limit 1))
  || case when p.kind in ('delivery', 'courier') then jsonb_build_object(
    'new', (select count(*) from public.shipments where partner_id = p.id and status = 'sent'),
    'live', (select count(*) from public.shipments where partner_id = p.id and status in ('accepted', 'picked', 'failed')),
    'month', (select count(*) from public.shipments where partner_id = p.id and status = 'delivered' and closed_at >= m.a),
    'earn', (select coalesce(sum(charge), 0) from public.shipments where partner_id = p.id and closed_at >= m.a),
    'back', (select count(*) from public.shipments where partner_id = p.id and status = 'returned' and closed_at >= m.a),
    'drivers', (select count(*) from public.partner_drivers where partner_id = p.id and is_active),
    'days', (select jsonb_agg(jsonb_build_object('d', d::date, 'n', (select count(*) from public.shipments where partner_id = p.id and status = 'delivered' and (closed_at at time zone 'Asia/Dubai')::date = d::date)) order by d) from generate_series((now() at time zone 'Asia/Dubai')::date - 13, (now() at time zone 'Asia/Dubai')::date, interval '1 day') d))
  when p.kind = 'accountant' then jsonb_build_object(
    'new', (select count(*) from public.acc_links where partner_id = p.id and status = 'asked'),
    'live', (select count(*) from public.acc_links where partner_id = p.id and status = 'active'),
    'answered', (select count(*) from public.acc_notes n join public.acc_links l on l.store_id = n.store_id and l.partner_id = n.partner_id and l.status = 'active' where n.partner_id = p.id and n.status = 'answered'),
    'open', (select count(*) from public.acc_notes n join public.acc_links l on l.store_id = n.store_id and l.partner_id = n.partner_id and l.status = 'active' where n.partner_id = p.id and n.status = 'open'),
    'todo', (select count(*) from public.acc_links l where l.partner_id = p.id and l.status = 'active' and l.started_at < m.a and not exists (select 1 from public.acc_reviews r where r.store_id = l.store_id and r.month = (date_trunc('month', now() at time zone 'Asia/Dubai') - interval '1 month')::date)))
  when p.kind = 'supplier' then jsonb_build_object(
    'new', (select count(*) from public.quotes where partner_id = p.id and status = 'asked'),
    'offered', (select count(*) from public.quotes where partner_id = p.id and status = 'offered'),
    'live', (select count(*) from public.quotes where partner_id = p.id and status in ('accepted', 'sent')),
    'month', (select coalesce(sum(total), 0) from public.quotes where partner_id = p.id and status in ('accepted', 'sent', 'done') and accepted_at >= m.a),
    'stores', (select count(distinct store_id) from public.quotes where partner_id = p.id and status in ('accepted', 'sent', 'done')),
    'items', (select count(*) from public.supply_items where partner_id = p.id and is_active))
  else jsonb_build_object(
    'new', (select count(*) from public.program_joins j join public.programs g on g.id = j.program_id where g.partner_id = p.id and j.status = 'new'),
    'joins', (select count(*) from public.program_joins j join public.programs g on g.id = j.program_id where g.partner_id = p.id),
    'accepted', (select count(*) from public.program_joins j join public.programs g on g.id = j.program_id where g.partner_id = p.id and j.status = 'accepted'),
    'live', (select count(*) from public.programs where partner_id = p.id and status = 'live' and (deadline is null or deadline >= (now() at time zone 'Asia/Dubai')::date)),
    'review', (select count(*) from public.programs where partner_id = p.id and status = 'review')) end
  from public.partners p, lateral (select date_trunc('month', now() at time zone 'Asia/Dubai') at time zone 'Asia/Dubai' a) m where p.id = public.my_partner('any') $function$;

-- ---------- 5) شركة التوصيل ----------
CREATE OR REPLACE FUNCTION public.ship_move(p_id uuid, p_action text, p jsonb, p_driver boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare h public.shipments; o public.orders; amt numeric; txt text := left(nullif(trim(coalesce(p->>'text', '')), ''), 200); co text;
begin
  select * into h from public.shipments where id = p_id for update; if not found then raise exception 'not_found'; end if;
  select * into o from public.orders where id = h.order_id for update;
  select name into co from public.partners where id = h.partner_id;
  perform set_config('souq.sys', 'on', true); perform set_config('souq.ship', 'on', true);
  if p_action = 'accept' and h.status = 'sent' then
    update public.shipments set status = 'accepted', accepted_at = now(), prev_info = o.delivery_info where id = h.id;
    update public.orders set delivery_info = coalesce(delivery_info, '{}'::jsonb) || jsonb_build_object('m', 'co', 'co', co), updated_at = now() where id = o.id;
    perform public.notify('store', h.store_id::text, co || ' قبلت توصيل ' || o.number, null, '/dashboard/orders', 'ship-' || h.id);
  elsif p_action = 'reject' and h.status in ('sent', 'accepted') then
    if txt is null then raise exception 'reason_required'; end if;
    update public.shipments set status = 'rejected', reason = txt, closed_at = now() where id = h.id; delete from public.ship_keys where ship_id = h.id;
    perform public.notify('store', h.store_id::text, co || ' اعتذرت عن توصيل ' || o.number, txt || '. اختر شركة ثانية', '/dashboard/orders', 'ship-' || h.id);
  elsif p_action = 'driver' and h.status in ('accepted', 'picked', 'failed') then
    if char_length(trim(coalesce(p->>'name', ''))) < 2 or coalesce(p->>'phone', '') !~ '^[0-9]{9,15}$' then raise exception 'driver_required'; end if;
    -- سايق جديد = رابط جديد، والقديم يوقف
    if h.driver_phone is distinct from p->>'phone' or not exists (select 1 from public.ship_keys where ship_id = h.id) then
      insert into public.ship_keys (ship_id, key) values (h.id, encode(extensions.gen_random_bytes(16), 'hex')) on conflict (ship_id) do update set key = excluded.key;
    end if;
    update public.shipments set driver_name = left(trim(p->>'name'), 60), driver_phone = p->>'phone' where id = h.id;
  elsif p_action = 'picked' and h.status in ('accepted', 'failed') then
    if o.status not in ('confirmed', 'preparing', 'ready', 'out') then raise exception 'bad_transition'; end if;
    if o.proposal_status = 'pending' then raise exception 'proposal_wait'; end if;   -- السعر يمكن يتغير
    update public.shipments set status = 'picked', picked_at = now(), tries = tries + 1, reason = null where id = h.id;
    if o.status <> 'out' then update public.orders set status = 'out', out_at = now(), ready_at = coalesce(ready_at, now()), updated_at = now() where id = o.id;
    else perform public.notify('order', o.id::text, 'طلبك في الطريق مرة ثانية ' || o.number, null, '/track?t=' || o.token, 'order-' || o.id); end if;
    if h.status = 'accepted' then perform public.notify('store', h.store_id::text, co || ' استلمت الطلب ' || o.number, 'وهو في الطريق للعميل', '/dashboard/orders', 'ship-' || h.id); end if;
  elsif p_action = 'delivered' and h.status = 'picked' then
    amt := round((p->>'amount')::numeric, 2);
    if amt is null or amt < 0 then raise exception 'bad_amount'; end if;
    if amt > public.ship_max(o.id, h.collect) + 0.009 then raise exception 'over_collect'; end if;
    update public.shipments set status = 'delivered', collected = amt, charge = h.price, closed_at = now() where id = h.id;
    if o.status = 'out' then
      perform set_config('souq.paid', amt::text, true); perform set_config('souq.method', 'مع شركة التوصيل', true);
      update public.orders set status = 'delivered', delivered_at = now(), closed_at = now(), updated_at = now() where id = o.id;
      update public.stores set orders_done = orders_done + 1, points = points + 10 + case when o.confirmed_at - o.created_at <= interval '1 hour' then 5 else 0 end where id = o.store_id;
      if o.customer_user is not null then
        insert into public.customer_profiles (user_id, orders_done, points) values (o.customer_user, 1, 10) on conflict (user_id) do update set orders_done = customer_profiles.orders_done + 1, points = customer_profiles.points + 10;
      end if;
    end if;
    if h.price > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
      values (h.store_id, 'payment', public.fin_next(h.store_id, 'payment'), h.price, left(co, 80), 'توصيل', 'مع شركة التوصيل', 'توصيل طلب ' || o.number, o.id, true);
    end if;
    perform public.notify('store', h.store_id::text, 'تسلّم الطلب ' || o.number, case when amt = 0 then 'بدون تحصيل' when amt = h.collect then 'والسايق حصّل ' || amt || ' درهم' else 'السايق حصّل ' || amt || ' بدل ' || h.collect || ' درهم' end, '/dashboard/orders', 'ship-' || h.id);
  elsif p_action = 'failed' and h.status = 'picked' then
    if txt is null then raise exception 'reason_required'; end if;
    update public.shipments set status = 'failed', reason = txt where id = h.id;
    perform public.notify('store', h.store_id::text, 'ما تسلّم الطلب ' || o.number, txt || '. الشركة بتحاول مرة ثانية أو ترجعه لك', '/dashboard/orders', 'ship-' || h.id);
    if p_driver then perform public.notify('partner', h.partner_id::text, 'ما تسلّم الطلب ' || o.number, txt, '/partner#ship', 'ship-' || h.id); end if;
  elsif p_action = 'returned' and h.status in ('picked', 'failed') then
    update public.shipments set status = 'returned', charge = h.return_fee, collected = 0, closed_at = now(), reason = coalesce(txt, reason) where id = h.id; delete from public.ship_keys where ship_id = h.id;
    if h.return_fee > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
      values (h.store_id, 'payment', public.fin_next(h.store_id, 'payment'), h.return_fee, left(co, 80), 'توصيل', 'مع شركة التوصيل', 'رسوم رجوع طلب ' || o.number, o.id, true);
    end if;
    perform public.notify('store', h.store_id::text, 'رجع لك الطلب ' || o.number, 'أرسله مرة ثانية، أو سجّل إن العميل ما استلم', '/dashboard/orders', 'ship-' || h.id);
  else raise exception 'bad_transition'; end if;
  perform set_config('souq.ship', '', true); perform set_config('souq.paid', '', true); perform set_config('souq.method', '', true);
end $function$;
CREATE OR REPLACE FUNCTION public.ship_send(p_order uuid, p_partner bigint, p_collect numeric, p_price numeric, p_note text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; p public.partners; v uuid; em text; f public.staff;
begin
  select * into o from public.orders where id = p_order for update; if not found or not public.can(o.store_id, 'orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if o.fulfillment <> 'delivery' or o.status not in ('confirmed', 'preparing', 'ready', 'out') then raise exception 'bad_transition'; end if;
  if o.proposal_status = 'pending' then raise exception 'proposal_pending'; end if;
  if exists (select 1 from public.shipments where order_id = o.id and status in ('sent', 'accepted', 'picked', 'failed')) then raise exception 'ship_exists'; end if;
  select emirate into em from public.stores where id = o.store_id;
  select * into p from public.partners where id = p_partner and is_active and takes and kind in ('delivery', 'courier') and rates ? o.customer_emirate and (cardinality(emirates) = 0 or em = any(emirates));
  if not found or not exists (select 1 from public.partner_accounts where partner_id = p_partner) then raise exception 'partner_off'; end if;
  if (p.rates->>o.customer_emirate)::numeric is distinct from p_price then raise exception 'price_changed'; end if;   -- الشركة غيرت سعرها وهو يختار
  if p_collect is null or p_collect < 0 or p_collect > public.ship_max(o.id, 100000) + 0.009 then raise exception 'bad_amount'; end if;
  insert into public.shipments (order_id, store_id, partner_id, region, price, return_fee, collect, note)
  values (o.id, o.store_id, p.id, o.customer_emirate, (p.rates->>o.customer_emirate)::numeric, p.return_fee, round(p_collect, 2), left(nullif(trim(coalesce(p_note, '')), ''), 200)) returning id into v;
  perform public.notify('partner', p.id::text, 'طلب توصيل جديد', (select name from public.stores where id = o.store_id) || ' إلى ' || o.customer_emirate, '/partner#ship', 'ship-' || v);
  select * into f from public.staff where scope = 'store' and store_id = o.store_id and user_id = auth.uid() and status = 'active';
  if found then insert into public.store_log (store_id, user_id, who, action, ref) values (o.store_id, auth.uid(), f.name, 'أرسل الطلب لشركة ' || p.name, o.number); end if;
  return v;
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

  -- الطلب مع شركة التوصيل: هي اللي تقفله. وإذا نسته 12 ساعة، المتجر يقدر
  if p_action in ('delivered','no_show','no_show_restock','cancel') and exists (select 1 from public.shipments where order_id = o.id and status = 'picked' and picked_at > now() - interval '12 hours') then raise exception 'with_courier'; end if;
  -- المتجر يقفله بدل الشركة: المبلغ عند السايق، ويدخل في حسابه مع الشركة
  if p_action = 'delivered' and exists (select 1 from public.shipments where order_id = o.id and status in ('picked','failed')) then
    if nullif(current_setting('souq.paid', true), '')::numeric > public.ship_max(o.id, (select collect from public.shipments where order_id = o.id and status in ('picked','failed'))) + 0.009 then raise exception 'over_collect'; end if;
    perform set_config('souq.method', 'مع شركة التوصيل', true);
  end if;
  if p_action = 'confirm' then
    if o.status <> 'new' then raise exception 'bad_transition'; end if;
    if p_due is null or p_due < now() - interval '1 hour' then raise exception 'due_required'; end if;
    perform public.hold_stock(o.id);   -- الكمية تنحجز لما المتجر يأكد، مب لما ينرسل الطلب
    update public.orders set status = 'confirmed', due_at = p_due, confirmed_at = now(), updated_at = now() where id = o.id returning * into o;
    update public.stores set confirms_total = confirms_total + 1,
           confirms_fast = confirms_fast + case when now() - o.created_at <= interval '2 hours' then 1 else 0 end
    where id = s.id;
    if s.day_cap is not null then perform public.cap_note(o); end if;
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
CREATE OR REPLACE FUNCTION public.deliver_order(p_order uuid, p_paid numeric, p_method text, p_courier_amount numeric DEFAULT NULL::numeric, p_courier_name text DEFAULT NULL::text, p_courier_method text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r jsonb; o public.orders; co boolean := exists (select 1 from public.shipments where order_id = p_order and status in ('picked','failed'));
begin
  if p_paid is null or p_paid < 0 or p_paid > 1000000 then raise exception 'bad_amount'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  if p_courier_amount is not null and (p_courier_amount < 0 or p_courier_amount > 100000) then raise exception 'bad_amount'; end if;
  perform set_config('souq.paid', round(p_paid, 2)::text, true);
  perform set_config('souq.method', p_method, true);
  r := to_jsonb(public.order_action(p_order, 'delivered', null, null, null));
  if coalesce(p_courier_amount, 0) > 0 and not co then   -- أجرة الشركة تنحسب من شحنتها
    select * into o from public.orders where id = p_order;
    insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
    values (o.store_id, 'payment', public.fin_next(o.store_id, 'payment'), round(p_courier_amount, 2),
            left(coalesce(nullif(trim(p_courier_name), ''), 'المندوب'), 80), 'توصيل',
            case when p_courier_method in ('كاش','تحويل بنكي','بطاقة','أخرى') then p_courier_method else 'كاش' end,
            'توصيل طلب ' || o.number, o.id, true);
  end if;
  return r;
end $function$;
-- المتجر حرّك الطلب بنفسه: الشحنة تمشي معه، وأجرة الشركة ما تضيع
create or replace function public.trg_ship_sync() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare h public.shipments; co text; got numeric; fee numeric;
begin
  if current_setting('souq.ship', true) = 'on' or new.status = old.status then return null; end if;
  select * into h from public.shipments where order_id = new.id and status in ('sent', 'accepted', 'picked', 'failed') for update; if not found then return null; end if;
  if new.status = 'out' and h.status = 'accepted' then update public.shipments set status = 'picked', picked_at = now(), tries = tries + 1 where id = h.id; return null; end if;
  if new.status not in ('out', 'delivered', 'cancelled', 'declined', 'no_show') then return null; end if;
  if h.status in ('sent', 'accepted') then
    update public.shipments set status = 'cancelled', closed_at = now(), reason = 'المتجر كمّل الطلب بنفسه' where id = h.id;
    perform public.notify('partner', h.partner_id::text, 'المتجر أقفل الطلب ' || new.number, 'ما عاد يحتاج توصيل منكم', '/partner#ship', 'ship-' || h.id);
  else
    select name into co from public.partners where id = h.partner_id;
    if new.status = 'delivered' then select coalesce(sum(amount), 0) into got from public.fin_entries where order_id = new.id and kind = 'receipt' and status = 'ok' and method = 'مع شركة التوصيل'; fee := h.price; else got := 0; fee := h.return_fee; end if;
    update public.shipments set status = case when new.status = 'delivered' then 'delivered' else 'returned' end, collected = got, charge = fee, closed_at = now(), reason = 'المتجر أقفل الطلب بنفسه' where id = h.id;
    if fee > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
      values (h.store_id, 'payment', public.fin_next(h.store_id, 'payment'), fee, left(co, 80), 'توصيل', 'مع شركة التوصيل', case when new.status = 'delivered' then 'توصيل طلب ' else 'رسوم رجوع طلب ' end || new.number, new.id, true);
    end if;
    perform public.notify('partner', h.partner_id::text, 'المتجر أقفل الطلب ' || new.number, case when new.status = 'delivered' then 'كتب إنكم حصّلتوا ' || got || ' درهم. إذا المبلغ غلط صححوه من الحساب' else 'كتب إنه ما تسلّم. رجّعوه له، وتنحسب لكم رسوم الرجوع' end, '/partner#money', 'ship-' || h.id);
  end if;
  delete from public.ship_keys where ship_id = h.id;
  return null;
end $$;
-- السعر تغير والطلب عند الشركة: المبلغ اللي يحصّله السايق يتغير معه
create or replace function public.trg_ship_collect() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare h public.shipments; d numeric := (coalesce(new.subtotal, 0) + coalesce(new.delivery_fee, 0)) - (coalesce(old.subtotal, 0) + coalesce(old.delivery_fee, 0)); c numeric;
begin
  select * into h from public.shipments where order_id = new.id and status in ('sent', 'accepted', 'picked', 'failed') for update; if not found then return null; end if;
  if d <> 0 then
    c := least(greatest(h.collect + d, 0), public.ship_max(new.id, greatest(h.collect + d, 0)));
    update public.shipments set collect = c where id = h.id;
    perform public.notify('partner', h.partner_id::text, 'تغيّر المبلغ في ' || new.number, 'السايق يحصّل ' || c || ' بدل ' || h.collect || ' درهم', '/partner#ship', 'ship-' || h.id);
  elsif new.proposal_status = 'pending' and old.proposal_status is distinct from 'pending' then
    perform public.notify('partner', h.partner_id::text, 'المتجر يعدّل الطلب ' || new.number, 'لا تستلمونه لين يوافق العميل', '/partner#ship', 'ship-' || h.id);
  end if;
  return null;
end $$;
drop trigger if exists ship_collect on public.orders;
create trigger ship_collect after update of subtotal, delivery_fee, proposal_status on public.orders for each row execute function public.trg_ship_collect();
-- تصحيح المبلغ بعد التسليم، وقبل ما يتقفل الحساب. السند القديم ينلغي ويطلع بداله، وكل تصحيح ينحفظ
create or replace function public.ship_fix(p_id uuid, p_amount numeric, p_reason text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare h public.shipments; o public.orders; a numeric := round(p_amount, 2); t text := left(nullif(trim(coalesce(p_reason, '')), ''), 200); who text; co text;
begin
  select * into h from public.shipments where id = p_id for update; if not found or h.partner_id is distinct from coalesce(public.my_partner('money'), public.my_partner('ship')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if h.status <> 'delivered' then raise exception 'bad_transition'; end if; if h.settle_id is not null then raise exception 'ship_settled'; end if;
  if char_length(coalesce(t, '')) < 3 then raise exception 'reason_required'; end if; if a is null or a < 0 then raise exception 'bad_amount'; end if;
  if a is not distinct from h.collected then return; end if;
  if a > public.ship_max(h.order_id, greatest(h.collect, coalesce(h.collected, 0))) + 0.009 then raise exception 'over_collect'; end if;
  select * into o from public.orders where id = h.order_id; select name into co from public.partners where id = h.partner_id;
  who := coalesce((select name from public.staff where scope = 'partner' and partner_id = h.partner_id and user_id = auth.uid() and status = 'active'), co);
  update public.shipments set collected = a, fixes = fixes || jsonb_build_object('from', h.collected, 'to', a, 'why', t, 'by', who, 'at', now()) where id = h.id;
  update public.fin_entries set status = 'void', resolved_at = now(), resolution = left('تصحيح مبلغ السايق: ' || t, 200) where order_id = h.order_id and kind = 'receipt' and method = 'مع شركة التوصيل' and status = 'ok';
  if a > 0 then
    insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
    values (h.store_id, 'receipt', public.fin_next(h.store_id, 'receipt'), a, o.customer_name, 'مبيعات طلب', 'مع شركة التوصيل', 'تحصيل طلب ' || o.number || ' بعد التصحيح', o.id, true);
  end if;
  perform public.notify('store', h.store_id::text, co || ' صححت مبلغ ' || o.number, 'من ' || coalesce(h.collected, 0) || ' إلى ' || a || ' درهم. ' || t, '/dashboard/finance', 'ship-' || h.id);
end $$;
CREATE OR REPLACE FUNCTION public.partner_money()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'stores', (select coalesce(jsonb_agg(x order by abs((x->>'net')::numeric) desc), '[]') from (select jsonb_build_object('id', h.store_id, 'name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'n', count(*), 'collected', sum(coalesce(h.collected, 0)), 'charge', sum(coalesce(h.charge, 0)), 'net', sum(coalesce(h.collected, 0) - coalesce(h.charge, 0)),
        'list', jsonb_agg(jsonb_build_object('id', h.id, 'number', o.number, 'at', h.closed_at, 'fixes', h.fixes, 'status', h.status, 'collected', h.collected, 'charge', h.charge) order by h.closed_at desc)) x
      from public.shipments h join public.stores s on s.id = h.store_id join public.orders o on o.id = h.order_id
      where h.partner_id = public.my_partner('money') and h.status in ('delivered', 'returned') and h.settle_id is null and (coalesce(h.collected, 0) <> 0 or coalesce(h.charge, 0) <> 0) group by h.store_id, s.name, s.whatsapp, s.phone) q),
    'settles', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'store', s.name, 'amount', t.amount, 'n', t.n, 'method', t.method, 'note', t.note, 'status', t.status, 'reply', t.reply, 'at', t.at) order by t.id desc), '[]')
      from (select * from public.partner_settles where partner_id = public.my_partner('money') order by id desc limit 60) t left join public.stores s on s.id = t.store_id)) $function$;
CREATE OR REPLACE FUNCTION public.partner_ships(p_tab text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(x order by ord), '[]') from (
    select row_number() over (order by case when p_tab = 'done' then h.closed_at end desc nulls last, case h.status when 'failed' then 0 else 1 end, coalesce(o.delivery_date::timestamptz, o.due_at, h.sent_at)) ord, jsonb_build_object(
      'id', h.id, 'status', h.status, 'number', o.number, 'region', h.region, 'price', h.price, 'return_fee', h.return_fee, 'collect', h.collect, 'collected', h.collected, 'fixes', h.fixes, 'can_fix', h.status = 'delivered' and h.settle_id is null, 'pending', o.proposal_status = 'pending', 'note', h.note, 'reason', h.reason, 'tries', h.tries,
      'sent_at', h.sent_at, 'picked_at', h.picked_at, 'closed_at', h.closed_at, 'due_at', o.due_at, 'delivery_date', o.delivery_date, 'info', o.delivery_info - 'co', 'order_status', o.status,
      'items', (select jsonb_agg(jsonb_build_object('name', i->>'name', 'qty', i->'qty', 'opt', i->>'opt')) from jsonb_array_elements(o.items) i),
      'store', jsonb_build_object('name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'emirate', s.emirate, 'area', s.area, 'lat', case when h.status <> 'sent' then l.lat end, 'lng', case when h.status <> 'sent' then l.lng end, 'loc_note', case when h.status <> 'sent' then l.note end),
      'driver', h.driver_name, 'driver_phone', h.driver_phone, 'key', case when h.status in ('accepted', 'picked', 'failed') then (select key from public.ship_keys where ship_id = h.id) end,
      'customer', case when h.status in ('accepted', 'picked', 'failed') or (h.status in ('delivered', 'returned') and h.closed_at > now() - interval '7 days')
        then jsonb_build_object('name', o.customer_name, 'phone', o.customer_whatsapp, 'area', o.customer_area, 'location', o.customer_location) end) x
    from public.shipments h join public.orders o on o.id = h.order_id left join public.stores s on s.id = h.store_id left join public.store_locations l on l.store_id = h.store_id
    where h.partner_id = public.my_partner('ship') and case p_tab when 'new' then h.status = 'sent' when 'live' then h.status in ('accepted', 'picked', 'failed') else h.status in ('delivered', 'returned', 'rejected', 'cancelled') and h.sent_at > now() - interval '120 days' end
    order by ord limit 200) z $function$;
CREATE OR REPLACE FUNCTION public.driver_page(p_key text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('status', h.status, 'number', o.number, 'co', p.name, 'co_phone', coalesce(p.whatsapp, p.phone), 'driver', h.driver_name, 'reason', h.reason) || case when h.status in ('accepted', 'picked', 'failed') then jsonb_build_object(
      'collect', h.collect, 'pending', o.proposal_status = 'pending', 'note', h.note, 'region', h.region, 'due_at', o.due_at, 'delivery_date', o.delivery_date, 'info', o.delivery_info - 'co', 'items', (select jsonb_agg(jsonb_build_object('name', i->>'name', 'qty', i->'qty', 'opt', i->>'opt')) from jsonb_array_elements(o.items) i),
      'store', jsonb_build_object('name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'emirate', s.emirate, 'area', s.area, 'lat', l.lat, 'lng', l.lng, 'loc_note', l.note),
      'customer', jsonb_build_object('name', o.customer_name, 'phone', o.customer_whatsapp, 'area', o.customer_area, 'location', o.customer_location)) else '{}'::jsonb end
  from public.ship_keys k join public.shipments h on h.id = k.ship_id join public.orders o on o.id = h.order_id join public.partners p on p.id = h.partner_id left join public.stores s on s.id = h.store_id left join public.store_locations l on l.store_id = h.store_id
  where k.key = p_key $function$;

-- ---------- 6) التوريد ----------
CREATE OR REPLACE FUNCTION public.quote_act(p_id bigint, p_action text, p jsonb DEFAULT '{}'::jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare q public.quotes; st boolean; pt boolean; txt text := left(nullif(trim(coalesce(p->>'text', '')), ''), 200); pn text; e bigint;
begin
  select * into q from public.quotes where id = p_id for update; if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
  st := public.can(q.store_id, 'products'); pt := q.partner_id is not distinct from public.my_partner('quotes'); if not st and not pt then raise exception 'not_allowed' using errcode = '42501'; end if;
  select name into pn from public.partners where id = q.partner_id;
  if st and p_action = 'accept' and q.status = 'offered' then
    if q.valid_until < (now() at time zone 'Asia/Dubai')::date then raise exception 'offer_expired'; end if;
    if (p->>'total')::numeric is distinct from q.total then raise exception 'price_changed'; end if;   -- المورد عدّل العرض وهو يشوفه
    update public.quotes set status = 'accepted', accepted_at = now() where id = q.id;
    perform public.notify('partner', q.partner_id::text, q.store_name || ' وافق على عرضك ✓', 'الإجمالي ' || q.total || ' درهم. جهّز الطلب', '/partner#quotes', 'quote-' || q.id);
  elsif st and p_action = 'decline' and q.status = 'offered' then
    update public.quotes set status = 'declined', reason = txt, closed_at = now() where id = q.id; perform public.notify('partner', q.partner_id::text, q.store_name || ' ما ناسبه العرض', txt, '/partner#quotes', 'quote-' || q.id);
  elsif st and p_action = 'cancel' and q.status in ('asked', 'offered', 'accepted', 'sent') then
    if q.status in ('accepted', 'sent') and txt is null then raise exception 'reason_required'; end if;
    update public.quotes set status = 'cancelled', reason = coalesce('المتجر: ' || txt, 'المتجر ألغى الطلب'), closed_at = now() where id = q.id; perform public.notify('partner', q.partner_id::text, q.store_name || ' ألغى طلبه', txt, '/partner#quotes', 'quote-' || q.id);
  elsif st and p_action = 'done' and q.status in ('accepted', 'sent') then
    if coalesce((p->>'pay')::boolean, false) then
      if not public.can(q.store_id, 'finance') then raise exception 'not_allowed' using errcode = '42501'; end if;
      if coalesce(p->>'method', '') not in ('كاش', 'تحويل بنكي', 'بطاقة', 'أخرى') or coalesce(p->>'cat', '') not in ('مواد خام', 'تغليف', 'أدوات ومعدات', 'أخرى') then raise exception 'bad_input'; end if;
      if q.total > 0 then
        insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, auto) values (q.store_id, 'payment', public.fin_next(q.store_id, 'payment'), q.total, left(pn, 80), p->>'cat', p->>'method', 'طلب توريد ' || q.id, true) returning id into e;
      end if;
    end if;
    update public.quotes set status = 'done', entry_id = e, closed_at = now() where id = q.id; perform public.notify('partner', q.partner_id::text, q.store_name || ' استلم الطلب ✓', null, '/partner#quotes', 'quote-' || q.id);
  elsif pt and p_action = 'reject' and q.status in ('asked', 'offered') then
    if txt is null then raise exception 'reason_required'; end if;
    update public.quotes set status = 'rejected', reason = txt, closed_at = now() where id = q.id; perform public.notify('store', q.store_id::text, pn || ' اعتذر عن طلبك', txt, '/dashboard/partners?t=quotes', 'quote-' || q.id);
  elsif pt and p_action = 'sent' and q.status = 'accepted' then
    update public.quotes set status = 'sent', sent_at = now() where id = q.id; perform public.notify('store', q.store_id::text, 'طلب التوريد في الطريق', pn || '. أول ما يوصلك اضغط "استلمته"', '/dashboard/partners?t=quotes', 'quote-' || q.id);
  elsif pt and p_action = 'cancel' and q.status in ('accepted', 'sent') then
    if txt is null then raise exception 'reason_required'; end if;
    update public.quotes set status = 'cancelled', reason = 'المورد: ' || txt, closed_at = now() where id = q.id; perform public.notify('store', q.store_id::text, pn || ' ألغى طلب التوريد', txt, '/dashboard/partners?t=quotes', 'quote-' || q.id);
  else raise exception 'bad_transition'; end if;
end $function$;
CREATE OR REPLACE FUNCTION public.quote_ask(p_partner bigint, p_lines jsonb, p_note text DEFAULT NULL::text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare sid bigint := public.staff_store('products'); s public.stores; x jsonb; ls jsonb := '[]'; it public.supply_items; q numeric; v bigint;
begin
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.partners p where id = p_partner and kind = 'supplier' and is_active and takes and exists (select 1 from public.partner_accounts a where a.partner_id = p.id)) then raise exception 'partner_off'; end if;
  if exists (select 1 from public.partner_accounts where partner_id = p_partner and user_id = auth.uid()) then raise exception 'own_partner'; end if;
  if jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) not between 1 and 30 then raise exception 'lines_required'; end if;
  if (select count(*) from public.quotes where store_id = sid and partner_id = p_partner and status = 'asked') >= 3 or (select count(*) from public.quotes where store_id = sid and asked_at > now() - interval '1 day') >= 20 then raise exception 'too_many'; end if;
  for x in select * from jsonb_array_elements(p_lines) loop
    q := (x->>'qty')::numeric; if q is null or q <= 0 or q > 100000 then raise exception 'bad_qty'; end if; it := null;
    if nullif(x->>'item', '') is not null then select * into it from public.supply_items where id = (x->>'item')::bigint and partner_id = p_partner and is_active; if it.id is null then raise exception 'item_gone'; end if; if q < it.min_qty then raise exception 'min_qty:%', it.name || '، أقل كمية ' || it.min_qty; end if; end if;
    if it.id is null and char_length(trim(coalesce(x->>'name', ''))) < 2 then raise exception 'lines_required'; end if;
    ls := ls || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item', it.id, 'name', left(coalesce(it.name, trim(x->>'name')), 80), 'unit', left(coalesce(it.unit, nullif(trim(coalesce(x->>'unit', '')), ''), 'حبة'), 20), 'qty', q, 'list', it.price)));
  end loop;
  select * into s from public.stores where id = sid;
  insert into public.quotes (partner_id, store_id, store_name, emirate, area, lines, note) values (p_partner, sid, s.name, s.emirate, s.area, ls, left(nullif(trim(coalesce(p_note, '')), ''), 500)) returning id into v;
  perform public.notify('partner', p_partner::text, 'طلب عرض سعر من ' || s.name, jsonb_array_length(ls) || ' أصناف' || coalesce(' · ' || s.emirate, ''), '/partner#quotes', 'quote-' || v);
  return v;
end $function$;

-- ---------- 7) الطلب والمخزون والحد اليومي ----------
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
  if public.store_off(s) then raise exception 'store_no_wa'; end if;
  if p_fulfillment = 'delivery' and not s.delivers and not public.delivery_unset(s) then raise exception 'no_delivery'; end if;
  if p_fulfillment = 'pickup' and not public.pickup_on(s) then raise exception 'no_pickup'; end if;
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
    if pr.stock is not null and pr.stock < (select sum(greatest(1, least(coalesce((z->>'qty')::int, 1), 50))) from jsonb_array_elements(p_items) z where z->>'id' = it->>'id') then raise exception 'out_of_stock:%', pr.name; end if;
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
          case when v_prep > 0 then public.dubai_today() + v_prep end,
          case when p_fulfillment = 'delivery' then p_date end, v_plan, v_hash, coalesce(v_refs, '{}'))
  returning * into o;
  if public.req_ip() is not null then insert into public.find_tries (k) values ('o' || public.req_ip()); end if;
  if cardinality(o.refs) > 0 then update public.ref_files set order_id = o.id where path = any(o.refs); end if;
  if s.day_cap is not null then perform public.cap_note(o); end if;
  return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id), 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;
CREATE OR REPLACE FUNCTION public.restock(o orders)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare it jsonb;
begin
  if not coalesce(o.stock_held, false) then return; end if;   -- ما انحجزت له كمية
  update public.orders set stock_held = false where id = o.id;
  perform set_config('souq.stock', 'رجعت من طلب', true); perform set_config('souq.stock_ref', o.number, true);
  for it in select * from jsonb_array_elements(o.items) loop
    update public.products set stock = stock + greatest(1, (it->>'qty')::int)
    where id = (it->>'id')::uuid and stock is not null;
  end loop;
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
    if not o.stock_held then   -- ما انحجزت كمية للحين، نتأكد إنها متوفرة بس
      if d > 0 and exists (select 1 from public.products where id = (it->>'id')::uuid and stock < q) then raise exception 'out_of_stock:%', it->>'name'; end if;
    elsif d > 0 then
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
CREATE OR REPLACE FUNCTION public.day_orders(p_store bigint, p_day date)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select count(*)::int from public.orders where store_id = p_store and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired') and (status <> 'new' or customer_user is not null or public.known_phone(customer_whatsapp))
    and coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) = p_day $function$;
CREATE OR REPLACE FUNCTION public.full_days(s stores)
 RETURNS date[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select case when s.day_cap is null then '{}'::date[] else coalesce((select array_agg(d order by d) from (
    select coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) d from public.orders
    where store_id = s.id and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired') and (status <> 'new' or customer_user is not null or public.known_phone(customer_whatsapp)) group by 1 having count(*) >= s.day_cap) x where d >= public.dubai_today()), '{}') end $function$;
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
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', case when public.store_off(s) then 'closed' else s.mode end,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url, 'full', public.day_full(s))) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.id = any(hi))
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed' and not public.store_off(s) and not public.day_full(s)))
        and (not 'preorder' = any(fl) or p.prep_days > 0)
        and (not 'offers' = any(fl) or p.old_price > p.price or p.section in ('عروض','عرض','العروض'))
        and (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or public.pickup_on(s))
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
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', case when public.store_off(s) then 'closed' else s.mode end,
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
        and (not 'pickup' = any(fl) or public.pickup_on(s))
        and (not 'today' = any(fl) or (s.mode = 'open' and not public.store_off(s)))
        and (not 'front' = any(fl) or public.store_ready(s))))
    order by case when t is not null and p_sort = 'top' then hs[array_position(hi, s.id)] end desc nulls last,
             case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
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
  select jsonb_object_agg(e.key, e.value) || case when public.store_off(s) then jsonb_build_object('mode', 'closed', 'no_wa', true) else '{}'::jsonb end || jsonb_build_object('phone', case when coalesce(s.whatsapp, '') = '' then s.phone end, 'claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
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
    'ship', (select jsonb_build_object('co', p.name, 'driver', h.driver_name, 'phone', h.driver_phone) from public.shipments h join public.partners p on p.id = h.partner_id where h.order_id = o.id and h.status = 'picked'),
    'refs_n', cardinality(o.refs), 'refs', case when o.customer_user is not null and o.customer_user = auth.uid() then to_jsonb(o.refs) else '[]'::jsonb end,
    'customer_name', o.customer_name, 'proposal', o.proposal, 'proposal_status', o.proposal_status,
    'store', jsonb_build_object('name', s.name, 'slug', s.slug, 'whatsapp', s.whatsapp, 'phone', s.phone, 'instagram', s.instagram, 'tiktok', s.tiktok, 'snapchat', s.snapchat, 'website', s.website, 'public_email', s.public_email, 'logo_url', s.logo_url,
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
CREATE OR REPLACE FUNCTION public.stores_contact()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if new.slug is distinct from old.slug then
    if exists (select 1 from public.store_slugs where slug = new.slug and store_id <> new.id) then raise exception 'slug_taken'; end if;
    delete from public.store_slugs where slug = new.slug and store_id = new.id;
    if old.slug not like 'tmp-%' then
      insert into public.store_slugs (slug, store_id) values (old.slug, new.id) on conflict (slug) do nothing;
    end if;
  end if;
  -- لازم تبقى قناة وحدة على الأقل عشان العميل يوصل للمتجر
  if auth.uid() is not null and public.no_contact(new) and not public.no_contact(old) then raise exception 'contact_required'; end if;
  return new;
end $function$;
drop trigger if exists stores_contact on public.stores;
create trigger stores_contact before update of slug, whatsapp, phone, instagram, tiktok, snapchat, website, public_email on public.stores for each row execute function public.stores_contact();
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
      coalesce(new.customer_name, 'عميل') || ' · ' || case when new.subtotal + coalesce(new.delivery_fee, 0) <= 0 then 'السعر حسب الاتفاق'
        else trim(to_char(new.subtotal + coalesce(new.delivery_fee, 0), 'FM9999990.##'), '.') || ' درهم' || case when exists (select 1 from jsonb_array_elements(new.items) i where i->>'price' is null) then '، ومعه أصناف حسب الاتفاق' when coalesce(new.delivery_fee, 0) > 0 then ' مع التوصيل' else '' end end, '/dashboard/orders', 'order-' || new.id);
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

-- ---------- 8) التواريخ بتوقيت الإمارات ----------
CREATE OR REPLACE FUNCTION public.fin_open_from()
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$ select date_trunc('month', public.dubai_today() - 7)::date; $function$;
CREATE OR REPLACE FUNCTION public.add_voucher(p_kind text, p_amount numeric, p_date date, p_party text, p_category text, p_method text, p_note text, p_order_number text DEFAULT NULL::text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare sid bigint := public.fin_store_id(); v bigint; o public.orders;
begin
  if sid is null then raise exception 'not_allowed'; end if;
  if p_kind not in ('receipt','payment') then raise exception 'bad_input'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000 then raise exception 'bad_amount'; end if;
  if p_date is null or p_date > public.dubai_today() + 1 then raise exception 'bad_date'; end if;
  if p_date < public.fin_open_from() then raise exception 'period_closed'; end if;
  if nullif(trim(p_order_number), '') is not null then
    select * into o from public.orders where store_id = sid and upper(number) = upper(trim(p_order_number));
    if not found then raise exception 'order_not_found'; end if;
    if p_kind = 'receipt' and round(p_amount, 2) > (coalesce(o.subtotal,0) + coalesce(o.delivery_fee,0)) - public.order_paid(o.id) + 0.009 then raise exception 'over_paid'; end if;
  end if;
  insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note, order_id)
  values (sid, p_kind, public.fin_next(sid, p_kind), round(p_amount, 2), p_date, left(coalesce(nullif(trim(p_party),''), o.customer_name),80),
          left(coalesce(nullif(trim(p_category),''), 'أخرى'),40), left(nullif(trim(p_method),''),30),
          left(coalesce(nullif(trim(p_note),''), case when o.id is not null then 'طلب ' || o.number end),200), o.id)
  returning id into v;
  return v;
end $function$;
CREATE OR REPLACE FUNCTION public.push_daily()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', id::text, 'فترة التجربة تخلص بعد يومين', 'ارفع رخصتك عشان يبقى متجرك ظاهر', '/dashboard/license', 'trial-' || id
  from public.stores where owner_id is not null and status = 'active' and approved_at is null and (trial_ends_at at time zone 'Asia/Dubai')::date = public.dubai_today() + 2;
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', id::text, 'رخصتك تنتهي بعد ' || (license_expires - public.dubai_today()) || ' يوم', 'جدّدها وارفعها من لوحتك', '/dashboard/license', 'licexp-' || id
  from public.stores where owner_id is not null and license_status = 'approved' and license_expires - public.dubai_today() in (30, 7);
end $function$;
CREATE OR REPLACE FUNCTION public.returns_tick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', r.store_id::text, 'متأخر في إرجاع مبلغ', 'فيه مرتجع مقبول وما رجّعت المبلغ للحين', '/dashboard/finance', 'ret-' || r.id
  from public.returns r join public.stores s on s.id = r.store_id
  where r.status in ('accepted','received') and (r.accepted_at at time zone 'Asia/Dubai')::date = public.dubai_today() - s.refund_days;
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
  begin perform public.ship_tick(); exception when others then null; end;
  begin perform public.partner_tick(); exception when others then null; end;
  perform set_config('souq.sys', 'on', true);
  for o in select * from public.orders where status = 'new' and greatest(coalesce(opens_at, created_at), case when proposal_status = 'pending' then (proposal->>'at')::timestamptz end) < now() - interval '24 hours' for update skip locked loop
    update public.orders set status = 'expired', closed_at = now(), updated_at = now(),
           decline_reason = case when o.proposal_status = 'pending' then 'ما وصل رد العميل على تعديل المتجر خلال 24 ساعة' else 'ما رد المتجر خلال 24 ساعة' end where id = o.id;
    if o.proposal_status is distinct from 'pending' then update public.stores set orders_declined = orders_declined + 1 where id = o.store_id; end if;
    perform public.restock(o);
    n := n + 1;
  end loop;
  update public.stores set license_status = 'expired'
  where license_status = 'approved' and license_expires is not null and license_expires < public.dubai_today();
  return n;
end $function$;

do $$ declare r record; begin
  for r in select p.oid::regprocedure g, proname from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('agreed_units','order_net','return_amt','invoice_due','ship_max','pickup_on','store_off','no_contact','known_phone','hold_stock','cap_note','trg_return_sync','trg_ship_sync','trg_ship_collect','ship_fix') loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.g);
    if r.proname = 'ship_fix' then execute format('grant execute on function %s to authenticated', r.g); end if;
  end loop;
end $$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v54-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v54-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v54 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
