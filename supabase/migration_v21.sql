-- =====================================================================
--  سوق المشاريع — تحديث قاعدة البيانات (النسخة 2.1)
--  شغّله مرة وحدة بعد schema.sql (اللي شغلته قبل).
--  آمن: ما يحذف بيانات، وتقدر تعيد تشغيله بدون مشاكل.
--  Supabase › SQL Editor › New query › الصق الملف كامل › Run
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0) المشرف يحتاج تحقق بخطوتين (رمز من تطبيق المصادقة)
--    إذا ضاع جوالك وانقفلت عن لوحة الإدارة: غيّر true إلى false تحت وشغّل السطرين.
-- ---------------------------------------------------------------------
create or replace function public.admin_requires_mfa()
returns boolean language sql immutable as $$ select true $$;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public, pg_temp as
$$ select exists (select 1 from public.admin_users where user_id = auth.uid())
          and (not public.admin_requires_mfa() or coalesce(auth.jwt()->>'aal', 'aal1') = 'aal2') $$;

-- ---------------------------------------------------------------------
-- 1) المتاجر: التوصيل، السياسات، المستوى
-- ---------------------------------------------------------------------
alter table public.stores
  add column if not exists delivers          boolean not null default true,
  add column if not exists fee_amount        numeric(10,2) check (fee_amount >= 0),
  add column if not exists free_over         numeric(10,2) check (free_over >= 0),
  add column if not exists delivery_emirates text[] not null default '{}',
  add column if not exists courier_ok        boolean not null default true,
  add column if not exists policy_cancel     text check (char_length(policy_cancel) <= 400),
  add column if not exists policy_return     text check (char_length(policy_return) <= 400),
  add column if not exists deposit_note      text check (char_length(deposit_note) <= 200),
  add column if not exists license_expires   date,
  add column if not exists orders_done       int not null default 0,
  add column if not exists orders_declined   int not null default 0,
  add column if not exists confirms_total    int not null default 0,
  add column if not exists confirms_fast     int not null default 0,
  add column if not exists rating_sum        int not null default 0,
  add column if not exists rating_count      int not null default 0,
  add column if not exists points            int not null default 0;

alter table public.stores add column if not exists level text generated always as (
  case
    when orders_done >= 50 and rating_count > 0 and rating_sum >= 4.8 * rating_count
         and orders_declined * 100 < 5 * (orders_done + orders_declined) then 'star'
    when orders_done >= 10 and confirms_fast * 10 >= confirms_total * 9 then 'trusted'
    else 'new' end) stored;

do $$ begin
  alter table public.stores add constraint stores_delivery_emirates_check
    check (delivery_emirates <@ array['أبوظبي','دبي','الشارقة','عجمان','أم القيوين','رأس الخيمة','الفجيرة']);
exception when duplicate_object then null; end $$;

alter table public.stores drop constraint if exists stores_license_status_check;
alter table public.stores add constraint stores_license_status_check
  check (license_status in ('none','pending','approved','rejected','expired'));

-- الحارس: التاجر ما يعدل حقول الإدارة ولا العدادات
create or replace function public.stores_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if new.mode <> 'closed' then new.closed_until := null; end if;
  if auth.uid() is null or public.is_admin() or current_setting('souq.sys', true) = 'on' then
    return new;
  end if;
  if new.id is distinct from old.id or new.owner_id is distinct from old.owner_id
     or new.status_reason is distinct from old.status_reason
     or new.license_status is distinct from old.license_status
     or new.license_note is distinct from old.license_note
     or new.license_expires is distinct from old.license_expires
     or new.approved_at is distinct from old.approved_at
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
end $$;

-- ---------------------------------------------------------------------
-- 2) المنتجات: المكونات، الحساسية، الخيارات، الطلب المسبق، الكمية
-- ---------------------------------------------------------------------
alter table public.products
  add column if not exists ingredients   text check (char_length(ingredients) <= 600),
  add column if not exists allergens     text[] not null default '{}',
  add column if not exists option_name   text check (char_length(option_name) <= 30),
  add column if not exists option_values text[] not null default '{}',
  add column if not exists prep_days     smallint not null default 0,
  add column if not exists stock         int;

do $$ begin
  alter table public.products add constraint products_allergens_check
    check (allergens <@ array['nuts','milk','wheat','egg','sesame','seafood','soy']);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.products add constraint products_options_check check (cardinality(option_values) <= 8);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.products add constraint products_prep_check check (prep_days between 0 and 30);
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.products add constraint products_stock_check check (stock is null or stock >= 0);
exception when duplicate_object then null; end $$;

-- ---------------------------------------------------------------------
-- 3) الطلبات: رحلة الطلب كاملة
-- ---------------------------------------------------------------------
alter table public.orders drop constraint if exists orders_status_check;
alter table public.orders add constraint orders_status_check
  check (status in ('new','confirmed','preparing','ready','out','delivered','cancelled','declined','no_show','expired'));

alter table public.orders
  add column if not exists token            text,
  add column if not exists customer_name    text check (char_length(customer_name) <= 60),
  add column if not exists customer_area    text check (char_length(customer_area) <= 80),
  add column if not exists customer_user    uuid references auth.users(id) on delete set null,
  add column if not exists customer_level   text not null default 'new',
  add column if not exists customer_noshows int not null default 0,
  add column if not exists fulfillment      text not null default 'delivery',
  add column if not exists delivery_fee     numeric(10,2),
  add column if not exists preferred_time   text check (char_length(preferred_time) <= 80),
  add column if not exists earliest_date    date,
  add column if not exists due_at           timestamptz,
  add column if not exists decline_reason   text check (char_length(decline_reason) <= 300),
  add column if not exists proposal         jsonb,
  add column if not exists proposal_status  text,
  add column if not exists confirmed_at     timestamptz,
  add column if not exists ready_at         timestamptz,
  add column if not exists out_at           timestamptz,
  add column if not exists delivered_at     timestamptz,
  add column if not exists closed_at        timestamptz;

update public.orders set token = encode(gen_random_bytes(12), 'hex') where token is null;
alter table public.orders alter column token set default encode(gen_random_bytes(12), 'hex');
alter table public.orders alter column token set not null;
create unique index if not exists orders_token_key on public.orders (token);
create index if not exists orders_phone_idx on public.orders (customer_whatsapp, created_at desc);
create index if not exists orders_user_idx on public.orders (customer_user, created_at desc);

do $$ begin
  alter table public.orders add constraint orders_fulfillment_check check (fulfillment in ('delivery','pickup','courier'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.orders add constraint orders_proposal_check check (proposal_status is null or proposal_status in ('pending','accepted','rejected'));
exception when duplicate_object then null; end $$;

-- حظر رقم من متجر معين
create table if not exists public.store_blocks (
  store_id   bigint not null references public.stores(id) on delete cascade,
  phone      text not null,
  created_at timestamptz not null default now(),
  primary key (store_id, phone)
);
alter table public.store_blocks enable row level security;
revoke insert, update on public.store_blocks from anon, authenticated;
drop policy if exists blocks_owner_read on public.store_blocks;
create policy blocks_owner_read on public.store_blocks for select to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());
drop policy if exists blocks_owner_delete on public.store_blocks;
create policy blocks_owner_delete on public.store_blocks for delete to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());

