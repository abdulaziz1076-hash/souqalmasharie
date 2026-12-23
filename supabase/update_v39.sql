-- souq-v39 الكامل: يشمل v37 (النظام المالي) + v39 (الفاتورة الضريبية). شغّله مرة وحدة حتى لو شغلت v37 قبل
-- souq-v37 الكامل: النظام المالي (v36) + سد الثغرات (v37) + التوصيل في الحسابات. يصلح يتشغل حتى لو شغلت v36 قبل
-- v36: النظام المالي للتاجر (فواتير، سندات قبض وصرف، مرتجعات، ملخص شهري، ومعاملات فيها خطأ للمحاسب)
-- المحاسب الحين = المشرف (لين يصير عندنا محاسب شريك)

-- عدادات لكل متجر (الفواتير والسندات)
create table if not exists public.fin_counters (
  store_id bigint not null references public.stores(id) on delete cascade,
  kind text not null,
  n int not null default 0,
  primary key (store_id, kind)
);
alter table public.fin_counters enable row level security;
revoke all on public.fin_counters from anon, authenticated;

create or replace function public.fin_next(p_store bigint, p_kind text) returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare v int;
begin
  insert into public.fin_counters (store_id, kind, n) values (p_store, p_kind, 1)
  on conflict (store_id, kind) do update set n = fin_counters.n + 1 returning n into v;
  return v;
end $$;
revoke all on function public.fin_next(bigint, text) from public, anon, authenticated;

-- الفواتير: تطلع لحالها لما يتسلم الطلب، وما تنعدل
create table if not exists public.invoices (
  id bigserial primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  number int not null,
  order_id uuid unique references public.orders(id) on delete set null,
  issued_at timestamptz not null default now(),
  customer_name text, customer_whatsapp text,
  items jsonb not null default '[]',
  subtotal numeric not null default 0, delivery_fee numeric not null default 0, total numeric not null default 0,
  priced boolean not null default true,
  status text not null default 'issued' check (status in ('issued','error','void')),
  error_reason text, error_amount numeric, error_at timestamptz,
  resolved_at timestamptz, resolution text,
  unique (store_id, number)
);

-- السندات: قبض (دخل) وصرف (مصروف)
create table if not exists public.fin_entries (
  id bigserial primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  kind text not null check (kind in ('receipt','payment')),
  number int not null,
  amount numeric not null check (amount > 0),
  entry_date date not null default current_date,
  party text, category text, method text, note text,
  order_id uuid references public.orders(id) on delete set null,
  return_id bigint,
  auto boolean not null default false,
  status text not null default 'ok' check (status in ('ok','error','void')),
  error_reason text, error_at timestamptz, resolved_at timestamptz, resolution text,
  created_at timestamptz not null default now(),
  unique (store_id, kind, number)
);
create index if not exists fin_entries_store on public.fin_entries(store_id, entry_date);

-- المرتجعات
create table if not exists public.returns (
  id bigserial primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  order_id uuid not null references public.orders(id) on delete cascade,
  customer_user uuid references auth.users(id) on delete set null,
  items jsonb not null default '[]',
  amount numeric not null default 0,
  reason text,
  status text not null default 'requested' check (status in ('requested','accepted','rejected','received','refunded','done','escalated','closed')),
  reject_reason text, refund_method text, admin_note text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now(),
  accepted_at timestamptz, received_at timestamptz, refunded_at timestamptz, done_at timestamptz
);
create index if not exists returns_store on public.returns(store_id, status);

-- سياسة الإرجاع (اختيارات بسيطة)
alter table public.stores add column if not exists return_ok boolean not null default false;
alter table public.stores add column if not exists return_days int not null default 3 check (return_days between 1 and 30);
alter table public.stores add column if not exists refund_days int not null default 3 check (refund_days between 1 and 30);
alter table public.stores add column if not exists return_terms text check (char_length(return_terms) <= 200);

-- الصلاحيات: التاجر يقرا بيانات متجره، والمشرف كل شي. الكتابة من الدوال بس
alter table public.invoices enable row level security;
alter table public.fin_entries enable row level security;
alter table public.returns enable row level security;
revoke insert, update, delete on public.invoices, public.fin_entries, public.returns from anon, authenticated;
grant select on public.invoices, public.fin_entries, public.returns to authenticated;
drop policy if exists invoices_read on public.invoices;
create policy invoices_read on public.invoices for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop policy if exists fin_entries_read on public.fin_entries;
create policy fin_entries_read on public.fin_entries for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop policy if exists returns_read on public.returns;
create policy returns_read on public.returns for select to authenticated
  using (public.is_admin() or customer_user = auth.uid() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));

create or replace function public.fin_store_id() returns bigint
language sql stable security definer set search_path = public, pg_temp as $$
  select id from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;
$$;

-- 1) لما يتسلم الطلب: فاتورة + سند قبض تلقائي
create or replace function public.trg_orders_invoice() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_priced boolean; v_total numeric;
begin
  if new.status = 'delivered' and old.status is distinct from 'delivered' and not exists (select 1 from public.invoices where order_id = new.id) then
    v_priced := not exists (select 1 from jsonb_array_elements(new.items) i where i->>'price' is null);
    v_total := coalesce(new.subtotal, 0) + coalesce(new.delivery_fee, 0);
    insert into public.invoices (store_id, number, order_id, customer_name, customer_whatsapp, items, subtotal, delivery_fee, total, priced, status, error_reason, error_amount, error_at)
    values (new.store_id, public.fin_next(new.store_id, 'invoice'), new.id, new.customer_name, new.customer_whatsapp, new.items,
            coalesce(new.subtotal, 0), coalesce(new.delivery_fee, 0), v_total, v_priced,
            case when v_priced and v_total > 0 then 'issued' else 'error' end,
            case when not v_priced then 'فيه أصناف بدون سعر' when v_total <= 0 then 'مجموع الفاتورة صفر' end,
            case when not v_priced or v_total <= 0 then v_total end,
            case when not v_priced or v_total <= 0 then now() end);
    if v_total > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
      values (new.store_id, 'receipt', public.fin_next(new.store_id, 'receipt'), v_total, new.customer_name, 'مبيعات طلب', 'كاش أو تحويل',
              'تحصيل طلب ' || new.number, new.id, true);
    end if;
  end if;
  return null;
