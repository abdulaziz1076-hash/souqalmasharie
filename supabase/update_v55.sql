-- ============================================================
-- سوق المشاريع · تحديث 55
-- ملاحظات الجودة على 54: تأكيد فوق الحد اليومي، تصحيح مبلغ السايق بعد الإرجاع، سعر الإرجاع، وسندات الفاتورة الملغاة
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.no_contact(public.stores)') is null then raise exception 'شغّل update_v54.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v55'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v55-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v55-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v55-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v55-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v55-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v55-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;








-- ---------- 1) تأكيد الطلب فوق الحد اليومي ----------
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
  if p_action in ('confirm', 'confirm_over') then
    if o.status <> 'new' then raise exception 'bad_transition'; end if;
    if p_due is null or p_due < now() - interval '1 hour' then raise exception 'due_required'; end if;
    -- فوق الحد اليومي: ما يتأكد إلا إذا المتجر وافق صراحة
    if p_action = 'confirm' and s.day_cap is not null and (select count(*) from public.orders z where z.store_id = s.id and z.id <> o.id and z.created_at > now() - interval '60 days' and z.status not in ('new', 'declined', 'cancelled', 'expired')
      and coalesce(z.delivery_date, (z.created_at at time zone 'Asia/Dubai')::date) = coalesce(o.delivery_date, (o.created_at at time zone 'Asia/Dubai')::date)) >= s.day_cap then raise exception 'over_cap:%', s.day_cap; end if;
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

-- ---------- 2) تصحيح مبلغ السايق ----------
CREATE OR REPLACE FUNCTION public.ship_fix(p_id uuid, p_amount numeric, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare h public.shipments; o public.orders; a numeric := round(p_amount, 2); t text := left(nullif(trim(coalesce(p_reason, '')), ''), 200); who text; co text;
begin
  select * into h from public.shipments where id = p_id for update; if not found or h.partner_id is distinct from coalesce(public.my_partner('money'), public.my_partner('ship')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if h.status <> 'delivered' then raise exception 'bad_transition'; end if; if h.settle_id is not null then raise exception 'ship_settled'; end if;
  if char_length(coalesce(t, '')) < 3 then raise exception 'reason_required'; end if; if a is null or a < 0 then raise exception 'bad_amount'; end if;
  if a is not distinct from h.collected then return; end if;
  if a > public.ship_max(h.order_id, greatest(h.collect, coalesce(h.collected, 0))) + 0.009 then raise exception 'over_collect'; end if;
  -- المبلغ رجع للعميل من قبل: المدفوع ما يصير أقل من اللي رجع
  if a + coalesce((select sum(amount) from public.fin_entries where order_id = h.order_id and kind = 'receipt' and status = 'ok' and method is distinct from 'مع شركة التوصيل'), 0)
     < coalesce((select sum(amount) from public.fin_entries where order_id = h.order_id and kind = 'payment' and category = 'مرتجعات' and status = 'ok'), 0) - 0.009 then raise exception 'refunded_more'; end if;
  select * into o from public.orders where id = h.order_id; select name into co from public.partners where id = h.partner_id;
  who := coalesce((select name from public.staff where scope = 'partner' and partner_id = h.partner_id and user_id = auth.uid() and status = 'active'), co);
  update public.shipments set collected = a, fixes = fixes || jsonb_build_object('from', h.collected, 'to', a, 'why', t, 'by', who, 'at', now()) where id = h.id;
  update public.fin_entries set status = 'void', resolved_at = now(), resolution = left('تصحيح مبلغ السايق: ' || t, 200) where order_id = h.order_id and kind = 'receipt' and method = 'مع شركة التوصيل' and status = 'ok';
  if a > 0 then
    insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
    values (h.store_id, 'receipt', public.fin_next(h.store_id, 'receipt'), a, o.customer_name, 'مبيعات طلب', 'مع شركة التوصيل', 'تحصيل طلب ' || o.number || ' بعد التصحيح', o.id, true);
  end if;
  perform public.notify('store', h.store_id::text, co || ' صححت مبلغ ' || o.number, 'من ' || coalesce(h.collected, 0) || ' إلى ' || a || ' درهم. ' || t, '/dashboard/finance', 'ship-' || h.id);
end $function$;

-- ---------- 3) سعر القطعة المتفق عليه في شاشة الإرجاع ----------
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

-- ---------- 4) الإدارة تلغي فاتورة رجع مبلغها ----------
CREATE OR REPLACE FUNCTION public.resolve_fin_error(p_type text, p_id bigint, p_action text, p_note text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n int; v public.invoices;
begin
  if not public.admin_can('finance') then raise exception 'not_allowed'; end if;
  if p_action not in ('void','keep') then raise exception 'bad_input'; end if;
  if p_type = 'invoice' then
    update public.invoices set status = case when p_action = 'void' then 'void' else 'issued' end, resolved_at = now(), resolution = left(p_note, 300)
    where id = p_id and status = 'error' returning * into v;
    get diagnostics n = row_count;
    if n > 0 and p_action = 'void' and v.order_id is not null then
      update public.fin_entries set status = 'void', resolved_at = now(), resolution = 'انلغى مع الفاتورة ' || v.number
      where order_id = v.order_id and (kind = 'receipt' or (kind = 'payment' and category = 'مرتجعات')) and status in ('ok','error');   -- وسند الإرجاع معه، عشان الصندوق ما ينقص
    end if;
    if n > 0 and p_action = 'void' and v.order_id is null then
      update public.fin_entries set status = 'void', resolved_at = now(), resolution = 'انلغى مع الفاتورة ' || v.number where invoice_id = v.id and (kind = 'receipt' or (kind = 'payment' and category = 'مرتجعات')) and status in ('ok','error');
      perform set_config('souq.sys', 'on', true); perform set_config('souq.stock', 'رجعت من فاتورة ملغية', true); perform set_config('souq.stock_ref', 'فاتورة ' || v.number, true);
      update public.products p set stock = p.stock + x.q from (select (i->>'id')::uuid id, sum((i->>'qty')::int)::int q from jsonb_array_elements(v.items) i where i ? 'id' group by 1) x where p.id = x.id and p.stock is not null;
    end if;
  elsif p_type = 'entry' then
    update public.fin_entries set status = case when p_action = 'void' then 'void' else 'ok' end, resolved_at = now(), resolution = left(p_note, 300)
    where id = p_id and status = 'error';
    get diagnostics n = row_count;
  elsif p_type = 'count' then
    update public.fin_counts set status = 'ok', resolved_at = now(), resolution = left(p_note, 300) where id = p_id and status = 'error';
    get diagnostics n = row_count;
  else raise exception 'bad_input'; end if;
  if n = 0 then raise exception 'cannot_edit'; end if;
end $function$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v55-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v55-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v55 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
