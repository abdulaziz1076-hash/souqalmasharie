-- ============================================================
-- سوق المشاريع · تحديث 64
-- الدفع: العميل يختار الطريقة، يحوّل ويبلغ المتجر، والمتجر يعرف المدفوع من غير المدفوع قبل ما يقبل
-- التوصيل: سبب واضح إذا ما ينفع، والإدارة تشوف وش ناقص كل شركة
-- تشغله قبل ما ينزل الموقع، والموقع الحالي يبقى شغال معه. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو طلب.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.order_ref(text,boolean)') is null or not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'stores' and column_name = 'en_auto') then raise exception 'القاعدة ناقصها تحديث 59. ما تغير شي، كلم مهندس البرمجيات'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v64'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v64-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v64-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','en','en_auto']), '{}') from public.stores s
  union all select 'v64-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p) - array['en','en_auto']), '{}') from public.products p
  union all select 'v64-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held','pay_method','pay_early','pay_claimed_at','pay_receipt','pay_ok_at','pay_reminded_at','pay_paid','refund_due','refunded_at']), '{}') from public.orders o
  union all select 'v64-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v64-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;

-- ---------- 1) الأعمدة والجدول الخاص ----------
-- بيانات التحويل بجدول لحاله، لأن جدول المتاجر يقراه الكل. ما تطلع إلا لصاحب الطلب من track_order
create table if not exists public.store_pay (
  store_id bigint primary key references public.stores(id) on delete cascade,
  holder text check (char_length(holder) <= 80), bank text check (char_length(bank) <= 60), number text check (char_length(number) <= 34),
  early boolean not null default false, updated_at timestamptz not null default now());
alter table public.store_pay enable row level security;
revoke all on public.store_pay from public, anon, authenticated;
grant select on public.store_pay to authenticated;
drop policy if exists store_pay_read on public.store_pay;
create policy store_pay_read on public.store_pay for select to authenticated using (public.can(store_id, 'orders') or public.can(store_id, 'store'));

-- الطلبات القديمة: pay_method فاضي، فما يطلع لها علامة ولا يتغير فيها شي
alter table public.orders add column if not exists pay_method text, add column if not exists pay_early boolean not null default false,
  add column if not exists pay_claimed_at timestamptz, add column if not exists pay_receipt text, add column if not exists pay_ok_at timestamptz,
  add column if not exists pay_reminded_at timestamptz, add column if not exists pay_paid numeric(10,2) not null default 0,
  add column if not exists refund_due numeric(10,2) not null default 0, add column if not exists refunded_at timestamptz;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'orders_pay_method_chk') then alter table public.orders add constraint orders_pay_method_chk check (pay_method in ('cod', 'transfer', 'link', 'card')); end if;
end $$;
create index if not exists orders_pay_wait on public.orders (store_id) where pay_method in ('transfer', 'link') and pay_ok_at is null;
-- إيصال مرفوع بتذكرة لطلب معين
alter table public.ref_files add column if not exists for_order uuid references public.orders(id) on delete set null;

-- إذا تغير صاحب المتجر أو انحذف حسابه، بيانات تحويل الأول تنحذف عشان ما يتحول له شي
create or replace function public.trg_store_pay_owner() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin delete from public.store_pay where store_id = new.id; return null; end $$;
drop trigger if exists store_pay_owner on public.stores;
create trigger store_pay_owner after update of owner_id on public.stores for each row when (old.owner_id is distinct from new.owner_id and old.owner_id is not null) execute function public.trg_store_pay_owner();

-- ---------- 2) حساب الدفع: من السندات بس، مب من كلام أحد ----------
create or replace function public.order_priced(o public.orders) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(o.subtotal, 0) > 0 and (not exists (select 1 from jsonb_array_elements(o.items) i where i->>'price' is null) or coalesce(o.proposal_status = 'accepted' and o.proposal->>'total' is not null, false)) $$;
-- وقت الدفع: مع الطلب إذا المتجر اختارها، أو بعد القبول. والسعر حسب الاتفاق ما ينفتح إلا بعد ما يتحدد
create or replace function public.pay_open(o public.orders) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(o.pay_method in ('transfer', 'link') and o.pay_ok_at is null and o.proposal_status is distinct from 'pending' and public.order_priced(o)
    and coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) > o.pay_paid
    and (o.status in ('confirmed', 'preparing', 'ready', 'out') or (o.status = 'new' and o.pay_early)), false) $$;