-- ---------------------------------------------------------------------
-- 4) حسابات العملاء (اختيارية): النقاط والمستوى
-- ---------------------------------------------------------------------
create table if not exists public.customer_profiles (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  name        text check (char_length(name) <= 60),
  phone       text check (phone ~ '^[0-9]{9,15}$'),
  points      int not null default 0,
  orders_done int not null default 0,
  no_shows    int not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
alter table public.customer_profiles add column if not exists level text generated always as (
  case when orders_done >= 15 and no_shows = 0 then 'star' when orders_done >= 3 then 'trusted' else 'new' end) stored;
alter table public.customer_profiles enable row level security;
revoke insert, delete on public.customer_profiles from anon, authenticated;
drop policy if exists profile_self_read on public.customer_profiles;
create policy profile_self_read on public.customer_profiles for select to authenticated using (user_id = auth.uid() or public.is_admin());
drop policy if exists profile_self_update on public.customer_profiles;
create policy profile_self_update on public.customer_profiles for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

create or replace function public.profile_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  new.user_id := old.user_id; new.points := old.points; new.orders_done := old.orders_done;
  new.no_shows := old.no_shows; new.created_at := old.created_at;
  return new;
end $$;
drop trigger if exists profile_guard on public.customer_profiles;
create trigger profile_guard before update on public.customer_profiles for each row execute function public.profile_guard();

create or replace function public.ensure_profile(p_name text default null, p_phone text default null)
returns public.customer_profiles language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.customer_profiles; v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2); end if;
  if v_ph <> '' and (length(v_ph) < 9 or length(v_ph) > 15) then raise exception 'bad_whatsapp'; end if;
  insert into public.customer_profiles (user_id, name, phone)
  values (auth.uid(), nullif(left(trim(coalesce(p_name, '')), 60), ''), nullif(v_ph, ''))
  on conflict (user_id) do update set
    name = coalesce(nullif(left(trim(coalesce(p_name, '')), 60), ''), customer_profiles.name),
    phone = coalesce(nullif(v_ph, ''), customer_profiles.phone)
  returning * into r;
  return r;
end $$;

-- ---------------------------------------------------------------------
-- 5) المفضلة (للي عنده حساب؛ اللي بدون حساب تنحفظ في جهازه)
-- ---------------------------------------------------------------------
create table if not exists public.favorites (
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  kind       text not null check (kind in ('store','product')),
  ref        text not null check (char_length(ref) <= 64),
  created_at timestamptz not null default now(),
  primary key (user_id, kind, ref)
);
alter table public.favorites enable row level security;
drop policy if exists fav_self on public.favorites;
create policy fav_self on public.favorites for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ---------------------------------------------------------------------
-- 6) التقييمات (بس من طلب مكتمل) والمشاكل على الطلبات
-- ---------------------------------------------------------------------
create table if not exists public.reviews (
  id          bigint generated always as identity primary key,
  order_id    uuid not null unique references public.orders(id) on delete cascade,
  store_id    bigint not null references public.stores(id) on delete cascade,
  product_ids uuid[] not null default '{}',
  rating      smallint not null check (rating between 1 and 5),
  comment     text check (char_length(comment) <= 500),
  author      text check (char_length(author) <= 30),
  reply       text check (char_length(reply) <= 500),
  replied_at  timestamptz,
  hidden      boolean not null default false,
  created_at  timestamptz not null default now()
);
create index if not exists reviews_store_idx on public.reviews (store_id, created_at desc);
alter table public.reviews enable row level security;
revoke insert, update, delete on public.reviews from anon, authenticated;
drop policy if exists reviews_public on public.reviews;
create policy reviews_public on public.reviews for select to anon, authenticated
  using (not hidden and exists (select 1 from public.stores s where s.id = store_id and s.status = 'active'));
drop policy if exists reviews_owner on public.reviews;
create policy reviews_owner on public.reviews for select to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());

create table if not exists public.order_cases (
  id             bigint generated always as identity primary key,
  order_id       uuid not null unique references public.orders(id) on delete cascade,
  store_id       bigint not null references public.stores(id) on delete cascade,
  kind           text not null check (kind in ('not_as_described','damaged','late','not_received','other')),
  details        text not null check (char_length(details) between 5 and 1000),
  status         text not null default 'open' check (status in ('open','replied','escalated','resolved','closed')),
  merchant_reply text check (char_length(merchant_reply) <= 1000),
  replied_at     timestamptz,
  admin_note     text check (char_length(admin_note) <= 1000),
  outcome        text check (char_length(outcome) <= 300),
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  resolved_at    timestamptz
);
alter table public.order_cases enable row level security;
revoke insert, update, delete on public.order_cases from anon, authenticated;
drop policy if exists cases_read on public.order_cases;
create policy cases_read on public.order_cases for select to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());

-- ---------------------------------------------------------------------
-- 7) دليل الشركاء: شركات توصيل، مناديب، موردين، جهات داعمة
-- ---------------------------------------------------------------------
alter table public.partner_applications drop constraint if exists partner_applications_kind_check;
alter table public.partner_applications add constraint partner_applications_kind_check
  check (kind in ('delivery','courier','supplier','sponsor'));

create table if not exists public.partners (
  id             bigint generated always as identity primary key,
  kind           text not null check (kind in ('delivery','courier','supplier','sponsor')),
  name           text not null check (char_length(name) between 2 and 120),
  about          text check (char_length(about) <= 600),
  services       text check (char_length(services) <= 300),
  emirates       text[] not null default '{}',
  whatsapp       text check (whatsapp ~ '^[0-9]{9,15}$'),
  phone          text check (char_length(phone) <= 20),
  website        text check (char_length(website) <= 120),
  instagram      text check (char_length(instagram) <= 60),
  logo_url       text,
  is_active      boolean not null default true,
  is_featured    boolean not null default false,
  application_id bigint references public.partner_applications(id) on delete set null,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
alter table public.partners enable row level security;
drop policy if exists partners_public on public.partners;
create policy partners_public on public.partners for select to anon, authenticated using (is_active or public.is_admin());
drop policy if exists partners_admin_all on public.partners;
create policy partners_admin_all on public.partners for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.submit_partner(p_kind text, p_org text, p_contact text, p_emirate text, p_phone text, p_email text, p_details text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_kind not in ('delivery','courier','supplier','sponsor') then raise exception 'bad_kind'; end if;
  if coalesce(p_phone, '') = '' and coalesce(p_email, '') = '' then raise exception 'contact_required'; end if;
  if (select count(*) from public.partner_applications where (phone = p_phone or email = p_email) and created_at > now() - interval '1 day') >= 3 then raise exception 'too_many'; end if;
  insert into public.partner_applications (kind, org_name, contact_name, emirate, phone, email, details)
  values (p_kind, trim(p_org), left(p_contact, 80), p_emirate, left(p_phone, 20), left(p_email, 120), left(p_details, 1500));
end $$;

create or replace function public.admin_approve_partner(p_app bigint)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare a public.partner_applications; v_id bigint; v_wa text;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

-- ---------------------------------------------------------------------
-- 8) سجل عمليات الإدارة، وطلبات حذف الحساب
-- ---------------------------------------------------------------------
create table if not exists public.admin_log (
  id         bigint generated always as identity primary key,
  admin_id   uuid,
  action     text not null,
  target     text,
  details    jsonb,
  created_at timestamptz not null default now()
);
alter table public.admin_log enable row level security;
revoke insert, update, delete on public.admin_log from anon, authenticated;
drop policy if exists admin_log_read on public.admin_log;
create policy admin_log_read on public.admin_log for select to authenticated using (public.is_admin());

create or replace function public.audit_admin()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare n jsonb; o jsonb; d jsonb;
begin
  if not public.is_admin() then return coalesce(new, old); end if;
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
end $$;
do $$ declare t text; begin
  foreach t in array array['stores','products','reviews','order_cases','partners','partner_applications','license_requests','reports','store_claims'] loop
    execute format('drop trigger if exists audit_admin on public.%I', t);
    execute format('create trigger audit_admin after insert or update or delete on public.%I for each row execute function public.audit_admin()', t);
  end loop;
end $$;

create table if not exists public.deletion_requests (
  id         bigint generated always as identity primary key,
  user_id    uuid not null,
  email      text,
  done       boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.deletion_requests enable row level security;
revoke insert, delete on public.deletion_requests from anon, authenticated;
drop policy if exists deletion_admin on public.deletion_requests;
create policy deletion_admin on public.deletion_requests for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.delete_my_data()
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if exists (select 1 from public.stores where owner_id = auth.uid() and status <> 'deleted') then raise exception 'has_store'; end if;
  delete from public.favorites where user_id = auth.uid();
  delete from public.customer_profiles where user_id = auth.uid();
  update public.orders set customer_user = null where customer_user = auth.uid();
  insert into public.deletion_requests (user_id, email) values (auth.uid(), auth.jwt()->>'email');
end $$;

-- ---------------------------------------------------------------------
-- 9) من أنا؟ (للدخول الموحد: عميل، تاجر، مشرف)
-- ---------------------------------------------------------------------
create or replace function public.my_role()
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'store', (select jsonb_build_object('id', id, 'slug', slug, 'name', name, 'status', status) from public.stores where owner_id = auth.uid() and status <> 'deleted'),
    'admin', exists (select 1 from public.admin_users where user_id = auth.uid()),
    'mfa_required', public.admin_requires_mfa(),
    'aal', coalesce(auth.jwt()->>'aal', 'aal1'),
    'profile', (select to_jsonb(p) - 'user_id' from public.customer_profiles p where user_id = auth.uid()))
