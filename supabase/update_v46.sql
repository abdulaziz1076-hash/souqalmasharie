-- ============================================================
-- سوق المشاريع · تحديث 46
-- إصلاح إصدار الفاتورة اليدوية، طرق الدفع عند المتجر، فحص التنبيهات، والشركاء "قريباً"
-- شغّل update_v45.sql قبله. آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
begin;
do $$ begin
  if to_regclass('public.staff') is null then raise exception 'شغّل update_v45.sql أول، وبعدها هذا الملف'; end if;
end $$;

-- ---------- 1) إصلاح: gen_random_bytes does not exist ----------
alter table public.staff alter column code set default replace(gen_random_uuid()::text, '-', '');
CREATE OR REPLACE FUNCTION public.create_invoice(p_items jsonb, p_channel text, p_pay text, p_paid numeric DEFAULT NULL::numeric, p_method text DEFAULT 'كاش'::text, p_customer text DEFAULT NULL::text, p_phone text DEFAULT NULL::text, p_discount numeric DEFAULT 0, p_fee numeric DEFAULT 0, p_note text DEFAULT NULL::text, p_date date DEFAULT NULL::date, p_due date DEFAULT NULL::date, p_trn text DEFAULT NULL::text, p_address text DEFAULT NULL::text, p_key uuid DEFAULT NULL::uuid, p_force boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare sid bigint := coalesce(public.staff_store('sell'), public.staff_store('finance')); s public.stores; v public.invoices; it jsonb; pr public.products;
        lines jsonb := '[]'; sub numeric := 0; q int; px numeric; nm text; tot numeric; pd numeric; ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
        ch text := left(trim(coalesce(p_channel, '')), 30); d date := coalesce(p_date, public.dubai_today()); cu text := left(nullif(trim(coalesce(p_customer, '')), ''), 60);
        tr text := nullif(regexp_replace(coalesce(p_trn, ''), '[^0-9]', '', 'g'), '');
begin
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  perform pg_advisory_xact_lock(hashtext('inv:' || sid));
  select * into s from public.stores where id = sid;
  if s.status = 'suspended' then raise exception 'store_unavailable'; end if;
  -- نفس الضغطة مرتين ترجع نفس الفاتورة
  if p_key is not null then
    select * into v from public.invoices where store_id = sid and req_key = p_key;
    if found then return jsonb_build_object('id', v.id, 'number', v.number, 'token', v.token, 'total', v.total); end if;
  end if;
  if ch = '' then raise exception 'channel_required'; end if;
  if ch ~ '(من الموقع|سوق المشاريع)' or lower(ch) = 'site' then raise exception 'channel_site'; end if;
  if p_pay not in ('full','part','none') then raise exception 'bad_input'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  if d > public.dubai_today() or d < public.dubai_today() - 3 then raise exception 'inv_date'; end if;
  if d < public.fin_open_from() then raise exception 'period_closed'; end if;
  if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'bad_items'; end if;
  if ph like '00%' then ph := substr(ph, 3); end if;
  if ph like '05%' then ph := '971' || substr(ph, 2); elsif ph like '5%' and length(ph) = 9 then ph := '971' || ph; end if;
  if ph <> '' and (length(ph) < 9 or length(ph) > 15) then raise exception 'bad_whatsapp'; end if;
  if p_pay <> 'full' and (cu is null or ph = '') then raise exception 'inv_customer'; end if;
  if tr is not null and (tr !~ '^100\d{12}$' or cu is null or char_length(trim(coalesce(p_address, ''))) < 5) then raise exception 'inv_trn'; end if;
  perform set_config('souq.sys', 'on', true);
  perform set_config('souq.stock', 'فاتورة يدوية', true);
  for it in select * from jsonb_array_elements(p_items) loop
    q := (it->>'qty')::int; px := round((it->>'price')::numeric, 2); nm := left(trim(coalesce(it->>'name', '')), 80); pr := null;
    if q is null or q < 1 or q > 1000 or px is null or px < 0 or px > 1000000 then raise exception 'bad_items'; end if;
    if nullif(it->>'id', '') is not null then
      select * into pr from public.products where id = (it->>'id')::uuid and store_id = sid for update;
      if not found then raise exception 'product_unavailable'; end if;
      if pr.stock is not null then
        if pr.stock < q then raise exception 'out_of_stock:%', pr.name; end if;
        update public.products set stock = stock - q where id = pr.id;
      end if;
      nm := pr.name;
    end if;
    if char_length(nm) < 2 then raise exception 'inv_item_name'; end if;
    lines := lines || jsonb_strip_nulls(jsonb_build_object('id', pr.id, 'name', nm, 'qty', q, 'price', px, 'opt', left(nullif(trim(coalesce(it->>'opt', '')), ''), 120)));
    sub := sub + px * q;
  end loop;
  if coalesce(p_discount, 0) < 0 or coalesce(p_discount, 0) > sub or coalesce(p_fee, 0) < 0 or coalesce(p_fee, 0) > 100000 then raise exception 'bad_amount'; end if;
  tot := round(sub - coalesce(p_discount, 0) + coalesce(p_fee, 0), 2);
  if tot <= 0 or tot > 1000000 then raise exception 'bad_amount'; end if;
  pd := case p_pay when 'full' then tot when 'part' then round(p_paid, 2) else 0 end;
  if p_pay = 'part' and (pd is null or pd <= 0 or pd >= tot) then raise exception 'inv_part'; end if;
  -- ممكن تكون مكررة: نفس العميل ونفس المبلغ اليوم
  if not p_force and (cu is not null or ph <> '') and exists (select 1 from public.invoices where store_id = sid and source = 'manual' and status = 'issued' and total = tot
       and (issued_at at time zone 'Asia/Dubai')::date = public.dubai_today() and ((ph <> '' and customer_whatsapp = ph) or (ph = '' and customer_name = cu))) then raise exception 'inv_dup'; end if;
  insert into public.invoices (store_id, number, source, channel, token, created_by, customer_name, customer_whatsapp, customer_trn, customer_address, items, subtotal, discount, delivery_fee, total,
                               note, supply_date, due_date, req_key)
  values (sid, public.fin_next(sid, 'invoice'), 'manual', ch, replace(gen_random_uuid()::text, '-', ''), auth.uid(), cu, nullif(ph, ''), tr, case when tr is not null then left(trim(p_address), 200) end,
          lines, sub, coalesce(round(p_discount, 2), 0), coalesce(round(p_fee, 2), 0), tot, left(nullif(trim(coalesce(p_note, '')), ''), 200), d,
          case when pd < tot then greatest(coalesce(p_due, public.dubai_today() + 7), public.dubai_today()) end, p_key)
  returning * into v;
  update public.stock_moves set ref = 'فاتورة ' || v.number where store_id = sid and reason = 'فاتورة يدوية' and ref is null and at = now();
  if pd > 0 then
    insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note, invoice_id, auto)
    values (sid, 'receipt', public.fin_next(sid, 'receipt'), pd, d, cu, 'مبيعات خارج الموقع', p_method, case p_pay when 'part' then 'عربون فاتورة ' else 'تحصيل فاتورة ' end || v.number, v.id, true);
  end if;
  -- مكان بيع جديد ينحفظ لحاله
  if not coalesce(s.inv_prefs->'channels', '[]') ? ch and ch not in ('واتساب','انستقرام','تيك توك','المحل أو البيت','معرض أو سوق') and jsonb_array_length(coalesce(s.inv_prefs->'channels', '[]')) < 15 then
    update public.stores set inv_prefs = jsonb_set(inv_prefs, '{channels}', coalesce(inv_prefs->'channels', '[]') || to_jsonb(ch)) where id = sid;
  end if;
  if tot >= 50000 then perform public.notify('admins', null, 'فاتورة يدوية بمبلغ كبير', s.name || ' · ' || tot || ' درهم', '/admin/finance', 'inv-' || v.id); end if;
  return jsonb_build_object('id', v.id, 'number', v.number, 'token', v.token, 'total', v.total);