create or replace function public.pay_state(o public.orders) returns text language sql immutable set search_path = public, pg_temp as $$
  select case when o.pay_method is null then null when o.refund_due > 0 then 'refund' when o.pay_claimed_at is not null then 'claimed'
    when o.status in ('declined', 'cancelled', 'expired', 'no_show') then case when o.refunded_at is not null then 'refunded' end
    when o.pay_ok_at is not null then 'paid' when o.pay_method in ('cod', 'card') then 'cash' else 'unpaid' end $$;

create or replace function public.pay_sync(p uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; v numeric; t numeric; shut boolean; ok boolean; back numeric;
begin
  select * into o from public.orders where id = p for update;
  if not found or o.pay_method is null then return; end if;
  select coalesce(sum(case when f.kind = 'receipt' then f.amount when f.category = 'مرتجعات' and f.return_id is null then -f.amount else 0 end), 0) into v
    from public.fin_entries f where f.status = 'ok' and (f.order_id = p or f.invoice_id = (select id from public.invoices where order_id = p));
  v := greatest(v, 0); t := coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0);
  shut := o.status in ('declined', 'cancelled', 'expired', 'no_show');
  ok := not shut and t > 0 and v >= t - 0.009 and public.order_priced(o);
  back := case when shut then v when t > 0 then greatest(v - t, 0) else 0 end;
  update public.orders set pay_paid = v, pay_ok_at = case when ok then coalesce(pay_ok_at, now()) end, refund_due = back,
         pay_claimed_at = case when ok or (shut and v > 0) then null else pay_claimed_at end where id = p;
  if back > 0 and o.refund_due = 0 then
    perform public.notify('store', o.store_id::text, 'رجّع المبلغ للعميل ' || o.number, trim(to_char(back, 'FM9999990.##'), '.') || ' درهم. وبعد ما ترجعه سجله من الطلب', '/dashboard/orders', 'pay-' || o.id);
  end if;
end $$;
create or replace function public.trg_pay_order() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin perform public.pay_sync(new.id); return null; end $$;
drop trigger if exists pay_order on public.orders;
create trigger pay_order after update of status, subtotal, delivery_fee, proposal_status on public.orders for each row when (new.pay_method is not null) execute function public.trg_pay_order();
-- كل سند قبض أو إرجاع يحدث الطلب، والسايق ما يحصّل شي اندفع
create or replace function public.trg_pay_fin() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare oid uuid := coalesce(new.order_id, (select order_id from public.invoices where id = new.invoice_id)); h public.shipments; c numeric;
begin
  if oid is null then return null; end if;
  perform public.pay_sync(oid);
  if new.kind = 'receipt' and new.status = 'ok' and new.method is distinct from 'مع شركة التوصيل' then
    select * into h from public.shipments where order_id = oid and status in ('sent', 'accepted', 'picked', 'failed') for update;
    if found then
      c := least(h.collect, public.ship_max(oid, h.collect));
      if c < h.collect then
        update public.shipments set collect = c where id = h.id;
        perform public.notify('partner', h.partner_id::text, 'تغيّر المبلغ في ' || (select number from public.orders where id = oid), 'السايق يحصّل ' || c || ' بدل ' || h.collect || ' درهم', '/partner#ship', 'ship-' || h.id);
      end if;
    end if;
  end if;
  return null;
end $$;
drop trigger if exists pay_fin on public.fin_entries;
create trigger pay_fin after insert or update of status on public.fin_entries for each row execute function public.trg_pay_fin();

