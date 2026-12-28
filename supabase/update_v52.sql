-- ============================================================
-- سوق المشاريع · تحديث 52
-- حساب الشريك ولوحة شركة التوصيل: الشحنات، الأسعار، رابط السايق، والحساب مع المتاجر
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.ref_ticket(bigint,int)') is null then raise exception 'شغّل update_v51.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v52'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v52-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v52-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v52-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v52-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'refs'), '{}') from public.orders o
  union all select 'v52-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v52-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;





-- ---------- 1) حساب الشريك ----------
alter table public.partners add column if not exists rates jsonb not null default '{}';        -- {"دبي": 25}
alter table public.partners add column if not exists takes boolean not null default false;     -- يستقبل طلبات الحين
alter table public.partners add column if not exists return_fee numeric(8,2) not null default 0;
alter table public.partners add column if not exists ship_note text;
create table if not exists public.partner_accounts (partner_id bigint primary key references public.partners(id) on delete cascade, user_id uuid not null unique references auth.users(id) on delete cascade, at timestamptz not null default now());
create table if not exists public.partner_claims (partner_id bigint primary key references public.partners(id) on delete cascade, code text not null unique, created_at timestamptz not null default now());
alter table public.partner_accounts enable row level security; alter table public.partner_claims enable row level security;
revoke all on public.partner_accounts, public.partner_claims from public, anon, authenticated;
alter table public.staff add column if not exists partner_id bigint references public.partners(id) on delete cascade;
alter table public.staff drop constraint if exists staff_scope_check; alter table public.staff add constraint staff_scope_check check (scope in ('store', 'platform', 'partner'));
alter table public.staff drop constraint if exists staff_check; alter table public.staff add constraint staff_check check ((scope = 'store') = (store_id is not null) and (scope = 'partner') = (partner_id is not null));
alter table public.notify_queue drop constraint if exists notify_queue_aud_check; alter table public.notify_queue add constraint notify_queue_aud_check check (aud in ('user', 'store', 'admins', 'order', 'partner'));

create or replace function public.my_partner(p_perm text) returns bigint language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce((select partner_id from public.partner_accounts where user_id = auth.uid()),
    (select partner_id from public.staff where scope = 'partner' and user_id = auth.uid() and status = 'active' and (p_perm = 'any' or p_perm = any(perms)) limit 1)) $$;
-- صاحب الحساب بس
create or replace function public.partner_owner() returns bigint language sql stable security definer set search_path = public, pg_temp as $$
  select partner_id from public.partner_accounts where user_id = auth.uid() $$;
drop policy if exists staff_read on public.staff;
create policy staff_read on public.staff for select to authenticated using (user_id = auth.uid() or (scope = 'platform' and public.is_admin())
  or (scope = 'store' and exists (select 1 from public.stores s where s.id = staff.store_id and s.owner_id = auth.uid())) or (scope = 'partner' and partner_id = public.partner_owner()));

-- رابط الحساب من الإدارة
create or replace function public.admin_partner_link(p_id bigint) returns jsonb language plpgsql security definer set search_path = public, extensions, pg_temp as $$
declare p public.partners; c text; em text;
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into p from public.partners where id = p_id; if not found then raise exception 'not_found'; end if;
  select u.email into em from public.partner_accounts a join auth.users u on u.id = a.user_id where a.partner_id = p_id;
  if em is not null then return jsonb_build_object('email', em); end if;
  if p.kind not in ('delivery', 'courier') then return jsonb_build_object('soon', true); end if;
  insert into public.partner_claims (partner_id, code) values (p_id, encode(extensions.gen_random_bytes(12), 'hex')) on conflict (partner_id) do nothing;
  select code into c from public.partner_claims where partner_id = p_id;
  return jsonb_build_object('code', c);
