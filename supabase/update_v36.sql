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