-- ---------- 3) المتجر: بيانات التحويل، ذكّره، وصلني المبلغ، رجّعت المبلغ ----------
create or replace function public.iban_ok(p text) returns boolean language plpgsql immutable set search_path = public, pg_temp as $$
declare r text; c text; m int := 0;
begin
  if p !~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$' or (p like 'AE%' and length(p) <> 23) then return false; end if;
  r := substr(p, 5) || substr(p, 1, 4);
  foreach c in array regexp_split_to_array(r, '') loop
    if c ~ '[A-Z]' then m := (m * 100 + ascii(c) - 55) % 97; else m := (m * 10 + c::int) % 97; end if;
  end loop;
  return m = 1;
end $$;
-- صاحب المتجر بس، مثل رقم الواتساب. الموظف والإدارة ما يغيرون الحساب اللي تروح له الفلوس
create or replace function public.set_store_pay(p_store bigint, p_holder text, p_bank text, p_number text, p_early boolean) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; n text := nullif(upper(regexp_replace(coalesce(p_number, ''), '[\s-]', '', 'g')), ''); h text := nullif(trim(coalesce(p_holder, '')), '');
begin
  select * into s from public.stores where id = p_store and owner_id = auth.uid() and status <> 'deleted';
  if not found then raise exception 'owner_only' using errcode = '42501'; end if;
  if n is not null then
    if n ~ '^[A-Z]{2}' then if not public.iban_ok(n) then raise exception 'bad_iban'; end if;
    elsif n !~ '^[0-9]{6,24}$' then raise exception 'bad_iban'; end if;
    if char_length(coalesce(h, '')) < 3 then raise exception 'pay_holder'; end if;
  elsif coalesce(p_early, false) and 'transfer' = any(s.pay_methods) then raise exception 'pay_details_first'; end if;
  insert into public.store_pay (store_id, holder, bank, number, early) values (s.id, case when n is not null then left(h, 80) end, case when n is not null then left(nullif(trim(coalesce(p_bank, '')), ''), 60) end, n, coalesce(p_early, false))
  on conflict (store_id) do update set holder = excluded.holder, bank = excluded.bank, number = excluded.number, early = excluded.early, updated_at = now();
end $$;

-- ذكّره. وإذا قال إنه حوّل والمتجر ما لقى شي: ترجع "ما دفع" ويوصله السبب
create or replace function public.pay_remind(p_order uuid) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or not public.can(o.store_id, 'orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if o.pay_claimed_at is not null then
    update public.orders set pay_claimed_at = null, pay_reminded_at = now() where id = o.id;
    perform public.notify('order', o.id::text, 'المتجر ما وصله تحويلك ' || o.number, case when o.status in ('declined', 'cancelled', 'expired', 'no_show') then 'إذا حوّلت فعلاً، كلم المتجر وأرسل له الإيصال' else 'تأكد من التحويل، وأرفق الإيصال من صفحة الطلب' end, '/track?t=' || o.token, 'pay-' || o.id);
    return 'missing';
  end if;
  if not public.pay_open(o) then raise exception 'pay_closed'; end if;
  if o.pay_reminded_at > now() - interval '1 hour' then raise exception 'remind_wait'; end if;
  update public.orders set pay_reminded_at = now() where id = o.id;
  perform public.notify('order', o.id::text, 'باقي تحويل مبلغ الطلب ' || o.number, 'افتح الطلب وحوّل المبلغ، وبعدها اضغط «حوّلت»', '/track?t=' || o.token, 'pay-' || o.id);
  return 'sent';
end $$;

-- التأكيد: قفل على الطلب، فلو انضغط مرتين ينكتب سند واحد
create or replace function public.pay_confirm(p_order uuid) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; v public.invoices; rest numeric; n int;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or not (public.can(o.store_id, 'orders') or public.can(o.store_id, 'finance')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if o.pay_method is null or o.pay_method not in ('transfer', 'link') then raise exception 'pay_closed'; end if;
  if o.status in ('declined', 'cancelled', 'expired', 'no_show') and o.pay_claimed_at is null then return jsonb_build_object('done', true); end if;   -- طلب مقفل: بس إذا العميل قال إنه حوّل
  if o.proposal_status = 'pending' then raise exception 'proposal_pending'; end if;
  if not public.order_priced(o) then raise exception 'price_first'; end if;
  select * into v from public.invoices where order_id = o.id;
  rest := round(case when v.id is not null then public.invoice_due(v) else coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) - o.pay_paid end, 2);
  if rest <= 0 then return jsonb_build_object('done', true); end if;
  n := public.fin_next(o.store_id, 'receipt');
  insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, invoice_id, auto)
  values (o.store_id, 'receipt', n, rest, o.customer_name, 'مبيعات طلب', case o.pay_method when 'link' then 'بطاقة' else 'تحويل بنكي' end, 'تحصيل طلب ' || o.number, o.id, v.id, false);
  if o.status not in ('declined', 'cancelled', 'expired', 'no_show') then
    perform public.notify('order', o.id::text, 'المتجر استلم المبلغ ' || o.number, null, '/track?t=' || o.token, 'pay-' || o.id);
  end if;
  return jsonb_build_object('number', n, 'amount', rest);