end $$;
create or replace function public.admin_partner_unlink(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if exists (select 1 from public.shipments where partner_id = p_id and status in ('sent','accepted','picked','failed')) then raise exception 'partner_busy'; end if;
  delete from public.partner_accounts where partner_id = p_id; delete from public.partner_claims where partner_id = p_id;
  update public.staff set status = 'stopped', stopped_at = now() where partner_id = p_id and status <> 'stopped';
  update public.partners set takes = false where id = p_id;
end $$;
-- p_ok = false: يشوف اسم الشركة بس قبل ما يوافق
create or replace function public.partner_claim(p_code text, p_ok boolean default false) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare c public.partner_claims; n text;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if (select count(*) from public.find_tries where k = 'c' || auth.uid() and at > now() - interval '1 hour') >= 10 then raise exception 'too_many_tries'; end if;
  select * into c from public.partner_claims where code = lower(trim(p_code));
  if not found then insert into public.find_tries (k) values ('c' || auth.uid()); return null; end if;
  select name into n from public.partners where id = c.partner_id;
  if not coalesce(p_ok, false) then return n; end if;
  if exists (select 1 from public.staff where user_id = auth.uid() and status = 'active') or exists (select 1 from public.partner_accounts where user_id = auth.uid()) then raise exception 'staff_busy'; end if;
  insert into public.partner_accounts (partner_id, user_id) values (c.partner_id, auth.uid());
  delete from public.partner_claims where partner_id = c.partner_id;
  perform public.notify('admins', null, 'شريك فتح لوحته: ' || n, null, '/admin/partners', 'partner-acc-' || c.partner_id);
  return n;
end $$;

-- ---------- 2) الشحنات ----------
create table if not exists public.partner_settles (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id), store_id bigint references public.stores(id) on delete set null,
  amount numeric(12,2) not null, n int not null, method text not null, note text, status text not null default 'sent' check (status in ('sent', 'ok', 'disputed')), reply text, at timestamptz not null default now(), done_at timestamptz, by_user uuid);
create table if not exists public.shipments (id uuid primary key default gen_random_uuid(), order_id uuid not null references public.orders(id) on delete cascade, store_id bigint references public.stores(id) on delete set null, partner_id bigint not null references public.partners(id),
  status text not null default 'sent' check (status in ('sent', 'accepted', 'picked', 'failed', 'delivered', 'returned', 'rejected', 'cancelled')), region text not null, price numeric(8,2) not null, return_fee numeric(8,2) not null default 0,
  collect numeric(12,2) not null default 0, collected numeric(12,2), charge numeric(8,2), note text, driver_name text, driver_phone text, reason text, tries int not null default 0,
  prev_info jsonb, sent_at timestamptz not null default now(), accepted_at timestamptz, picked_at timestamptz, closed_at timestamptz, reminded_at timestamptz, told_at timestamptz, settle_id bigint references public.partner_settles(id) on delete set null);
create unique index if not exists shipments_live on public.shipments (order_id) where status in ('sent', 'accepted', 'picked', 'failed');
create index if not exists shipments_partner on public.shipments (partner_id, status, sent_at desc);
create index if not exists shipments_order on public.shipments (order_id);
create table if not exists public.ship_keys (ship_id uuid primary key references public.shipments(id) on delete cascade, key text not null unique);
alter table public.shipments enable row level security; alter table public.partner_settles enable row level security; alter table public.ship_keys enable row level security;
revoke all on public.shipments, public.partner_settles, public.ship_keys from public, anon, authenticated;
grant select on public.shipments, public.partner_settles to authenticated;
drop policy if exists shipments_read on public.shipments;
create policy shipments_read on public.shipments for select to authenticated using (public.can(store_id, 'orders') or public.can(store_id, 'finance') or public.admin_can('orders') or public.admin_can('finance'));
drop policy if exists settles_read on public.partner_settles;
create policy settles_read on public.partner_settles for select to authenticated using (public.can(store_id, 'finance') or public.admin_can('finance'));

-- شركات التوصيل اللي تقدر تاخذ هذا الطلب، بأسعارها
create or replace function public.ship_offers(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare o public.orders; em text;
begin
  select * into o from public.orders where id = p_order; if not found or not public.can(o.store_id, 'orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select emirate into em from public.stores where id = o.store_id;
  return coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'logo', p.logo_url, 'kind', p.kind, 'price', (p.rates->>o.customer_emirate)::numeric, 'return_fee', p.return_fee, 'note', p.ship_note, 'done',
      (select count(*) from public.shipments h where h.partner_id = p.id and h.status = 'delivered')) order by (p.rates->>o.customer_emirate)::numeric, p.id)
    from public.partners p where p.is_active and p.takes and p.kind in ('delivery', 'courier') and p.rates ? o.customer_emirate and (cardinality(p.emirates) = 0 or em = any(p.emirates))
      and exists (select 1 from public.partner_accounts a where a.partner_id = p.id)), '[]');