end $function$;

-- ---------- 2) طرق الدفع عند المتجر (للتوضيح بس، ما فيه دفع في الموقع) ----------
alter table public.stores add column if not exists pay_methods text[] not null default '{}';
alter table public.stores add column if not exists pay_note text;
alter table public.stores drop constraint if exists stores_pay_chk;
alter table public.stores add constraint stores_pay_chk check (pay_methods <@ array['cod','transfer','link','card'] and char_length(coalesce(pay_note, '')) <= 120
  and regexp_replace(coalesce(pay_note, ''), '[\s-]', '', 'g') !~ '\d{8,}');   -- رقم الحساب ما ينكتب في صفحة عامة
CREATE OR REPLACE FUNCTION public.track_order(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; s public.stores; c public.order_cases; rv public.reviews; loc public.store_locations;
begin
  select * into o from public.orders where token = p_token;
  if not found then raise exception 'order_not_found'; end if;
  select * into s from public.stores where id = o.store_id;
  select * into c from public.order_cases where order_id = o.id;
  select * into rv from public.reviews where order_id = o.id;
  if o.fulfillment = 'pickup' and o.status in ('confirmed','preparing','ready') then
    select * into loc from public.store_locations where store_id = s.id;
  end if;
  return jsonb_build_object(
    'number', o.number, 'status', o.status, 'items', o.items, 'subtotal', o.subtotal, 'fee', o.delivery_fee,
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
  select * into o from public.orders where token = p_token;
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

-- ---------- 3) التنبيهات: نعرف وين وقفت ----------
create table if not exists public.push_log (id bigint generated always as identity primary key, req bigint, at timestamptz not null default now());
alter table public.push_log enable row level security;
revoke all on public.push_log from anon, authenticated;
CREATE OR REPLACE FUNCTION public.push_kick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare rid bigint;
begin
  select net.http_post(
    url := 'https://xyepcwptfihnztgghimx.supabase.co/functions/v1/push',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json',
      'Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh5ZXBjd3B0Zmlobnp0Z2doaW14Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY0ODA2OTcsImV4cCI6MjA5MjA1NjY5N30.SZvZjWpih1JiUlv24xLhNwjTvzo9RNsrTiI9fchWldE')) into rid;
  insert into public.push_log (req) values (rid);
  delete from public.push_log where at < now() - interval '2 days';