$$;

-- ---------------------------------------------------------------------
-- 10) التصفح: المنتجات والمتاجر مع الفلاتر
-- ---------------------------------------------------------------------
create or replace function public.browse_products(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'new', p_limit int default 24, p_offset int default 0, p_store bigint default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or s.coverage in ('uae','gcc') or p_emirate = any(s.delivery_emirates))
      and (p_filter is null
           or (p_filter = 'today' and p.prep_days = 0 and s.mode <> 'closed')
           or (p_filter = 'preorder' and p.prep_days > 0)
           or (p_filter = 'offers' and (p.old_price > p.price or p.section in ('عروض','عرض','العروض')))
           or (p_filter = 'licensed' and s.license_status = 'approved')
           or (p_filter = 'pickup' and s.pickup))
    order by
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when p_sort = 'top' then s.boost end desc,
      case when p_sort = 'top' then s.orders_done end desc,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

create or replace function public.browse_stores(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or s.coverage in ('uae','gcc') or p_emirate = any(s.delivery_emirates))
      and (p_filter is null or (p_filter = 'licensed' and s.license_status = 'approved') or (p_filter = 'pickup' and s.pickup)
           or (p_filter = 'today' and s.mode = 'open') or p_filter in ('preorder','offers'))
    order by case when p_sort = 'new' then s.created_at end desc, s.boost desc, s.orders_done desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

-- ---------------------------------------------------------------------
-- 11) إرسال الطلب
-- ---------------------------------------------------------------------
drop function if exists public.create_order(bigint, jsonb, text, text, text);

create or replace function public.phone_level(p_phone text)
returns text language sql stable security definer set search_path = public, pg_temp as $$
  select case
    when count(*) filter (where status = 'delivered') >= 15 and count(*) filter (where status = 'no_show') = 0 then 'star'
    when count(*) filter (where status = 'delivered') >= 3 then 'trusted' else 'new' end
  from public.orders where customer_whatsapp = p_phone
$$;

create or replace function public.place_order(
  p_store bigint, p_items jsonb, p_phone text, p_name text, p_area text default null,
  p_fulfillment text default 'delivery', p_preferred text default null, p_note text default null, p_location text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v_lines jsonb := '[]'::jsonb; v_total numeric := 0; it jsonb; pr public.products; q int;
        v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v_num text; v_priced boolean := true;
        v_opt text; v_prep int := 0; v_fee numeric; v_level text; v_noshow int; o public.orders; v_prof public.customer_profiles;
begin
  select * into s from public.stores where id = p_store and status = 'active';
  if not found then raise exception 'store_unavailable'; end if;
  if s.mode = 'closed' then raise exception 'store_closed'; end if;
  if v_ph like '00%' then v_ph := substr(v_ph, 3); end if;
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2);
  elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if length(v_ph) < 9 or length(v_ph) > 15 then raise exception 'bad_whatsapp'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 then raise exception 'name_required'; end if;
  if p_fulfillment not in ('delivery','pickup','courier') then raise exception 'bad_fulfillment'; end if;
  if p_fulfillment = 'delivery' and not s.delivers then raise exception 'no_delivery'; end if;
  if p_fulfillment = 'pickup' and not s.pickup then raise exception 'no_pickup'; end if;
  if p_fulfillment = 'courier' and not s.courier_ok then raise exception 'no_courier'; end if;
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
    v_opt := nullif(trim(coalesce(it->>'opt', '')), '');
    if cardinality(pr.option_values) > 0 then
      if v_opt is null or not (v_opt = any(pr.option_values)) then raise exception 'option_required:%', pr.name; end if;
    else v_opt := null; end if;
    if pr.stock is not null then update public.products set stock = stock - q where id = pr.id; end if;
    if pr.price is null then v_priced := false; end if;
    v_prep := greatest(v_prep, pr.prep_days);
    v_total := v_total + coalesce(pr.price, 0) * q;
    v_lines := v_lines || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', pr.price, 'opt', v_opt,
                                             'allergens', to_jsonb(pr.allergens));
  end loop;

  if s.min_order is not null and v_priced and v_total < s.min_order then raise exception 'below_min'; end if;
  v_fee := case when p_fulfillment = 'delivery' then
             case when s.free_over is not null and v_priced and v_total >= s.free_over then 0 else s.fee_amount end
           else 0 end;
  if auth.uid() is not null then select * into v_prof from public.customer_profiles where user_id = auth.uid(); end if;
  v_level := coalesce(v_prof.level, public.phone_level(v_ph));

  v_num := 'SQ-' || nextval('public.order_number_seq');
  insert into public.orders (number, store_id, items, subtotal, customer_whatsapp, customer_name, customer_area, customer_note,
                             customer_location, customer_user, customer_level, customer_noshows, fulfillment, delivery_fee,
                             preferred_time, earliest_date)
  values (v_num, p_store, v_lines, v_total, v_ph, left(trim(p_name), 60), left(nullif(trim(coalesce(p_area, '')), ''), 80),
          left(nullif(trim(coalesce(p_note, '')), ''), 300), left(nullif(trim(coalesce(p_location, '')), ''), 200),
          auth.uid(), v_level, v_noshow, p_fulfillment, v_fee, left(nullif(trim(coalesce(p_preferred, '')), ''), 80),
          case when v_prep > 0 then current_date + v_prep end)
  returning * into o;
  return jsonb_build_object('number', o.number, 'token', o.token, 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $$;

-- ---------------------------------------------------------------------
-- 12) متابعة الطلب للعميل (برابط سري أو برقم الطلب + الجوال)
-- ---------------------------------------------------------------------
create or replace function public.track_order(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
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
                                'policy_cancel', s.policy_cancel, 'policy_return', s.policy_return),
    'pickup_location', case when loc.store_id is not null then jsonb_build_object('lat', loc.lat, 'lng', loc.lng, 'note', loc.note) end,
    'case', case when c.id is not null then jsonb_build_object('id', c.id, 'kind', c.kind, 'details', c.details, 'status', c.status,
              'merchant_reply', c.merchant_reply, 'outcome', c.outcome, 'created_at', c.created_at,
              'can_escalate', c.status = 'replied' or (c.status = 'open' and c.created_at < now() - interval '48 hours')) end,
    'review', case when rv.id is not null then jsonb_build_object('rating', rv.rating, 'comment', rv.comment, 'reply', rv.reply) end,
    'can_cancel', o.status = 'new',
    'can_review', o.status = 'delivered' and rv.id is null and o.delivered_at > now() - interval '14 days',
    'can_case', c.id is null and (
         (o.status = 'delivered' and o.delivered_at > now() - interval '48 hours')
      or (o.status in ('confirmed','preparing','ready','out') and o.due_at is not null and o.due_at < now())));