end $$;
create or replace function public.ship_send(p_order uuid, p_partner bigint, p_collect numeric, p_price numeric, p_note text default null) returns uuid language plpgsql security definer set search_path = public, pg_temp as $$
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
  if p_collect is null or p_collect < 0 or p_collect > coalesce(o.subtotal, 0) + coalesce(o.delivery_fee, 0) + 1000 then raise exception 'bad_amount'; end if;
  insert into public.shipments (order_id, store_id, partner_id, region, price, return_fee, collect, note)
  values (o.id, o.store_id, p.id, o.customer_emirate, (p.rates->>o.customer_emirate)::numeric, p.return_fee, round(p_collect, 2), left(nullif(trim(coalesce(p_note, '')), ''), 200)) returning id into v;
  perform public.notify('partner', p.id::text, 'طلب توصيل جديد', (select name from public.stores where id = o.store_id) || ' إلى ' || o.customer_emirate, '/partner#ship', 'ship-' || v);
  select * into f from public.staff where scope = 'store' and store_id = o.store_id and user_id = auth.uid() and status = 'active';
  if found then insert into public.store_log (store_id, user_id, who, action, ref) values (o.store_id, auth.uid(), f.name, 'أرسل الطلب لشركة ' || p.name, o.number); end if;
  return v;
end $$;
create or replace function public.ship_cancel(p_id uuid) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare h public.shipments;
begin
  select * into h from public.shipments where id = p_id for update; if not found or not public.can(h.store_id, 'orders') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if h.status not in ('sent', 'accepted') then raise exception 'ship_late'; end if;
  update public.shipments set status = 'cancelled', closed_at = now(), reason = 'المتجر ألغى' where id = h.id;
  delete from public.ship_keys where ship_id = h.id;
  perform public.notify('partner', h.partner_id::text, 'المتجر ألغى طلب التوصيل', (select number from public.orders where id = h.order_id), '/partner#ship', 'ship-' || h.id);
end $$;

-- كل حركة على الشحنة تمر من هني: الشركة أو السايق
create or replace function public.ship_move(p_id uuid, p_action text, p jsonb, p_driver boolean) returns void language plpgsql security definer set search_path = public, extensions, pg_temp as $$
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
    update public.shipments set status = 'picked', picked_at = now(), tries = tries + 1, reason = null where id = h.id;
    if o.status <> 'out' then update public.orders set status = 'out', out_at = now(), ready_at = coalesce(ready_at, now()), updated_at = now() where id = o.id;
    else perform public.notify('order', o.id::text, 'طلبك في الطريق مرة ثانية ' || o.number, null, '/track?t=' || o.token, 'order-' || o.id); end if;
    if h.status = 'accepted' then perform public.notify('store', h.store_id::text, co || ' استلمت الطلب ' || o.number, 'وهو في الطريق للعميل', '/dashboard/orders', 'ship-' || h.id); end if;
  elsif p_action = 'delivered' and h.status = 'picked' then
    amt := round((p->>'amount')::numeric, 2);
    if amt is null or amt < 0 or amt > 100000 then raise exception 'bad_amount'; end if;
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
end $$;
create or replace function public.ship_act(p_id uuid, p_action text, p jsonb default '{}') returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not exists (select 1 from public.shipments where id = p_id and partner_id = public.my_partner('ship')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  perform public.ship_move(p_id, p_action, p, false);
end $$;

-- المتجر حرّك الطلب بنفسه: الشحنة تمشي معه
create or replace function public.trg_ship_sync() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare h public.shipments;
begin
  if current_setting('souq.ship', true) = 'on' or new.status = old.status then return null; end if;
  select * into h from public.shipments where order_id = new.id and status in ('sent', 'accepted', 'picked', 'failed') for update; if not found then return null; end if;
  if new.status = 'out' and h.status = 'accepted' then update public.shipments set status = 'picked', picked_at = now(), tries = tries + 1 where id = h.id; return null; end if;
  if new.status not in ('out', 'delivered', 'cancelled', 'declined', 'no_show') then return null; end if;
  if h.status in ('sent', 'accepted') then update public.shipments set status = 'cancelled', closed_at = now(), reason = 'المتجر كمّل الطلب بنفسه' where id = h.id;
  else update public.shipments set status = case when new.status = 'delivered' then 'delivered' else 'returned' end, collected = 0, charge = 0, closed_at = now(), reason = 'المتجر أقفل الطلب بنفسه' where id = h.id; end if;
  delete from public.ship_keys where ship_id = h.id;
  perform public.notify('partner', h.partner_id::text, 'المتجر أقفل الطلب ' || new.number, 'ما عاد يحتاج توصيل منكم', '/partner#ship', 'ship-' || h.id);
  return null;
end $$;
drop trigger if exists ship_sync on public.orders;
create trigger ship_sync after update of status on public.orders for each row execute function public.trg_ship_sync();
-- الشركة طلعت من الطلب: معلومات التوصيل ترجع مثل ما كانت، والعميل ما يشوف اسمها
create or replace function public.trg_ship_undo() returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.status in ('rejected', 'cancelled', 'returned') and old.status in ('accepted', 'picked', 'failed') then
    perform set_config('souq.sys', 'on', true);
    update public.orders set delivery_info = new.prev_info where id = new.order_id;
  end if;
  return null;
end $$;
drop trigger if exists ship_undo on public.shipments;
create trigger ship_undo after update of status on public.shipments for each row execute function public.trg_ship_undo();
create or replace function public.ship_tick() returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare h record;
begin
  for h in select s.*, o.number, p.name co from public.shipments s join public.orders o on o.id = s.order_id join public.partners p on p.id = s.partner_id where s.status = 'sent' and s.sent_at < now() - interval '30 minutes' for update of s skip locked loop
    if h.sent_at < now() - interval '12 hours' then
      update public.shipments set status = 'cancelled', closed_at = now(), reason = 'ما ردت الشركة خلال 12 ساعة' where id = h.id;
      perform public.notify('store', h.store_id::text, h.co || ' ما ردت على توصيل ' || h.number, 'انلغى طلب التوصيل، اختر شركة ثانية', '/dashboard/orders', 'ship-' || h.id);
    elsif h.told_at is null and h.sent_at < now() - interval '2 hours' then
      update public.shipments set told_at = now() where id = h.id;
      perform public.notify('store', h.store_id::text, h.co || ' ما ردت للحين على ' || h.number, 'تقدر تلغي وتختار غيرها', '/dashboard/orders', 'ship-' || h.id);
    elsif h.reminded_at is null then
      update public.shipments set reminded_at = now() where id = h.id;
      perform public.notify('partner', h.partner_id::text, 'تذكير: طلب توصيل ينتظر ردك', h.number, '/partner#ship', 'ship-' || h.id);
    end if;
  end loop;
end $$;

-- ---------- 3) لوحة الشركة ----------
create or replace function public.partner_home() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('p', to_jsonb(p) - 'application_id', 'owner', public.partner_owner() = p.id,
    'perms', (select to_jsonb(perms) from public.staff where scope = 'partner' and user_id = auth.uid() and status = 'active' and partner_id = p.id limit 1),
    'new', (select count(*) from public.shipments where partner_id = p.id and status = 'sent'),
    'live', (select count(*) from public.shipments where partner_id = p.id and status in ('accepted', 'picked', 'failed')),
    'month', (select count(*) from public.shipments where partner_id = p.id and status = 'delivered' and closed_at >= date_trunc('month', now() at time zone 'Asia/Dubai') at time zone 'Asia/Dubai'))
  from public.partners p where p.id = public.my_partner('any') $$;