exception when others then null;  -- التنبيه ما يوقف أي إجراء لو تعطل
end $function$;
revoke all on function public.push_kick() from public, anon, authenticated;

create or replace function public.push_check() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.push_log; q public.notify_queue; st int; body text; er text;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  select * into q from public.notify_queue where aud = 'user' and ref = auth.uid()::text and tag = 'test' order by id desc limit 1;
  select * into l from public.push_log where at >= q.created_at order by id limit 1;
  begin
    execute 'select status_code, left(content, 400), error_msg from net._http_response where id = $1' into st, body, er using l.req;
  exception when others then er := 'net';
  end;
  return jsonb_build_object('subs', (select count(*) from public.push_subs where user_id = auth.uid()), 'taken', q.sent_at is not null, 'kicked', l.id is not null,
    'status', st, 'body', body, 'error', er);
end $$;
revoke execute on function public.push_check() from public, anon;
grant execute on function public.push_check() to authenticated;

-- ---------- 4) الشركاء: "قريباً" لين ينضاف أول شريك ----------
create or replace function public.partners_open() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$ select exists (select 1 from public.partners where is_active) $$;
grant execute on function public.partners_open() to anon, authenticated;
-- ---------- 5) عروض الصفحة الرئيسية: ترجع حتى لو العرض بدون سعر ----------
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
    -- العرض يطلع حتى لو بدون سعر (هدية أو باقة)، والأولوية للي عليه سعر، ولازم له صورة
    'offer', coalesce(public.browse_products(p_filter => 'offers,front', p_limit => 1)->0,
      (select x from jsonb_array_elements(public.browse_products(p_filter => 'offers', p_limit => 20)) x where x->>'img' is not null limit 1)),
    'today', public.browse_products(p_filter => 'today,front', p_sort => 'top', p_limit => 5));
end $$;
commit;
select 'v46 ok' as "النتيجة", (select count(*) from public.push_subs) as "أجهزة مفعلة للتنبيه";
notify pgrst, 'reload schema';