end $$;

create or replace function public.find_order(p_number text, p_phone text)
returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v text;
        v_num text := upper(trim(coalesce(p_number, '')));
begin
  if v_ph like '05%' then v_ph := '971' || substr(v_ph, 2); elsif v_ph like '5%' and length(v_ph) = 9 then v_ph := '971' || v_ph; end if;
  if v_num ~ '^[0-9]+$' then v_num := 'SQ-' || v_num; end if;
  select token into v from public.orders where number = v_num and customer_whatsapp = v_ph;
  if v is null then raise exception 'order_not_found'; end if;
  return v;
end $$;

create or replace function public.my_orders()
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('token', o.token, 'number', o.number, 'status', o.status, 'subtotal', o.subtotal,
           'created_at', o.created_at, 'store_name', s.name, 'items', jsonb_array_length(o.items)) order by o.created_at desc), '[]'::jsonb)
  from (select * from public.orders where customer_user = auth.uid() order by created_at desc limit 50) o
  join public.stores s on s.id = o.store_id
$$;

-- يرجع الكميات للمخزون لما ينلغي الطلب
create or replace function public.restock(o public.orders)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare it jsonb;
begin
  for it in select * from jsonb_array_elements(o.items) loop
    update public.products set stock = stock + greatest(1, (it->>'qty')::int)
    where id = (it->>'id')::uuid and stock is not null;
  end loop;
end $$;

create or replace function public.customer_cancel(p_token text, p_reason text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  select * into o from public.orders where token = p_token for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status <> 'new' then raise exception 'cannot_cancel'; end if;
  update public.orders set status = 'cancelled', closed_at = now(), updated_at = now(),
         decline_reason = left('ألغى العميل' || coalesce(': ' || nullif(trim(p_reason), ''), ''), 300)
  where id = o.id;
  perform public.restock(o);
end $$;

create or replace function public.respond_proposal(p_token text, p_accept boolean)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  select * into o from public.orders where token = p_token for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.proposal_status is distinct from 'pending' then raise exception 'no_proposal'; end if;
  if p_accept then
    update public.orders set proposal_status = 'accepted', updated_at = now(),
           subtotal = coalesce((o.proposal->>'total')::numeric, subtotal)
    where id = o.id;
  else
    update public.orders set proposal_status = 'rejected', status = 'cancelled', closed_at = now(), updated_at = now(),
           decline_reason = 'العميل ما وافق على التعديل'
    where id = o.id;
    perform public.restock(o);
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 13) أزرار التاجر على الطلب (التسلسل محمي من القاعدة)
-- ---------------------------------------------------------------------
drop function if exists public.set_order_status(uuid, text);

create or replace function public.order_action(p_order uuid, p_action text, p_due timestamptz default null,
                                               p_text text default null, p_total numeric default null)
returns public.orders language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; s public.stores; v_txt text := nullif(left(trim(coalesce(p_text, '')), 300), '');
begin
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  select * into s from public.stores where id = o.store_id;
  if s.owner_id is distinct from auth.uid() and not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

create or replace function public.block_order_phone(p_order uuid, p_block boolean default true)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  select o2.* into o from public.orders o2 join public.stores s on s.id = o2.store_id where o2.id = p_order and s.owner_id = auth.uid();
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_block then insert into public.store_blocks (store_id, phone) values (o.store_id, o.customer_whatsapp) on conflict do nothing;
  else delete from public.store_blocks where store_id = o.store_id and phone = o.customer_whatsapp; end if;
end $$;

-- الطلب اللي ما رد عليه التاجر خلال 24 ساعة ينلغي، والرخصة المنتهية تشيل الشارة
create or replace function public.expire_orders()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; n int := 0;
begin
  perform set_config('souq.sys', 'on', true);
  for o in select * from public.orders where status = 'new' and created_at < now() - interval '24 hours' for update skip locked loop
    update public.orders set status = 'expired', closed_at = now(), updated_at = now(),
           decline_reason = 'ما رد التاجر خلال 24 ساعة' where id = o.id;
    update public.stores set orders_declined = orders_declined + 1 where id = o.store_id;
    perform public.restock(o);
    n := n + 1;
  end loop;
  update public.stores set license_status = 'expired'
  where license_status = 'approved' and license_expires is not null and license_expires < current_date;
  return n;
end $$;