create or replace function public.partner_save(p jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('rates'); own boolean; r jsonb := '{}'; k text; v text;
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if; own := public.partner_owner() = pid;
  if p ? 'rates' then
    for k, v in select * from jsonb_each_text(p->'rates') loop
      if k not in ('أبوظبي', 'العين', 'الغربية', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة') then raise exception 'bad_input'; end if;
      if v !~ '^[0-9]{1,4}([.][0-9]+)?$' or v::numeric > 2000 then raise exception 'bad_amount'; end if;
      r := r || jsonb_build_object(k, round(v::numeric, 2));
    end loop;
    if coalesce((p->>'takes')::boolean, false) and r = '{}'::jsonb then raise exception 'rates_required'; end if;
    if coalesce((p->>'return_fee')::numeric, 0) not between 0 and 2000 then raise exception 'bad_amount'; end if;
    update public.partners set rates = r, takes = coalesce((p->>'takes')::boolean, false), return_fee = coalesce((p->>'return_fee')::numeric, 0), ship_note = left(nullif(trim(coalesce(p->>'ship_note', '')), ''), 200),
      emirates = coalesce(array(select e from jsonb_array_elements_text(p->'emirates') e where e in ('أبوظبي', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة')), '{}'), updated_at = now() where id = pid;
  end if;
  if p ? 'about' then
    if not own then raise exception 'not_allowed' using errcode = '42501'; end if;
    if coalesce(p->>'whatsapp', '') <> '' and p->>'whatsapp' !~ '^[0-9]{9,15}$' then raise exception 'bad_whatsapp'; end if;
    update public.partners set about = left(nullif(trim(p->>'about'), ''), 600), services = left(nullif(trim(coalesce(p->>'services', '')), ''), 300), phone = left(nullif(trim(coalesce(p->>'phone', '')), ''), 20),
      whatsapp = nullif(p->>'whatsapp', ''), website = left(nullif(trim(coalesce(p->>'website', '')), ''), 120), instagram = left(nullif(trim(coalesce(p->>'instagram', '')), ''), 60), updated_at = now() where id = pid;
  end if;
end $$;
-- بيانات العميل تطلع بعد القبول بس، وتختفي بعد 7 أيام من الإقفال
create or replace function public.partner_ships(p_tab text) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(x order by ord), '[]') from (
    select row_number() over (order by case when p_tab = 'done' then h.closed_at end desc nulls last, case h.status when 'failed' then 0 else 1 end, coalesce(o.delivery_date::timestamptz, o.due_at, h.sent_at)) ord, jsonb_build_object(
      'id', h.id, 'status', h.status, 'number', o.number, 'region', h.region, 'price', h.price, 'return_fee', h.return_fee, 'collect', h.collect, 'collected', h.collected, 'note', h.note, 'reason', h.reason, 'tries', h.tries,
      'sent_at', h.sent_at, 'picked_at', h.picked_at, 'closed_at', h.closed_at, 'due_at', o.due_at, 'delivery_date', o.delivery_date, 'info', o.delivery_info - 'co', 'order_status', o.status,
      'items', (select jsonb_agg(jsonb_build_object('name', i->>'name', 'qty', i->'qty', 'opt', i->>'opt')) from jsonb_array_elements(o.items) i),
      'store', jsonb_build_object('name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'emirate', s.emirate, 'area', s.area, 'lat', case when h.status <> 'sent' then l.lat end, 'lng', case when h.status <> 'sent' then l.lng end, 'loc_note', case when h.status <> 'sent' then l.note end),
      'driver', h.driver_name, 'driver_phone', h.driver_phone, 'key', case when h.status in ('accepted', 'picked', 'failed') then (select key from public.ship_keys where ship_id = h.id) end,
      'customer', case when h.status in ('accepted', 'picked', 'failed') or (h.status in ('delivered', 'returned') and h.closed_at > now() - interval '7 days')
        then jsonb_build_object('name', o.customer_name, 'phone', o.customer_whatsapp, 'area', o.customer_area, 'location', o.customer_location) end) x
    from public.shipments h join public.orders o on o.id = h.order_id left join public.stores s on s.id = h.store_id left join public.store_locations l on l.store_id = h.store_id
    where h.partner_id = public.my_partner('ship') and case p_tab when 'new' then h.status = 'sent' when 'live' then h.status in ('accepted', 'picked', 'failed') else h.status in ('delivered', 'returned', 'rejected', 'cancelled') and h.sent_at > now() - interval '120 days' end
    order by ord limit 200) z $$;

-- ---------- 4) السايق: رابط بدون حساب، ويقفل بعد التسليم ----------
create or replace function public.driver_page(p_key text) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('status', h.status, 'number', o.number, 'co', p.name, 'co_phone', coalesce(p.whatsapp, p.phone), 'driver', h.driver_name, 'reason', h.reason) || case when h.status in ('accepted', 'picked', 'failed') then jsonb_build_object(
      'collect', h.collect, 'note', h.note, 'region', h.region, 'due_at', o.due_at, 'delivery_date', o.delivery_date, 'info', o.delivery_info - 'co', 'items', (select jsonb_agg(jsonb_build_object('name', i->>'name', 'qty', i->'qty', 'opt', i->>'opt')) from jsonb_array_elements(o.items) i),
      'store', jsonb_build_object('name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'emirate', s.emirate, 'area', s.area, 'lat', l.lat, 'lng', l.lng, 'loc_note', l.note),
      'customer', jsonb_build_object('name', o.customer_name, 'phone', o.customer_whatsapp, 'area', o.customer_area, 'location', o.customer_location)) else '{}'::jsonb end
  from public.ship_keys k join public.shipments h on h.id = k.ship_id join public.orders o on o.id = h.order_id join public.partners p on p.id = h.partner_id left join public.stores s on s.id = h.store_id left join public.store_locations l on l.store_id = h.store_id
  where k.key = p_key $$;
create or replace function public.driver_act(p_key text, p_action text, p jsonb default '{}') returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare v uuid;
begin
  select ship_id into v from public.ship_keys where key = p_key; if v is null then raise exception 'link_gone'; end if;
  if p_action not in ('picked', 'delivered', 'failed') then raise exception 'bad_input'; end if;
  perform public.ship_move(v, p_action, p, true);
end $$;

-- ---------- 5) الحساب بين الشركة والمتجر: المبلغ = اللي حصّله السايق ناقص أجرة التوصيل ----------
create or replace function public.partner_money() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'stores', (select coalesce(jsonb_agg(x order by abs((x->>'net')::numeric) desc), '[]') from (select jsonb_build_object('id', h.store_id, 'name', s.name, 'phone', coalesce(s.whatsapp, s.phone), 'n', count(*), 'collected', sum(coalesce(h.collected, 0)), 'charge', sum(coalesce(h.charge, 0)), 'net', sum(coalesce(h.collected, 0) - coalesce(h.charge, 0)),
        'list', jsonb_agg(jsonb_build_object('number', o.number, 'at', h.closed_at, 'status', h.status, 'collected', h.collected, 'charge', h.charge) order by h.closed_at desc)) x
      from public.shipments h join public.stores s on s.id = h.store_id join public.orders o on o.id = h.order_id
      where h.partner_id = public.my_partner('money') and h.status in ('delivered', 'returned') and h.settle_id is null and (coalesce(h.collected, 0) <> 0 or coalesce(h.charge, 0) <> 0) group by h.store_id, s.name, s.whatsapp, s.phone) q),
    'settles', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'store', s.name, 'amount', t.amount, 'n', t.n, 'method', t.method, 'note', t.note, 'status', t.status, 'reply', t.reply, 'at', t.at) order by t.id desc), '[]')
      from (select * from public.partner_settles where partner_id = public.my_partner('money') order by id desc limit 60) t left join public.stores s on s.id = t.store_id)) $$;