end $$;
drop trigger if exists orders_invoice on public.orders;
create trigger orders_invoice after update on public.orders for each row execute function public.trg_orders_invoice();

-- الطلبات اللي تسلمت قبل: نطلع لها فواتير (بدون سندات، عشان ما تتكرر الأرقام بالدخل القديم)
insert into public.invoices (store_id, number, order_id, issued_at, customer_name, customer_whatsapp, items, subtotal, delivery_fee, total, priced)
select o.store_id, public.fin_next(o.store_id, 'invoice'), o.id, coalesce(o.delivered_at, o.updated_at), o.customer_name, o.customer_whatsapp, o.items,
       coalesce(o.subtotal,0), coalesce(o.delivery_fee,0), coalesce(o.subtotal,0) + coalesce(o.delivery_fee,0),
       not exists (select 1 from jsonb_array_elements(o.items) i where i->>'price' is null)
from public.orders o
where o.status = 'delivered' and not exists (select 1 from public.invoices v where v.order_id = o.id)
order by o.delivered_at nulls first;

-- 2) الفاتورة للعميل برابط طلبه
create or replace function public.invoice_by_token(p_token text) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare o public.orders; v public.invoices; s public.stores;
begin
  select * into o from public.orders where token = p_token;
  if not found then raise exception 'order_not_found'; end if;
  select * into v from public.invoices where order_id = o.id;
  if not found then raise exception 'invoice_not_ready'; end if;
  select * into s from public.stores where id = v.store_id;
  return jsonb_build_object('number', v.number, 'issued_at', v.issued_at, 'items', v.items, 'subtotal', v.subtotal, 'fee', v.delivery_fee,
    'total', v.total, 'status', v.status, 'order_number', o.number, 'customer_name', v.customer_name, 'fulfillment', o.fulfillment,
    'store', jsonb_build_object('name', s.name, 'logo_url', s.logo_url, 'emirate', s.emirate, 'whatsapp', s.whatsapp, 'license_status', s.license_status),
    'returns', (select coalesce(jsonb_agg(jsonb_build_object('amount', r.amount, 'status', r.status, 'at', r.refunded_at)), '[]') from public.returns r where r.order_id = o.id and r.status in ('refunded','done')));
end $$;
grant execute on function public.invoice_by_token(text) to anon, authenticated;

-- 3) السندات اليدوية
create or replace function public.add_voucher(p_kind text, p_amount numeric, p_date date, p_party text, p_category text, p_method text, p_note text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.fin_store_id(); v bigint;
begin
  if sid is null then raise exception 'not_allowed'; end if;
  if p_kind not in ('receipt','payment') then raise exception 'bad_input'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000 then raise exception 'bad_amount'; end if;
  if p_date is null or p_date > current_date + 1 or p_date < current_date - 366 then raise exception 'bad_date'; end if;
  insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note)
  values (sid, p_kind, public.fin_next(sid, p_kind), round(p_amount, 2), p_date, left(nullif(trim(p_party),''),80),
          left(coalesce(nullif(trim(p_category),''), 'أخرى'),40), left(nullif(trim(p_method),''),30), left(nullif(trim(p_note),''),200))
  returning id into v;
  return v;
end $$;
grant execute on function public.add_voucher(text, numeric, date, text, text, text, text) to authenticated;

