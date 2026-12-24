-- ============================================================
-- سوق المشاريع · تحديث 45
-- 1) موظفين المتجر والمنصة وصلاحياتهم   2) الفاتورة اليدوية ونقطة البيع والسداد
-- 3) حركة المخزون   4) سجل حركة الموظفين
-- شغّل update_v44.sql قبله. آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.store_ready(public.stores)') is null then raise exception 'شغّل update_v44.sql أول، وبعدها هذا الملف'; end if;
end $$;

create or replace function public.dubai_today() returns date language sql stable as $$ select (now() at time zone 'Asia/Dubai')::date $$;

-- ---------- الجداول ----------
create table if not exists public.staff (
  id bigint generated always as identity primary key,
  scope text not null check (scope in ('store','platform')),
  store_id bigint references public.stores(id) on delete cascade,
  email text not null, name text not null,
  user_id uuid references auth.users(id) on delete set null,
  perms text[] not null default '{}',
  status text not null default 'invited' check (status in ('invited','active','stopped')),
  code text not null unique default replace(gen_random_uuid()::text, '-', ''),
  invited_by uuid, created_at timestamptz not null default now(), joined_at timestamptz, stopped_at timestamptz,
  check ((scope = 'store') = (store_id is not null)));
create unique index if not exists staff_one_active on public.staff (user_id) where status = 'active';
create unique index if not exists staff_email_open on public.staff (scope, coalesce(store_id, 0), email) where status <> 'stopped';
create index if not exists staff_store on public.staff (store_id);
alter table public.staff enable row level security;

create table if not exists public.store_log (
  id bigint generated always as identity primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  user_id uuid, who text, action text not null, ref text, at timestamptz not null default now());
create index if not exists store_log_i on public.store_log (store_id, id desc);
alter table public.store_log enable row level security;

create table if not exists public.stock_moves (
  id bigint generated always as identity primary key,
  store_id bigint not null references public.stores(id) on delete cascade,
  product_id uuid references public.products(id) on delete cascade,
  qty int not null, left_qty int not null, reason text not null, ref text, user_id uuid, at timestamptz not null default now());
create index if not exists stock_moves_i on public.stock_moves (store_id, id desc);
create index if not exists stock_moves_p on public.stock_moves (product_id, id desc);
alter table public.stock_moves enable row level security;

alter table public.admin_users add column if not exists perms text[];   -- فاضي = مالك المنصة، كل الصلاحيات
alter table public.admin_users add column if not exists name text;
alter table public.stores add column if not exists inv_prefs jsonb not null default '{}';

alter table public.invoices add column if not exists source text not null default 'site';
alter table public.invoices add column if not exists channel text;
alter table public.invoices add column if not exists token text;
alter table public.invoices add column if not exists created_by uuid;
alter table public.invoices add column if not exists discount numeric not null default 0;
alter table public.invoices add column if not exists note text;
alter table public.invoices add column if not exists supply_date date;
alter table public.invoices add column if not exists due_date date;
alter table public.invoices add column if not exists customer_trn text;
alter table public.invoices add column if not exists customer_address text;
alter table public.invoices add column if not exists req_key uuid;
alter table public.fin_entries add column if not exists invoice_id bigint references public.invoices(id) on delete set null;
create unique index if not exists invoices_token on public.invoices (token) where token is not null;
create unique index if not exists invoices_req on public.invoices (store_id, req_key) where req_key is not null;
create index if not exists fin_entries_inv on public.fin_entries (invoice_id) where invoice_id is not null;
alter table public.invoices drop constraint if exists invoices_tax_mode_chk;
alter table public.invoices add constraint invoices_tax_mode_chk check (tax_mode in ('none','simplified','full'));
alter table public.invoices drop constraint if exists invoices_source_chk;
alter table public.invoices add constraint invoices_source_chk check (source in ('site','manual'));

-- ---------- 1) الصلاحيات ----------
-- المتجر: المالك له كل شي، والموظف له اللي اختاره المالك بس
create or replace function public.can(p_store bigint, p_perm text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select auth.uid() is not null and (
    exists (select 1 from public.stores where id = p_store and owner_id = auth.uid())
    or exists (select 1 from public.staff where scope = 'store' and store_id = p_store and user_id = auth.uid() and status = 'active'
               and (p_perm = 'any' or p_perm = any(perms))))
$$;
-- المنصة: المالك (بدون perms) له كل شي، والموظف قسمه بس
create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid() and perms is null)
     and (not public.admin_requires_mfa() or coalesce(auth.jwt()->>'aal', 'aal1') = 'aal2')
$$;
create or replace function public.admin_can(p_perm text) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.admin_users where user_id = auth.uid() and (perms is null or p_perm = 'any' or p_perm = any(perms)))
     and (not public.admin_requires_mfa() or coalesce(auth.jwt()->>'aal', 'aal1') = 'aal2')
$$;
create or replace function public.staff_store(p_perm text) returns bigint
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(
    (select id from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1),
    (select f.store_id from public.staff f join public.stores s on s.id = f.store_id and s.status <> 'deleted'
      where f.scope = 'store' and f.user_id = auth.uid() and f.status = 'active' and (p_perm = 'any' or p_perm = any(f.perms)) limit 1))
$$;
create or replace function public.fin_store_id() returns bigint
language sql stable security definer set search_path = public, pg_temp as $$ select public.staff_store('finance') $$;
-- مجلد الصور: المالك، أو موظف يعدل المنتجات أو بيانات المتجر
create or replace function public.media_store_id() returns text
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(public.staff_store('products'), public.staff_store('store'))::text
$$;

create or replace function public.my_role() returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'store', (select jsonb_build_object('id', id, 'slug', slug, 'name', name, 'status', status) from public.stores where id = public.staff_store('any')),
    'staff', (select to_jsonb(f.perms) from public.staff f where f.user_id = auth.uid() and f.status = 'active' and f.scope = 'store'
                and not exists (select 1 from public.stores where owner_id = auth.uid() and status <> 'deleted') limit 1),
    'admin', exists (select 1 from public.admin_users where user_id = auth.uid()),
    'admin_perms', (select to_jsonb(perms) from public.admin_users where user_id = auth.uid()),
    'invites', (select coalesce(jsonb_agg(jsonb_build_object('code', f.code, 'scope', f.scope, 'store', s.name)), '[]')
                from public.staff f join auth.users u on u.id = auth.uid() and lower(u.email) = f.email and u.email_confirmed_at is not null
                left join public.stores s on s.id = f.store_id where f.status = 'invited'),
    'mfa_required', public.admin_requires_mfa(),
    'aal', coalesce(auth.jwt()->>'aal', 'aal1'),
    'profile', (select to_jsonb(p) - 'user_id' from public.customer_profiles p where user_id = auth.uid()))
$$;

create or replace function public.staff_save(p_id bigint, p_scope text, p_name text, p_email text, p_perms text[]) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint; f public.staff; em text := lower(trim(coalesce(p_email, ''))); ok text[];
begin
  if p_scope = 'store' then
    select id into sid from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;   -- المالك بس
    if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
    ok := array['orders','products','sell','finance','reviews','store'];
  elsif p_scope = 'platform' then
    if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
    ok := array['support','stores','orders','finance','content'];
  else raise exception 'bad_input'; end if;
  if coalesce(cardinality(p_perms), 0) = 0 then raise exception 'perms_required'; end if;
  if not p_perms <@ ok then raise exception 'bad_input'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'name_required'; end if;
  if p_id is not null then
    update public.staff set name = left(trim(p_name), 60), perms = p_perms
     where id = p_id and scope = p_scope and store_id is not distinct from sid and status <> 'stopped' returning * into f;
    if not found then raise exception 'not_found'; end if;
    if f.scope = 'platform' and f.status = 'active' then
      update public.admin_users set perms = p_perms, name = f.name where user_id = f.user_id and perms is not null;
    end if;
  else
    if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'bad_email'; end if;
    if em = lower(coalesce((select email from auth.users where id = auth.uid()), '')) then raise exception 'staff_self'; end if;
    if (select count(*) from public.staff where scope = p_scope and store_id is not distinct from sid and status <> 'stopped') >= 15 then raise exception 'too_many'; end if;
    if exists (select 1 from public.staff where scope = p_scope and store_id is not distinct from sid and email = em and status <> 'stopped') then raise exception 'staff_exists'; end if;
    insert into public.staff (scope, store_id, email, name, perms, invited_by) values (p_scope, sid, em, left(trim(p_name), 60), p_perms, auth.uid()) returning * into f;
  end if;
  return to_jsonb(f) - 'user_id' - 'invited_by';