create or replace function public.partner_settle(p_store bigint, p_net numeric, p_method text, p_note text default null) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('money'); ids uuid[]; net numeric; v bigint;
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_method not in ('كاش', 'تحويل بنكي') then raise exception 'bad_input'; end if;
  perform 1 from public.shipments where partner_id = pid and store_id = p_store and status in ('delivered', 'returned') and settle_id is null for update;
  select array_agg(id), coalesce(sum(coalesce(collected, 0) - coalesce(charge, 0)), 0) into ids, net from public.shipments
    where partner_id = pid and store_id = p_store and status in ('delivered', 'returned') and settle_id is null and (coalesce(collected, 0) <> 0 or coalesce(charge, 0) <> 0);
  if ids is null then raise exception 'nothing_due'; end if;
  if net is distinct from round(p_net, 2) then raise exception 'net_changed'; end if;   -- انضافت شحنة وهو يشوف الصفحة
  insert into public.partner_settles (partner_id, store_id, amount, n, method, note, by_user) values (pid, p_store, net, cardinality(ids), p_method, left(nullif(trim(coalesce(p_note, '')), ''), 120), auth.uid()) returning id into v;
  update public.shipments set settle_id = v where id = any(ids);
  perform public.notify('store', p_store::text, (select name from public.partners where id = pid) || case when net >= 0 then ' حولت لك ' || net || ' درهم' else ' سجّلت إنك دفعت ' || -net || ' درهم' end, 'أكّد من المالية', '/dashboard/finance', 'settle-' || v);
  return v;