-- ---------------------------------------------------------------------
-- 14) التقييم والمشاكل
-- ---------------------------------------------------------------------
create or replace function public.submit_review(p_token text, p_rating int, p_comment text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; v_ids uuid[];
begin
  select * into o from public.orders where token = p_token;
  if not found then raise exception 'order_not_found'; end if;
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
end $$;

create or replace function public.reply_review(p_review bigint, p_reply text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  update public.reviews r set reply = left(nullif(trim(coalesce(p_reply, '')), ''), 500), replied_at = now()
  where r.id = p_review and exists (select 1 from public.stores s where s.id = r.store_id and s.owner_id = auth.uid());
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
end $$;

create or replace function public.admin_hide_review(p_review bigint, p_hidden boolean)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.reviews;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into r from public.reviews where id = p_review for update;
  if not found or r.hidden = p_hidden then return; end if;
  update public.reviews set hidden = p_hidden where id = r.id;
  update public.stores set rating_sum = rating_sum + case when p_hidden then -r.rating else r.rating end,
                           rating_count = rating_count + case when p_hidden then -1 else 1 end
  where id = r.store_id;
end $$;

create or replace function public.open_case(p_token text, p_kind text, p_details text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; v bigint; ok boolean;
begin
  select * into o from public.orders where token = p_token;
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
end $$;

create or replace function public.case_customer(p_token text, p_action text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c public.order_cases;
begin
  select c2.* into c from public.order_cases c2 join public.orders o on o.id = c2.order_id where o.token = p_token for update of c2;
  if not found then raise exception 'not_found'; end if;
  if p_action = 'resolved' then
    if c.status in ('resolved','closed') then return; end if;
    update public.order_cases set status = 'resolved', resolved_at = now(), updated_at = now(), outcome = coalesce(outcome, 'انحلت مع التاجر') where id = c.id;
  elsif p_action = 'escalate' then
    if not (c.status = 'replied' or (c.status = 'open' and c.created_at < now() - interval '48 hours')) then raise exception 'cannot_escalate'; end if;
    update public.order_cases set status = 'escalated', updated_at = now() where id = c.id;
  else raise exception 'bad_action'; end if;
end $$;

create or replace function public.reply_case(p_case bigint, p_reply text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if char_length(trim(coalesce(p_reply, ''))) < 2 then raise exception 'details_required'; end if;
  update public.order_cases c set merchant_reply = left(trim(p_reply), 1000), replied_at = now(), updated_at = now(),
         status = case when c.status = 'open' then 'replied' else c.status end
  where c.id = p_case and c.status in ('open','replied','escalated')
    and exists (select 1 from public.stores s where s.id = c.store_id and s.owner_id = auth.uid());
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
end $$;

create or replace function public.admin_case(p_case bigint, p_status text, p_note text default null, p_outcome text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_status not in ('open','replied','escalated','resolved','closed') then raise exception 'bad_status'; end if;
  update public.order_cases set status = p_status, admin_note = coalesce(nullif(trim(coalesce(p_note, '')), ''), admin_note),
         outcome = coalesce(nullif(trim(coalesce(p_outcome, '')), ''), outcome), updated_at = now(),
         resolved_at = case when p_status in ('resolved','closed') then coalesce(resolved_at, now()) else null end
  where id = p_case;
end $$;

-- ---------------------------------------------------------------------
-- 15) الرخصة مع تاريخ الانتهاء
-- ---------------------------------------------------------------------
drop function if exists public.submit_license(text);
create or replace function public.submit_license(p_path text, p_expires date default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores;
begin
  select * into s from public.stores where owner_id = auth.uid();
  if not found then raise exception 'no_store'; end if;
  if split_part(p_path, '/', 1) <> s.id::text then raise exception 'bad_path'; end if;
  if p_expires is not null and p_expires < current_date then raise exception 'license_expired'; end if;
  insert into public.license_requests (store_id, file_path, note) values (s.id, p_path, case when p_expires is not null then 'تنتهي: ' || p_expires end);
  perform set_config('souq.sys', 'on', true);
  update public.stores set license_status = 'pending', license_note = null, license_expires = coalesce(p_expires, license_expires) where id = s.id;
end $$;

-- ---------------------------------------------------------------------
-- 16) الأرقام: لوحة الإدارة وإحصائيات التاجر
-- ---------------------------------------------------------------------
create or replace function public.admin_overview()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

create or replace function public.store_stats(p_store bigint, p_days int default 7)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare d int := greatest(1, least(coalesce(p_days, 7), 90));
        since timestamptz := date_trunc('day', now()) - make_interval(days => d - 1);
        prev timestamptz := since - make_interval(days => d);
begin
  if not (public.is_admin() or exists (select 1 from public.stores where id = p_store and owner_id = auth.uid())) then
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
    'revenue', (select coalesce(sum(subtotal), 0) from orders where store_id = p_store and status = 'delivered' and delivered_at >= since),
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
end $$;

create or replace function public.public_stats()
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object(
    'stores', (select count(*) from stores where status = 'active'),
    'licensed', (select count(*) from stores where status = 'active' and license_status = 'approved'),
    'emirates', (select count(distinct emirate) from stores where status = 'active'),
    'products', (select count(*) from products p join stores s on s.id = p.store_id where s.status = 'active'),
    'founder_taken', (select count(*) from stores where plan = 'founder'),
    'founder_total', 50)
$$;

-- ---------------------------------------------------------------------
-- 17) الملفات: المشرف يقدر يرفع شعارات الشركاء
-- ---------------------------------------------------------------------
drop policy if exists media_write on storage.objects;
create policy media_write on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and ((storage.foldername(name))[1] = public.my_store_id()
              or ((storage.foldername(name))[1] = 'partners' and public.is_admin())));

-- ---------------------------------------------------------------------
-- 18) المهام المجدولة
-- ---------------------------------------------------------------------
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available: enable it from Database > Extensions, then run this block again';
  end;
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'souq-expire-orders';
    perform cron.schedule('souq-expire-orders', '*/15 * * * *', 'select public.expire_orders()');
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 19) الصلاحيات
-- ---------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'public.ensure_profile(text, text)', 'public.my_role()', 'public.my_orders()', 'public.delete_my_data()',
    'public.order_action(uuid, text, timestamptz, text, numeric)', 'public.block_order_phone(uuid, boolean)',
    'public.reply_case(bigint, text)', 'public.reply_review(bigint, text)', 'public.admin_case(bigint, text, text, text)',
    'public.admin_hide_review(bigint, boolean)', 'public.admin_approve_partner(bigint)', 'public.submit_license(text, date)',
    'public.store_stats(bigint, integer)', 'public.admin_overview()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
  foreach f in array array[
    'public.place_order(bigint, jsonb, text, text, text, text, text, text, text)', 'public.track_order(text)',
    'public.find_order(text, text)', 'public.customer_cancel(text, text)', 'public.respond_proposal(text, boolean)',
    'public.submit_review(text, integer, text)', 'public.open_case(text, text, text)', 'public.case_customer(text, text)',
    'public.browse_products(text, text, text, text, text, integer, integer, bigint)',
    'public.browse_stores(text, text, text, text, text, integer, integer)', 'public.submit_partner(text, text, text, text, text, text, text)'] loop
    execute format('grant execute on function %s to anon, authenticated', f);
  end loop;
  revoke execute on function public.expire_orders() from public, anon, authenticated;
  revoke execute on function public.restock(public.orders) from public, anon, authenticated;
  revoke execute on function public.phone_level(text) from public, anon, authenticated;
  revoke execute on function public.audit_admin() from public, anon, authenticated;
end $$;


-- ---------------------------------------------------------------------
-- 20) الباقات مؤجلة: كل التجار مجاناً بكل الميزات (حد أمان 500 منتج)
-- ---------------------------------------------------------------------
create or replace function public.products_limit()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if tg_op = 'INSERT' and (select count(*) from public.products where store_id = new.store_id) >= 500 then
    raise exception 'plan_limit_products' using errcode = 'P0001';
  end if;
  return new;
end $$;

-- ترتيب السوق: المتجر الجديد ياخذ دفعة أول 30 يوم، والطلبات المكتملة ترفع، والتقييم والرخصة يساعدون
create or replace function public.store_rank(s public.stores)
returns numeric language sql stable as $$
  select (ln(1 + s.orders_done) * 10)
       + greatest(0, 15 * (1 - extract(epoch from (now() - s.created_at)) / (30 * 86400)))
       + case when s.license_status = 'approved' then 3 else 0 end
       + case when s.rating_count >= 3 then (s.rating_sum::numeric / s.rating_count - 3) * 2 else 0 end
       + case when s.is_featured then 5 else 0 end
       - case when s.mode = 'closed' then 8 else 0 end
$$;

create or replace function public.browse_products(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_store bigint default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or s.coverage in ('uae','gcc') or p_emirate = any(s.delivery_emirates))
      and (p_filter is null
           or (p_filter = 'today' and p.prep_days = 0 and s.mode <> 'closed')
           or (p_filter = 'preorder' and p.prep_days > 0)
           or (p_filter = 'offers' and (p.old_price > p.price or p.section in ('عروض','عرض','العروض')))
           or (p_filter = 'licensed' and s.license_status = 'approved')
           or (p_filter = 'pickup' and s.pickup))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when p_sort = 'top' then public.store_rank(s) + greatest(0, 6 * (1 - extract(epoch from (now() - p.created_at)) / (14 * 86400))) end desc nulls last,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