-- 4) "فيه خطأ": المعاملة تنقفل عند التاجر وتروح للمحاسب
create or replace function public.flag_fin_error(p_type text, p_id bigint, p_reason text, p_amount numeric default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.fin_store_id(); n int;
begin
  if sid is null then raise exception 'not_allowed'; end if;
  if char_length(trim(coalesce(p_reason,''))) < 3 then raise exception 'reason_required'; end if;
  if p_type = 'invoice' then
    update public.invoices set status = 'error', error_reason = left(trim(p_reason),200), error_amount = coalesce(p_amount, total), error_at = now()
    where id = p_id and store_id = sid and status = 'issued';
  elsif p_type = 'entry' then
    update public.fin_entries set status = 'error', error_reason = left(trim(p_reason),200), error_at = now()
    where id = p_id and store_id = sid and status = 'ok';
  else raise exception 'bad_input'; end if;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'cannot_edit'; end if;
  perform public.notify('admins', null, 'معاملة مالية فيها خطأ', (select name from public.stores where id = sid) || ' · ' || left(p_reason, 80), '/admin/finance', 'fin-' || sid);
end $$;
grant execute on function public.flag_fin_error(text, bigint, text, numeric) to authenticated;

-- 5) المحاسب (المشرف الحين): يحل المعاملة
create or replace function public.resolve_fin_error(p_type text, p_id bigint, p_action text, p_note text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare n int;
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  if p_action not in ('void','keep') then raise exception 'bad_input'; end if;
  if p_type = 'invoice' then
    update public.invoices set status = case when p_action = 'void' then 'void' else 'issued' end, resolved_at = now(), resolution = left(p_note, 300)
    where id = p_id and status = 'error';
  elsif p_type = 'entry' then
    update public.fin_entries set status = case when p_action = 'void' then 'void' else 'ok' end, resolved_at = now(), resolution = left(p_note, 300)
    where id = p_id and status = 'error';
  else raise exception 'bad_input'; end if;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'cannot_edit'; end if;
end $$;
grant execute on function public.resolve_fin_error(text, bigint, text, text) to authenticated;

-- المحاسب يصحح: سند جديد باسم المتجر (مثلاً المبلغ الصحيح)
create or replace function public.admin_add_voucher(p_store bigint, p_kind text, p_amount numeric, p_party text, p_category text, p_note text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare v bigint;
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  if p_kind not in ('receipt','payment') or p_amount is null or p_amount <= 0 then raise exception 'bad_input'; end if;
  insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note)
  values (p_store, p_kind, public.fin_next(p_store, p_kind), round(p_amount,2), left(p_party,80), left(coalesce(p_category,'تصحيح محاسب'),40), 'تصحيح', left('من المحاسب: ' || coalesce(p_note,''), 200))
  returning id into v;
  return v;
end $$;
grant execute on function public.admin_add_voucher(bigint, text, numeric, text, text, text) to authenticated;

-- 6) المرتجعات
create or replace function public.request_return(p_token text, p_qty int[], p_reason text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; s public.stores; it jsonb; i int := 0; q int; v_items jsonb := '[]'; v_amt numeric := 0; r bigint;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  select * into o from public.orders where token = p_token for update;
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
end $$;
grant execute on function public.request_return(text, int[], text) to authenticated;

create or replace function public.return_action(p_id bigint, p_action text, p_note text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.returns; o public.orders; mine boolean; cust boolean;
begin
  select * into r from public.returns where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  select * into o from public.orders where id = r.order_id;
  mine := exists (select 1 from public.stores where id = r.store_id and owner_id = auth.uid());
  cust := r.customer_user = auth.uid();
  if p_action = 'accept' and mine and r.status = 'requested' then
    update public.returns set status = 'accepted', accepted_at = now(), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'التاجر قبل الإرجاع', 'رجّع المنتج للتاجر، وبعدها يرجّع لك المبلغ', '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'reject' and mine and r.status = 'requested' then
    if char_length(trim(coalesce(p_note,''))) < 3 then raise exception 'reason_required'; end if;
    update public.returns set status = 'rejected', reject_reason = left(trim(p_note),200), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'التاجر رفض الإرجاع', left(p_note, 100), '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'received' and mine and r.status = 'accepted' then
    update public.returns set status = 'received', received_at = now(), updated_at = now() where id = r.id;
  elsif p_action = 'refunded' and mine and r.status in ('accepted','received') then
    update public.returns set status = 'refunded', refunded_at = now(), refund_method = left(coalesce(nullif(trim(p_note),''),'كاش أو تحويل'),30), updated_at = now() where id = r.id;
    if r.amount > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, return_id, auto)
      values (r.store_id, 'payment', public.fin_next(r.store_id, 'payment'), r.amount, o.customer_name, 'مرتجعات',
              left(coalesce(nullif(trim(p_note),''),'كاش أو تحويل'),30), 'استرجاع مبلغ طلب ' || o.number, o.id, r.id, true);
    end if;
    perform public.notify('order', o.id::text, 'التاجر رجّع لك المبلغ', 'أكد إنه وصلك من صفحة الطلب', '/track?t=' || o.token, 'ret-' || r.id);
  elsif p_action = 'confirm' and cust and r.status = 'refunded' then
    update public.returns set status = 'done', done_at = now(), updated_at = now() where id = r.id;
  elsif p_action = 'escalate' and cust and (r.status = 'rejected' or (r.status in ('accepted','received') and r.accepted_at < now() - make_interval(days => (select refund_days from public.stores where id = r.store_id)))) then
    update public.returns set status = 'escalated', admin_note = left(p_note, 300), updated_at = now() where id = r.id;
    perform public.notify('admins', null, 'مرتجع تصعّد للإدارة', o.number || ' · ' || coalesce(left(p_note, 80), ''), '/admin/finance', 'ret-' || r.id);
  elsif p_action = 'close' and public.is_admin() and r.status = 'escalated' then
    update public.returns set status = 'closed', admin_note = left(p_note, 300), updated_at = now() where id = r.id;
    perform public.notify('order', o.id::text, 'الإدارة ردت على المرتجع', left(p_note, 100), '/track?t=' || o.token, 'ret-' || r.id);
  else
    raise exception 'cannot_edit';
  end if;
end $$;
grant execute on function public.return_action(bigint, text, text) to authenticated;

-- صفحة الطلب: حالة الإرجاع وسياسته
do $$
declare d text := pg_get_functiondef('public.track_order(text)'::regprocedure);
begin
  if position('''return''' in d) = 0 then
    d := replace(d, '''can_cancel'', o.status = ''new'',',
      '''return'', (select jsonb_build_object(''id'', r.id, ''status'', r.status, ''amount'', r.amount, ''items'', r.items, ''reason'', r.reason, ''reject_reason'', r.reject_reason, ''refunded_at'', r.refunded_at, ''accepted_at'', r.accepted_at) from public.returns r where r.order_id = o.id order by r.id desc limit 1),
       ''return_policy'', jsonb_build_object(''ok'', s.return_ok, ''days'', s.return_days, ''refund_days'', s.refund_days, ''terms'', s.return_terms),
       ''can_return'', s.return_ok and o.status = ''delivered'' and o.delivered_at > now() - make_interval(days => s.return_days) and not exists (select 1 from public.returns r2 where r2.order_id = o.id and r2.status not in (''rejected'',''closed'')),
       ''has_invoice'', exists (select 1 from public.invoices v where v.order_id = o.id),
       ''can_cancel'', o.status = ''new'',');
    if position('''can_return''' in d) = 0 then raise exception 'v36: track_order patch failed'; end if;
    execute d;
  end if;
end $$;

-- تذكير: التاجر تأخر يرجّع المبلغ
create or replace function public.returns_tick() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', r.store_id::text, 'متأخر في إرجاع مبلغ', 'فيه مرتجع مقبول وما رجّعت المبلغ للحين', '/dashboard/finance', 'ret-' || r.id
  from public.returns r join public.stores s on s.id = r.store_id
  where r.status in ('accepted','received') and r.accepted_at::date = current_date - s.refund_days;
end $$;
do $$ begin
  perform cron.unschedule(jobid) from cron.job where jobname = 'souq-returns-tick';
  perform cron.schedule('souq-returns-tick', '13 6 * * *', 'select public.returns_tick()');
end $$;

select 'v36 ok' as result,
  (select count(*) from public.invoices) as invoices,
  (select count(*) from pg_proc where proname in ('add_voucher','flag_fin_error','resolve_fin_error','request_return','return_action','invoice_by_token')) as functions;

-- v37: سد ثغرات النظام المالي
-- 1) الدفع عند التسليم (كامل / جزء / بعدين) والذمم  2) العربون ينربط بالطلب  3) إلغاء الفاتورة يلغي قبضها
-- 4) قفل الأشهر  5) السجلات المالية ما تنمسح  6) مطابقة الصندوق