end $$;
create or replace function public.store_ship_money(p_store bigint) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.can(p_store, 'finance') or public.admin_can('finance') then jsonb_build_object(
    'due', (select coalesce(jsonb_agg(x), '[]') from (select jsonb_build_object('id', p.id, 'name', p.name, 'whatsapp', p.whatsapp, 'n', count(*), 'net', sum(coalesce(h.collected, 0) - coalesce(h.charge, 0)), 'since', min(h.closed_at)) x
      from public.shipments h join public.partners p on p.id = h.partner_id where h.store_id = p_store and h.status in ('delivered', 'returned') and h.settle_id is null and (coalesce(h.collected, 0) <> 0 or coalesce(h.charge, 0) <> 0) group by p.id, p.name, p.whatsapp) q),
    'settles', (select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'name', p.name, 'whatsapp', p.whatsapp, 'amount', t.amount, 'n', t.n, 'method', t.method, 'note', t.note, 'status', t.status, 'at', t.at, 'orders', (select string_agg(o.number, '، ' order by o.number) from public.shipments h join public.orders o on o.id = h.order_id where h.settle_id = t.id)) order by t.id desc), '[]')
      from (select * from public.partner_settles where store_id = p_store order by id desc limit 20) t join public.partners p on p.id = t.partner_id)) end $$;