create or replace function public.browse_stores(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t text := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), ''); r jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or s.coverage in ('uae','gcc') or p_emirate = any(s.delivery_emirates))
      and (p_filter is null or (p_filter = 'licensed' and s.license_status = 'approved') or (p_filter = 'pickup' and s.pickup)
           or (p_filter = 'today' and s.mode = 'open') or p_filter in ('preorder','offers'))
    order by case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

-- ---------------------------------------------------------------------
-- 21) المدونة: مقالات ونقاشات مفتوحة وتعليقات وتصويت
-- ---------------------------------------------------------------------
create table if not exists public.posts (
  id             bigint generated always as identity primary key,
  slug           text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,79}$'),
  kind           text not null default 'article' check (kind in ('article','discussion','news')),
  title          text not null check (char_length(title) between 3 and 160),
  excerpt        text check (char_length(excerpt) <= 300),
  body           text not null default '' check (char_length(body) <= 60000),
  cover_url      text,
  status         text not null default 'published' check (status in ('draft','published')),
  pinned         boolean not null default false,
  allow_comments boolean not null default true,
  votes_up       int not null default 0,
  votes_down     int not null default 0,
  comments_count int not null default 0,
  views          int not null default 0,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  published_at   timestamptz default now()
);
alter table public.posts enable row level security;
drop policy if exists posts_public on public.posts;
create policy posts_public on public.posts for select to anon, authenticated using (status = 'published' or public.is_admin());
drop policy if exists posts_admin on public.posts;
create policy posts_admin on public.posts for all to authenticated using (public.is_admin()) with check (public.is_admin());

create table if not exists public.post_comments (
  id         bigint generated always as identity primary key,
  post_id    bigint not null references public.posts(id) on delete cascade,
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  author     text not null,
  role       text not null default 'customer' check (role in ('customer','merchant','admin')),
  body       text not null check (char_length(body) between 2 and 1500),
  hidden     boolean not null default false,
  created_at timestamptz not null default now()
);
create index if not exists post_comments_idx on public.post_comments (post_id, created_at);
alter table public.post_comments enable row level security;
revoke insert, update on public.post_comments from anon, authenticated;
drop policy if exists comments_public on public.post_comments;
create policy comments_public on public.post_comments for select to anon, authenticated using (not hidden or public.is_admin());
drop policy if exists comments_own_delete on public.post_comments;
create policy comments_own_delete on public.post_comments for delete to authenticated using (user_id = auth.uid() or public.is_admin());