-- 5) السجلات تبقى حتى لو انحذف المتجر أو الطلب: نحفظ الاسم، والربط يصير فاضي بدل المسح
alter table public.invoices add column if not exists store_name text;
alter table public.fin_entries add column if not exists store_name text;
alter table public.returns add column if not exists store_name text;
update public.invoices v set store_name = s.name from public.stores s where s.id = v.store_id and v.store_name is null;
update public.fin_entries v set store_name = s.name from public.stores s where s.id = v.store_id and v.store_name is null;
update public.returns v set store_name = s.name from public.stores s where s.id = v.store_id and v.store_name is null;
do $$
declare r record;
begin
  for r in select conrelid::regclass t, conname from pg_constraint
           where contype = 'f' and conrelid::regclass::text in ('invoices','fin_entries','returns')
             and confrelid::regclass::text in ('stores','orders') loop
    execute format('alter table %s drop constraint %I', r.t, r.conname);
  end loop;
end $$;
alter table public.invoices alter column store_id drop not null;
alter table public.fin_entries alter column store_id drop not null;
alter table public.returns alter column store_id drop not null, alter column order_id drop not null;
alter table public.invoices add constraint invoices_store_fk foreign key (store_id) references public.stores(id) on delete set null;
alter table public.invoices add constraint invoices_order_fk foreign key (order_id) references public.orders(id) on delete set null;
alter table public.fin_entries add constraint fin_entries_store_fk foreign key (store_id) references public.stores(id) on delete set null;
alter table public.fin_entries add constraint fin_entries_order_fk foreign key (order_id) references public.orders(id) on delete set null;
alter table public.returns add constraint returns_store_fk foreign key (store_id) references public.stores(id) on delete set null;
alter table public.returns add constraint returns_order_fk foreign key (order_id) references public.orders(id) on delete set null;

create or replace function public.trg_fin_store_name() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.store_name is null and new.store_id is not null then select name into new.store_name from public.stores where id = new.store_id; end if;
  return new;
end $$;
drop trigger if exists fin_store_name on public.invoices;
create trigger fin_store_name before insert on public.invoices for each row execute function public.trg_fin_store_name();
drop trigger if exists fin_store_name on public.fin_entries;
create trigger fin_store_name before insert on public.fin_entries for each row execute function public.trg_fin_store_name();
drop trigger if exists fin_store_name on public.returns;
create trigger fin_store_name before insert on public.returns for each row execute function public.trg_fin_store_name();

-- 1) كم دفع العميل: مجموع سندات القبض السليمة المربوطة بالطلب (عربون + عند التسليم + دفعات بعدين)
create or replace function public.order_paid(p_order uuid) returns numeric
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(sum(amount), 0) from public.fin_entries where order_id = p_order and kind = 'receipt' and status = 'ok';
$$;
grant execute on function public.order_paid(uuid) to authenticated;