end $$;

-- رجّعت المبلغ: سند صرف مرة وحدة، وبكامل المطلوب إرجاعه
create or replace function public.pay_refund(p_order uuid, p_method text) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; n int;
begin
  select * into o from public.orders where id = p_order for update;
  if not found or not (public.can(o.store_id, 'orders') or public.can(o.store_id, 'finance')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_method is null or p_method not in ('كاش', 'تحويل بنكي', 'بطاقة') then raise exception 'bad_input'; end if;
  if o.refund_due <= 0 then return jsonb_build_object('done', true); end if;
  n := public.fin_next(o.store_id, 'payment');
  insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
  values (o.store_id, 'payment', n, o.refund_due, o.customer_name, 'مرتجعات', p_method, 'استرجاع مبلغ طلب ' || o.number, o.id, false);
  update public.orders set refunded_at = now() where id = o.id;
  perform public.notify('order', o.id::text, 'المتجر رجّع لك المبلغ ' || o.number, trim(to_char(o.refund_due, 'FM9999990.##'), '.') || ' درهم. إذا ما وصلك كلم المتجر', '/track?t=' || o.token, 'pay-' || o.id);
  return jsonb_build_object('number', n, 'amount', o.refund_due);
end $$;

-- ---------- 4) العميل: "حوّلت" والإيصال ----------
create or replace function public.pay_ticket(p_token text) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; p text;
begin
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  if not public.pay_open(o) then raise exception 'pay_closed'; end if;
  if (select count(*) from public.ref_files where for_order = o.id) >= 6 then raise exception 'too_many_tries'; end if;
  p := o.store_id || '/' || replace(gen_random_uuid()::text, '-', '');
  insert into public.ref_files (path, store_id, for_order) values (p, o.store_id, o.id);
  return p;
end $$;
create or replace function public.pay_claim(p_token text, p_receipt text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  select * into o from public.orders where id = public.order_ref(p_token, true) for update;
  if not found then raise exception 'order_not_found'; end if;
  if not public.pay_open(o) then raise exception 'pay_closed'; end if;
  if p_receipt is not null then
    update public.ref_files r set order_id = o.id where r.path = p_receipt and r.for_order = o.id and r.order_id is null and not r.gone
      and exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path);
    if not found then raise exception 'bad_ref'; end if;
    if o.pay_receipt is not null then update public.ref_files set gone = true where path = o.pay_receipt; end if;
  elsif o.pay_claimed_at is not null then return; end if;
  update public.orders set pay_claimed_at = coalesce(pay_claimed_at, now()), pay_receipt = coalesce(p_receipt, pay_receipt) where id = o.id;
  perform public.notify('store', o.store_id::text, case when o.pay_claimed_at is null then 'العميل يقول إنه حوّل ' else 'العميل أرفق إيصال التحويل ' end || o.number, 'شيّك حسابك، وإذا وصلك اضغط «وصلني المبلغ»', '/dashboard/orders', 'pay-' || o.id);
end $$;