create table if not exists public.post_votes (
  post_id bigint not null references public.posts(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  value   smallint not null check (value in (-1, 1)),
  primary key (post_id, user_id)
);
alter table public.post_votes enable row level security;
revoke insert, update, delete on public.post_votes from anon, authenticated;
drop policy if exists votes_own on public.post_votes;
create policy votes_own on public.post_votes for select to authenticated using (user_id = auth.uid());

create or replace function public.add_comment(p_post bigint, p_body text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare p public.posts; v bigint; v_author text; v_role text := 'customer'; s public.stores;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  select * into p from public.posts where id = p_post and status = 'published';
  if not found or not p.allow_comments then raise exception 'comments_closed'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 2 then raise exception 'details_required'; end if;
  if (select count(*) from public.post_comments where user_id = auth.uid() and created_at > now() - interval '1 day') >= 15 then raise exception 'too_many'; end if;
  select * into s from public.stores where owner_id = auth.uid() and status <> 'deleted';
  if exists (select 1 from public.admin_users where user_id = auth.uid()) then v_role := 'admin'; v_author := 'إدارة سوق المشاريع';
  elsif s.id is not null then v_role := 'merchant'; v_author := s.name;
  else v_author := coalesce(nullif(split_part(trim((select name from public.customer_profiles where user_id = auth.uid())), ' ', 1), ''), 'عميل');
  end if;
  insert into public.post_comments (post_id, author, role, body) values (p.id, left(v_author, 60), v_role, left(trim(p_body), 1500)) returning id into v;
  update public.posts set comments_count = comments_count + 1 where id = p.id;
  return v;
end $$;

create or replace function public.vote_post(p_post bigint, p_value int)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare old int; p public.posts;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if p_value not in (-1, 0, 1) then raise exception 'bad_vote'; end if;
  select value into old from public.post_votes where post_id = p_post and user_id = auth.uid();
  if p_value = 0 then delete from public.post_votes where post_id = p_post and user_id = auth.uid();
  else insert into public.post_votes values (p_post, auth.uid(), p_value) on conflict (post_id, user_id) do update set value = excluded.value; end if;
  update public.posts set votes_up = votes_up - case when old = 1 then 1 else 0 end + case when p_value = 1 then 1 else 0 end,
                          votes_down = votes_down - case when old = -1 then 1 else 0 end + case when p_value = -1 then 1 else 0 end
  where id = p_post returning * into p;
  return jsonb_build_object('up', p.votes_up, 'down', p.votes_down, 'mine', p_value);
end $$;

create or replace function public.post_view(p_post bigint)
returns void language sql security definer set search_path = public, pg_temp as $$
  update public.posts set views = views + 1 where id = p_post and status = 'published'
$$;

create or replace function public.admin_hide_comment(p_comment bigint, p_hidden boolean)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare c public.post_comments;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into c from public.post_comments where id = p_comment for update;
  if not found or c.hidden = p_hidden then return; end if;
  update public.post_comments set hidden = p_hidden where id = c.id;
  update public.posts set comments_count = comments_count + case when p_hidden then -1 else 1 end where id = c.post_id;
end $$;

create or replace function public.comment_deleted()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not old.hidden then update public.posts set comments_count = greatest(0, comments_count - 1) where id = old.post_id; end if;
  return old;
end $$;
drop trigger if exists comment_deleted on public.post_comments;
create trigger comment_deleted after delete on public.post_comments for each row execute function public.comment_deleted();

drop trigger if exists audit_admin on public.posts;
create trigger audit_admin after insert or update or delete on public.posts for each row execute function public.audit_admin();

do $$ begin
  revoke execute on function public.add_comment(bigint, text) from public, anon;
  grant execute on function public.add_comment(bigint, text) to authenticated;
  revoke execute on function public.vote_post(bigint, integer) from public, anon;
  grant execute on function public.vote_post(bigint, integer) to authenticated;
  revoke execute on function public.admin_hide_comment(bigint, boolean) from public, anon;
  grant execute on function public.admin_hide_comment(bigint, boolean) to authenticated;
  grant execute on function public.post_view(bigint) to anon, authenticated;
  grant execute on function public.browse_products(text, text, text, text, text, integer, integer, bigint) to anon, authenticated;
  grant execute on function public.browse_stores(text, text, text, text, text, integer, integer) to anon, authenticated;
end $$;

-- أول المحتوى: دليل التراخيص من النسخة الأولى، ونقاشين مفتوحين
insert into public.posts (slug, kind, title, excerpt, body, pinned, published_at) values
('home-business-licenses-uae', 'article', 'الدليل الشامل لتراخيص المشاريع المنزلية في الإمارات (الإمارات السبع)',
 'التراخيص والجهات والرسوم والمستندات المطلوبة في أبوظبي ودبي والشارقة وعجمان وأم القيوين ورأس الخيمة والفجيرة.',
 $art$**تاريخ التحديث: أبريل 2026**

هذا الدليل هو مرجعك الوحيد لفهم كامل متطلبات تراخيص المشاريع المنزلية في دولة الإمارات العربية المتحدة. يغطي جميع الإمارات السبع، ويعتمد على أحدث القوانين واللوائح الصادرة عن الدوائر الاقتصادية والبلديات والجهات الاتحادية.

**⚠ تحذير قانوني:** العمل بدون ترخيص في أي إمارة يعرضك لغرامات تبدأ من 5,000 درهم وقد تصل إلى 100,000 درهم بموجب قرار مجلس الوزراء رقم 200 لسنة 2025، بالإضافة إلى عقوبات تصل إلى الإغلاق والترحيل للمقيمين.

## 1. الإطار القانوني الموحد (الاتحادي)

تخضع المشاريع المنزلية للقوانين الاتحادية التالية:

- **قانون الشركات التجارية الاتحادي رقم 32 لسنة 2021 وتعديلاته بالقانون رقم 20 لسنة 2025** يلزم كل نشاط تجاري بالترخيص.

- **قانون العمل الاتحادي رقم 33 لسنة 2021** ينظم العمل الحر والعمل عن بُعد.

- **قانون التجارة الإلكترونية الاتحادي** يلزم الحصول على موافقة مسبقة من TDRA.

- **قانون سلامة الغذاء الاتحادي** يحدد اشتراطات المشاريع الغذائية المنزلية.

بالإضافة إلى القوانين المحلية لكل إمارة (التي تتفوق في التفاصيل التنفيذية).

## 2. تراخيص إمارة أبوظبي
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة "تاجر أبوظبي" | سلطة أبوظبي للتسجيل (ADRA) عبر منصة TAMM | مواطنون، مقيمون، مواطنو دول التعاون | 790 إلى 5,500 درهم سنوياً | أكثر من 1200 نشاط، لا حاجة لمقر مادي، تجدد إلكترونياً |
| رخصة "مبدعة" | هيئة الأعمال النسائية أبوظبي | المواطنات الإماراتيات فقط (مقيمات في أبوظبي) | معفاة بالكامل | 50 نشاطاً إبداعياً، ممنوع استقدام عمالة أو البيع بالتجزئة من المنزل |
| رخصة المهن الحرة (Freelance) | دائرة التنمية الاقتصادية أبوظبي (ADDED) | المواطنون والمقيمون | تبدأ من 2,500 درهم | تشمل أكثر من 1500 نشاط مهني (استشارات، تصميم، تقنية) |
| الرخصة الافتراضية | ADDED | المستثمرون الأجانب غير المقيمين | تختلف حسب النشاط | تأسيس شركة عن بعد دون حاجة للتواجد الفعلي |
**المصادر الرسمية:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

## 3. تراخيص إمارة دبي
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة E-Trader | دائرة الاقتصاد والسياحة دبي (DET) عبر منصة DED Cafe | المواطنون والمقيمون (بموافقة الكفيل) | 1,370 درهم سنوياً (1,070 + 300 غرفة دبي) | حد الإيرادات 375,000 درهم، إلزامي لمتاجر التواصل الاجتماعي |
| رخصة Intelaq (انطلاق) | DET بوابة "استثمر في دبي" | رواد الأعمال من سكان دبي | 1,070 درهم سنوياً | للمشاريع المنزلية والإلكترونية، لا تشترط وجود كفيل للمواطنين |
| رخصة المهنة الحرة (Freelance Permit) | مناطق حرة مثل DMC, Dubai South, Creative Zone | الجميع | تبدأ من 7,500 درهم (شاملة الفيزا اختيارياً) | تمنح تأشيرة إقامة لمدة عامين، وتسمح بالعمل مع عدة جهات |
**المصادر الرسمية:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

## 4. تراخيص إمارة الشارقة
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| ترخيص "اعتماد" | دائرة التنمية الاقتصادية بالشارقة (SEDD) | المواطنون فقط | 1 درهم سنوياً (رسوم رمزية) | للمشاريع المنزلية والإلكترونية، يشترط السكن في الشارقة |
| رخصة "روّاد" (المناطق الحرة) | مؤسسة روّاد للريادة | المواطنون والمقيمون | تختلف حسب النشاط | دعم المشاريع الناشئة، إمكانية الحصول على فيزا |
| رخصة المتاجرة الإلكترونية | SEDD | المواطنون والمقيمون | حوالي 1,500 درهم | أصدرت 75 رخصة في الربع الأول 2026 |
**المصادر الرسمية:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

## 5. تراخيص إمارة عجمان
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة "بدايات" | دائرة التنمية الاقتصادية بعجمان (Ajman DED) | المواطنون | تبدأ من 1,000 درهم سنوياً | يشترط أن يكون مقر النشاط في محل إقامة المالك أو قريب من الدرجة الأولى |
| رخصة العمل الحر | Ajman DED | المقيمون (بعد موافقة الكفيل) | حوالي 2,500 درهم | للمهن الحرة والخدمات (تصميم، تسويق، استشارات) |
**المصادر الرسمية:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

## 6. تراخيص إمارة أم القيوين
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة المشاريع المنزلية | دائرة التنمية الاقتصادية بأم القيوين (UAQ DED) | المواطنون والمقيمون | تبدأ من 1,200 درهم سنوياً | تغطي الأنشطة الحرفية والغذائية الخفيفة بموافقة البلدية |
| رخصة المنطقة الحرة (UAQ FTZ) | منطقة أم القيوين الحرة | الجميع | تبدأ من 5,000 درهم | تشمل فيزا إقامة اختيارية، مناسبة للتجارة الإلكترونية |
**المصادر الرسمية:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

## 7. تراخيص إمارة رأس الخيمة
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة "التاجر الافتراضي" | دائرة التنمية الاقتصادية برأس الخيمة (RAK DED) | المواطنون والمقيمون (من عمر 18 سنة) | 1,000 درهم إصدار + 800 درهم تجديد سنوي | خاص بالتجارة عبر وسائل التواصل الاجتماعي والمواقع الإلكترونية |
| رخصة "فرصة" | RAK DED | المواطنون والمقيمون | تبدأ من 1,500 درهم | للمشاريع المنزلية الصغيرة والمتوسطة |
| رخصة المنطقة الحرة (RAKEZ) | RAKEZ | الجميع | تبدأ من 6,000 درهم | تشمل إقامة اختيارية، من أفضل المناطق الحرة للشركات الناشئة |
**المصادر الرسمية:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

## 8. تراخيص إمارة الفجيرة
| نوع الترخيص | الجهة المسؤولة | الفئة المستهدفة | الرسوم (تقريبية) | الملاحظات |
|---|---|---|---|---|
| رخصة المشاريع المنزلية (تسوق إلكتروني) | دائرة التنمية الاقتصادية بالفجيرة (Fujairah DED) | المواطنون والمقيمون | تبدأ من 1,500 درهم سنوياً | يشترط موافقة البلدية للنشاط الغذائي أو الصحي |
| رخصة "فجيرة الحرة" (FZCO) | منطقة الفجيرة الحرة | الجميع | تبدأ من 4,500 درهم | تغطي التجارة الإلكترونية، الخدمات اللوجستية، والاستشارات |
**المصادر الرسمية:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

## 9. المتطلبات الموحدة للجهات الاتحادية (جميع الإمارات)

- **هيئة تنظيم الاتصالات والحكومة الرقمية (TDRA):** شهادة عدم ممانعة إلزامية لكل نشاط تجارة إلكترونية أو موقع إلكتروني أو تطبيق. يتم التقديم عبر منصة TDRA. [tdra.gov.ae](https://tdra.gov.ae)

- **مجلس الإمارات للإعلام:** تصريح "معلن" إلزامي لصانعي المحتوى والمؤثرين الذين ينشرون محتوى إعلانياً مدفوعاً. [nmc.gov.ae](https://nmc.gov.ae)

- **بلدية كل إمارة:** لأي نشاط غذائي (مثل الطبخ المنزلي، الحلويات، المأكولات) يجب الحصول على موافقة بلدية الإمارة واجتياز الاشتراطات الصحية (فحص المطبخ، شهادة صحية، دورات سلامة الغذاء).

- **وزارة الموارد البشرية والتوطين (MOHRE):** إذا كان المشروع سيوظف عمالة (حتى ولو عاملاً واحداً) فيجب تسجيل عقد عمل.

## 10. المستندات العامة المطلوبة (لجميع التراخيص المنزلية)
| المستند | ملاحظات خاصة |
|---|---|
| صورة الهوية الإماراتية (سارية) | للمواطنين والمقيمين |
| صورة جواز السفر (ساري) | للمقيمين: يرفق مع صفحة الإقامة |
| صورة شخصية حديثة | خلفية بيضاء |
| شهادة عدم ممانعة (NOC) | للمقيمين: من الكفيل أو جهة العمل (شرط أساسي في دبي وأبوظبي) |
| عقد إيجار المنزل (Ejari أو نظيره) | لإثبات عنوان السكن (يشترط أن يكون النشاط من نفس العنوان) |
| خطة عمل مختصرة | توضح النشاط، الجمهور المستهدف، التوقعات المالية |
| موافقة TDRA | إلزامية لأي نشاط إلكتروني (قبل إصدار الترخيص التجاري) |
| موافقة البلدية | للأنشطة الغذائية أو الصحية (بعد إصدار الترخيص التجاري) |
## 11. تفصيل الرسوم والعقوبات المحدثة (2025-2026)
| نوع الرسوم / العقوبة | التكلفة التقريبية | المرجع |
|---|---|---|
| رخصة E-Trader (دبي) | 1,370 درهم سنوياً | DET |
| رخصة "تاجر أبوظبي" | 790 إلى 5,500 درهم | TAMM |
| رخصة "التاجر الافتراضي" (رأس الخيمة) | 1,000 إصدار + 800 تجديد | RAK DED |
| رخصة "بدايات" (عجمان) | تبدأ من 1,000 درهم | Ajman DED |
| رخصة "اعتماد" (الشارقة) | 1 درهم سنوياً | SEDD |
| غرامة العمل بدون ترخيص (اتحادي) | حتى 100,000 درهم (قرار مجلس الوزراء 200/2025) | وزارة الاقتصاد |
| غرامة ممارسة نشاط بدون ترخيص (الشارقة محلياً) | 2,000 درهم | SEDD |
| رسوم تأخير تجديد الرخص المنتهية | 250 1,000 درهم شهرياً (حسب الإمارة) | كل دائرة اقتصادية |
| مخالفة عدم الحصول على موافقة TDRA | غرامة تصل إلى 50,000 درهم | TDRA |
## 12. خطوات عملية للحصول على الترخيص (تنطبق على أي إمارة)

- **تحديد النشاط التجاري** والتأكد من أنه مدرج ضمن الأنشطة المسموحة للمشاريع المنزلية في إمارتك (قوائم الأنشطة متاحة على مواقع دوائر التنمية الاقتصادية).

- **إذا كان النشاط إلكترونياً:** التقدم بطلب شهادة عدم ممانعة من TDRA عبر موقعهم (عادة ما تستغرق 3-5 أيام عمل).

- **التقديم عبر المنصة الإلكترونية** للجهة المختصة في إمارتك (مثل TAMM لأبوظبي، DED Cafe لدبي، SEDD للشارقة، إلخ).

- **رفع المستندات** (هوية، جواز، NOC، عقد الإيجار، موافقة TDRA إن وجدت).

- **دفع الرسوم** وإصدار الرخصة إلكترونياً (فورية أو خلال 24-48 ساعة).

- **للأنشطة الغذائية:** بعد إصدار الترخيص التجاري، التقدم بطلب إلى بلدية الإمارة للحصول على "تصريح تقديم طعام من المنزل" واجتياز التفتيش.

- **التجديد السنوي** قبل 30 يوماً من انتهاء الصلاحية لتجنب غرامات التأخير.

**نصيحة:** إذا كنت تواجه صعوبة في فهم الإجراءات، يمكنك الاستعانة بمراكز الخدمات الحكومية أو مكاتب خدمات الأعمال المعتمدة اللي تقوم بالعملية نيابة عنك برسوم رمزية.

### قائمة كاملة بالمصادر الرسمية (حسب الإمارة)

- **أبوظبي:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

- **دبي:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

- **الشارقة:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

- **عجمان:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

- **أم القيوين:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

- **رأس الخيمة:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

- **الفجيرة:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

- **جهات اتحادية:** [tdra.gov.ae](https://tdra.gov.ae) | [nmc.gov.ae](https://nmc.gov.ae) | [u.ae](https://u.ae)

تم جمع وتحديث هذه المعلومات في أبريل 2026 من المصادر الرسمية المذكورة. ننصح بالتحقق المباشر قبل اتخاذ أي إجراء، حيث أن الرسوم والإجراءات قابلة للتغيير بقرارات حكومية. هذا الدليل للإرشاد العام وليس بديلاً عن الاستشارة القانونية.$art$, true, '2026-04-14')
on conflict (slug) do nothing;
insert into public.posts (slug, kind, title, excerpt, body, pinned) values
('discussion-plans', 'discussion', 'الباقات: وش يناسبكم كتجار؟',
 'السوق الحين مجاني بالكامل. نبي رأيكم قبل ما نقرر أي باقات في المستقبل.',
 E'السوق الحين **مجاني بالكامل** لكل التجار، وبكل الميزات.\n\nقبل ما نقرر أي شي عن الباقات، نبي نسمع منكم:\n\n- هل تفضلون اشتراك شهري ثابت، ولا ما فيه اشتراك أبداً؟\n- وش الميزة اللي تستاهل تدفعون عشانها؟ (ظهور أعلى، إحصائيات، توصيل، دفع إلكتروني…)\n- كم السعر اللي تشوفونه مناسب لمشروع منزلي؟\n\nصوّتوا تحت إذا تؤيدون بقاء السوق مجاني، واكتبوا رأيكم في التعليقات.', true),
('discussion-features', 'discussion', 'وش الخدمة اللي تبونها في سوق المشاريع؟',
 'اقترحوا علينا: للعملاء والتجار والشركاء. نقرأ كل تعليق.',
 E'نبني سوق المشاريع معكم.\n\n**للعملاء:** وش اللي يسهل عليكم الطلب؟\n\n**للتجار:** وش اللي يوفر وقتكم أو يجيب لكم طلبات أكثر؟\n\n**لشركات التوصيل والموردين:** كيف نسهل شغلكم مع التجار؟\n\nاكتبوا اقتراحاتكم في التعليقات، وصوّتوا على الموضوع إذا تبون نعطيه أولوية.', false)
on conflict (slug) do nothing;

notify pgrst, 'reload schema';

-- للتأكد: لازم يطلع رقم المتاجر والمنتجات، و"ok"
select (select count(*) from public.stores) as stores,
       (select count(*) from public.products) as products,
       (select count(*) from public.orders) as orders,
       'ok' as migration_v21;