-- الفاتورة والقبض عند التسليم: القبض = المبلغ اللي قال التاجر إنه استلمه الحين (والعربون محسوب من قبل)
create or replace function public.trg_orders_invoice() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v_priced boolean; v_total numeric; v_paid numeric; v_prev numeric; v_method text;
begin
  if new.status = 'delivered' and old.status is distinct from 'delivered' and not exists (select 1 from public.invoices where order_id = new.id) then
    v_priced := not exists (select 1 from jsonb_array_elements(new.items) i where i->>'price' is null);
    v_total := coalesce(new.subtotal, 0) + coalesce(new.delivery_fee, 0);
    v_prev := public.order_paid(new.id);
    v_paid := nullif(current_setting('souq.paid', true), '')::numeric;
    if v_paid is null then v_paid := greatest(v_total - v_prev, 0); end if;   -- مسار قديم: نعتبره دفع الباقي
    v_method := coalesce(nullif(current_setting('souq.method', true), ''), 'كاش');
    insert into public.invoices (store_id, number, order_id, customer_name, customer_whatsapp, items, subtotal, delivery_fee, total, priced, status, error_reason, error_amount, error_at)
    values (new.store_id, public.fin_next(new.store_id, 'invoice'), new.id, new.customer_name, new.customer_whatsapp, new.items,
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
end $$;

-- التسليم من لوحة التاجر: يسأله كم استلم وبأي طريقة
create or replace function public.deliver_order(p_order uuid, p_paid numeric, p_method text)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_paid is null or p_paid < 0 or p_paid > 1000000 then raise exception 'bad_amount'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  perform set_config('souq.paid', round(p_paid, 2)::text, true);
  perform set_config('souq.method', p_method, true);
  return to_jsonb(public.order_action(p_order, 'delivered', null, null, null));
end $$;
grant execute on function public.deliver_order(uuid, numeric, text) to authenticated;

-- الفلوس اللي عند العملاء (ذمم): فواتير ما انقبضت كامل
create or replace function public.store_receivables() returns table (invoice_id bigint, number int, order_id uuid, order_number text, customer_name text, customer_whatsapp text, total numeric, paid numeric, due numeric, issued_at timestamptz)
language sql stable security definer set search_path = public, pg_temp as $$
  select v.id, v.number, v.order_id, o.number, v.customer_name, v.customer_whatsapp, v.total, public.order_paid(v.order_id),
         v.total - public.order_paid(v.order_id), v.issued_at
  from public.invoices v left join public.orders o on o.id = v.order_id
  where v.store_id = (select id from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1)
    and v.status = 'issued' and v.total - public.order_paid(v.order_id) > 0.009
  order by v.issued_at;
$$;
grant execute on function public.store_receivables() to authenticated;

-- 4) قفل الأشهر: الشهر ينقفل بعد 7 أيام من نهايته
create or replace function public.fin_open_from() returns date
language sql stable as $$ select date_trunc('month', current_date - 7)::date; $$;
grant execute on function public.fin_open_from() to anon, authenticated;

-- 2) السندات اليدوية: العربون والدفعات تنربط بالطلب، والتاريخ ما يكون في شهر مقفل
drop function if exists public.add_voucher(text, numeric, date, text, text, text, text);
create or replace function public.add_voucher(p_kind text, p_amount numeric, p_date date, p_party text, p_category text, p_method text, p_note text, p_order_number text default null)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.fin_store_id(); v bigint; o public.orders;
begin
  if sid is null then raise exception 'not_allowed'; end if;
  if p_kind not in ('receipt','payment') then raise exception 'bad_input'; end if;
  if p_amount is null or p_amount <= 0 or p_amount > 1000000 then raise exception 'bad_amount'; end if;
  if p_date is null or p_date > current_date + 1 then raise exception 'bad_date'; end if;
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
end $$;
grant execute on function public.add_voucher(text, numeric, date, text, text, text, text, text) to authenticated;

-- 6) مطابقة الصندوق: التاجر يعد الكاش وفلوس الحساب، والنظام يقارن بالحسبة
create table if not exists public.fin_counts (
  id bigserial primary key,
  store_id bigint references public.stores(id) on delete set null,
  store_name text,
  counted_at timestamptz not null default now(),
  cash numeric not null, bank numeric not null,
  expected_cash numeric, expected_bank numeric,
  opening boolean not null default false,
  status text not null default 'ok' check (status in ('ok','error')),
  error_reason text, resolved_at timestamptz, resolution text
);
alter table public.fin_counts enable row level security;
revoke insert, update, delete on public.fin_counts from anon, authenticated;
grant select on public.fin_counts to authenticated;
drop policy if exists fin_counts_read on public.fin_counts;
create policy fin_counts_read on public.fin_counts for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop trigger if exists fin_store_name on public.fin_counts;
create trigger fin_store_name before insert on public.fin_counts for each row execute function public.trg_fin_store_name();

create or replace function public.submit_count(p_cash numeric, p_bank numeric) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.fin_store_id(); last public.fin_counts; ec numeric; eb numeric; dc numeric; db numeric; bad boolean; c public.fin_counts;
begin
  if sid is null then raise exception 'not_allowed'; end if;
  if p_cash is null or p_bank is null or p_cash < 0 or p_bank < 0 then raise exception 'bad_amount'; end if;
  select * into last from public.fin_counts where store_id = sid order by counted_at desc limit 1;
  if last.id is null then
    insert into public.fin_counts (store_id, cash, bank, opening) values (sid, round(p_cash,2), round(p_bank,2), true) returning * into c;
    return jsonb_build_object('opening', true);
  end if;
  -- الحسبة: آخر عد + اللي دخل − اللي طلع من بعده (الكاش لحاله، وغيره حساب بنكي)
  select last.cash + coalesce(sum(case when method = 'كاش' then (case when kind = 'receipt' then amount else -amount end) end), 0),
         last.bank + coalesce(sum(case when coalesce(method,'') <> 'كاش' then (case when kind = 'receipt' then amount else -amount end) end), 0)
    into ec, eb
  from public.fin_entries where store_id = sid and status = 'ok' and created_at > last.counted_at;
  dc := round(p_cash - ec, 2); db := round(p_bank - eb, 2);
  bad := abs(dc) > 1 or abs(db) > 1;
  insert into public.fin_counts (store_id, cash, bank, expected_cash, expected_bank, status, error_reason)
  values (sid, round(p_cash,2), round(p_bank,2), ec, eb, case when bad then 'error' else 'ok' end,
          case when bad then concat_ws(' · ', case when abs(dc) > 1 then 'فرق الكاش ' || dc end, case when abs(db) > 1 then 'فرق الحساب ' || db end) end)
  returning * into c;
  if bad then
    perform public.notify('admins', null, 'فرق في صندوق متجر', (select name from public.stores where id = sid) || ' · ' || c.error_reason, '/admin/finance', 'count-' || sid);
  end if;
  return jsonb_build_object('opening', false, 'expected_cash', ec, 'expected_bank', eb, 'diff_cash', dc, 'diff_bank', db, 'ok', not bad);