end $$;

create or replace function public.staff_accept(p_code text) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
declare f public.staff; em text;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  select lower(email) into em from auth.users where id = auth.uid() and email_confirmed_at is not null;
  select * into f from public.staff where code = trim(p_code) for update;
  if not found or f.status = 'stopped' then raise exception 'invite_gone'; end if;
  if f.email is distinct from em then raise exception 'invite_other_email'; end if;
  if f.status = 'active' then return jsonb_build_object('scope', f.scope); end if;
  if exists (select 1 from public.stores where owner_id = auth.uid() and status <> 'deleted') then raise exception 'staff_has_store'; end if;
  if exists (select 1 from public.admin_users where user_id = auth.uid()) or exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') then raise exception 'staff_busy'; end if;
  if f.scope = 'platform' then insert into public.admin_users (user_id, perms, name) values (auth.uid(), f.perms, f.name); end if;
  update public.staff set status = 'active', user_id = auth.uid(), joined_at = now() where id = f.id;
  if f.scope = 'store' then
    insert into public.store_log (store_id, user_id, who, action) values (f.store_id, auth.uid(), f.name, 'انضم للمتجر');
    perform public.notify('store', f.store_id::text, f.name || ' انضم لمتجرك', 'تقدر تعدل صلاحياته من الموظفين', '/dashboard/staff', 'staff-' || f.id);
  end if;
  return jsonb_build_object('scope', f.scope);
end $$;

create or replace function public.staff_stop(p_id bigint) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare f public.staff;
begin
  select * into f from public.staff where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if not (f.user_id = auth.uid()   -- يطلع بنفسه
       or (f.scope = 'store' and exists (select 1 from public.stores where id = f.store_id and owner_id = auth.uid()))
       or (f.scope = 'platform' and public.is_admin())) is true then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.staff set status = 'stopped', stopped_at = now() where id = f.id;
  if f.scope = 'platform' and f.user_id is not null then delete from public.admin_users where user_id = f.user_id and perms is not null; end if;
end $$;

drop policy if exists staff_read on public.staff;
create policy staff_read on public.staff for select to authenticated using (
  user_id = auth.uid() or (scope = 'platform' and public.is_admin())
  or (scope = 'store' and exists (select 1 from public.stores s where s.id = staff.store_id and s.owner_id = auth.uid())));
drop policy if exists store_log_read on public.store_log;
create policy store_log_read on public.store_log for select to authenticated using (exists (select 1 from public.stores s where s.id = store_log.store_id and s.owner_id = auth.uid()));
drop policy if exists stock_moves_read on public.stock_moves;
create policy stock_moves_read on public.stock_moves for select to authenticated using (public.can(store_id, 'products'));
revoke all on public.staff, public.store_log, public.stock_moves from anon, authenticated;
grant select on public.staff, public.store_log, public.stock_moves to authenticated;

-- سجل حركة الموظفين (المالك ما ينسجل، الموظف كل حركة باسمه)
create or replace function public.log_staff() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare f public.staff; sid bigint; a text; r text; n jsonb := to_jsonb(coalesce(new, old)); o jsonb := to_jsonb(old);
begin
  if auth.uid() is null then return null; end if;
  sid := case when tg_table_name = 'stores' then (n->>'id')::bigint else (n->>'store_id')::bigint end;
  select * into f from public.staff where scope = 'store' and store_id = sid and user_id = auth.uid() and status = 'active';
  if not found then return null; end if;
  if tg_table_name = 'orders' then
    if n->>'status' is not distinct from o->>'status' and n->>'proposal_status' is not distinct from o->>'proposal_status' then return null; end if;
    a := case when n->>'status' is distinct from o->>'status' then case n->>'status' when 'confirmed' then 'أكد الطلب' when 'preparing' then 'بدأ تحضير الطلب' when 'ready' then 'جهّز الطلب' when 'out' then 'طلّع الطلب للتوصيل'
           when 'delivered' then 'سلّم الطلب' when 'declined' then 'اعتذر عن الطلب' when 'cancelled' then 'ألغى الطلب' when 'no_show' then 'سجّل إن العميل ما استلم' end
         else 'اقترح تعديل على الطلب' end; r := n->>'number';
  elsif tg_table_name = 'products' then
    a := case tg_op when 'INSERT' then 'أضاف منتج' when 'DELETE' then 'حذف منتج' else
      case when n->>'price' is distinct from o->>'price' then 'غيّر سعر منتج من ' || coalesce(o->>'price', 'بدون') || ' إلى ' || coalesce(n->>'price', 'بدون')
           when (n - 'stock' - 'updated_at' - 'sort') = (o - 'stock' - 'updated_at' - 'sort') then null else 'عدّل منتج' end end; r := n->>'name';
  elsif tg_table_name = 'stores' then
    if current_setting('souq.sys', true) = 'on' or (n - 'updated_at') = (o - 'updated_at') then return null; end if;
    a := case when n->>'mode' is distinct from o->>'mode' then 'غيّر حالة المتجر إلى ' || case n->>'mode' when 'open' then 'يستقبل طلبات' when 'busy' then 'مشغول' else 'مغلق مؤقتاً' end else 'عدّل بيانات المتجر' end;
  elsif tg_table_name = 'invoices' then
    a := case when tg_op = 'INSERT' then case when n->>'source' = 'manual' then 'أصدر فاتورة بمبلغ ' || (n->>'total') end
              when n->>'status' is distinct from o->>'status' then case n->>'status' when 'void' then 'ألغى فاتورة بمبلغ ' || (n->>'total') when 'error' then 'علّم فاتورة فيها خطأ' end end; r := 'فاتورة ' || (n->>'number');
  elsif tg_table_name = 'fin_entries' then
    a := case when tg_op = 'INSERT' and not coalesce((n->>'auto')::boolean, false) then case n->>'kind' when 'receipt' then 'سند قبض ' else 'سند صرف ' end || (n->>'amount') end; r := 'سند ' || (n->>'number');
  end if;
  if a is not null then insert into public.store_log (store_id, user_id, who, action, ref) values (sid, auth.uid(), f.name, a, left(r, 80)); end if;
  return null;
end $$;
do $$ declare t text; begin
  foreach t in array array['orders','products','stores','invoices','fin_entries'] loop
    execute format('drop trigger if exists log_staff on public.%I', t);
    execute format('create trigger log_staff after insert or update or delete on public.%I for each row execute function public.log_staff()', t);
  end loop;
end $$;

-- ---------- 3) حركة المخزون ----------
create or replace function public.trg_stock_move() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare rs text := coalesce(nullif(current_setting('souq.stock', true), ''), 'تعديل من صفحة المنتج'); rf text := nullif(current_setting('souq.stock_ref', true), '');
begin
  if new.stock is null or old.stock is null or new.stock = old.stock then return null; end if;
  insert into public.stock_moves (store_id, product_id, qty, left_qty, reason, ref, user_id) values (new.store_id, new.id, new.stock - old.stock, new.stock, rs, rf, auth.uid());
  if new.stock <= 3 and old.stock > 3 then
    perform public.notify('store', new.store_id::text, case when new.stock = 0 then 'خلصت كمية ' else 'قربت تخلص كمية ' end || new.name,
      case when new.stock = 0 then 'ما يقدر العميل يطلبه لين تزيد الكمية' else 'باقي ' || new.stock end, '/dashboard/products', 'stock-' || new.id);
  end if;
  return null;