create or replace function public.settle_reply(p_id bigint, p_ok boolean, p_note text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare t public.partner_settles;
begin
  select * into t from public.partner_settles where id = p_id for update; if not found or not public.can(t.store_id, 'finance') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if t.status <> 'sent' then raise exception 'bad_transition'; end if;
  if p_ok then
    update public.partner_settles set status = 'ok', done_at = now() where id = t.id;
    -- الفلوس وصلت: السندات تدخل الصندوق أو البنك من اليوم
    perform set_config('souq.sys', 'on', true);
    update public.fin_entries set method = t.method, created_at = now(), note = left(coalesce(note, '') || ' · وصل مع تسوية ' || t.id, 200) where store_id = t.store_id and method = 'مع شركة التوصيل' and status = 'ok' and created_at <= t.at
      and ((kind = 'receipt' and order_id in (select order_id from public.shipments where settle_id = t.id and status = 'delivered'))
        or (kind = 'payment' and party = left((select name from public.partners where id = t.partner_id), 80) and order_id in (select order_id from public.shipments where settle_id = t.id)));
    perform public.notify('partner', t.partner_id::text, 'المتجر أكّد الحساب ✓', (select name from public.stores where id = t.store_id) || ' · ' || abs(t.amount) || ' درهم', '/partner#money', 'settle-' || t.id);
  else
    if char_length(trim(coalesce(p_note, ''))) < 3 then raise exception 'reason_required'; end if;
    update public.partner_settles set status = 'disputed', reply = left(trim(p_note), 200), done_at = now() where id = t.id;
    update public.shipments set settle_id = null where settle_id = t.id;
    perform public.notify('partner', t.partner_id::text, 'المتجر يقول الحساب مب صحيح', left(trim(p_note), 120), '/partner#money', 'settle-' || t.id);
  end if;
end $$;
do $$ declare r record; begin
  for r in select p.oid::regprocedure g, proname from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('my_partner','partner_owner','admin_partner_link','admin_partner_unlink','partner_claim','ship_offers','ship_send','ship_cancel','ship_move','ship_act','trg_ship_sync','trg_ship_undo','ship_tick',
    'partner_home','partner_save','partner_ships','driver_page','driver_act','partner_money','partner_settle','store_ship_money','settle_reply') loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.g);
    if r.proname in ('driver_page', 'driver_act') then execute format('grant execute on function %s to anon, authenticated', r.g);
    elsif r.proname not in ('ship_move', 'trg_ship_sync', 'trg_ship_undo', 'ship_tick') then execute format('grant execute on function %s to authenticated', r.g); end if;
  end loop;
end $$;