end $$;
grant execute on function public.submit_count(numeric, numeric) to authenticated;

-- 3) المحاسب: إلغاء الفاتورة يلغي قبضها التلقائي، وفيه حل لفروقات الصندوق
create or replace function public.resolve_fin_error(p_type text, p_id bigint, p_action text, p_note text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare n int; v public.invoices;
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  if p_action not in ('void','keep') then raise exception 'bad_input'; end if;
  if p_type = 'invoice' then
    update public.invoices set status = case when p_action = 'void' then 'void' else 'issued' end, resolved_at = now(), resolution = left(p_note, 300)
    where id = p_id and status = 'error' returning * into v;
    get diagnostics n = row_count;
    if n > 0 and p_action = 'void' and v.order_id is not null then
      update public.fin_entries set status = 'void', resolved_at = now(), resolution = 'انلغى مع الفاتورة ' || v.number
      where order_id = v.order_id and kind = 'receipt' and status in ('ok','error');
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
end $$;

-- المرتجع: طريقة إرجاع المبلغ لازم تكون وحدة من الطرق المعروفة (عشان المطابقة)
do $$
declare d text := pg_get_functiondef('public.return_action(bigint,text,text)'::regprocedure);
begin
  d := replace(d, 'left(coalesce(nullif(trim(p_note),''''),''كاش أو تحويل''),30)', 'case when p_note in (''كاش'',''تحويل بنكي'',''بطاقة'') then p_note else ''كاش'' end');
  execute d;
end $$;
update public.fin_entries set method = 'كاش' where method = 'كاش أو تحويل';

-- الفاتورة للعميل: كم دفع
do $$
declare d text := pg_get_functiondef('public.invoice_by_token(text)'::regprocedure);
begin
  if position('''paid''' in d) = 0 then
    d := replace(d, '''total'', v.total,', '''total'', v.total, ''paid'', public.order_paid(o.id),');
    if position('''paid''' in d) = 0 then raise exception 'v37: invoice_by_token patch failed'; end if;
    execute d;
  end if;
end $$;

select 'v37 part ok' as step,
  (select count(*) from pg_proc where proname in ('deliver_order','store_receivables','submit_count','order_paid','fin_open_from')) as functions,
  (select count(*) from pg_constraint where conname like '%_fk' and conrelid::regclass::text in ('invoices','fin_entries','returns')) as fks;

-- v38: التوصيل في الحسابات: إذا وصّل غير التاجر، ينسجل سند صرف للمندوب أو شركة التوصيل
drop function if exists public.deliver_order(uuid, numeric, text);
create or replace function public.deliver_order(p_order uuid, p_paid numeric, p_method text,
  p_courier_amount numeric default null, p_courier_name text default null, p_courier_method text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare r jsonb; o public.orders;
begin
  if p_paid is null or p_paid < 0 or p_paid > 1000000 then raise exception 'bad_amount'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  if p_courier_amount is not null and (p_courier_amount < 0 or p_courier_amount > 100000) then raise exception 'bad_amount'; end if;
  perform set_config('souq.paid', round(p_paid, 2)::text, true);
  perform set_config('souq.method', p_method, true);
  r := to_jsonb(public.order_action(p_order, 'delivered', null, null, null));
  if coalesce(p_courier_amount, 0) > 0 then
    select * into o from public.orders where id = p_order;
    insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, auto)
    values (o.store_id, 'payment', public.fin_next(o.store_id, 'payment'), round(p_courier_amount, 2),
            left(coalesce(nullif(trim(p_courier_name), ''), 'المندوب'), 80), 'توصيل',
            case when p_courier_method in ('كاش','تحويل بنكي','بطاقة','أخرى') then p_courier_method else 'كاش' end,
            'توصيل طلب ' || o.number, o.id, true);
  end if;
  return r;
end $$;
grant execute on function public.deliver_order(uuid, numeric, text, numeric, text, text) to authenticated;

select 'v37 ok' as result, (select count(*) from pg_proc where proname in ('deliver_order','store_receivables','submit_count','order_paid','fin_open_from','add_voucher','flag_fin_error','resolve_fin_error','request_return','return_action','invoice_by_token')) as functions;

-- souq-v39: الفاتورة الضريبية المبسطة (النسخة الإماراتية)
-- التاجر غير المسجل في الضريبة: فاتورة غير ضريبية مثل قبل
-- التاجر المسجل: يدخل رقمه الضريبي، الإدارة تراجعه مع الرخصة، وبعدها فواتيره تطلع "فاتورة ضريبية مبسطة" 5% من السعر الشامل
-- المرتجع أو إلغاء فاتورة ضريبية يطلع "إشعار دائن ضريبي" (الفاتورة الضريبية ما تنحذف)
-- البيع للشركات (فوترة إلكترونية عن طريق مزود معتمد) خارج المنصة، والحقول einv_* جاهزة لربط مزود مستقبلاً
-- يصلح يتشغل أكثر من مرة

-- 1) بيانات التاجر الضريبية
alter table public.stores add column if not exists vat_trn text;
alter table public.stores add column if not exists vat_name text;
alter table public.stores add column if not exists vat_address text;
alter table public.stores add column if not exists vat_status text not null default 'none';
alter table public.stores add column if not exists vat_note text;
alter table public.stores add column if not exists vat_since timestamptz;
alter table public.stores add column if not exists vat_requested_at timestamptz;
do $$ begin
  alter table public.stores add constraint stores_vat_status_chk check (vat_status in ('none','pending','ok','rejected'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.stores add constraint stores_vat_trn_chk check (vat_trn is null or vat_trn ~ '^100[0-9]{12}$');
exception when duplicate_object then null; end $$;

-- التاجر ما يعدل بياناته الضريبية مباشرة (من الدوال بس)
do $$
declare d text := pg_get_functiondef('public.stores_guard()'::regprocedure);
begin
  if position('vat_status' in d) = 0 then
    d := replace(d, 'or new.approved_at is distinct from old.approved_at',
      'or new.approved_at is distinct from old.approved_at
     or new.vat_trn is distinct from old.vat_trn
     or new.vat_name is distinct from old.vat_name
     or new.vat_address is distinct from old.vat_address
     or new.vat_status is distinct from old.vat_status
     or new.vat_note is distinct from old.vat_note
     or new.vat_since is distinct from old.vat_since
     or new.vat_requested_at is distinct from old.vat_requested_at');
    if position('vat_status' in d) = 0 then raise exception 'v39: stores_guard patch failed'; end if;
    execute d;
  end if;
end $$;

-- التاجر يطلب تفعيل الفاتورة الضريبية (أو يوقفها بإرسال رقم فاضي)
create or replace function public.request_vat(p_trn text, p_name text default null, p_address text default null)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; t text := regexp_replace(coalesce(p_trn, ''), '[^0-9]', '', 'g');
begin
  select * into s from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;
  if not found then raise exception 'not_allowed'; end if;
  perform set_config('souq.sys', 'on', true);
  if t = '' then
    update public.stores set vat_status = 'none', vat_note = null, vat_since = null where id = s.id;
    return 'none';
  end if;
  if t !~ '^100[0-9]{12}$' then raise exception 'bad_trn'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 3 or char_length(trim(coalesce(p_address, ''))) < 5 then raise exception 'bad_input'; end if;
  update public.stores set vat_trn = t, vat_name = left(trim(p_name), 120), vat_address = left(trim(p_address), 200),
    vat_status = 'pending', vat_note = null, vat_since = null, vat_requested_at = now() where id = s.id;
  perform public.notify('admins', null, 'رقم ضريبي يحتاج مراجعة', s.name, '/admin/finance', 'vat-' || s.id);
  return 'pending';
end $$;
grant execute on function public.request_vat(text, text, text) to authenticated;

-- المحاسب (المشرف) يراجع الرقم مع الرخصة
create or replace function public.review_vat(p_store bigint, p_ok boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores;
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  select * into s from public.stores where id = p_store for update;
  if not found or s.vat_status <> 'pending' then raise exception 'cannot_edit'; end if;
  if p_ok and coalesce(s.license_status, '') <> 'approved' then raise exception 'license_required'; end if;
  if not p_ok and char_length(trim(coalesce(p_note, ''))) < 3 then raise exception 'reason_required'; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set vat_status = case when p_ok then 'ok' else 'rejected' end,
    vat_note = left(nullif(trim(p_note), ''), 200), vat_since = case when p_ok then now() end where id = s.id;
  perform public.notify('store', s.id::text,
    case when p_ok then 'انعتمد رقمك الضريبي' else 'رقمك الضريبي يحتاج تعديل' end,
    case when p_ok then 'فواتيرك من الحين تطلع فاتورة ضريبية مبسطة' else left(p_note, 100) end, '/dashboard/finance', 'vat-' || s.id);
end $$;
grant execute on function public.review_vat(bigint, boolean, text) to authenticated;

-- 2) الفاتورة: حقول الضريبة (لقطة وقت الإصدار، ما تتغير)
alter table public.invoices add column if not exists tax_mode text not null default 'none';
alter table public.invoices add column if not exists trn text;
alter table public.invoices add column if not exists seller_name text;
alter table public.invoices add column if not exists seller_address text;
alter table public.invoices add column if not exists vat_rate numeric not null default 0;
alter table public.invoices add column if not exists vat_amount numeric not null default 0;
-- جاهزة لربط مزود فوترة معتمد مستقبلاً (ما تنستخدم الحين)
alter table public.invoices add column if not exists einv_status text;
alter table public.invoices add column if not exists einv_ref text;
do $$ begin
  alter table public.invoices add constraint invoices_tax_mode_chk check (tax_mode in ('none','simplified'));
exception when duplicate_object then null; end $$;

create or replace function public.trg_invoice_tax() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores;
begin
  select * into s from public.stores where id = new.store_id;
  if found and s.vat_status = 'ok' and s.vat_trn is not null then
    new.tax_mode := 'simplified';
    new.trn := s.vat_trn;
    new.seller_name := coalesce(s.vat_name, s.name);
    new.seller_address := s.vat_address;
    new.vat_rate := 5;
    new.vat_amount := round(coalesce(new.total, 0) * 5 / 105, 2);   -- الأسعار شاملة الضريبة
  else
    new.tax_mode := 'none'; new.trn := null; new.vat_rate := 0; new.vat_amount := 0;
  end if;
  return new;
end $$;
drop trigger if exists invoice_tax on public.invoices;
create trigger invoice_tax before insert on public.invoices for each row execute function public.trg_invoice_tax();

-- 3) الإشعار الدائن الضريبي
create table if not exists public.credit_notes (
  id bigserial primary key,
  store_id bigint references public.stores(id) on delete set null,
  store_name text,
  number int not null,
  invoice_id bigint references public.invoices(id) on delete set null,
  invoice_number int,
  order_id uuid references public.orders(id) on delete set null,
  return_id bigint references public.returns(id) on delete set null,
  issued_at timestamptz not null default now(),
  amount numeric not null check (amount > 0),
  vat_amount numeric not null default 0,
  reason text,
  einv_status text, einv_ref text,
  unique (store_id, number)
);
create unique index if not exists credit_notes_return on public.credit_notes(return_id) where return_id is not null;
create unique index if not exists credit_notes_void on public.credit_notes(invoice_id) where return_id is null;
alter table public.credit_notes enable row level security;
revoke insert, update, delete on public.credit_notes from anon, authenticated;
grant select on public.credit_notes to authenticated;
drop policy if exists credit_notes_read on public.credit_notes;
create policy credit_notes_read on public.credit_notes for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));

-- مرتجع انرد مبلغه على فاتورة ضريبية: إشعار دائن بالمبلغ
create or replace function public.trg_returns_credit() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare v public.invoices;
begin
  if new.status = 'refunded' and old.status is distinct from 'refunded' and new.amount > 0 then
    select * into v from public.invoices where order_id = new.order_id;
    if found and v.tax_mode = 'simplified' and v.status = 'issued' then
      insert into public.credit_notes (store_id, store_name, number, invoice_id, invoice_number, order_id, return_id, amount, vat_amount, reason)
      values (v.store_id, v.store_name, public.fin_next(v.store_id, 'credit'), v.id, v.number, v.order_id, new.id,
              least(new.amount, v.total), round(least(new.amount, v.total) * v.vat_rate / (100 + v.vat_rate), 2), 'مرتجع: ' || left(coalesce(new.reason, ''), 150))
      on conflict do nothing;
    end if;
  end if;
  return null;
end $$;
drop trigger if exists returns_credit on public.returns;
create trigger returns_credit after update on public.returns for each row execute function public.trg_returns_credit();

-- فاتورة ضريبية ألغاها المحاسب: إشعار دائن بكامل المبلغ (الفاتورة تبقى ظاهرة ومربوطة)
create or replace function public.trg_invoice_void_credit() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare done numeric;
begin
  if new.status = 'void' and old.status is distinct from 'void' and new.tax_mode = 'simplified' then
    select coalesce(sum(amount), 0) into done from public.credit_notes where invoice_id = new.id;
    if new.total - done > 0.009 then
      insert into public.credit_notes (store_id, store_name, number, invoice_id, invoice_number, order_id, amount, vat_amount, reason)
      values (new.store_id, new.store_name, public.fin_next(new.store_id, 'credit'), new.id, new.number, new.order_id,
              new.total - done, round((new.total - done) * new.vat_rate / (100 + new.vat_rate), 2),
              'إلغاء الفاتورة: ' || left(coalesce(new.resolution, ''), 150))
      on conflict do nothing;
    end if;
  end if;
  return null;
end $$;
drop trigger if exists invoice_void_credit on public.invoices;
create trigger invoice_void_credit after update on public.invoices for each row execute function public.trg_invoice_void_credit();

-- 4) الفاتورة للعميل: حقول الضريبة والإشعارات الدائنة
create or replace function public.invoice_by_token(p_token text) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare o public.orders; v public.invoices; s public.stores;
begin
  select * into o from public.orders where token = p_token;
  if not found then raise exception 'order_not_found'; end if;
  select * into v from public.invoices where order_id = o.id;
  if not found then raise exception 'invoice_not_ready'; end if;
  select * into s from public.stores where id = v.store_id;
  return jsonb_build_object('number', v.number, 'issued_at', v.issued_at, 'items', v.items, 'subtotal', v.subtotal, 'fee', v.delivery_fee,
    'total', v.total, 'paid', public.order_paid(o.id), 'status', v.status, 'order_number', o.number, 'customer_name', v.customer_name, 'fulfillment', o.fulfillment,
    'tax_mode', v.tax_mode, 'trn', v.trn, 'seller_name', v.seller_name, 'seller_address', v.seller_address, 'vat_rate', v.vat_rate, 'vat_amount', v.vat_amount,
    'store', jsonb_build_object('name', coalesce(s.name, v.store_name), 'logo_url', s.logo_url, 'emirate', s.emirate, 'whatsapp', s.whatsapp, 'license_status', s.license_status),
    'returns', (select coalesce(jsonb_agg(jsonb_build_object('amount', r.amount, 'status', r.status, 'at', r.refunded_at)), '[]') from public.returns r where r.order_id = o.id and r.status in ('refunded','done')),
    'credit_notes', (select coalesce(jsonb_agg(jsonb_build_object('number', c.number, 'amount', c.amount, 'vat', c.vat_amount, 'at', c.issued_at, 'reason', c.reason) order by c.number), '[]') from public.credit_notes c where c.invoice_id = v.id));
end $$;
grant execute on function public.invoice_by_token(text) to anon, authenticated;

select 'v39 ok' as result,
  (select count(*) from pg_proc where proname in ('request_vat','review_vat','trg_invoice_tax','trg_returns_credit','trg_invoice_void_credit','invoice_by_token')) as functions,
  (select count(*) from information_schema.columns where table_name = 'invoices' and column_name in ('tax_mode','trn','vat_amount','einv_status')) as invoice_cols;