end $$;
drop trigger if exists stock_move on public.products;
create trigger stock_move after update of stock on public.products for each row execute function public.trg_stock_move();

create or replace function public.adjust_stock(p_product uuid, p_qty int, p_reason text) returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare p public.products;
begin
  select * into p from public.products where id = p_product for update;
  if not found or not public.can(p.store_id, 'products') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_reason not in ('كمية جديدة','تالف أو منتهي','عينة أو هدية','جرد') then raise exception 'bad_input'; end if;
  if p_qty is null or p_qty = 0 or abs(p_qty) > 100000 then raise exception 'bad_amount'; end if;
  if (p_reason = 'كمية جديدة' and p_qty < 0) or (p_reason in ('تالف أو منتهي','عينة أو هدية') and p_qty > 0) then raise exception 'bad_amount'; end if;
  if coalesce(p.stock, 0) + p_qty < 0 then raise exception 'out_of_stock:%', p.name; end if;
  perform set_config('souq.stock', p_reason, true);
  update public.products set stock = coalesce(stock, 0) + p_qty, updated_at = now() where id = p.id returning * into p;
  return p.stock;
end $$;

-- ---------- 2) الفواتير ----------
update public.invoices v set token = replace(gen_random_uuid()::text, '-', '') where token is null and order_id is null;

create or replace function public.invoice_paid(v public.invoices) returns numeric
language sql stable security definer set search_path = public, pg_temp as $$
  select case when v.order_id is not null then public.order_paid(v.order_id)
    else coalesce((select sum(case kind when 'receipt' then amount else -amount end) from public.fin_entries where invoice_id = v.id and status = 'ok'), 0) end
$$;
revoke execute on function public.invoice_paid(public.invoices) from public, anon, authenticated;

create or replace function public.trg_invoice_tax() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores;
begin
  select * into s from public.stores where id = new.store_id;
  if found and s.vat_status = 'ok' and s.vat_trn is not null then
    -- العميل المسجل في الضريبة ياخذ فاتورة ضريبية كاملة، وغيره مبسطة
    new.tax_mode := case when new.customer_trn is not null then 'full' else 'simplified' end;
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

create or replace function public.create_invoice(p_items jsonb, p_channel text, p_pay text, p_paid numeric default null, p_method text default 'كاش',
  p_customer text default null, p_phone text default null, p_discount numeric default 0, p_fee numeric default 0, p_note text default null,
  p_date date default null, p_due date default null, p_trn text default null, p_address text default null, p_key uuid default null, p_force boolean default false) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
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
end $$;

create or replace function public.pay_invoice(p_id bigint, p_amount numeric, p_method text default 'كاش') returns numeric
language plpgsql security definer set search_path = public, pg_temp as $$
declare v public.invoices; due numeric; a numeric := round(p_amount, 2); num text;
begin
  select * into v from public.invoices where id = p_id for update;
  if not found or not (public.can(v.store_id, 'finance') or (public.can(v.store_id, 'sell') and v.created_by = auth.uid())) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if v.status <> 'issued' then raise exception 'inv_closed'; end if;
  if p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  due := v.total - public.invoice_paid(v);
  if a is null or a <= 0 then raise exception 'bad_amount'; end if;
  if a > due + 0.009 then raise exception 'over_paid'; end if;
  if v.order_id is not null then select number into num from public.orders where id = v.order_id; end if;
  insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note, order_id, invoice_id, auto)
  values (v.store_id, 'receipt', public.fin_next(v.store_id, 'receipt'), a, public.dubai_today(), v.customer_name, case when v.order_id is null then 'مبيعات خارج الموقع' else 'مبيعات طلب' end, p_method,
          'سداد فاتورة ' || v.number || coalesce(' · طلب ' || num, ''), v.order_id, v.id, true);
  return due - a;
end $$;

-- الإلغاء: الفاتورة تبقى في السجل، والكمية ترجع. refund = الفلوس دخلت ورجعت للعميل، mistake = ما دخلت أصلاً
create or replace function public.void_invoice(p_id bigint, p_reason text, p_mode text default 'refund', p_method text default 'كاش') returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare v public.invoices; pd numeric; it jsonb; c int;
begin
  select * into v from public.invoices where id = p_id for update;
  if not found or not public.can(v.store_id, 'finance') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if v.source <> 'manual' or v.status <> 'issued' then raise exception 'inv_closed'; end if;
  if char_length(trim(coalesce(p_reason, ''))) < 3 then raise exception 'reason_required'; end if;
  if p_mode not in ('refund','mistake') or p_method not in ('كاش','تحويل بنكي','بطاقة','أخرى') then raise exception 'bad_input'; end if;
  pd := public.invoice_paid(v);
  if pd > 0 and p_mode = 'refund' then
    insert into public.fin_entries (store_id, kind, number, amount, entry_date, party, category, method, note, invoice_id, auto)
    values (v.store_id, 'payment', public.fin_next(v.store_id, 'payment'), pd, public.dubai_today(), v.customer_name, 'مرتجعات', p_method, 'إرجاع مبلغ فاتورة ' || v.number, v.id, true);
  elsif pd > 0 then
    update public.fin_entries set status = 'void', resolved_at = now(), resolution = 'انلغى مع الفاتورة ' || v.number where invoice_id = v.id and kind = 'receipt' and status = 'ok';
  end if;
  update public.invoices set status = 'void', resolution = left(trim(p_reason), 200), resolved_at = now() where id = v.id;
  perform set_config('souq.sys', 'on', true); perform set_config('souq.stock', 'رجعت من فاتورة ملغية', true); perform set_config('souq.stock_ref', 'فاتورة ' || v.number, true);
  for it in select * from jsonb_array_elements(v.items) loop
    if it ? 'id' then update public.products set stock = stock + (it->>'qty')::int where id = (it->>'id')::uuid and stock is not null; end if;
  end loop;
  select count(*) into c from public.invoices where store_id = v.store_id and source = 'manual' and status = 'void' and resolved_at > now() - interval '7 days';
  if c in (5, 10, 20) then perform public.notify('admins', null, 'إلغاء فواتير كثير', (select name from public.stores where id = v.store_id) || ' · ' || c || ' فواتير في أسبوع', '/admin/finance', 'void-' || v.store_id); end if;
end $$;

-- قائمة الفواتير: صاحب المالية يشوف الكل، والبايع يشوف اللي أصدرها بس
create or replace function public.store_invoices(p_filter text default null, p_limit int default 60, p_offset int default 0) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
declare sid bigint := public.staff_store('finance'); mine boolean := false;
begin
  if sid is null then sid := public.staff_store('sell'); mine := true; end if;
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(x) order by x.number desc), '[]') from (
    select v.id, v.number, v.source, v.channel, v.status, v.issued_at, v.supply_date, v.due_date, v.customer_name, v.customer_whatsapp, v.items, v.subtotal, v.discount, v.delivery_fee, v.total,
           v.tax_mode, v.vat_amount, v.error_reason, v.resolution, v.order_id, o.number as order_number, coalesce(o.token, v.token) as token, public.invoice_paid(v) as paid,
           exists (select 1 from public.fin_entries e where e.order_id = v.order_id and e.category = 'توصيل' and e.kind = 'payment') as courier_paid,
           (select name from public.staff f where f.store_id = v.store_id and f.user_id = v.created_by limit 1) as by_name
    from public.invoices v left join public.orders o on o.id = v.order_id
    where v.store_id = sid and (not mine or v.created_by = auth.uid())
      and (p_filter is null or v.source = p_filter or (p_filter = 'due' and v.status = 'issued' and v.total - public.invoice_paid(v) > 0.009))
    order by v.number desc limit greatest(1, least(p_limit, 500)) offset greatest(p_offset, 0)) x);