-- ---------- 6) الموظفين والتنبيهات والطلب ----------
CREATE OR REPLACE FUNCTION public.staff_save(p_id bigint, p_scope text, p_name text, p_email text, p_perms text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare pid bigint; sid bigint; f public.staff; em text := lower(trim(coalesce(p_email, ''))); ok text[];
begin
  if p_scope = 'store' then
    select id into sid from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;   -- المالك بس
    if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
    ok := array['orders','products','sell','finance','reviews','store'];
  elsif p_scope = 'platform' then
    if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
    ok := array['support','stores','orders','finance','content'];
  elsif p_scope = 'partner' then
    select partner_id into pid from public.partner_accounts where user_id = auth.uid();   -- صاحب حساب الشريك بس
    if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
    ok := array['ship','rates','money'];
  else raise exception 'bad_input'; end if;
  if coalesce(cardinality(p_perms), 0) = 0 then raise exception 'perms_required'; end if;
  if not p_perms <@ ok then raise exception 'bad_input'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'name_required'; end if;
  if p_id is not null then
    update public.staff set name = left(trim(p_name), 60), perms = p_perms
     where id = p_id and scope = p_scope and store_id is not distinct from sid and partner_id is not distinct from pid and status <> 'stopped' returning * into f;
    if not found then raise exception 'not_found'; end if;
    if f.scope = 'platform' and f.status = 'active' then
      update public.admin_users set perms = p_perms, name = f.name where user_id = f.user_id and perms is not null;
    end if;
  else
    if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'bad_email'; end if;
    if em = lower(coalesce((select email from auth.users where id = auth.uid()), '')) then raise exception 'staff_self'; end if;
    if (select count(*) from public.staff where scope = p_scope and store_id is not distinct from sid and partner_id is not distinct from pid and status <> 'stopped') >= 15 then raise exception 'too_many'; end if;
    if exists (select 1 from public.staff where scope = p_scope and store_id is not distinct from sid and partner_id is not distinct from pid and email = em and status <> 'stopped') then raise exception 'staff_exists'; end if;
    insert into public.staff (scope, store_id, partner_id, email, name, perms, invited_by) values (p_scope, sid, pid, em, left(trim(p_name), 60), p_perms, auth.uid()) returning * into f;
  end if;
  return to_jsonb(f) - 'user_id' - 'invited_by';
end $function$;
CREATE OR REPLACE FUNCTION public.staff_accept(p_code text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  if exists (select 1 from public.partner_accounts where user_id = auth.uid()) then raise exception 'staff_busy'; end if;
  update public.staff set status = 'active', user_id = auth.uid(), joined_at = now() where id = f.id;
  if f.scope = 'store' then
    insert into public.store_log (store_id, user_id, who, action) values (f.store_id, auth.uid(), f.name, 'انضم للمتجر');
    perform public.notify('store', f.store_id::text, f.name || ' انضم لمتجرك', 'تقدر تعدل صلاحياته من الموظفين', '/dashboard/staff', 'staff-' || f.id);
  end if;
  if f.scope = 'partner' then perform public.notify('partner', f.partner_id::text, f.name || ' انضم لفريقك', 'تقدر تعدل صلاحياته من الموظفين', '/partner#staff', 'staff-' || f.id); end if;
  return jsonb_build_object('scope', f.scope);
end $function$;
CREATE OR REPLACE FUNCTION public.staff_stop(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare f public.staff;
begin
  select * into f from public.staff where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if not (f.user_id = auth.uid()   -- يطلع بنفسه
       or (f.scope = 'store' and exists (select 1 from public.stores where id = f.store_id and owner_id = auth.uid()))
       or (f.scope = 'partner' and exists (select 1 from public.partner_accounts where partner_id = f.partner_id and user_id = auth.uid()))
       or (f.scope = 'platform' and public.is_admin())) is true then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.staff set status = 'stopped', stopped_at = now() where id = f.id;
  if f.scope = 'platform' and f.user_id is not null then delete from public.admin_users where user_id = f.user_id and perms is not null; end if;
end $function$;
CREATE OR REPLACE FUNCTION public.my_role()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object(
    'store', (select jsonb_build_object('id', id, 'slug', slug, 'name', name, 'status', status) from public.stores where id = public.staff_store('any')),
    'staff', (select to_jsonb(f.perms) from public.staff f where f.user_id = auth.uid() and f.status = 'active' and f.scope = 'store'
                and not exists (select 1 from public.stores where owner_id = auth.uid() and status <> 'deleted') limit 1),
    'partner', (select jsonb_build_object('id', p.id, 'name', p.name, 'kind', p.kind) from public.partners p where p.id = public.my_partner('any')),
    'admin', exists (select 1 from public.admin_users where user_id = auth.uid()),
    'admin_perms', (select to_jsonb(perms) from public.admin_users where user_id = auth.uid()),
    'invites', (select coalesce(jsonb_agg(jsonb_build_object('code', f.code, 'scope', f.scope, 'store', coalesce(s.name, pr.name))), '[]')
                from public.staff f join auth.users u on u.id = auth.uid() and lower(u.email) = f.email and u.email_confirmed_at is not null
                left join public.stores s on s.id = f.store_id left join public.partners pr on pr.id = f.partner_id where f.status = 'invited'),
    'mfa_required', public.admin_requires_mfa(),
    'aal', coalesce(auth.jwt()->>'aal', 'aal1'),
    'profile', (select to_jsonb(p) - 'user_id' from public.customer_profiles p where user_id = auth.uid()))
$function$;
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
         or (q.aud = 'partner' and (p.user_id = (select user_id from public.partner_accounts where partner_id::text = q.ref)
               or p.user_id in (select f.user_id from public.staff f where f.partner_id::text = q.ref and f.status = 'active' and case split_part(coalesce(q.url, ''), '#', 2) when 'money' then 'money' when 'staff' then 'owner' else 'ship' end = any(f.perms))))
         or (q.aud = 'order' and (p.order_id::text = q.ref
               or p.user_id = (select customer_user from public.orders where id::text = q.ref)));
  end loop;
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
  if p_action in ('delivered','no_show','no_show_restock') and exists (select 1 from public.shipments where order_id = o.id and status = 'picked' and picked_at > now() - interval '12 hours') then raise exception 'with_courier'; end if;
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
CREATE OR REPLACE FUNCTION public.submit_count(p_cash numeric, p_bank numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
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
  from public.fin_entries where store_id = sid and status = 'ok' and created_at > last.counted_at and method is distinct from 'مع شركة التوصيل';   -- الفلوس اللي عند الشركة ما وصلت الصندوق للحين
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
end $function$;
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
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views', 'find_tries', 'order_keys', 'ref_files', 'ship_keys') order by 1 loop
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

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'refs' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v52-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v52-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v52 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