-- الإيصال يشوفه المتجر والعميل والإدارة بس، وينحذف مثل باقي الصور بعد 60 يوم من انتهاء الطلب
CREATE OR REPLACE FUNCTION public.ref_read(p_name text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select public.admin_can('support') or exists (select 1 from public.ref_files r join public.orders o on o.id = r.order_id where r.path = p_name and not r.gone
    and (public.can(o.store_id, 'orders') or (r.for_order is not null and public.can(o.store_id, 'finance')) or (o.customer_user is not null and o.customer_user = auth.uid()))) $function$;
CREATE OR REPLACE FUNCTION public.refs_done(p_paths text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  p_paths := array(select r.path from public.ref_files r where r.path = any(p_paths) and public.ref_due(r.path) and not exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path));
  update public.orders o set refs = array(select x from unnest(o.refs) x where x <> all(p_paths)), pay_receipt = case when o.pay_receipt = any(p_paths) then null else o.pay_receipt end where o.id in (select order_id from public.ref_files where path = any(p_paths));
  delete from public.ref_files where path = any(p_paths);
end $function$;

-- ---------- 5) الطلب والتتبع ----------
drop function if exists public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text,date,text[]);
CREATE OR REPLACE FUNCTION public.place_order(p_store bigint, p_items jsonb, p_phone text, p_name text, p_area text DEFAULT NULL::text, p_fulfillment text DEFAULT 'delivery'::text, p_preferred text DEFAULT NULL::text, p_note text DEFAULT NULL::text, p_location text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text, p_date date DEFAULT NULL::date, p_refs text[] DEFAULT NULL::text[], p_pay text DEFAULT NULL::text)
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
  if p_pay is not null and not p_pay = any(s.pay_methods) then raise exception 'bad_pay'; end if;
  -- طلبات نفس الرقم تمشي وحدة وحدة، ونفس الطلب خلال 3 دقائق يرجع نفس الرقم بدل ما يتكرر
  perform pg_advisory_xact_lock(hashtext('order:' || v_ph));
  v_hash := md5(concat_ws('|', p_items::text, p_fulfillment, trim(p_name), p_area, p_emirate, p_date, p_preferred, p_note, p_location, p_pay));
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
    select array_agg(path) into v_refs from public.ref_files r where r.path = any(p_refs) and r.store_id = s.id and r.order_id is null and r.for_order is null and r.at > now() - interval '3 hours'
      and exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path);
    if coalesce(cardinality(v_refs), 0) <> cardinality(p_refs) or cardinality(p_refs) > 3 then raise exception 'bad_ref'; end if;
  end if;
  if auth.uid() is not null then select * into v_prof from public.customer_profiles where user_id = auth.uid(); end if;
  v_level := coalesce(v_prof.level, public.phone_level(v_ph));

  v_num := 'SQ-' || nextval('public.order_number_seq');
  insert into public.orders (number, store_id, items, subtotal, customer_whatsapp, customer_name, customer_area, customer_note,
                             customer_location, customer_emirate, opens_at, customer_user, customer_level, customer_noshows, fulfillment, delivery_fee,
                             preferred_time, earliest_date, delivery_date, delivery_info, req_hash, refs, pay_method, pay_early)
  values (v_num, p_store, v_lines, v_total, v_ph, left(trim(p_name), 60), left(nullif(trim(coalesce(p_area, '')), ''), 80),
          left(nullif(trim(coalesce(p_note, '')), ''), 300), left(nullif(trim(coalesce(p_location, '')), ''), 200),
          left(nullif(trim(coalesce(p_emirate, '')), ''), 40), nullif(public.store_open_at(s.hours), now()),
          auth.uid(), v_level, v_noshow, p_fulfillment, v_fee, left(nullif(trim(coalesce(p_preferred, '')), ''), 80),
          case when v_prep > 0 then public.dubai_today() + v_prep end,
          case when p_fulfillment = 'delivery' then p_date end, v_plan, v_hash, coalesce(v_refs, '{}'), p_pay,
          -- مع الطلب: بس إذا المبلغ كله معروف. السعر أو التوصيل حسب الاتفاق دايماً بعد القبول
          coalesce(p_pay in ('transfer', 'link') and v_priced and v_total > 0 and v_fee is not null and (select early from public.store_pay where store_id = s.id), false))
  returning * into o;
  if public.req_ip() is not null then insert into public.find_tries (k) values ('o' || public.req_ip()); end if;
  if cardinality(o.refs) > 0 then update public.ref_files set order_id = o.id where path = any(o.refs); end if;
  if s.day_cap is not null then perform public.cap_note(o); end if;
  return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id), 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'pay_open', public.pay_open(o), 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;