end $$;

drop function if exists public.store_receivables();
create or replace function public.store_receivables()
returns table(invoice_id bigint, number int, order_number text, channel text, customer_name text, customer_whatsapp text, total numeric, paid numeric, due numeric, issued_at timestamptz, due_date date, token text)
language sql stable security definer set search_path = public, pg_temp as $$
  select v.id, v.number, o.number, v.channel, v.customer_name, v.customer_whatsapp, v.total, public.invoice_paid(v), v.total - public.invoice_paid(v), v.issued_at, v.due_date, coalesce(o.token, v.token)
  from public.invoices v left join public.orders o on o.id = v.order_id
  where v.store_id = public.fin_store_id() and v.status = 'issued' and v.total - public.invoice_paid(v) > 0.009
  order by coalesce(v.due_date, v.issued_at::date);
$$;

create or replace function public.sales_by_channel(p_from date, p_to date) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.total desc), '[]') from (
    select case when source = 'site' then 'من الموقع' else channel end as channel, count(*) as n, sum(total) as total
    from public.invoices where store_id = public.fin_store_id() and status = 'issued'
      and coalesce(supply_date, (issued_at at time zone 'Asia/Dubai')::date) >= p_from and coalesce(supply_date, (issued_at at time zone 'Asia/Dubai')::date) < p_to
    group by 1) x
$$;

create or replace function public.invoice_by_token(p_token text) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $$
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
             'whatsapp', s.whatsapp, 'instagram', s.instagram, 'license_status', s.license_status),
    'returns', (select coalesce(jsonb_agg(jsonb_build_object('amount', r.amount, 'status', r.status, 'at', r.refunded_at)), '[]') from public.returns r where r.order_id = o.id and r.status in ('refunded','done')),
    'credit_notes', (select coalesce(jsonb_agg(jsonb_build_object('number', c.number, 'amount', c.amount, 'vat', c.vat_amount, 'at', c.issued_at, 'reason', c.reason) order by c.number), '[]') from public.credit_notes c where c.invoice_id = v.id));
end $$;

grant execute on function public.staff_save(bigint, text, text, text, text[]), public.staff_accept(text), public.staff_stop(bigint), public.adjust_stock(uuid, int, text),
  public.create_invoice(jsonb, text, text, numeric, text, text, text, numeric, numeric, text, date, date, text, text, uuid, boolean), public.pay_invoice(bigint, numeric, text),
  public.void_invoice(bigint, text, text, text), public.store_invoices(text, int, int), public.store_receivables(), public.sales_by_channel(date, date) to authenticated;
revoke execute on function public.staff_save(bigint, text, text, text, text[]), public.staff_accept(text), public.staff_stop(bigint), public.adjust_stock(uuid, int, text),
  public.create_invoice(jsonb, text, text, numeric, text, text, text, numeric, numeric, text, date, date, text, text, uuid, boolean), public.pay_invoice(bigint, numeric, text),
  public.void_invoice(bigint, text, text, text), public.store_invoices(text, int, int), public.store_receivables(), public.sales_by_channel(date, date) from public, anon;
grant execute on function public.can(bigint, text), public.admin_can(text), public.staff_store(text), public.media_store_id(), public.dubai_today() to anon, authenticated;

-- ---------- الصلاحيات على الدوال والسياسات الموجودة (متولدة من النسخة الحالية) ----------
CREATE OR REPLACE FUNCTION public.block_order_phone(p_order uuid, p_block boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders;
begin
  select o2.* into o from public.orders o2 join public.stores s on s.id = o2.store_id where o2.id = p_order and public.can(s.id, 'orders');
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_block then insert into public.store_blocks (store_id, phone) values (o.store_id, o.customer_whatsapp) on conflict do nothing;
  else delete from public.store_blocks where store_id = o.store_id and phone = o.customer_whatsapp; end if;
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
  elsif p_action = 'no_show' then
    if o.status not in ('ready','out') then raise exception 'bad_transition'; end if;
    update public.orders set status = 'no_show', decline_reason = coalesce(v_txt, 'العميل ما استلم'), closed_at = now(), updated_at = now()
    where id = o.id returning * into o;
    if o.customer_user is not null then
      update public.customer_profiles set no_shows = no_shows + 1 where user_id = o.customer_user;
    end if;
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

CREATE OR REPLACE FUNCTION public.orders_seen(p_store bigint DEFAULT NULL::bigint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n int;
begin
  update public.orders o set seen_at = now()
  from public.stores s
  where s.id = o.store_id and o.status = 'new' and o.seen_at is null
    and (public.can(s.id, 'orders') or (public.is_admin() and s.id = p_store and coalesce(s.support_until > now(), false)))
    and (p_store is null or s.id = p_store);
  get diagnostics n = row_count; return n;
end $function$;

CREATE OR REPLACE FUNCTION public.set_shipping(p_order uuid, p_company text, p_tracking text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare o public.orders; t text := left(nullif(trim(coalesce(p_tracking, '')), ''), 60); c text := left(nullif(trim(coalesce(p_company, '')), ''), 60);
begin
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  if not public.is_admin() and not public.can(o.store_id, 'orders') then raise exception 'not_allowed'; end if;
  if o.fulfillment = 'pickup' or o.status not in ('confirmed','preparing','ready','out') then raise exception 'bad_transition'; end if;
  update public.orders set tracking_no = t, updated_at = now(),
    delivery_info = case when c is null then delivery_info else coalesce(delivery_info, '{}'::jsonb) || jsonb_build_object('m', 'co', 'co', c) end where id = o.id;
  if t is not null and t is distinct from o.tracking_no then
    perform public.notify('order', o.id::text, 'رقم شحنة طلبك ' || o.number, t || coalesce(' · ' || c, ''), '/track?t=' || o.token, 'ship-' || o.id);
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.reply_case(p_case bigint, p_reply text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if char_length(trim(coalesce(p_reply, ''))) < 2 then raise exception 'details_required'; end if;
  update public.order_cases c set merchant_reply = left(trim(p_reply), 1000), replied_at = now(), updated_at = now(),
         status = case when c.status = 'open' then 'replied' else c.status end
  where c.id = p_case and c.status in ('open','replied','escalated')
    and public.can(c.store_id, 'reviews');
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
end $function$;

CREATE OR REPLACE FUNCTION public.reply_review(p_review bigint, p_reply text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  update public.reviews r set reply = left(nullif(trim(coalesce(p_reply, '')), ''), 500), replied_at = now()
  where r.id = p_review and public.can(r.store_id, 'reviews');
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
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
    update public.returns set status = 'refunded', refunded_at = now(), refund_method = case when p_note in ('كاش','تحويل بنكي','بطاقة') then p_note else 'كاش' end, updated_at = now() where id = r.id;
    if r.amount > 0 then
      insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note, order_id, return_id, auto)
      values (r.store_id, 'payment', public.fin_next(r.store_id, 'payment'), r.amount, o.customer_name, 'مرتجعات',
              case when p_note in ('كاش','تحويل بنكي','بطاقة') then p_note else 'كاش' end, 'استرجاع مبلغ طلب ' || o.number, o.id, r.id, true);
    end if;
    perform public.notify('order', o.id::text, 'المتجر رجّع لك المبلغ', 'أكد إنه وصلك من صفحة الطلب', '/track?t=' || o.token, 'ret-' || r.id);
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

CREATE OR REPLACE FUNCTION public.open_ticket(p_subject text, p_body text, p_kind text DEFAULT 'other'::text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_store bigint; t bigint; v_kind text := coalesce(nullif(p_kind, ''), 'other');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if v_kind not in ('account','delete','order','store','bug','other') then v_kind := 'other'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 3 then raise exception 'reason_required'; end if;
  v_store := public.staff_store('reviews');
  if (select count(*) from public.tickets where user_id = auth.uid() and created_at > now() - interval '1 day') >= 5 then raise exception 'too_many'; end if;
  insert into public.tickets (store_id, user_id, user_email, kind, subject)
  values (v_store, auth.uid(), auth.jwt()->>'email', v_kind,
          left(coalesce(nullif(trim(p_subject), ''), case v_kind when 'delete' then 'طلب حذف الحساب' when 'account' then 'مشكلة في الحساب'
               when 'order' then 'مشكلة في طلب' when 'store' then 'سؤال عن المتجر' when 'bug' then 'خلل في الموقع' else 'سؤال' end), 120))
  returning id into t;
  insert into public.ticket_messages (ticket_id, sender, body) values (t, 'merchant', left(trim(p_body), 2000));
  return t;
end $function$;

CREATE OR REPLACE FUNCTION public.reply_ticket(p_ticket bigint, p_body text, p_close boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare t public.tickets; is_owner boolean;
begin
  select * into t from public.tickets where id = p_ticket;
  if not found then raise exception 'not_found'; end if;
  is_owner := coalesce(t.user_id = auth.uid(), false) or public.can(t.store_id, 'reviews');
  if public.admin_can('support') and not is_owner then
    if nullif(trim(coalesce(p_body, '')), '') is not null then
      insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'admin', trim(p_body));
    end if;
    update public.tickets set status = case when p_close then 'closed' else 'answered' end, updated_at = now() where id = t.id;
    if p_close then insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'system', 'أغلق الدعم التذكرة'); end if;
  elsif is_owner then
    if p_close then
      update public.tickets set status = 'closed', updated_at = now() where id = t.id;
      insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'system', 'أغلق صاحب التذكرة التذكرة');
      return;
    end if;
    if t.status <> 'answered' then raise exception 'wait_for_admin'; end if;
    insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'merchant', trim(p_body));
    update public.tickets set status = 'open', updated_at = now() where id = t.id;
  else
    raise exception 'not_allowed' using errcode = '42501';
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.store_stats(p_store bigint, p_days integer DEFAULT 7)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare d int := greatest(1, least(coalesce(p_days, 7), 90));
        since timestamptz := date_trunc('day', now()) - make_interval(days => d - 1);
        prev timestamptz := since - make_interval(days => d);
begin
  if not (public.is_admin() or public.can(p_store, 'any')) then
    raise exception 'not_allowed' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'days', d,
    'views', (select count(*) from store_events where store_id = p_store and kind = 'view' and created_at >= since),
    'views_prev', (select count(*) from store_events where store_id = p_store and kind = 'view' and created_at >= prev and created_at < since),
    'visitors', (select count(distinct visitor) from store_events where store_id = p_store and created_at >= since),
    'contacts', (select count(*) from store_events where store_id = p_store and kind = 'contact' and created_at >= since),
    'orders', (select count(*) from orders where store_id = p_store and created_at >= since),
    'delivered', (select count(*) from orders where store_id = p_store and status = 'delivered' and delivered_at >= since),
    'revenue', case when public.is_admin() or public.can(p_store, 'finance') then (select coalesce(sum(subtotal), 0) from orders where store_id = p_store and status = 'delivered' and delivered_at >= since) end,
    'orders_open', (select count(*) from orders where store_id = p_store and status in ('new','confirmed','preparing','ready','out')),
    'orders_new', (select count(*) from orders where store_id = p_store and status = 'new'),
    'cases_open', (select count(*) from order_cases where store_id = p_store and status in ('open','escalated')),
    'products', (select count(*) from products where store_id = p_store),
    'series', (select coalesce(jsonb_agg(jsonb_build_object('day', to_char(g, 'YYYY-MM-DD'), 'views',
                 (select count(*) from store_events e where e.store_id = p_store and e.kind = 'view' and e.created_at >= g and e.created_at < g + interval '1 day')) order by g), '[]'::jsonb)
               from generate_series(since, date_trunc('day', now()), interval '1 day') g),
    'top_products', (select coalesce(jsonb_agg(t), '[]'::jsonb) from (
        select p.name, count(*) as views from store_events e join products p on p.id = e.product_id
        where e.store_id = p_store and e.kind = 'product_view' and e.created_at >= since
        group by p.name order by count(*) desc limit 5) t)
  );
end $function$;

CREATE OR REPLACE FUNCTION public.track_event(p_store bigint, p_kind text, p_visitor text, p_product uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v text := left(regexp_replace(coalesce(p_visitor, ''), '[^A-Za-z0-9_-]', '', 'g'), 40);
begin
  if p_kind not in ('view','product_view','contact','order','share') or v = '' then return; end if;
  if not exists (select 1 from public.stores where id = p_store and status = 'active') then return; end if;
  if auth.uid() is not null and public.can(p_store, 'any') then return; end if;
  if exists (select 1 from public.store_events where store_id = p_store and kind = p_kind and visitor = v
             and product_id is not distinct from p_product and created_at > now() - interval '30 minutes') then return; end if;
  if (select count(*) from public.store_events where visitor = v and created_at > now() - interval '1 day') >= 300 then return; end if;
  insert into public.store_events (store_id, kind, product_id, visitor) values (p_store, p_kind, p_product, v);
end $function$;

CREATE OR REPLACE FUNCTION public.create_my_store(p_name text, p_category text, p_emirate text, p_whatsapp text)
 RETURNS stores
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.stores; v_plan text; v_wa text := regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') then raise exception 'staff_busy'; end if;
  select * into s from public.stores where owner_id = auth.uid();
  if found then return s; end if;
  if v_wa like '05%' then v_wa := '971' || substr(v_wa, 2);
  elsif v_wa like '5%' and length(v_wa) = 9 then v_wa := '971' || v_wa; end if;
  v_plan := case when (select count(*) from public.stores where plan = 'founder') < 50 then 'founder' else 'free' end;
  insert into public.stores (owner_id, slug, name, category, emirate, whatsapp, plan, plan_until)
  values (auth.uid(), 'tmp-' || substr(md5(random()::text), 1, 10), trim(p_name), p_category, p_emirate,
          nullif(v_wa, ''), v_plan, case when v_plan = 'founder' then (now() + interval '3 months')::date end)
  returning * into s;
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
  if exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') then raise exception 'staff_busy'; end if;
  if exists (select 1 from public.stores where owner_id = auth.uid()) then raise exception 'has_store'; end if;
  select * into cl from public.store_claims where code = upper(trim(p_code));
  if not found then raise exception 'bad_code'; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = auth.uid() where id = cl.store_id and owner_id is null returning * into s;
  if not found then raise exception 'already_claimed'; end if;
  delete from public.store_claims where store_id = cl.store_id;
  return s;
end $function$;

CREATE OR REPLACE FUNCTION public.purge_user(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_email text;
begin
  select email into v_email from auth.users where id = p_user;
  perform set_config('souq.sys', 'on', true);
  update public.stores set status = 'deleted', owner_id = null, updated_at = now() where owner_id = p_user;
  delete from public.favorites where user_id = p_user;
  delete from public.customer_profiles where user_id = p_user;
  update public.orders set customer_user = null where customer_user = p_user;
  update public.tickets set user_id = null where user_id = p_user;
  delete from public.admin_users where user_id = p_user;
  update public.staff set status = 'stopped', stopped_at = now(), user_id = null where user_id = p_user;
  -- بقايا النسخة الأولى (إذا موجودة)
  begin execute 'update v1.projects set owner_user_id = null where owner_user_id = $1' using p_user; exception when others then null; end;
  begin execute 'delete from v1.admin_users where user_id = $1' using p_user; exception when others then null; end;
  insert into public.deletion_requests (user_id, email, done) values (p_user, v_email, true);
  update public.deletion_requests set done = true where user_id = p_user;
  delete from auth.users where id = p_user;
end $function$;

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
    end if;
  end if;
  if new.proposal_status is distinct from old.proposal_status then
    if new.proposal_status = 'pending' then
      perform public.notify('order', new.id::text, 'المتجر اقترح تعديل على طلبك ' || num, 'افتح الطلب ووافق أو ارفض', '/track?t=' || new.token, 'order-' || new.id);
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

CREATE OR REPLACE FUNCTION public.push_batch(p_limit integer DEFAULT 200)
 RETURNS TABLE(endpoint text, p256dh text, auth text, title text, body text, url text, tag text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare q record;
begin
  for q in select * from public.notify_queue where sent_at is null order by id limit p_limit for update skip locked loop
    update public.notify_queue set sent_at = now() where id = q.id;
    return query
      select distinct on (p.endpoint) p.endpoint, p.p256dh, p.auth, q.title, q.body, q.url, q.tag
      from public.push_subs p
      where (q.aud = 'user' and p.user_id::text = q.ref)
         or (q.aud = 'store' and (p.user_id = (select owner_id from public.stores where id::text = q.ref)
               or p.user_id in (select f.user_id from public.staff f where f.store_id::text = q.ref and f.status = 'active' and case split_part(coalesce(q.url, ''), '/', 3)
                    when 'finance' then 'finance' when 'reviews' then 'reviews' when 'support' then 'reviews' when 'products' then 'products' when 'orders' then 'orders' else 'owner' end = any(f.perms))))
         or (q.aud = 'admins' and p.user_id in (select a.user_id from public.admin_users a where a.perms is null or case split_part(coalesce(q.url, ''), '/', 3)
                    when 'finance' then 'finance' when 'cases' then 'orders' when 'orders' then 'orders' when 'stores' then 'stores' when 'licenses' then 'stores'
                    when 'partners' then 'content' when 'blog' then 'content' when 'tickets' then 'support' when 'reports' then 'support' else 'owner' end = any(a.perms)))
         or (q.aud = 'order' and (p.order_id::text = q.ref
               or p.user_id = (select customer_user from public.orders where id::text = q.ref)));
  end loop;
end $function$;

CREATE OR REPLACE FUNCTION public.restock(o orders)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare it jsonb;
begin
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
  select * into o from public.orders where token = p_token for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status <> 'new' then raise exception 'cannot_edit'; end if;
  if o.proposal_status = 'pending' then raise exception 'cannot_edit'; end if;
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
  if p_fulfillment = 'delivery' and not s.delivers then raise exception 'no_delivery'; end if;
  if p_fulfillment = 'pickup' and not s.pickup then raise exception 'no_pickup'; end if;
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

CREATE OR REPLACE FUNCTION public.trg_invoice_void_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare done numeric;
begin
  if new.status = 'void' and old.status is distinct from 'void' and new.tax_mode <> 'none' then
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
end $function$;

CREATE OR REPLACE FUNCTION public.trg_returns_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v public.invoices;
begin
  if new.status = 'refunded' and old.status is distinct from 'refunded' and new.amount > 0 then
    select * into v from public.invoices where order_id = new.order_id;
    if found and v.tax_mode <> 'none' and v.status = 'issued' then
      insert into public.credit_notes (store_id, store_name, number, invoice_id, invoice_number, order_id, return_id, amount, vat_amount, reason)
      values (v.store_id, v.store_name, public.fin_next(v.store_id, 'credit'), v.id, v.number, v.order_id, new.id,
              least(new.amount, v.total), round(least(new.amount, v.total) * v.vat_rate / (100 + v.vat_rate), 2), 'مرتجع: ' || left(coalesce(new.reason, ''), 150))
      on conflict do nothing;
    end if;
  end if;
  return null;
end $function$;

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
      where order_id = v.order_id and kind = 'receipt' and status in ('ok','error');
    end if;
    if n > 0 and p_action = 'void' and v.order_id is null then
      update public.fin_entries set status = 'void', resolved_at = now(), resolution = 'انلغى مع الفاتورة ' || v.number where invoice_id = v.id and kind = 'receipt' and status in ('ok','error');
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

CREATE OR REPLACE FUNCTION public.admin_add_voucher(p_store bigint, p_kind text, p_amount numeric, p_party text, p_category text, p_note text)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v bigint;
begin
  if not public.admin_can('finance') then raise exception 'not_allowed'; end if;
  if p_kind not in ('receipt','payment') or p_amount is null or p_amount <= 0 then raise exception 'bad_input'; end if;
  insert into public.fin_entries (store_id, kind, number, amount, party, category, method, note)
  values (p_store, p_kind, public.fin_next(p_store, p_kind), round(p_amount,2), left(p_party,80), left(coalesce(p_category,'تصحيح محاسب'),40), 'تصحيح', left('من المحاسب: ' || coalesce(p_note,''), 200))
  returning id into v;
  return v;
end $function$;

CREATE OR REPLACE FUNCTION public.review_vat(p_store bigint, p_ok boolean, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.stores;
begin
  if not public.admin_can('finance') then raise exception 'not_allowed'; end if;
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
end $function$;

CREATE OR REPLACE FUNCTION public.admin_case(p_case bigint, p_status text, p_note text DEFAULT NULL::text, p_outcome text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.admin_can('orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_status not in ('open','replied','escalated','resolved','closed') then raise exception 'bad_status'; end if;
  update public.order_cases set status = p_status, admin_note = coalesce(nullif(trim(coalesce(p_note, '')), ''), admin_note),
         outcome = coalesce(nullif(trim(coalesce(p_outcome, '')), ''), outcome), updated_at = now(),
         resolved_at = case when p_status in ('resolved','closed') then coalesce(resolved_at, now()) else null end
  where id = p_case;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_ticket_info(p_ticket bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare t public.tickets; u uuid; r jsonb;
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into t from public.tickets where id = p_ticket;
  if not found then raise exception 'not_found'; end if;
  u := coalesce(t.user_id, (select owner_id from public.stores where id = t.store_id));
  select jsonb_build_object(
    'user_id', u,
    'email', coalesce((select email from auth.users where id = u), t.user_email),
    'joined', (select created_at from auth.users where id = u),
    'exists', exists (select 1 from auth.users where id = u),
    'name', (select name from public.customer_profiles where user_id = u),
    'phone', (select phone from public.customer_profiles where user_id = u),
    'store', (select jsonb_build_object('id', id, 'name', name, 'slug', slug, 'status', status) from public.stores
              where id = t.store_id or (owner_id = u and status <> 'deleted') limit 1),
    'orders', (select count(*) from public.orders where customer_user = u)) into r;
  return r;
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
    'blocked_by', (select count(*) from public.store_blocks where v_ph is not null and phone = v_ph),
    'cases', (select count(*) from public.order_cases c join public.orders o on o.id = c.order_id
              where (u is not null and o.customer_user = u) or (v_ph is not null and o.customer_whatsapp = v_ph)),
    'tickets', (select count(*) from public.tickets where u is not null and user_id = u)
  ) into r;
  return r;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_hide_comment(p_comment bigint, p_hidden boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c public.post_comments;
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into c from public.post_comments where id = p_comment for update;
  if not found or c.hidden = p_hidden then return; end if;
  update public.post_comments set hidden = p_hidden where id = c.id;
  update public.posts set comments_count = comments_count + case when p_hidden then -1 else 1 end where id = c.post_id;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_hide_review(p_review bigint, p_hidden boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r public.reviews;
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into r from public.reviews where id = p_review for update;
  if not found or r.hidden = p_hidden then return; end if;
  update public.reviews set hidden = p_hidden where id = r.id;
  update public.stores set rating_sum = rating_sum + case when p_hidden then -r.rating else r.rating end,
                           rating_count = rating_count + case when p_hidden then -1 else 1 end
  where id = r.store_id;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_claim_code(p_store bigint)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c text := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 8));
begin
  if not public.admin_can('stores') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if (select owner_id from public.stores where id = p_store) is not null then raise exception 'already_claimed'; end if;
  insert into public.store_claims (store_id, code) values (p_store, c)
  on conflict (store_id) do update set code = excluded.code, created_at = now();
  return c;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_store_info(p_store bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare s public.stores; u jsonb; r jsonb;
begin
  if not public.admin_can('stores') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into s from public.stores where id = p_store;
  if not found then raise exception 'not_found'; end if;
  select jsonb_build_object('id', x.id, 'email', x.email, 'joined', x.created_at, 'confirmed', x.email_confirmed_at is not null,
                            'last_login', to_jsonb(x)->>'last_sign_in_at')
    into u from auth.users x where x.id = s.owner_id;
  select jsonb_build_object(
    'owner', u || coalesce((select jsonb_build_object('name', p.name, 'phone', p.phone) from public.customer_profiles p where p.user_id = s.owner_id), '{}'::jsonb),
    'store', to_jsonb(s),
    'location', (select jsonb_build_object('lat', lat, 'lng', lng, 'note', note) from public.store_locations where store_id = s.id),
    'products', jsonb_build_object(
       'total', (select count(*) from public.products where store_id = s.id),
       'available', (select count(*) from public.products where store_id = s.id and is_available),
       'no_image', (select count(*) from public.products where store_id = s.id and coalesce(cardinality(images), 0) = 0),
       'no_price', (select count(*) from public.products where store_id = s.id and price is null)),
    'orders', jsonb_build_object(
       'total', (select count(*) from public.orders where store_id = s.id),
       'by_status', (select coalesce(jsonb_object_agg(status, c), '{}'::jsonb) from (select status, count(*) c from public.orders where store_id = s.id group by status) t),
       'sales', (select coalesce(sum(subtotal), 0) from public.orders where store_id = s.id and status = 'delivered'),
       'last', (select max(created_at) from public.orders where store_id = s.id),
       'customers', (select count(distinct customer_whatsapp) from public.orders where store_id = s.id)),
    'license', (select jsonb_build_object('status', status, 'note', note, 'at', created_at) from public.license_requests where store_id = s.id order by created_at desc limit 1),
    'reports', (select count(*) from public.reports where store_id = s.id),
    'reports_new', (select count(*) from public.reports where store_id = s.id and status = 'new'),
    'cases', (select count(*) from public.order_cases where store_id = s.id),
    'cases_open', (select count(*) from public.order_cases where store_id = s.id and status not in ('resolved','closed')),
    'reviews', (select count(*) from public.reviews where store_id = s.id),
    'blocks', (select count(*) from public.store_blocks where store_id = s.id),
    'tickets', (select count(*) from public.tickets where store_id = s.id or (s.owner_id is not null and user_id = s.owner_id)),
    'tickets_open', (select count(*) from public.tickets where (store_id = s.id or (s.owner_id is not null and user_id = s.owner_id)) and status = 'open')
  ) into r;
  return r;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_block_product(p_id uuid, p_reason text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.admin_can('stores') then raise exception 'not_allowed' using errcode = '42501'; end if;
  perform set_config('souq.sys', 'on', true);
  if nullif(trim(coalesce(p_reason, '')), '') is null then
    update public.products set blocked_reason = null where id = p_id;          -- رفع الإخفاء (التاجر يرجعه متوفر بنفسه)
  else
    update public.products set blocked_reason = left(trim(p_reason), 200), is_available = false where id = p_id;
  end if;
  insert into public.admin_log (admin_id, action, target, details)
  values (auth.uid(), case when nullif(trim(coalesce(p_reason, '')), '') is null then 'product.unblock' else 'product.block' end, p_id::text,
          jsonb_build_object('reason', p_reason));
end $function$;

CREATE OR REPLACE FUNCTION public.review_license(p_request bigint, p_approve boolean, p_note text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare r public.license_requests;
begin
  if not public.admin_can('stores') then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.license_requests set status = case when p_approve then 'approved' else 'rejected' end,
         note = p_note, reviewed_at = now() where id = p_request returning * into r;
  if not found then raise exception 'not_found'; end if;
  update public.stores set
    license_status = case when p_approve then 'approved' else 'rejected' end,
    license_note = case when p_approve then null else p_note end,
    approved_at = case when p_approve then coalesce(approved_at, now()) else approved_at end,
    trial_ends_at = case when p_approve then null else trial_ends_at end,
    status = case when p_approve and status = 'expired' then 'active' else status end
  where id = r.store_id;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_approve_partner(p_app bigint)
 RETURNS bigint
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare a public.partner_applications; v_id bigint; v_wa text;
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into a from public.partner_applications where id = p_app;
  if not found then raise exception 'not_found'; end if;
  select id into v_id from public.partners where application_id = a.id;
  if v_id is not null then return v_id; end if;
  v_wa := regexp_replace(coalesce(a.phone, ''), '[^0-9]', '', 'g');
  if v_wa like '05%' then v_wa := '971' || substr(v_wa, 2); end if;
  if v_wa !~ '^[0-9]{9,15}$' then v_wa := null; end if;
  insert into public.partners (kind, name, about, emirates, whatsapp, phone, application_id)
  values (a.kind, a.org_name, left(a.details, 600),
          case when a.emirate in ('أبوظبي','دبي','الشارقة','عجمان','أم القيوين','رأس الخيمة','الفجيرة') then array[a.emirate] else '{}' end,
          v_wa, a.phone, a.id)
  returning id into v_id;
  update public.partner_applications set status = 'approved' where id = a.id;
  return v_id;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_overview()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.admin_can('any') then raise exception 'not_allowed' using errcode = '42501'; end if;
  return jsonb_build_object(
    'stores_active', (select count(*) from stores where status = 'active'),
    'stores_trial', (select count(*) from stores where status = 'active' and approved_at is null),
    'stores_total', (select count(*) from stores where status <> 'deleted'),
    'stores_unclaimed', (select count(*) from stores where owner_id is null and status <> 'deleted'),
    'licenses_pending', (select count(*) from license_requests where status = 'pending'),
    'tickets_open', (select count(*) from tickets where status = 'open'),
    'reports_new', (select count(*) from reports where status = 'new'),
    'partners_new', (select count(*) from partner_applications where status = 'new'),
    'partners_active', (select count(*) from partners where is_active),
    'cases_escalated', (select count(*) from order_cases where status = 'escalated'),
    'cases_open', (select count(*) from order_cases where status in ('open','replied','escalated')),
    'deletions', (select count(*) from deletion_requests where not done),
    'orders_7d', (select count(*) from orders where created_at > now() - interval '7 days'),
    'delivered_7d', (select count(*) from orders where status = 'delivered' and delivered_at > now() - interval '7 days'),
    'views_7d', (select count(*) from store_events where kind = 'view' and created_at > now() - interval '7 days'),
    'founder_taken', (select count(*) from stores where plan = 'founder')
  );
end $function$;

CREATE OR REPLACE FUNCTION public.audit_admin()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare n jsonb; o jsonb; d jsonb;
begin
  if not public.admin_can('any') then return coalesce(new, old); end if;
  n := case when tg_op = 'DELETE' then null else to_jsonb(new) end;
  o := case when tg_op = 'INSERT' then null else to_jsonb(old) end;
  if tg_op = 'UPDATE' then
    select jsonb_object_agg(key, value) into d from jsonb_each(n) where o->key is distinct from value and key not in ('updated_at');
    if d is null then return new; end if;
  elsif tg_op = 'INSERT' then d := n - 'about' - 'details';
  else d := jsonb_build_object('name', o->'name');
  end if;
  insert into public.admin_log (admin_id, action, target, details)
  values (auth.uid(), tg_table_name || '.' || lower(tg_op), coalesce(n->>'id', o->>'id', n->>'store_id', o->>'store_id'), d);
  return coalesce(new, old);
end $function$;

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
    elsif (to_jsonb(new) - array['mode','closed_until','notice','updated_at','level','boost']) is distinct from (to_jsonb(old) - array['mode','closed_until','notice','updated_at','level','boost']) then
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

drop policy if exists stores_owner_read on public.stores;
create policy stores_owner_read on public.stores for select to authenticated
  using ((owner_id = auth.uid()) OR public.can(id, 'any'));
drop policy if exists stores_owner_update on public.stores;
create policy stores_owner_update on public.stores for update to authenticated
  using ((owner_id = auth.uid()) OR public.can(id, 'store') OR public.can(id, 'orders'))
  with check ((owner_id = auth.uid()) OR public.can(id, 'store') OR public.can(id, 'orders'));
drop policy if exists loc_owner on public.store_locations;
create policy loc_owner on public.store_locations for all to authenticated
  using (((public.can(store_locations.store_id, 'store')) OR is_admin()))
  with check (((public.can(store_locations.store_id, 'store')) OR is_admin()));
drop policy if exists partners_admin_all on public.partners;
create policy partners_admin_all on public.partners for all to authenticated
  using (public.admin_can('content'))
  with check (public.admin_can('content'));
drop policy if exists products_owner on public.products;
create policy products_owner on public.products for all to authenticated
  using ((public.can(products.store_id, 'products')))
  with check ((public.can(products.store_id, 'products')));
drop policy if exists orders_owner_read on public.orders;
create policy orders_owner_read on public.orders for select to authenticated
  using (((public.can(orders.store_id, 'orders') OR public.can(orders.store_id, 'finance') OR public.can(orders.store_id, 'reviews')) OR public.admin_can('orders')));
drop policy if exists license_read on public.license_requests;
create policy license_read on public.license_requests for select to authenticated
  using ((public.admin_can('stores') OR (EXISTS ( SELECT 1
   FROM stores s
  WHERE ((s.id = license_requests.store_id) AND (s.owner_id = auth.uid()))))));
drop policy if exists reports_admin on public.reports;
create policy reports_admin on public.reports for all to authenticated
  using (public.admin_can('support'))
  with check (public.admin_can('support'));
drop policy if exists partners_admin on public.partner_applications;
create policy partners_admin on public.partner_applications for all to authenticated
  using (public.admin_can('content'))
  with check (public.admin_can('content'));
drop policy if exists media_update on storage.objects;
create policy media_update on storage.objects for update to authenticated
  using (((bucket_id = 'media'::text) AND ((storage.foldername(name))[1] = public.media_store_id())));
drop policy if exists media_delete on storage.objects;
create policy media_delete on storage.objects for delete to authenticated
  using (((bucket_id = 'media'::text) AND (((storage.foldername(name))[1] = public.media_store_id()) OR public.admin_can('content'))));
drop policy if exists licenses_read on storage.objects;
create policy licenses_read on storage.objects for select to authenticated
  using (((bucket_id = 'licenses'::text) AND (((storage.foldername(name))[1] = my_store_id()) OR public.admin_can('stores'))));
drop policy if exists blocks_owner_read on public.store_blocks;
create policy blocks_owner_read on public.store_blocks for select to authenticated
  using (((public.can(store_blocks.store_id, 'orders')) OR is_admin()));
drop policy if exists blocks_owner_delete on public.store_blocks;
create policy blocks_owner_delete on public.store_blocks for delete to authenticated
  using (((public.can(store_blocks.store_id, 'orders')) OR is_admin()));
drop policy if exists profile_self_read on public.customer_profiles;
create policy profile_self_read on public.customer_profiles for select to authenticated
  using (((user_id = auth.uid()) OR public.admin_can('support')));
drop policy if exists reviews_owner on public.reviews;
create policy reviews_owner on public.reviews for select to authenticated
  using (((public.can(reviews.store_id, 'reviews')) OR public.admin_can('support')));
drop policy if exists cases_read on public.order_cases;
create policy cases_read on public.order_cases for select to authenticated
  using (((public.can(order_cases.store_id, 'reviews') OR public.can(order_cases.store_id, 'orders')) OR public.admin_can('orders')));
drop policy if exists media_write on storage.objects;
create policy media_write on storage.objects for insert to authenticated
  with check (((bucket_id = 'media'::text) AND (((storage.foldername(name))[1] = public.media_store_id()) OR (((storage.foldername(name))[1] = 'partners'::text) AND public.admin_can('content')))));
drop policy if exists posts_public on public.posts;
create policy posts_public on public.posts for select to anon,authenticated
  using (((status = 'published'::text) OR public.admin_can('content')));
drop policy if exists posts_admin on public.posts;
create policy posts_admin on public.posts for all to authenticated
  using (public.admin_can('content'))
  with check (public.admin_can('content'));
drop policy if exists comments_public on public.post_comments;
create policy comments_public on public.post_comments for select to anon,authenticated
  using (((NOT hidden) OR public.admin_can('support')));
drop policy if exists comments_own_delete on public.post_comments;
create policy comments_own_delete on public.post_comments for delete to authenticated
  using (((user_id = auth.uid()) OR public.admin_can('support')));
drop policy if exists tickets_read on public.tickets;
create policy tickets_read on public.tickets for select to authenticated
  using ((public.admin_can('support') OR (user_id = auth.uid()) OR public.can(tickets.store_id, 'reviews')));
drop policy if exists ticket_messages_read on public.ticket_messages;
create policy ticket_messages_read on public.ticket_messages for select to authenticated
  using ((EXISTS ( SELECT 1
   FROM (tickets t
     LEFT JOIN stores s ON ((s.id = t.store_id)))
  WHERE ((t.id = ticket_messages.ticket_id) AND ((t.user_id = auth.uid()) OR public.can(t.store_id, 'reviews') OR public.admin_can('support'))))));
drop policy if exists partners_public on public.partners;
create policy partners_public on public.partners for select to authenticated
  using (((is_active AND (public.staff_store('any') IS NOT NULL)) OR public.admin_can('content')));
drop policy if exists invoices_read on public.invoices;
create policy invoices_read on public.invoices for select to authenticated
  using ((public.admin_can('finance') OR (public.can(invoices.store_id, 'finance') OR (created_by = auth.uid() AND public.can(invoices.store_id, 'sell')))));
drop policy if exists fin_entries_read on public.fin_entries;
create policy fin_entries_read on public.fin_entries for select to authenticated
  using ((public.admin_can('finance') OR (public.can(fin_entries.store_id, 'finance'))));
drop policy if exists returns_read on public.returns;
create policy returns_read on public.returns for select to authenticated
  using ((public.admin_can('finance') OR (customer_user = auth.uid()) OR (public.can(returns.store_id, 'finance'))));
drop policy if exists fin_counts_read on public.fin_counts;
create policy fin_counts_read on public.fin_counts for select to authenticated
  using ((public.admin_can('finance') OR (public.can(fin_counts.store_id, 'finance'))));
drop policy if exists credit_notes_read on public.credit_notes;
create policy credit_notes_read on public.credit_notes for select to authenticated
  using ((public.admin_can('finance') OR (public.can(credit_notes.store_id, 'finance'))));

drop policy if exists stores_pstaff_read on public.stores;
create policy stores_pstaff_read on public.stores for select to authenticated using (public.admin_can('any'));
drop policy if exists stores_pstaff_update on public.stores;
create policy stores_pstaff_update on public.stores for update to authenticated using (public.admin_can('stores')) with check (public.admin_can('stores'));
drop policy if exists products_pstaff_read on public.products;
create policy products_pstaff_read on public.products for select to authenticated using (public.admin_can('stores') or public.admin_can('support'));

do $$ begin
  if to_regclass('cron.job') is not null then
    perform cron.unschedule(jobid) from cron.job where jobname = 'souq-log-prune';
    perform cron.schedule('souq-log-prune', '40 22 * * 5', $c$delete from public.store_log where at < now() - interval '1 year'$c$);
  end if;
end $$;
commit;
select 'v45 ok' as "النتيجة", (select count(*) from public.admin_users where perms is null) as "مالكين المنصة", (select count(*) from public.invoices) as "الفواتير";
notify pgrst, 'reload schema';