grant execute on function public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text,date,text[],text) to anon, authenticated, service_role;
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
    -- لصاحب الطلب بس. اللي معه رابط المشاهدة ما يشوف الدفع ولا بيانات التحويل
    'pay', case when o.pay_method is not null and public.order_can_act(p_token) then jsonb_build_object('method', o.pay_method, 'early', o.pay_early, 'state', public.pay_state(o), 'open', public.pay_open(o),
       'due', greatest(coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) - o.pay_paid, 0), 'paid', o.pay_paid, 'refund', o.refund_due, 'refunded_at', o.refunded_at, 'claimed_at', o.pay_claimed_at, 'receipt', o.pay_receipt is not null,
       'missing', o.pay_claimed_at is null and o.pay_receipt is not null and public.pay_open(o),
       'to', case when o.pay_method = 'transfer' and public.pay_open(o) then (select jsonb_build_object('holder', x.holder, 'bank', x.bank, 'number', x.number) from public.store_pay x where x.store_id = s.id and x.number is not null) end) end,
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
  if o.pay_claimed_at is not null or o.pay_paid > 0 then raise exception 'paid_edit'; end if;   -- دفع على مبلغ، فالتعديل عن طريق المتجر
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
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || case when public.store_off(s) then jsonb_build_object('mode', 'closed', 'no_wa', true) else '{}'::jsonb end || jsonb_build_object('phone', case when coalesce(s.whatsapp, '') = '' then s.phone end, 'claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)), 'pay_early', coalesce((select x.early from public.store_pay x where x.store_id = s.id), false))
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','name_en','tagline_en','en','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $function$;

-- التنبيهات: القبول يقول له يحوّل، وإذا نسى يتذكر مرة وحدة بعد ساعتين (بالنهار بس)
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
        perform public.notify('order', new.id::text, t || ' ' || num, case when new.status = 'confirmed' and new.pay_claimed_at is null and public.pay_open(new) then 'افتح الطلب وحوّل المبلغ، وبعدها اضغط «حوّلت»' end, '/track?t=' || new.token, 'order-' || new.id);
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
  if extract(hour from now() at time zone 'Asia/Dubai') between 9 and 21 then
    for o in select * from public.orders x where x.pay_method in ('transfer', 'link') and x.pay_ok_at is null and x.pay_claimed_at is null and x.pay_reminded_at is null
               and x.created_at > now() - interval '30 days' and greatest(x.created_at, x.confirmed_at) < now() - interval '2 hours' and public.pay_open(x) for update skip locked loop
      update public.orders set pay_reminded_at = now() where id = o.id;
      perform public.notify('order', o.id::text, 'باقي تحويل مبلغ الطلب ' || o.number, 'افتح الطلب وحوّل المبلغ، وبعدها اضغط «حوّلت»', '/track?t=' || o.token, 'pay-' || o.id);
    end loop;
  end if;
  if exists (select 1 from public.notify_queue where sent_at is null and created_at < now() - interval '1 minute') then
    perform public.push_kick();
  end if;
end $function$;

delete from public.push_en where ord between 201 and 209 or (ord = 0 and re in ('شيّك حسابك، وإذا وصلك اضغط «وصلني المبلغ»', 'افتح الطلب وحوّل المبلغ، وبعدها اضغط «حوّلت»', 'تأكد من التحويل، وأرفق الإيصال من صفحة الطلب', 'إذا حوّلت فعلاً، كلم المتجر وأرسل له الإيصال'));
insert into public.push_en (ord, re, en) values
  (0, 'شيّك حسابك، وإذا وصلك اضغط «وصلني المبلغ»', 'Check your account, and if it arrived tap “I received it”'),
  (0, 'افتح الطلب وحوّل المبلغ، وبعدها اضغط «حوّلت»', 'Open the order and transfer the amount, then tap “I’ve paid”'),
  (0, 'تأكد من التحويل، وأرفق الإيصال من صفحة الطلب', 'Check your transfer and attach the receipt on the order page'),
  (0, 'إذا حوّلت فعلاً، كلم المتجر وأرسل له الإيصال', 'If you did pay, contact the store and send them the receipt'),
  (201, '^العميل يقول إنه حوّل (.+?)$', 'The customer says they’ve paid for {1}'),
  (202, '^العميل أرفق إيصال التحويل (.+?)$', 'The customer attached a payment receipt for {1}'),
  (203, '^المتجر استلم المبلغ (.+?)$', 'The store received your payment for {1}'),
  (204, '^باقي تحويل مبلغ الطلب (.+?)$', 'Payment is still due for order {1}'),
  (205, '^المتجر ما وصله تحويلك (.+?)$', 'The store hasn’t received your payment for {1}'),
  (206, '^رجّع المبلغ للعميل (.+?)$', 'Refund the customer for {1}'),
  (207, '^(.+?) درهم\. وبعد ما ترجعه سجله من الطلب$', 'AED {1}. Once refunded, record it on the order'),
  (208, '^المتجر رجّع لك المبلغ (.+?)$', 'The store refunded you for {1}'),
  (209, '^(.+?) درهم\. إذا ما وصلك كلم المتجر$', 'AED {1}. If you don’t receive it, contact the store');

-- ---------- 6) التوصيل ----------
-- المناطق اللي توصل لها شركة الحين، بنفس شروط ship_offers. منها يعرف المتجر ليش الزر ما ينفع
create or replace function public.ship_areas(p_store bigint) returns text[] language plpgsql stable security definer set search_path = public, pg_temp as $$
declare em text;
begin
  if not public.can(p_store, 'orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select emirate into em from public.stores where id = p_store;
  return coalesce((select array_agg(distinct k) from public.partners p cross join lateral jsonb_object_keys(p.rates) k
    where p.is_active and p.takes and p.kind in ('delivery', 'courier') and (cardinality(p.emirates) = 0 or em = any(p.emirates)) and exists (select 1 from public.partner_accounts a where a.partner_id = p.id)), '{}');
end $$;
-- للإدارة: وش ناقص كل شركة عشان تطلع للمتاجر
create or replace function public.ship_gaps() returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'emirates', p.emirates, 'areas', (select count(*) from jsonb_object_keys(p.rates)),
      'miss', array_remove(array[case when not p.is_active then 'off' end, case when not exists (select 1 from public.partner_accounts a where a.partner_id = p.id) then 'account' end,
        case when p.rates = '{}'::jsonb then 'rates' end, case when not p.takes then 'takes' end], null)) order by p.name)
    from public.partners p where p.kind in ('delivery', 'courier')), '[]');
end $$;

-- ---------- الصلاحيات ----------
revoke all on function public.pay_sync(uuid), public.trg_pay_order(), public.trg_pay_fin(), public.trg_store_pay_owner(), public.pay_open(public.orders), public.pay_state(public.orders), public.order_priced(public.orders), public.iban_ok(text),
  public.set_store_pay(bigint, text, text, text, boolean), public.pay_remind(uuid), public.pay_confirm(uuid), public.pay_refund(uuid, text), public.pay_ticket(text), public.pay_claim(text, text), public.ship_areas(bigint), public.ship_gaps() from public, anon, authenticated;
grant execute on function public.pay_ticket(text), public.pay_claim(text, text) to anon, authenticated;
grant execute on function public.set_store_pay(bigint, text, text, text, boolean), public.pay_remind(uuid), public.pay_confirm(uuid), public.pay_refund(uuid, text), public.ship_areas(bigint), public.ship_gaps() to authenticated;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','en','en_auto'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) - array['en','en_auto'] from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held','pay_method','pay_early','pay_claimed_at','pay_receipt','pay_ok_at','pay_reminded_at','pay_paid','refund_due','refunded_at'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v64-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v64-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v64 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
