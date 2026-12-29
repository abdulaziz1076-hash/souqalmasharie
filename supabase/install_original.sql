-- =====================================================================
--  سوق المشاريع 2.1: ملف التركيب الكامل على القاعدة الأصلية
--  Supabase › مشروع xyepcwptfihnztgghimx › SQL Editor › New query
--  الصق الملف كامل › Run. لازم يطلع في الآخر install = ok
-- =====================================================================


-- ##################### parts/00_prep_original.sql #####################
-- =====================================================================
--  تركيب النسخة الجديدة على قاعدة النسخة الأصلية (xyepcwptfihnztgghimx)
--
--  وش يسوي هذا الجزء:
--  1) ينقل جداول ودوال النسخة الأولى كلها إلى مجلد اسمه v1 داخل نفس القاعدة.
--     ما ينحذف أي صف. البيانات القديمة تبقى محفوظة في v1، ومخفية عن الموقع.
--  2) يوقف المهام المجدولة القديمة (حذف التجارب المنتهية وإغلاق التذاكر)
--     لأنها مكتوبة للجداول القديمة.
--  3) يشيل قواعد التخزين القديمة، ويرجّع مجلد الرخص خاص (كان عام).
--  الحسابات (الإيميلات وكلمات المرور) ما تتغير، فكل واحد يدخل بحسابه القديم.
--
--  للرجوع للنسخة القديمة لاحقاً: انقل الجداول من v1 إلى public (موجود في README).
--  آمن تعيد تشغيل الملف كامل: إذا لقى النسخة الجديدة مركبة، يتخطى النقل.
-- =====================================================================

create schema if not exists v1;
revoke all on schema v1 from public, anon, authenticated;

do $$
declare r record; v_new boolean := to_regclass('public.stores') is null;
begin
  if not v_new then
    raise notice 'النسخة الجديدة موجودة من قبل، ما ننقل شي';
    return;
  end if;

  -- الجداول والعروض (views)
  for r in
    select c.relname, c.relkind from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r','p','v','m','f')
      and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype = 'e')
  loop
    if to_regclass('v1.' || quote_ident(r.relname)) is not null then
      execute format('alter table v1.%I rename to %I', r.relname, r.relname || '_old_' || to_char(now(), 'YYYYMMDDHH24MISS'));
    end if;
    if r.relkind = 'v' then execute format('alter view public.%I set schema v1', r.relname);
    elsif r.relkind = 'm' then execute format('alter materialized view public.%I set schema v1', r.relname);
    elsif r.relkind = 'f' then execute format('alter foreign table public.%I set schema v1', r.relname);
    else execute format('alter table public.%I set schema v1', r.relname);
    end if;
  end loop;

  -- التسلسلات المستقلة (اللي مو تابعة لجدول)
  for r in
    select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'S'
      and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype in ('a','i','e'))
  loop
    execute format('alter sequence public.%I set schema v1', r.relname);
  end loop;

  -- الدوال
  for r in
    select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) as args, p.prokind
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('alter %s public.%I(%s) set schema v1',
      case r.prokind when 'p' then 'procedure' when 'a' then 'aggregate' else 'function' end, r.proname, r.args);
  end loop;

  -- الأنواع (enum وغيرها) اللي مو تابعة لجدول
  for r in
    select t.typname from pg_type t join pg_namespace n on n.oid = t.typnamespace
    where n.nspname = 'public' and t.typtype in ('e','d','c') and (t.typrelid = 0 or (select relkind from pg_class where oid = t.typrelid) = 'c')
      and not exists (select 1 from pg_depend d where d.objid = t.oid and d.deptype = 'e')
  loop
    execute format('alter type public.%I set schema v1', r.typname);
  end loop;

  raise notice 'نقلنا النسخة الأولى إلى v1';
end $$;

-- التسجيل التلقائي القديم على جدول الحسابات (كان ينشئ مشروع في الجداول القديمة)
do $$ begin
  execute 'drop trigger if exists on_auth_user_confirmed on auth.users';
exception when others then raise notice 'ما قدرنا نشيل on_auth_user_confirmed: %', sqlerrm;
end $$;

-- المهام المجدولة القديمة
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname in ('delete-expired-trials', 'close-stale-tickets');
  end if;
exception when others then raise notice 'cron: %', sqlerrm;
end $$;

-- قواعد التخزين القديمة (قواعد بس، الملفات نفسها تبقى)
do $$ declare r record; begin
  for r in select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname not in ('media_read','media_write','media_update','media_delete','licenses_write','licenses_read')
  loop execute format('drop policy if exists %I on storage.objects', r.policyname); end loop;
exception when others then raise notice 'storage policies: %', sqlerrm;
end $$;


-- ##################### schema.sql #####################
-- =====================================================================
--  سوق المشاريع — قاعدة البيانات (النسخة 2)
--  شغّل هذا الملف مرة وحدة في مشروع Supabase جديد:
--  Supabase › SQL Editor › New query › الصق الملف كامل › Run
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- 1) المشرفين
-- ---------------------------------------------------------------------
create table if not exists public.admin_users (
  user_id    uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.admin_users enable row level security;

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public, pg_temp as
$$ select exists (select 1 from public.admin_users where user_id = auth.uid()) $$;

drop policy if exists admin_users_self on public.admin_users;
create policy admin_users_self on public.admin_users for select to authenticated
  using (user_id = auth.uid() or public.is_admin());

-- ---------------------------------------------------------------------
-- 2) التصنيفات
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  slug text primary key,
  name text not null,
  sort int  not null default 0
);
alter table public.categories enable row level security;
drop policy if exists categories_read on public.categories;
create policy categories_read on public.categories for select to anon, authenticated using (true);
drop policy if exists categories_admin on public.categories;
create policy categories_admin on public.categories for all to authenticated using (public.is_admin()) with check (public.is_admin());

insert into public.categories (slug, name, sort) values
  ('sweets',  'حلويات', 1), ('food', 'أكل بيت', 2), ('drinks', 'مشروبات وقهوة', 3),
  ('perfume', 'عطور وبخور', 4), ('care', 'عناية وتجميل', 5), ('fashion', 'ملابس وأزياء', 6),
  ('crafts',  'يدويات', 7), ('gifts', 'هدايا', 8), ('spices', 'عطارة', 9),
  ('art',     'فنون', 10), ('plants', 'نباتات', 11), ('kids', 'ألعاب وترفيه', 12),
  ('digital', 'خدمات رقمية', 13), ('other', 'أخرى', 14)
on conflict (slug) do nothing;

-- ---------------------------------------------------------------------
-- 3) المتاجر
-- ---------------------------------------------------------------------
create table if not exists public.stores (
  id             bigint generated always as identity primary key,
  owner_id       uuid unique references auth.users(id) on delete set null,
  slug           text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,39}$'),
  name           text not null check (char_length(name) between 2 and 60),
  tagline        text check (char_length(tagline) <= 120),
  about          text check (char_length(about) <= 1500),
  category       text not null references public.categories(slug),
  emirate        text not null check (emirate in ('أبوظبي','دبي','الشارقة','عجمان','أم القيوين','رأس الخيمة','الفجيرة')),
  area           text check (char_length(area) <= 60),
  coverage       text not null default 'emirate' check (coverage in ('emirate','uae','gcc')),
  logo_url       text,
  cover_url      text,
  -- التواصل
  whatsapp       text check (whatsapp ~ '^[0-9]{9,15}$'),
  phone          text check (char_length(phone) <= 20),
  instagram      text check (char_length(instagram) <= 60),
  tiktok         text check (char_length(tiktok) <= 60),
  snapchat       text check (char_length(snapchat) <= 60),
  website        text check (char_length(website) <= 120),
  public_email   text check (char_length(public_email) <= 120),
  -- التشغيل
  mode           text not null default 'open' check (mode in ('open','busy','closed')),
  closed_until   date,
  notice         text check (char_length(notice) <= 140),
  prep_time      text check (char_length(prep_time) <= 40),
  delivery_fee   text check (char_length(delivery_fee) <= 40),
  min_order      numeric(10,2) check (min_order >= 0),
  pickup         boolean not null default false,
  delivery_note  text check (char_length(delivery_note) <= 160),
  -- الإدارة
  status         text not null default 'active' check (status in ('active','disabled','suspended','expired','deleted')),
  status_reason  text,
  license_status text not null default 'none' check (license_status in ('none','pending','approved','rejected')),
  license_note   text,
  approved_at    timestamptz,
  trial_ends_at  timestamptz default now() + interval '7 days',
  is_featured    boolean not null default false,
  plan           text not null default 'free' check (plan in ('free','founder','pro','premium')),
  plan_until     date,
  boost          smallint generated always as ((case when is_featured then 10 else 0 end) + (case plan when 'premium' then 3 when 'pro' then 2 when 'founder' then 2 else 0 end) + (case when license_status = 'approved' then 1 else 0 end)) stored,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index if not exists stores_public_idx on public.stores (status, emirate, category);
alter table public.stores enable row level security;

drop policy if exists stores_public_read on public.stores;
create policy stores_public_read on public.stores for select to anon, authenticated using (status = 'active');
drop policy if exists stores_owner_read on public.stores;
create policy stores_owner_read on public.stores for select to authenticated using (owner_id = auth.uid());
drop policy if exists stores_owner_update on public.stores;
create policy stores_owner_update on public.stores for update to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());
drop policy if exists stores_admin on public.stores;
create policy stores_admin on public.stores for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- الحارس: صاحب المتجر ما يعدل حقول الإدارة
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
     or new.approved_at is distinct from old.approved_at
     or new.trial_ends_at is distinct from old.trial_ends_at
     or new.is_featured is distinct from old.is_featured
     or new.plan is distinct from old.plan
     or new.plan_until is distinct from old.plan_until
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
drop trigger if exists stores_guard on public.stores;
create trigger stores_guard before update on public.stores for each row execute function public.stores_guard();

-- موقع المتجر (منفصل عشان ما يطلع للعامة إلا إذا التاجر فعّله)
create table if not exists public.store_locations (
  store_id   bigint primary key references public.stores(id) on delete cascade,
  lat        double precision not null check (lat between 22 and 27),
  lng        double precision not null check (lng between 51 and 57),
  note       text check (char_length(note) <= 160),
  is_public  boolean not null default false,
  updated_at timestamptz not null default now()
);
alter table public.store_locations enable row level security;
drop policy if exists loc_public on public.store_locations;
create policy loc_public on public.store_locations for select to anon, authenticated
  using (is_public and exists (select 1 from public.stores s where s.id = store_id and s.status = 'active'));
drop policy if exists loc_owner on public.store_locations;
create policy loc_owner on public.store_locations for all to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin())
  with check (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());

-- تسليم متجر قديم لصاحبه (المتاجر المنقولة من النسخة الأولى ما لها حساب)
create table if not exists public.store_claims (
  store_id   bigint primary key references public.stores(id) on delete cascade,
  code       text not null unique,
  created_at timestamptz not null default now()
);
alter table public.store_claims enable row level security;
revoke all on public.store_claims from anon, authenticated;

create or replace function public.admin_claim_code(p_store bigint)
returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare c text := upper(substr(md5(random()::text || clock_timestamp()::text), 1, 8));
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if (select owner_id from public.stores where id = p_store) is not null then raise exception 'already_claimed'; end if;
  insert into public.store_claims (store_id, code) values (p_store, c)
  on conflict (store_id) do update set code = excluded.code, created_at = now();
  return c;
end $$;

create or replace function public.claim_store(p_code text)
returns public.stores language plpgsql security definer set search_path = public, pg_temp as $$
declare cl public.store_claims; s public.stores;
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if exists (select 1 from public.stores where owner_id = auth.uid()) then raise exception 'has_store'; end if;
  select * into cl from public.store_claims where code = upper(trim(p_code));
  if not found then raise exception 'bad_code'; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = auth.uid() where id = cl.store_id and owner_id is null returning * into s;
  if not found then raise exception 'already_claimed'; end if;
  delete from public.store_claims where store_id = cl.store_id;
  return s;
end $$;

-- إنشاء متجر للتاجر بعد التسجيل
create or replace function public.create_my_store(p_name text, p_category text, p_emirate text, p_whatsapp text)
returns public.stores language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v_plan text; v_wa text := regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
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
end $$;

-- ---------------------------------------------------------------------
-- 4) المنتجات
-- ---------------------------------------------------------------------
create table if not exists public.products (
  id           uuid primary key default gen_random_uuid(),
  store_id     bigint not null references public.stores(id) on delete cascade,
  name         text not null check (char_length(name) between 1 and 80),
  description  text check (char_length(description) <= 600),
  price        numeric(10,2) check (price >= 0),
  old_price    numeric(10,2) check (old_price >= 0),
  section      text check (char_length(section) <= 40),
  images       text[] not null default '{}' check (cardinality(images) <= 6),
  is_available boolean not null default true,
  sort         int not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);
create index if not exists products_store_idx on public.products (store_id, sort);
alter table public.products enable row level security;

drop policy if exists products_public_read on public.products;
create policy products_public_read on public.products for select to anon, authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.status = 'active'));
drop policy if exists products_owner on public.products;
create policy products_owner on public.products for all to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()))
  with check (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop policy if exists products_admin on public.products;
create policy products_admin on public.products for all to authenticated using (public.is_admin()) with check (public.is_admin());

-- الباقة المجانية: 15 منتج
create or replace function public.products_limit()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare v_plan text;
begin
  new.updated_at := now();
  if tg_op = 'INSERT' then
    select plan into v_plan from public.stores where id = new.store_id;
    if v_plan = 'free' and (select count(*) from public.products where store_id = new.store_id) >= 15 then
      raise exception 'plan_limit_products' using errcode = 'P0001';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists products_limit on public.products;
create trigger products_limit before insert or update on public.products for each row execute function public.products_limit();

-- ---------------------------------------------------------------------
-- 5) الطلبات
-- ---------------------------------------------------------------------
create sequence if not exists public.order_number_seq start 1001;
create table if not exists public.orders (
  id                uuid primary key default gen_random_uuid(),
  number            text not null unique,
  store_id          bigint not null references public.stores(id) on delete cascade,
  items             jsonb not null,
  subtotal          numeric(10,2) not null default 0,
  customer_whatsapp text not null,
  customer_note     text,
  customer_location text,
  status            text not null default 'new' check (status in ('new','preparing','ready','delivered','cancelled')),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index if not exists orders_store_idx on public.orders (store_id, created_at desc);
alter table public.orders enable row level security;
revoke insert, update, delete on public.orders from anon, authenticated;
drop policy if exists orders_owner_read on public.orders;
create policy orders_owner_read on public.orders for select to authenticated
  using (exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()) or public.is_admin());

create or replace function public.create_order(p_store bigint, p_items jsonb, p_whatsapp text, p_note text default null, p_location text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v_lines jsonb := '[]'::jsonb; v_total numeric := 0; it jsonb; pr public.products; q int;
        v_wa text := regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g'); v_num text; v_priced boolean := true;
begin
  select * into s from public.stores where id = p_store and status = 'active';
  if not found then raise exception 'store_unavailable'; end if;
  if s.mode = 'closed' then raise exception 'store_closed'; end if;
  if v_wa like '05%' then v_wa := '971' || substr(v_wa, 2); end if;
  if length(v_wa) < 9 or length(v_wa) > 15 then raise exception 'bad_whatsapp'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 40 then raise exception 'bad_items'; end if;
  if (select count(*) from public.orders where customer_whatsapp = v_wa and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too_many_orders';
  end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(coalesce((it->>'qty')::int, 1), 50));
    select * into pr from public.products where id = (it->>'id')::uuid and store_id = p_store and is_available;
    if not found then raise exception 'product_unavailable'; end if;
    if pr.price is null then v_priced := false; end if;
    v_total := v_total + coalesce(pr.price, 0) * q;
    v_lines := v_lines || jsonb_build_object('id', pr.id, 'name', pr.name, 'qty', q, 'price', pr.price);
  end loop;
  v_num := 'SQ-' || nextval('public.order_number_seq');
  insert into public.orders (number, store_id, items, subtotal, customer_whatsapp, customer_note, customer_location)
  values (v_num, p_store, v_lines, v_total, v_wa, left(p_note, 300), left(p_location, 200));
  return jsonb_build_object('number', v_num, 'subtotal', v_total, 'priced', v_priced, 'lines', v_lines,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name,
                            'below_min', s.min_order is not null and v_priced and v_total < s.min_order, 'min_order', s.min_order);
end $$;

create or replace function public.set_order_status(p_order uuid, p_status text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_status not in ('new','preparing','ready','delivered','cancelled') then raise exception 'bad_status'; end if;
  update public.orders o set status = p_status, updated_at = now()
  where o.id = p_order and (public.is_admin() or exists (select 1 from public.stores s where s.id = o.store_id and s.owner_id = auth.uid()));
  if not found then raise exception 'not_allowed' using errcode = '42501'; end if;
end $$;

-- ---------------------------------------------------------------------
-- 6) العداد والإحصائيات
-- ---------------------------------------------------------------------
create table if not exists public.store_events (
  id         bigint generated always as identity primary key,
  store_id   bigint not null references public.stores(id) on delete cascade,
  kind       text not null check (kind in ('view','product_view','contact','order','share')),
  product_id uuid,
  visitor    text not null,
  created_at timestamptz not null default now()
);
create index if not exists store_events_idx on public.store_events (store_id, created_at desc);
create index if not exists store_events_dedupe on public.store_events (store_id, kind, visitor, created_at desc);
alter table public.store_events enable row level security;
revoke all on public.store_events from anon, authenticated;

create or replace function public.track_event(p_store bigint, p_kind text, p_visitor text, p_product uuid default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare v text := left(regexp_replace(coalesce(p_visitor, ''), '[^A-Za-z0-9_-]', '', 'g'), 40);
begin
  if p_kind not in ('view','product_view','contact','order','share') or v = '' then return; end if;
  if not exists (select 1 from public.stores where id = p_store and status = 'active') then return; end if;
  if auth.uid() is not null and exists (select 1 from public.stores where id = p_store and owner_id = auth.uid()) then return; end if;
  if exists (select 1 from public.store_events where store_id = p_store and kind = p_kind and visitor = v
             and product_id is not distinct from p_product and created_at > now() - interval '30 minutes') then return; end if;
  if (select count(*) from public.store_events where visitor = v and created_at > now() - interval '1 day') >= 300 then return; end if;
  insert into public.store_events (store_id, kind, product_id, visitor) values (p_store, p_kind, p_product, v);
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
    'orders_open', (select count(*) from orders where store_id = p_store and status in ('new','preparing','ready')),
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
-- 7) الرخص
-- ---------------------------------------------------------------------
create table if not exists public.license_requests (
  id          bigint generated always as identity primary key,
  store_id    bigint not null references public.stores(id) on delete cascade,
  file_path   text not null,
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  note        text,
  created_at  timestamptz not null default now(),
  reviewed_at timestamptz
);
alter table public.license_requests enable row level security;
revoke insert, update, delete on public.license_requests from anon, authenticated;
drop policy if exists license_read on public.license_requests;
create policy license_read on public.license_requests for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));

create or replace function public.submit_license(p_path text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores;
begin
  select * into s from public.stores where owner_id = auth.uid();
  if not found then raise exception 'no_store'; end if;
  if split_part(p_path, '/', 1) <> s.id::text then raise exception 'bad_path'; end if;
  insert into public.license_requests (store_id, file_path) values (s.id, p_path);
  perform set_config('souq.sys', 'on', true);
  update public.stores set license_status = 'pending', license_note = null where id = s.id;
end $$;

create or replace function public.review_license(p_request bigint, p_approve boolean, p_note text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.license_requests;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

-- ---------------------------------------------------------------------
-- 8) الدعم الفني (تذاكر بين التاجر والإدارة)
-- ---------------------------------------------------------------------
create table if not exists public.tickets (
  id         bigint generated always as identity primary key,
  store_id   bigint not null references public.stores(id) on delete cascade,
  subject    text not null check (char_length(subject) between 2 and 120),
  status     text not null default 'open' check (status in ('open','answered','closed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.ticket_messages (
  id         bigint generated always as identity primary key,
  ticket_id  bigint not null references public.tickets(id) on delete cascade,
  sender     text not null check (sender in ('merchant','admin','system')),
  body       text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
alter table public.tickets enable row level security;
alter table public.ticket_messages enable row level security;
revoke insert, update, delete on public.tickets, public.ticket_messages from anon, authenticated;
drop policy if exists tickets_read on public.tickets;
create policy tickets_read on public.tickets for select to authenticated
  using (public.is_admin() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop policy if exists ticket_messages_read on public.ticket_messages;
create policy ticket_messages_read on public.ticket_messages for select to authenticated
  using (exists (select 1 from public.tickets t join public.stores s on s.id = t.store_id
                 where t.id = ticket_id and (s.owner_id = auth.uid() or public.is_admin())));

create or replace function public.open_ticket(p_subject text, p_body text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; t bigint;
begin
  select * into s from public.stores where owner_id = auth.uid();
  if not found then raise exception 'no_store'; end if;
  if (select count(*) from public.tickets where store_id = s.id and created_at > now() - interval '1 day') >= 5 then raise exception 'too_many'; end if;
  insert into public.tickets (store_id, subject) values (s.id, trim(p_subject)) returning id into t;
  insert into public.ticket_messages (ticket_id, sender, body) values (t, 'merchant', trim(p_body));
  return t;
end $$;

create or replace function public.reply_ticket(p_ticket bigint, p_body text, p_close boolean default false)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare t public.tickets; is_owner boolean;
begin
  select * into t from public.tickets where id = p_ticket;
  if not found then raise exception 'not_found'; end if;
  is_owner := exists (select 1 from public.stores where id = t.store_id and owner_id = auth.uid());
  if public.is_admin() and not is_owner then
    if nullif(trim(coalesce(p_body, '')), '') is not null then
      insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'admin', trim(p_body));
    end if;
    update public.tickets set status = case when p_close then 'closed' else 'answered' end, updated_at = now() where id = t.id;
    if p_close then insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'system', 'أغلق الدعم التذكرة'); end if;
  elsif is_owner then
    if p_close then
      update public.tickets set status = 'closed', updated_at = now() where id = t.id;
      insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'system', 'أغلق التاجر التذكرة');
      return;
    end if;
    if t.status <> 'answered' then raise exception 'wait_for_admin'; end if;
    insert into public.ticket_messages (ticket_id, sender, body) values (t.id, 'merchant', trim(p_body));
    update public.tickets set status = 'open', updated_at = now() where id = t.id;
  else
    raise exception 'not_allowed' using errcode = '42501';
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 9) بلاغات الزوار عن المتاجر
-- ---------------------------------------------------------------------
create table if not exists public.reports (
  id         bigint generated always as identity primary key,
  store_id   bigint references public.stores(id) on delete cascade,
  reason     text not null check (reason in ('quality','no_reply','wrong_info','unlicensed','other','suggestion')),
  details    text check (char_length(details) <= 1000),
  contact    text check (char_length(contact) <= 80),
  visitor    text,
  status     text not null default 'new' check (status in ('new','reviewed','closed')),
  admin_note text,
  created_at timestamptz not null default now()
);
alter table public.reports enable row level security;
revoke insert, update, delete on public.reports from anon, authenticated;
drop policy if exists reports_admin on public.reports;
create policy reports_admin on public.reports for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.submit_report(p_store bigint, p_reason text, p_details text, p_contact text, p_visitor text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if (select count(*) from public.reports where visitor = p_visitor and created_at > now() - interval '1 day') >= 5 then raise exception 'too_many'; end if;
  insert into public.reports (store_id, reason, details, contact, visitor) values (p_store, p_reason, left(p_details, 1000), left(p_contact, 80), left(p_visitor, 40));
end $$;

-- ---------------------------------------------------------------------
-- 10) طلبات الشركاء: توصيل، موردين، جهات داعمة
-- ---------------------------------------------------------------------
create table if not exists public.partner_applications (
  id           bigint generated always as identity primary key,
  kind         text not null check (kind in ('delivery','supplier','sponsor')),
  org_name     text not null check (char_length(org_name) between 2 and 120),
  contact_name text check (char_length(contact_name) <= 80),
  emirate      text,
  phone        text check (char_length(phone) <= 20),
  email        text check (char_length(email) <= 120),
  details      text check (char_length(details) <= 1500),
  status       text not null default 'new' check (status in ('new','contacted','approved','rejected')),
  admin_note   text,
  created_at   timestamptz not null default now()
);
alter table public.partner_applications enable row level security;
revoke insert, update, delete on public.partner_applications from anon, authenticated;
drop policy if exists partners_admin on public.partner_applications;
create policy partners_admin on public.partner_applications for all to authenticated using (public.is_admin()) with check (public.is_admin());

create or replace function public.submit_partner(p_kind text, p_org text, p_contact text, p_emirate text, p_phone text, p_email text, p_details text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if coalesce(p_phone, '') = '' and coalesce(p_email, '') = '' then raise exception 'contact_required'; end if;
  if (select count(*) from public.partner_applications where (phone = p_phone or email = p_email) and created_at > now() - interval '1 day') >= 3 then raise exception 'too_many'; end if;
  insert into public.partner_applications (kind, org_name, contact_name, emirate, phone, email, details)
  values (p_kind, trim(p_org), p_contact, p_emirate, p_phone, p_email, p_details);
end $$;

-- ---------------------------------------------------------------------
-- 11) لوحة المشرف: الأرقام
-- ---------------------------------------------------------------------
create or replace function public.admin_overview()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  return jsonb_build_object(
    'stores_active', (select count(*) from stores where status = 'active'),
    'stores_trial', (select count(*) from stores where status = 'active' and approved_at is null),
    'stores_total', (select count(*) from stores where status <> 'deleted'),
    'licenses_pending', (select count(*) from license_requests where status = 'pending'),
    'tickets_open', (select count(*) from tickets where status = 'open'),
    'reports_new', (select count(*) from reports where status = 'new'),
    'partners_new', (select count(*) from partner_applications where status = 'new'),
    'orders_7d', (select count(*) from orders where created_at > now() - interval '7 days'),
    'views_7d', (select count(*) from store_events where kind = 'view' and created_at > now() - interval '7 days'),
    'founder_taken', (select count(*) from stores where plan = 'founder')
  );
end $$;

-- ---------------------------------------------------------------------
-- 12) انتهاء فترة التجربة (المتجر يختفي إذا ما اعتمدت رخصته خلال 7 أيام)
-- ---------------------------------------------------------------------
create or replace function public.expire_trials()
returns int language plpgsql security definer set search_path = public, pg_temp as $$
declare n int;
begin
  update public.stores set status = 'expired', status_reason = 'انتهت فترة التجربة بدون اعتماد الرخصة'
  where status = 'active' and approved_at is null and trial_ends_at < now();
  get diagnostics n = row_count;
  return n;
end $$;

do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    raise notice 'pg_cron not available: enable it from Database > Extensions, then run this block again';
  end;
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname in ('souq-expire-trials', 'souq-prune-events');
    perform cron.schedule('souq-expire-trials', '23 * * * *', 'select public.expire_trials()');
    perform cron.schedule('souq-prune-events', '17 3 * * *', $c$delete from public.store_events where created_at < now() - interval '365 days'$c$);
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 13) الملفات: صور المتاجر (عامة) والرخص (خاصة)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('media', 'media', true, 1048576, array['image/webp','image/jpeg','image/png']),
  ('licenses', 'licenses', false, 5242880, array['image/webp','image/jpeg','image/png','application/pdf'])
on conflict (id) do nothing;

create or replace function public.my_store_id()
returns text language sql stable security definer set search_path = public, pg_temp as
$$ select id::text from public.stores where owner_id = auth.uid() $$;

drop policy if exists media_read on storage.objects;
create policy media_read on storage.objects for select to anon, authenticated using (bucket_id = 'media');
drop policy if exists media_write on storage.objects;
create policy media_write on storage.objects for insert to authenticated
  with check (bucket_id = 'media' and (storage.foldername(name))[1] = public.my_store_id());
drop policy if exists media_update on storage.objects;
create policy media_update on storage.objects for update to authenticated
  using (bucket_id = 'media' and (storage.foldername(name))[1] = public.my_store_id());
drop policy if exists media_delete on storage.objects;
create policy media_delete on storage.objects for delete to authenticated
  using (bucket_id = 'media' and ((storage.foldername(name))[1] = public.my_store_id() or public.is_admin()));

drop policy if exists licenses_write on storage.objects;
create policy licenses_write on storage.objects for insert to authenticated
  with check (bucket_id = 'licenses' and (storage.foldername(name))[1] = public.my_store_id());
drop policy if exists licenses_read on storage.objects;
create policy licenses_read on storage.objects for select to authenticated
  using (bucket_id = 'licenses' and ((storage.foldername(name))[1] = public.my_store_id() or public.is_admin()));

-- ---------------------------------------------------------------------
-- 14) الصلاحيات النهائية
-- ---------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'public.create_my_store(text, text, text, text)', 'public.set_order_status(uuid, text)',
    'public.store_stats(bigint, integer)', 'public.submit_license(text)',
    'public.review_license(bigint, boolean, text)', 'public.open_ticket(text, text)',
    'public.reply_ticket(bigint, text, boolean)', 'public.admin_overview()',
    'public.admin_claim_code(bigint)', 'public.claim_store(text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated, service_role', f);
  end loop;
  revoke execute on function public.expire_trials() from public, anon, authenticated;
end $$;

notify pgrst, 'reload schema';

-- للتأكد: لازم يطلع 14 تصنيف وجدولين ملفات
select (select count(*) from public.categories) as categories,
       (select count(*) from storage.buckets where id in ('media','licenses')) as buckets;


-- ##################### import_old_stores.sql #####################
-- =====================================================================
--  نقل متاجر النسخة الأولى إلى النسخة الجديدة (5 متاجر + منتجاتهم وعروضهم)
--  شغّله مرة وحدة بعد schema.sql. الصور موجودة داخل الموقع في assets/legacy
--  المتاجر تنضاف بدون صاحب حساب. من لوحة الإدارة › المتاجر اضغط "رابط التسليم"
--  وأرسله لصاحب المتجر، يسجل فيه ويستلم متجره.
-- =====================================================================
begin;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('sushi-crave', 'رغبة السوشي', 'أطباق يابانية مبتكرة بطابع عصري ونكهات غنية', 'أطباق يابانية مبتكرة بطابع عصري ونكهات غنية. نهتم بأدق التفاصيل في التحضير، ونستخدم مكونات مختارة بعناية لنقدم تجربة طعام مختلفة تجمع بين الجودة والطعم المميز.', 'food', 'أبوظبي', 'uae', 'assets/legacy/p11-sq.webp', 'assets/legacy/p11-6-1.webp', '971507657056', 'scrave.ae', null,
  'active', 'approved', '2026-06-16T16:12:06+00', null, true, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('motcha', 'موتشا - Motcha', 'نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.', 'اول براند ماتشا صينية في الامارات، نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.', 'drinks', 'دبي', 'uae', 'assets/legacy/p2-sq.webp', 'assets/legacy/p2-6-1.webp', '971555307912', 'motcha.ae', 'https://motcha.ae/',
  'active', 'approved', '2026-06-16T16:12:09+00', null, true, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('dukhon-hajar', 'دخون هاجر', 'دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة', 'دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة. نوفر لعملائنا تشكيلة راقية من دهن العود، البخور المعمول، والعطور التقليدية التي تمزج بين الأصالة والجودة العالية', 'perfume', 'الشارقة', 'uae', 'assets/legacy/p6-sq.webp', 'assets/legacy/p6-1-1.webp', '971569066061', 'dukhon.hajar', null,
  'active', 'approved', '2026-05-15T00:13:05+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('glow-tan', 'قلو تان', 'نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس', 'نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس، باستخدام منتجات عالية الجودة تناسب جميع ألوان البشرة مع نتائج تدوم لفترة طويلة.', 'care', 'أبوظبي', 'uae', 'assets/legacy/p8-sq.webp', 'assets/legacy/p8-1.webp', null, 'glowtan.ae', null,
  'active', 'approved', '2026-05-15T00:13:07+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('cards-play-qs', 'ورقة لعب قص', 'أوراق لعب فاخرة - تجربة احترافية في كل لعبة', 'اوراق لعب فاخرة - تجربة احترافية في كل لعبة.', 'kids', 'أبوظبي', 'emirate', 'assets/legacy/p1-sq.webp', 'assets/legacy/p1-1.webp', '971504730573', 'cardsplayuae', null,
  'active', 'approved', '2026-04-18T13:24:05+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا 5 جم', 'مسحوق ماتشا عضوي من الدرجة 6A ذو لون نابض بالحياة، ومذاق ناعم، ورائحة تشبه الشوكولاتة البيضاء، وطاقة طبيعية لمنحك دفعة هادئة ومتوازنة.

• خالي من المواد المضافة
• مثالي للمبتدئين والخبراء
• يمكن استخدامه في وصفات الحلويات والمشروبات
• عبوة عملية مناسبة للسفر', 15, 'مشروبات', array['assets/legacy/p2-6-1.webp','assets/legacy/p2-6-2.webp']::text[], 0 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ماتشا 5 جم');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا', 'تجربة النكهة والجودة الصينية الأصيلة مع ماتشا الدرجة الاحتفالية العضوية، يتم حصد أوراق الشاي بعناية من الظل للحفاظ على اللون الأخضر الزمردي والمذاق الغني والقوام الكريمي.

• الوزن: 50 جرام (تكفي لتحضير 25-30 كوب)
• الجودة: عضوية 100%، خالية من الإضافات والمواد الحافظة.
• النكهة: تمتاز بحلاوة طبيعية خفيفة وبدون مرارة تماماً.', 129, 'مشروبات', array['assets/legacy/p2-5.webp','assets/legacy/p2-5-1.webp','assets/legacy/p2-5-2.webp','assets/legacy/p2-5-3.webp']::text[], 1 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ملعقة ماتشا', 'ملعقة ماتشا حديد مقاوم للصدأ بلونين ذهبي و فضي', 39, 'أدوات', array['assets/legacy/p2-1.webp','assets/legacy/p2-1-1.webp','assets/legacy/p2-1-2.webp','assets/legacy/p2-1-3.webp']::text[], 2 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ملعقة ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كوب ماتشا', 'كوب ماتشا مميز

• تصميم مريح وأنيق: الشكل المتموج يوفر راحة أثناء الإمساك به ويمنع انزلاقه.
• زجاج بوروسيليكات متين وآمن غذائياً، لا يمتص الروائح أو النكهات.
• يتحمل المشروبات الساخنة والباردة دون أن يتصدع.
• هدية مميزة وأنيقة لعشاق الماتشا.', 49, 'أدوات', array['assets/legacy/p2-2.webp']::text[], 3 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'كوب ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عدة ماتشا', 'عدة الماتشا المتكاملة تجربة النكهة والجودة الصينية الأصيلة، لتحضير كوب مثالي من الماتشا في منزلك، صممت مجموعتنا بعناية فائقة لتأخذك في رحلة تبدأ من لحظة فتح العلبة وحتى آخر رشفة.', 139, 'أدوات', array['assets/legacy/p2-3-1.webp','assets/legacy/p2-3-2.webp']::text[], 4 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'عدة ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ورقة لعب قص', 'بطاقات لعب احترافية فاخرة مصنوعة من أجود أنواع الورق المقوى، مقاومة للثني والتمزق. مناسبة للمحترفين والهواة على حد سواء. تصميم كلاسيكي أنيق مع لمسات عصرية. تأتي في علبة هدايا فاخرة.

• مكونة من 52 بطاقة + 2 بطاقة جوكر
• ورق فاخر مقاوم للماء
• تغليف جيد
• جودة عالية', 29, null, array['assets/legacy/p1-1.webp','assets/legacy/p1-2.webp','assets/legacy/p1-3.webp']::text[], 5 from public.stores where slug = 'cards-play-qs'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'cards-play-qs' and p.name = 'ورقة لعب قص');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون شوق', 'دخون شوق هو بخور تقليدي مميز يجمع بين العود والعنبر ليمنحك تجربة عطرية غنية. مصنوع بعناية من أجود المكونات الطبيعية، ليدوم طويلاً وينشر أجواء من الفخامة والدفء في المكان.

• بخور عربي فاخر
• مزيج العود والعنبر
• رائحة دافئة وجذابة
• يدوم طويلاً
• مكونات طبيعية 100%', null, 'بخور', array['assets/legacy/p6-1-1.webp','assets/legacy/p6-1-2.webp']::text[], 6 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون شوق');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون ميره', 'دخون ميره يجمع بين نفحات العود والورد ليمنحك تجربة عطرية راقية. يتميز بتركيز عالٍ يدوم طويلاً، ويضفي لمسة من الأناقة على المجالس.

• بخور فاخر
• مزيج العود والورد
• رائحة زكية
• تركيز عالٍ
• يدوم طويلاً', null, 'بخور', array['assets/legacy/p6-2-1.webp','assets/legacy/p6-2-2.webp']::text[], 7 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون ميره');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون العنود', 'دخون العنود هو بخور عربي أصيل يعبق برائحة العود والعنبر والمسك. يمنح المكان جوًا من الدفء والروحانية، مثالي للمناسبات الخاصة والاسترخاء.

• بخور عربي أصيل
• مزيج العود والعنبر والمسك
• رائحة شرقية
• يدوم طويلاً
• مناسب للمجالس', null, 'بخور', array['assets/legacy/p6-3-1.webp','assets/legacy/p6-3-2.webp']::text[], 8 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون العنود');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون العين', 'دخون العين يجمع بين العود الفاخر ولمسات من الزعفران والعنبر ليقدم تجربة عطرية فريدة تعبق بالأصالة. مثالي لإضفاء أجواء تراثية عربية.

• بخور فاخر
• مزيج العود والزعفران والعنبر
• رائحة تراثية
• يدوم طويلاً
• إطلالة عربية أصيلة', null, 'بخور', array['assets/legacy/p6-4-1.webp','assets/legacy/p6-4-3.webp','assets/legacy/p6-4-4.webp']::text[], 9 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون العين');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون سوسن', 'دخون سوسن يمزج بين العود الدافئ وزهور الياسمين ليمنحك رائحة منعشة وجذابة. مناسب للاستخدام اليومي ولمن يحب العطور الخفيفة.

• بخور ناعم
• مزيج العود والياسمين
• رائحة منعشة
• مناسب للاستخدام اليومي
• عطر خفيف وجذاب', null, 'بخور', array['assets/legacy/p6-5-1.webp','assets/legacy/p6-5-2.webp']::text[], 10 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون سوسن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون مارية', 'دخون مارية هو بخور مميز يجمع بين العود الهندي والعنبر الفاخر ليمنحك تجربة عطرية غامرة. يدوم طويلاً وينشر الفخامة في المكان.

• بخور فاخر
• عود هندي وعنبر
• رائحة غامرة
• يدوم طويلاً
• فخامة عالية', null, 'بخور', array['assets/legacy/p6-6-1.webp','assets/legacy/p6-6-2.webp']::text[], 11 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون مارية');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود شمس المعطر', 'عود شمس المعطر هو عود طبيعي ممتاز يتميز برائحة خشبية عميقة مع لمسات حلوة. يحضر بعناية فائقة ليمنحك تجربة عطرية أصيلة تعبق بالفخامة.

• عود طبيعي فاخر
• رائحة خشبية دافئة
• يدوم طويلاً
• مناسب للمناسبات
• فخامة وأصالة', null, 'عود', array['assets/legacy/p6-7-1.webp','assets/legacy/p6-7-2.webp']::text[], 12 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود شمس المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود الشيخ محمد', 'عود الشيخ محمد هو عود طبيعي من أجود الأنواع، يتميز برائحة خشبية نقية وقوية. يعبق المكان بأجواء أصيلة تليق بالمجالس الراقية.

• عود طبيعي فاخر
• رائحة خشبية نقية
• قوي ويدوم طويلاً
• مناسب للمجالس الراقية
• أصالة عربية', null, 'عود', array['assets/legacy/p6-8-1.webp','assets/legacy/p6-8-2.webp']::text[], 13 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود الشيخ محمد');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود سيف الامارات', 'عود سيف الامارات هو عود طبيعي يجمع بين الفخامة والقوة، برائحة خشبية غنية تعكس روح الأصالة الإماراتية. مثالي للمناسبات الوطنية والخاصة.

• عود إماراتي فاخر
• رائحة خشبية غنية
• قوي وفخم
• يدوم طويلاً
• روح الأصالة', null, 'عود', array['assets/legacy/p6.webp']::text[], 14 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود سيف الامارات');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود الشيخ منصور', 'عود الشيخ منصور يتميز برائحة خشبية ناعمة مع لمسات من العنبر، ليمنحك تجربة عطرية هادئة ومريحة. مناسب للاسترخاء والتأمل.

• عود فاخر
• رائحة خشبية ناعمة
• لمسات عنبر
• يدوم طويلاً
• مناسب للاسترخاء', null, 'عود', array['assets/legacy/p6-9-1.webp','assets/legacy/p6-9-2.webp']::text[], 15 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود الشيخ منصور');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'لبان الصفوة المعطر', 'لبان الصفوة المعطر هو أجود أنواع اللبان العماني المضاف إليه عطور العود الفاخرة، ليمنحك تجربة تبخير فريدة. ينعش المكان ويهدئ النفس.

• لبان عماني فاخر
• معطر بروائح العود
• ينعش المكان
• يهدئ النفس
• جودة عالية', null, 'لبان', array['assets/legacy/p6-910-1.webp']::text[], 16 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'لبان الصفوة المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'لبان بالعود المعطر', 'لبان بالعود المعطر يجمع بين نقاء اللبان العماني ودهن العود الفاخر، ليمنحك رائحة مميزة تجمع بين العطور الشرقية الأصيلة. مثالي للتبخير اليومي.

• لبان عماني طبيعي
• ممزوج بدهن العود
• رائحة شرقية أصيلة
• مناسب للاستخدام اليومي
• ينعش الأجواء', null, 'لبان', array['assets/legacy/p6-910-1.webp']::text[], 17 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'لبان بالعود المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'باقة المحبة المصغرة', 'للهدايا وللي يحبون ينوعون', null, 'عروض', array['assets/legacy/p6-d-1.webp','assets/legacy/p6-d-2.webp']::text[], 18 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'باقة المحبة المصغرة');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'الدلع ما يليق إلا فيكم', 'هدية مدخن مع كل طلب - حتى نفاذ الكمية', null, 'عروض', array['assets/legacy/p6-d-3.webp']::text[], 19 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'الدلع ما يليق إلا فيكم');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'قلو تان', 'جلسة تان احترافية تمنحك لون برونزي متناسق وطبيعي باستخدام منتجات آمنة تدوم نتائجها لعدة أيام، مثالية للمناسبات والإطلالات اليومية.

• نتيجة طبيعية
• مناسب لجميع البشرة
• يدوم 5-10 أيام', 55, null, array['assets/legacy/p8-1.webp']::text[], 20 from public.stores where slug = 'glow-tan'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'glow-tan' and p.name = 'قلو تان');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سوب رامن', 'شوربة رامن دافئة ولذيذة، تحتوي على نودلز طازجة في مرق غني ومتبل. وجبة خفيفة ومريحة في أي وقت.

• نودلز طازجة
• مرق غني
• طعم تقليدي', 30, 'أطباق رئيسية', array['assets/legacy/p11-6-1.webp','assets/legacy/p11-6-2.webp']::text[], 21 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سوب رامن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تمبورا باك', 'باك يجمع بين قطع التيمبورا المقرمشة والصوص الكريمي، مغطى بطبقة من الجبن المحمر. وجبة مشبعة بنكهة مدخنة.

• تيمبورا مقرمش
• صوص كريمي حار/عادي
• جبنة محمرة
• حجم كبير', 45, 'أطباق رئيسية', array['assets/legacy/p11-2-1.webp','assets/legacy/p11-2-2.webp']::text[], 22 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تمبورا باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تونة باك', 'باك لذيذ بحشوة التونة الطازجة الممزوجة بالمايونيز والخضروات، مغطاة بطبقة من الجبن الذائب ومخبوزة حتى تصبح ذهبية.

• تونة طازجة
• مايونيز
• خضروات
• جبنة ذائبة', 36, 'أطباق رئيسية', array['assets/legacy/p11-3-1.webp','assets/legacy/p11-3-2.webp']::text[], 23 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تونة باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'فيج نودلز', 'نودلز مقلية مع تشكيلة من الخضروات الطازجة والصلصة الآسيوية المميزة. طبق نباتي شهي ومشبع.

• نودلز مقلية
• خضروات طازجة
• صلصة آسيوية
• طبق نباتي', 35, 'أطباق رئيسية', array['assets/legacy/p11-5-1.webp','assets/legacy/p11-5-2.webp']::text[], 24 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'فيج نودلز');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كريزي كراب باك', 'باك شهي بحشوة كابوريا طازجة مع صوص كريمي وجبنة ذائبة، يقدم ساخناً مع طبقة مقرمشة. طبق غني ومثالي لمحبي الكابوريا.

• باك كابوريا
• صوص كريمي
• جبنة ذائبة
• طبقة مقرمشة', 37, 'أطباق رئيسية', array['assets/legacy/p11-1-2.webp','assets/legacy/p11-1-1.webp']::text[], 25 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كريزي كراب باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'هاف آند هاف باك', 'أفضل خيار لمحبي التنوع! نصف باك بالتيمبورا الحار/العادي ونصف بكرياب الكابوريا الكريمي، مغطى بالجبن. يجمع بين النكهتين في طبق واحد.

• نصف تيمبورا حار/عادي
• نصف كابوريا
• صوص كريمي
• جبنة ذائبة', 42, 'أطباق رئيسية', array['assets/legacy/p11-4-1.webp','assets/legacy/p11-4-2.webp']::text[], 26 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'هاف آند هاف باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تشيزي رامن', 'تجربة فريدة لمحبي الجبن! رامن كريمي غني يقدم مع طبقة من الجبن الذائب، يخلق مزيجاً لا يقاوم بين النكهات الآسيوية والجبن.

• رامن كريمي
• جبن ذائب
• نكهة غنية
• لمحبي الجبن', 33, 'أطباق رئيسية', array['assets/legacy/p11-9-2.webp','assets/legacy/p11-9-1.webp']::text[], 27 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تشيزي رامن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تيمبورا بول', 'وعاء مميز يجمع بين الأرز الياباني الطري وشرائح اللحم أو الدجاج مع الخضروات والصلصة الخاصة. وجبة متكاملة ومشبعة.

• أرز ياباني
• شرائح لحم أو دجاج
• خضروات طازجة
• صلصة خاصة
• وجبة متكاملة', 39, 'أطباق رئيسية', array['assets/legacy/p11-15-1.webp']::text[], 28 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تيمبورا بول');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'إدامامي حار', 'فول الصويا الأخضر (الإدامامي) مسلوق ومتبل بخلطة حارة مميزة. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• سبايسي - حار
• مقبلات صحية
• يفتح الشهية', 27, 'مقبلات', array['assets/legacy/p11-7-1.webp']::text[], 29 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'إدامامي حار');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'إدامامي', 'فول الصويا الأخضر (الإدامامي) مسلوق. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• مقبلات صحية
• يفتح الشهية', 20, 'مقبلات', array['assets/legacy/p11-7-2.webp']::text[], 30 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'إدامامي');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سلطة خيار - كبير', 'سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم كبير
• طبق جانبي', 22, 'مقبلات', array['assets/legacy/p11-8-2.webp','assets/legacy/p11-8-1.webp']::text[], 31 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سلطة خيار - كبير');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سلطة خيار', 'سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم صغير
• طبق جانبي', 15, 'مقبلات', array['assets/legacy/p11-8-1.webp','assets/legacy/p11-8-2.webp']::text[], 32 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سلطة خيار');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كيكة سوشي', 'استمتع بتجربة فريدة مع كيكة السوشي، حيث يتم ترتيب طبقات من الأرز الياباني بالخل، وشرائح السمك الطازج، والأفوكادو، والخيار، مع صوص المايونيز الحار وصلصة الصويا. تقدم باردة ومقطعة مثل الكيكة.

• أرز سوشي
• سمك سلمون طازج
• أفوكادو
• خيار
• مايونيز حار
• صلصة صويا
• طحينة سمسم
• أعشاب بحرية', 55, 'حلويات', array['assets/legacy/p11-14-1.webp','assets/legacy/p11-14-2.webp']::text[], 33 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كيكة سوشي');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا', 'ماتشا هو شاي أخضر ياباني ناعم ومطحون، يُخفق مع الماء الساخن حتى يصبح رغويًا. يتميز بنكهته الغنية ومضادات الأكسدة العالية. يقدم باردًا أو ساخنًا حسب الرغبة.

• شاي أخضر ياباني
• غني بمضادات الأكسدة
• يقدم بارد أو ساخن
• قليل السكر
• طعم غني وكريمي', 26, 'مشروبات', array['assets/legacy/p11-16-1.webp','assets/legacy/p11-16-2.webp','assets/legacy/p11-16-3.webp','assets/legacy/p11-16-4.webp']::text[], 34 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا الفراولة', 'مزيج منعش وخفيف يجمع بين جودة الماتشا وحلاوة الفراولة الطبيعية. تتركز الماتشا بلونها الأخضر العشبي المركز فوق طبقة من الفراولة، مما يوفر طاقة طبيعية ونكهة قوية.

• الماتشا: درجة ممتازة، بلون أخضر عشبي داكن وقوام صافي.
• الفراولة: طبقة سفلية كثيفة من الفراولة الطبيعية.
• سعرات حرارية: منخفضة مقارنة بماتشا الحليب.', 32, 'مشروبات', array['assets/legacy/p11-16-5.webp']::text[], 35 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'ماتشا الفراولة');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سبرايت - Sprite', 'سبرايت المنعش بطعم الليمون الحامض والبارد، الخيار الأمثل ليوم دافئ.', 5, 'مشروبات', array['assets/legacy/p11-12.webp']::text[], 36 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سبرايت - Sprite');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'جينجر أيل - Ginger Ale', 'مشروب جينجر أيل الخفيف بنكهة الزنجبيل المميزة، مثالي لإنعاش الحلق بعد الوجبة.', 6, 'مشروبات', array['assets/legacy/p11-11.webp']::text[], 37 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'جينجر أيل - Ginger Ale');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'فانتا فراولة - Strawberry Fanta', 'فانتا بنكهة الفراولة الحلوة والمنعشة، لمحبي المشروبات الغازية بالفواكه.', 5, 'مشروبات', array['assets/legacy/p11-13.webp']::text[], 38 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'فانتا فراولة - Strawberry Fanta');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كوكاكولا - Coke', 'مشروب الكوكاكولا الكلاسيكي، بارد ومنعش، الرفيق المثالي لوجبتك.', 5, 'مشروبات', array['assets/legacy/p11-10-1.webp']::text[], 39 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كوكاكولا - Coke');

commit;

-- للتأكد
select s.name, count(p.id) as products from public.stores s left join public.products p on p.store_id = s.id
where s.slug in ('sushi-crave','motcha','dukhon-hajar','glow-tan','cards-play-qs') group by s.name order by 2 desc;


-- ##################### migration_v21.sql #####################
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

update public.orders set token = replace(gen_random_uuid()::text, '-', '') where token is null;
alter table public.orders alter column token set default replace(gen_random_uuid()::text, '-', '');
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


-- ##################### migration_v22.sql #####################
-- =====================================================================
--  تحديث 2.2: تصحيح فلاتر السوق
--  1) كل منتج له قسم خاص فيه (كيكة عند مطعم تطلع في الحلويات، مشروب في المشروبات)
--     وإذا التاجر ما حدد، ياخذ قسم المتجر.
--  2) فلتر الإمارة: المتاجر اللي في الإمارة نفسها، أو اللي التاجر حددها في "يوصل لـ".
--     (قبل كان أي متجر "يخدم كل الإمارات" يطلع في كل إمارة)
--  آمن تعيد تشغيله.
-- =====================================================================

alter table public.products add column if not exists category text references public.categories(slug) on update cascade on delete set null;
create index if not exists products_category_idx on public.products (category);

-- تعبئة أولى من أقسام التجار الموجودة
update public.products set category = 'sweets'
  where category is null and (section ilike '%حلو%' or section ilike '%كيك%' or section ilike '%حلا%');
update public.products set category = 'drinks'
  where category is null and (section ilike '%مشروب%' or section ilike '%عصير%' or section ilike '%قهو%');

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
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (p_emirate is null or s.emirate = p_emirate or p_emirate = any(coalesce(s.delivery_emirates, '{}')))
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
      case when p_emirate is not null then (s.emirate = p_emirate)::int end desc,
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
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (p_emirate is null or s.emirate = p_emirate or p_emirate = any(coalesce(s.delivery_emirates, '{}')))
      and (p_filter is null or (p_filter = 'licensed' and s.license_status = 'approved') or (p_filter = 'pickup' and s.pickup)
           or (p_filter = 'today' and s.mode = 'open') or p_filter in ('preorder','offers'))
    order by case when p_emirate is not null then (s.emirate = p_emirate)::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

grant execute on function public.browse_products(text, text, text, text, text, integer, integer, bigint) to anon, authenticated;
grant execute on function public.browse_stores(text, text, text, text, text, integer, integer) to anon, authenticated;
notify pgrst, 'reload schema';

select
  (select count(*) from public.products where category = 'sweets') as sweets_products,
  (select count(*) from public.products where category = 'drinks') as drinks_products,
  'ok' as migration_v22;


-- ##################### migration_v23.sql #####################
-- =====================================================================
--  تحديث 2.3: اختيار أكثر من فلتر مع بعض
--  (أكثر من إمارة، وأكثر من خيار مثل العروض + مرخص فقط + المفضلة)
--  آمن تعيد تشغيله.
-- =====================================================================

drop function if exists public.browse_products(text, text, text, text, text, integer, integer, bigint);
drop function if exists public.browse_products(text, text, text, text, text, integer, integer, bigint, text[]);
drop function if exists public.browse_stores(text, text, text, text, text, integer, integer);
drop function if exists public.browse_stores(text, text, text, text, text, integer, integer, text[]);

create or replace function public.browse_products(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_store bigint default null,
  p_ids text[] default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t  text   := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), '');
  em text[] := nullif(array_remove(string_to_array(coalesce(p_emirate, ''), ','), ''), '{}');
  fl text[] := nullif(array_remove(string_to_array(coalesce(p_filter, ''), ','), ''), '{}');
  r  jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed'))
        and (not 'preorder' = any(fl) or p.prep_days > 0)
        and (not 'offers' = any(fl) or p.old_price > p.price or p.section in ('عروض','عرض','العروض'))
        and (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
      case when em is not null then (s.emirate = any(em))::int end desc,
      case when p_sort = 'top' then public.store_rank(s) + greatest(0, 6 * (1 - extract(epoch from (now() - p.created_at)) / (14 * 86400))) end desc nulls last,
      p.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

create or replace function public.browse_stores(
  p_q text default null, p_cat text default null, p_emirate text default null, p_filter text default null,
  p_sort text default 'top', p_limit int default 24, p_offset int default 0, p_ids text[] default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare
  t  text   := nullif(trim(regexp_replace(coalesce(p_q, ''), '[%_\\]', ' ', 'g')), '');
  em text[] := nullif(array_remove(string_to_array(coalesce(p_emirate, ''), ','), ''), '{}');
  fl text[] := nullif(array_remove(string_to_array(coalesce(p_filter, ''), ','), ''), '{}');
  r  jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (p_ids is null or s.id::text = any(p_ids))
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)
        and (not 'today' = any(fl) or s.mode = 'open')))
    order by case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $$;

grant execute on function public.browse_products(text, text, text, text, text, integer, integer, bigint, text[]) to anon, authenticated;
grant execute on function public.browse_stores(text, text, text, text, text, integer, integer, text[]) to anon, authenticated;
notify pgrst, 'reload schema';

select 'ok' as migration_v23;

-- ##################### migration_v24.sql #####################
-- =====================================================================
-- سوق المشاريع v2.4  (يشتغل بعد v23، وتقدر تعيد تشغيله بأمان)
-- 1) خيارات المنتج مجموعات: الحجم، النكهة، اللون… والعميل يختار من كل مجموعة
-- 2) المنتج ما ينزل للسوق إلا ببيانات كافية (صورة، وصف، سعر، مكونات/خامات)
-- 3) رفض العميل للتعديل ما يلغي الطلب: يرجع للطلب الأصلي
-- 4) التذاكر: لكل الحسابات، وتبين مين أرسلها وليش
-- 5) حذف الحساب نهائياً: العميل بنفسه، والتاجر عن طريق الدعم
-- 6) رابط تسليم المتجر يبين المتجر قبل التسجيل
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1) مجموعات الخيارات
-- ---------------------------------------------------------------------
alter table public.products add column if not exists option_groups jsonb not null default '[]'::jsonb;
alter table public.products drop constraint if exists products_options_check;
alter table public.products drop constraint if exists products_option_groups_check;
alter table public.products add constraint products_option_groups_check
  check (jsonb_typeof(option_groups) = 'array' and jsonb_array_length(option_groups) <= 4 and cardinality(option_values) <= 40);

update public.products
   set option_groups = jsonb_build_array(jsonb_build_object('n', coalesce(nullif(trim(option_name), ''), 'النوع'), 'v', to_jsonb(option_values)))
 where cardinality(option_values) > 0 and option_groups = '[]'::jsonb;

-- تنظيف المجموعات + فحص البيانات قبل ما ينزل المنتج للسوق
create or replace function public.products_quality()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare g jsonb; v_groups jsonb := '[]'::jsonb; v_vals text[]; v_all text[] := '{}'; v_cat text; v_kind text; v_miss text[] := '{}';
begin
  -- لو جات خيارات بالطريقة القديمة (اسم + قيم) نحولها لمجموعة وحدة
  if jsonb_typeof(new.option_groups) is distinct from 'array' then new.option_groups := '[]'::jsonb; end if;
  if new.option_groups = '[]'::jsonb and cardinality(new.option_values) > 0
     and (tg_op = 'INSERT' or new.option_values is distinct from old.option_values or new.option_name is distinct from old.option_name) then
    new.option_groups := jsonb_build_array(jsonb_build_object('n', coalesce(nullif(trim(new.option_name), ''), 'النوع'), 'v', to_jsonb(new.option_values)));
  end if;
  for g in select * from jsonb_array_elements(new.option_groups) loop
    select array_agg(x order by o) into v_vals from (
      select x, min(o) o from jsonb_array_elements_text(case when jsonb_typeof(g->'v') = 'array' then g->'v' else '[]'::jsonb end) with ordinality as t(x0, o),
             lateral (select left(trim(x0), 40) x) l
      where trim(x0) <> '' group by x) s;
    if coalesce(cardinality(v_vals), 0) = 0 then continue; end if;
    if cardinality(v_vals) > 12 then raise exception 'too_many_options'; end if;
    v_groups := v_groups || jsonb_build_object('n', left(coalesce(nullif(trim(g->>'n'), ''), 'النوع'), 30), 'v', to_jsonb(v_vals));
    v_all := v_all || v_vals;
  end loop;
  new.option_groups := v_groups;
  new.option_values := v_all;
  new.option_name := case when jsonb_array_length(v_groups) > 0 then v_groups->0->>'n' end;

  -- فحص البيانات: للمنتج الجديد، أو لما يتعدل محتواه وهو متوفر
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  if new.is_available and (tg_op = 'INSERT'
       or new.name is distinct from old.name or new.description is distinct from old.description
       or new.images is distinct from old.images or new.price is distinct from old.price
       or new.ingredients is distinct from old.ingredients or new.option_groups is distinct from old.option_groups) then
    select coalesce(new.category, s.category) into v_cat from public.stores s where s.id = new.store_id;
    v_kind := case when v_cat in ('food','sweets','drinks') then 'food'
                   when v_cat in ('perfume','care','spices') then 'care'
                   when v_cat in ('crafts','gifts','fashion','art','kids') then 'made' else 'other' end;
    if coalesce(cardinality(new.images), 0) = 0 then v_miss := v_miss || 'صورة'::text; end if;
    if char_length(trim(coalesce(new.description, ''))) < 20 then v_miss := v_miss || 'وصف واضح'::text; end if;
    if new.price is null then v_miss := v_miss || 'السعر'::text; end if;
    if v_kind <> 'other' and char_length(trim(coalesce(new.ingredients, ''))) < 3 then
      v_miss := v_miss || (case when v_kind = 'made' then 'الخامات' else 'المكونات' end)::text;
    end if;
    if cardinality(v_miss) > 0 then raise exception 'product_incomplete:%', array_to_string(v_miss, '، '); end if;
  end if;
  return new;
end $$;
drop trigger if exists products_quality on public.products;
create trigger products_quality before insert or update on public.products for each row execute function public.products_quality();

-- الطلب: العميل يختار قيمة من كل مجموعة
create or replace function public.place_order(
  p_store bigint, p_items jsonb, p_phone text, p_name text, p_area text default null,
  p_fulfillment text default 'delivery', p_preferred text default null, p_note text default null, p_location text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v_lines jsonb := '[]'::jsonb; v_total numeric := 0; it jsonb; pr public.products; q int;
        v_ph text := regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'); v_num text; v_priced boolean := true;
        v_opt text; v_picks jsonb; v_parts text[]; i int; v_val text;
        v_prep int := 0; v_fee numeric; v_level text; v_noshow int; o public.orders; v_prof public.customer_profiles;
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
-- 3) العميل يرفض التعديل: الطلب يكمل بالأصلي، والتاجر يأكد أو يعتذر
-- ---------------------------------------------------------------------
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
    update public.orders set proposal_status = 'rejected', updated_at = now() where id = o.id;
  end if;
end $$;

-- ---------------------------------------------------------------------
-- 4) التذاكر لكل الحسابات (عميل أو تاجر) مع نوعها وصاحبها
-- ---------------------------------------------------------------------
alter table public.tickets alter column store_id drop not null;
alter table public.tickets add column if not exists user_id uuid;
alter table public.tickets add column if not exists user_email text;
alter table public.tickets add column if not exists kind text not null default 'other';
alter table public.tickets drop constraint if exists tickets_kind_check;
alter table public.tickets add constraint tickets_kind_check check (kind in ('account','delete','order','store','bug','other'));
-- التذاكر القديمة: نربطها بصاحب المتجر
update public.tickets t set user_id = s.owner_id from public.stores s where s.id = t.store_id and t.user_id is null and s.owner_id is not null;

drop policy if exists tickets_read on public.tickets;
create policy tickets_read on public.tickets for select to authenticated
  using (public.is_admin() or user_id = auth.uid() or exists (select 1 from public.stores s where s.id = store_id and s.owner_id = auth.uid()));
drop policy if exists ticket_messages_read on public.ticket_messages;
create policy ticket_messages_read on public.ticket_messages for select to authenticated
  using (exists (select 1 from public.tickets t left join public.stores s on s.id = t.store_id
                 where t.id = ticket_id and (t.user_id = auth.uid() or s.owner_id = auth.uid() or public.is_admin())));

drop function if exists public.open_ticket(text, text);
create or replace function public.open_ticket(p_subject text, p_body text, p_kind text default 'other')
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare v_store bigint; t bigint; v_kind text := coalesce(nullif(p_kind, ''), 'other');
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if v_kind not in ('account','delete','order','store','bug','other') then v_kind := 'other'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 3 then raise exception 'reason_required'; end if;
  select id into v_store from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;
  if (select count(*) from public.tickets where user_id = auth.uid() and created_at > now() - interval '1 day') >= 5 then raise exception 'too_many'; end if;
  insert into public.tickets (store_id, user_id, user_email, kind, subject)
  values (v_store, auth.uid(), auth.jwt()->>'email', v_kind,
          left(coalesce(nullif(trim(p_subject), ''), case v_kind when 'delete' then 'طلب حذف الحساب' when 'account' then 'مشكلة في الحساب'
               when 'order' then 'مشكلة في طلب' when 'store' then 'سؤال عن المتجر' when 'bug' then 'خلل في الموقع' else 'سؤال' end), 120))
  returning id into t;
  insert into public.ticket_messages (ticket_id, sender, body) values (t, 'merchant', left(trim(p_body), 2000));
  return t;
end $$;

create or replace function public.reply_ticket(p_ticket bigint, p_body text, p_close boolean default false)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare t public.tickets; is_owner boolean;
begin
  select * into t from public.tickets where id = p_ticket;
  if not found then raise exception 'not_found'; end if;
  is_owner := coalesce(t.user_id = auth.uid(), false) or exists (select 1 from public.stores where id = t.store_id and owner_id = auth.uid());
  if public.is_admin() and not is_owner then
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
end $$;

-- معلومات صاحب التذكرة للإدارة
create or replace function public.admin_ticket_info(p_ticket bigint)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare t public.tickets; u uuid; r jsonb;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

-- ---------------------------------------------------------------------
-- 5) حذف الحساب نهائياً
-- ---------------------------------------------------------------------
create or replace function public.purge_user(p_user uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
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
  -- بقايا النسخة الأولى (إذا موجودة)
  begin execute 'update v1.projects set owner_user_id = null where owner_user_id = $1' using p_user; exception when others then null; end;
  begin execute 'delete from v1.admin_users where user_id = $1' using p_user; exception when others then null; end;
  insert into public.deletion_requests (user_id, email, done) values (p_user, v_email, true);
  update public.deletion_requests set done = true where user_id = p_user;
  delete from auth.users where id = p_user;
end $$;
revoke all on function public.purge_user(uuid) from public, anon, authenticated;

-- العميل (بدون متجر) يحذف حسابه بنفسه
create or replace function public.delete_my_data()
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'login_required'; end if;
  if exists (select 1 from public.stores where owner_id = auth.uid() and status <> 'deleted') then raise exception 'has_store'; end if;
  if exists (select 1 from public.admin_users where user_id = auth.uid()) then raise exception 'not_allowed'; end if;
  perform public.purge_user(auth.uid());
end $$;

-- الإدارة تحذف حساب (عميل أو تاجر) بعد طلب في الدعم
create or replace function public.admin_delete_user(p_user uuid)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_user = auth.uid() then raise exception 'not_allowed'; end if;
  perform public.purge_user(p_user);
end $$;

-- ---------------------------------------------------------------------
-- 6) رابط تسليم المتجر: نعرض المتجر قبل التسجيل
-- ---------------------------------------------------------------------
create or replace function public.claim_info(p_code text)
returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('name', s.name, 'slug', s.slug, 'logo_url', s.logo_url, 'emirate', s.emirate, 'category', s.category,
                            'products', (select count(*) from public.products where store_id = s.id))
  from public.store_claims c join public.stores s on s.id = c.store_id
  where c.code = upper(trim(p_code)) and s.owner_id is null and s.status <> 'deleted'
$$;

-- ---------------------------------------------------------------------
-- الصلاحيات
-- ---------------------------------------------------------------------
grant execute on function public.place_order(bigint, jsonb, text, text, text, text, text, text, text) to anon, authenticated;
grant execute on function public.respond_proposal(text, boolean) to anon, authenticated;
grant execute on function public.open_ticket(text, text, text) to authenticated;
grant execute on function public.reply_ticket(bigint, text, boolean) to authenticated;
grant execute on function public.admin_ticket_info(bigint) to authenticated;
grant execute on function public.delete_my_data() to authenticated;
grant execute on function public.admin_delete_user(uuid) to authenticated;
grant execute on function public.claim_info(text) to anon, authenticated;
notify pgrst, 'reload schema';

select 'v24 ok' as result,
       (select count(*) from public.products where jsonb_array_length(option_groups) > 0) as products_with_options,
       (select count(*) from public.tickets) as tickets;



-- ##################### parts/99_post_original.sql #####################
-- =====================================================================
--  ربط النسخة الجديدة ببيانات النسخة الأصلية
-- =====================================================================

-- 1) المشرفين القدامى يصيرون مشرفين في النسخة الجديدة
do $$ begin
  if to_regclass('v1.admin_users') is not null then
    insert into public.admin_users (user_id)
    select a.user_id from v1.admin_users a where exists (select 1 from auth.users u where u.id = a.user_id)
    on conflict do nothing;
  end if;
end $$;

-- 2) كل تاجر قديم يستلم متجره تلقائياً بحسابه القديم
--    (رقم المشروع القديم ← رابط المتجر الجديد)
do $$
declare m record; v_owner uuid;
begin
  if to_regclass('v1.projects') is null then return; end if;
  perform set_config('souq.sys', 'on', true);
  for m in select * from (values (11, 'sushi-crave'), (1, 'motcha'), (6, 'dukhon-hajar'), (8, 'glow-tan'), (2, 'cards-play-qs')) x(old_id, slug)
  loop
    execute 'select owner_user_id from v1.projects where id = $1' into v_owner using m.old_id;
    if v_owner is not null and exists (select 1 from auth.users where id = v_owner)
       and not exists (select 1 from public.stores where owner_id = v_owner) then
      update public.stores set owner_id = v_owner where slug = m.slug and owner_id is null;
    end if;
  end loop;
end $$;

-- 3) مجلد الرخص خاص، وحجمه يكفي ملف PDF (كان عام في النسخة الأولى)
update storage.buckets set public = false, file_size_limit = 5242880,
  allowed_mime_types = array['image/webp','image/jpeg','image/png','application/pdf'] where id = 'licenses';
update storage.buckets set public = true where id = 'media';

-- 4) تحديث ذاكرة الـ API
notify pgrst, 'reload schema';

-- النتيجة
select
  (select count(*) from public.stores) as stores,
  (select count(*) from public.stores where owner_id is not null) as stores_with_owner,
  (select count(*) from public.products) as products,
  (select count(*) from public.admin_users) as admins,
  (select count(*) from public.posts) as posts,
  (select count(*) from information_schema.tables where table_schema = 'v1') as old_tables_kept_in_v1,
  'ok' as install;

-- ##################### migration_v25.sql #####################
-- =====================================================================
-- سوق المشاريع v2.5: ملف كامل للمتجر والعميل في لوحة المشرف
-- (يشتغل بعد v24، وتقدر تعيده بأمان)
-- =====================================================================

-- ملف المتجر: صاحبه وكل بياناته وأرقامه
create or replace function public.admin_store_info(p_store bigint)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare s public.stores; u jsonb; r jsonb;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

-- ملف العميل: بالحساب أو برقم الجوال
create or replace function public.admin_customer_info(p_user uuid default null, p_phone text default null)
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare v_ph text := nullif(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), ''); u uuid := p_user; r jsonb;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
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
end $$;

grant execute on function public.admin_store_info(bigint) to authenticated;
grant execute on function public.admin_customer_info(uuid, text) to authenticated;
notify pgrst, 'reload schema';
select 'v25 ok' as result;

-- ##################### migration_v26.sql #####################
-- سوق المشاريع v2.6: المشرف يقدر يغير حالة البلاغات والشكاوي وطلبات الشركاء
-- (الحماية باقية: سياسات RLS تسمح للمشرف بس)
grant update on public.reports to authenticated;
grant update on public.partner_applications to authenticated;
notify pgrst, 'reload schema';
select 'v26 ok' as result;

-- ##################### migration_v27.sql #####################
-- =====================================================================
-- سوق المشاريع v2.7: سد ثغرات أمان صغيرة + فحص الأمان (آمن تعيده)
-- =====================================================================
-- 1) حماية أعمدة المتجر (الترتيب والمستوى محسوبة تلقائياً وما أحد يقدر يغيرها)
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

-- 2) حماية ملف العميل (المستوى محسوب تلقائياً)
create or replace function public.profile_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  new.updated_at := now();
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  new.user_id := old.user_id; new.points := old.points; new.orders_done := old.orders_done;
  new.no_shows := old.no_shows; new.created_at := old.created_at;
  return new;
end $$;

-- 3) جداول النسخة الأولى القديمة: مقفلة تماماً عن الموقع
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'v1') then
    execute 'revoke all on schema v1 from anon, authenticated';
    execute 'revoke all on all tables in schema v1 from anon, authenticated';
  end if;
end $$;

notify pgrst, 'reload schema';

-- 4) فحص الأمان
select 'جداول بدون حماية RLS' as "الفحص",
       coalesce(nullif(string_agg(c.relname, '، '), ''), 'ولا جدول ✓') as "النتيجة"
from pg_class c join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity
union all
select 'مجلد الرخص (licenses)', case when public then '✗ عام! أي أحد يفتحه' else 'خاص ✓' end from storage.buckets where id = 'licenses'
union all
select 'مجلد الصور (media)', case when public then 'عام (صحيح: صور المتاجر)' else 'خاص' end from storage.buckets where id = 'media'
union all
select 'سياسات الملفات', string_agg(policyname, '، ' order by policyname) from pg_policies where schemaname = 'storage' and tablename = 'objects'
union all
select 'قراءة الرخص لأي أحد؟', case when exists (select 1 from pg_policies where schemaname = 'storage' and tablename = 'objects'
       and qual ilike '%licenses%' and roles::text ilike '%anon%') then '✗ فيه سياسة تسمح للزوار' else 'لا ✓ (صاحب المتجر والمشرف بس)' end
union all
select 'جداول النسخة القديمة v1', case when not exists (select 1 from pg_namespace where nspname = 'v1') then 'ما فيه ✓'
       when has_schema_privilege('anon', 'v1', 'USAGE') then '✗ مفتوحة' else 'مقفلة ✓' end
union all
select 'التحقق بخطوتين للمشرف', case when public.admin_requires_mfa() then 'مطلوب' else 'مطفي (بطلبك)' end;

-- ##################### migration_v28.sql #####################
-- =====================================================================
-- سوق المشاريع v2.8: تصنيف "أدوات ومستلزمات" للمنتجات غير الغذائية (آمن تعيده)
-- =====================================================================
insert into public.categories (slug, name, sort) values ('tools', 'أدوات ومستلزمات', 13)
on conflict (slug) do update set name = excluded.name;

-- أدوات موتشا (كوب، ملعقة، عدة) مو مشروبات: ما يطلع عليها تنبيه المكونات والحساسية
update public.products p set category = 'tools'
from public.stores s
where s.id = p.store_id and s.slug = 'motcha' and p.section = 'أدوات' and p.category is distinct from 'tools';

notify pgrst, 'reload schema';
select p.name, p.section, p.category from public.products p join public.stores s on s.id = p.store_id where s.slug = 'motcha' order by p.section;

-- ##################### migration_v29.sql #####################
-- =====================================================================
-- سوق المشاريع v2.9: أرقام المنصة للمشرف (آمن تعيده)
-- =====================================================================
create or replace function public.admin_platform_stats()
returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r jsonb;
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  select jsonb_build_object(
    'accounts',        (select count(*) from auth.users),
    'accounts_7d',     (select count(*) from auth.users where created_at > now() - interval '7 days'),
    'customers',       (select count(*) from auth.users u where not exists (select 1 from public.stores s where s.owner_id = u.id)
                                                          and not exists (select 1 from public.admin_users a where a.user_id = u.id)),
    'merchants',       (select count(distinct owner_id) from public.stores where owner_id is not null and status <> 'deleted'),
    'stores_unclaimed',(select count(*) from public.stores where owner_id is null and status = 'active'),
    'merchants_active',(select count(distinct store_id) from public.orders where created_at > now() - interval '30 days'),
    'guest_buyers',    (select count(distinct customer_whatsapp) from public.orders where customer_user is null),
    'buyers',          (select count(distinct customer_whatsapp) from public.orders),
    'buyers_repeat',   (select count(*) from (select customer_whatsapp from public.orders group by 1 having count(*) > 1) t),
    'orders_7d',       (select count(*) from public.orders where created_at > now() - interval '7 days'),
    'orders_30d',      (select count(*) from public.orders where created_at > now() - interval '30 days'),
    'delivered_30d',   (select count(*) from public.orders where status = 'delivered' and created_at > now() - interval '30 days'),
    'sales_30d',       (select coalesce(sum(subtotal), 0) from public.orders where status = 'delivered' and created_at > now() - interval '30 days'),
    'expired_30d',     (select count(*) from public.orders where status = 'expired' and created_at > now() - interval '30 days'),
    'products',        (select count(*) from public.products p join public.stores s on s.id = p.store_id where p.is_available and s.status = 'active'),
    'partners',        (select count(*) from public.partners),
    'visitors_7d',     (select count(distinct visitor) from public.store_events where created_at > now() - interval '7 days')
  ) into r;
  return r;
end $$;
grant execute on function public.admin_platform_stats() to authenticated;
notify pgrst, 'reload schema';
select 'v29 ok' as result;

-- ##################### migration_v30.sql #####################
-- =====================================================================
-- سوق المشاريع v3.0 (آمن تعيده)
-- 1) العميل يعدل طلبه قبل تأكيد التاجر
-- 2) المشرف يخفي منتج مخالف (التاجر ما يقدر يرجعه)
-- 3) دخول الدعم لمتجر التاجر بإذنه فقط، وكل تعديل ينسجل
-- 4) حذف بيانات النسخة الأولى (v1)
-- =====================================================================

-- 1) تعديل الطلب -----------------------------------------------------------
alter table public.orders add column if not exists edited_at timestamptz;

drop function if exists public.customer_edit_order(text, jsonb, text);
create or replace function public.customer_edit_order(p_token text, p_qty int[], p_note text default null)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; s public.stores; it jsonb; i int := 0; q int; oq int; d int;
        v_lines jsonb := '[]'::jsonb; v_total numeric := 0; v_priced boolean := true; v_fee numeric;
begin
  select * into o from public.orders where token = p_token for update;
  if not found then raise exception 'order_not_found'; end if;
  if o.status <> 'new' then raise exception 'cannot_edit'; end if;
  if o.proposal_status = 'pending' then raise exception 'cannot_edit'; end if;
  if coalesce(array_length(p_qty, 1), 0) <> jsonb_array_length(o.items) then raise exception 'bad_items'; end if;
  select * into s from public.stores where id = o.store_id;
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
             case when s.free_over is not null and v_priced and v_total >= s.free_over then 0 else s.fee_amount end
           else 0 end;
  update public.orders set items = v_lines, subtotal = v_total, delivery_fee = v_fee, edited_at = now(), updated_at = now(),
         customer_note = case when p_note is null then customer_note else left(nullif(trim(p_note), ''), 300) end
  where id = o.id;
  return jsonb_build_object('subtotal', v_total, 'fee', v_fee);
end $$;
grant execute on function public.customer_edit_order(text, int[], text) to anon, authenticated;

-- 2) و 3) الإخفاء من الإدارة، ودخول الدعم بإذن ----------------------------
alter table public.products add column if not exists blocked_reason text;
alter table public.stores add column if not exists support_until timestamptz;

-- هل المشرف مسموح له يعدل محتوى هالمتجر الحين؟
create or replace function public.support_ok(p_store bigint)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.stores where id = p_store and (owner_id = auth.uid() or support_until > now()))
$$;

create or replace function public.stores_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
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
  if new.support_until is distinct from old.support_until then raise exception 'not_allowed' using errcode = '42501'; end if;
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

-- منتجات: حماية الإخفاء ودخول الدعم (قبل فحص الجودة)
create or replace function public.products_access()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.products := coalesce(new, old);
begin
  if auth.uid() is null or current_setting('souq.sys', true) = 'on' then return coalesce(new, old); end if;
  if public.is_admin() and not exists (select 1 from public.stores where id = r.store_id and owner_id = auth.uid()) then
    if not public.support_ok(r.store_id) then raise exception 'support_access_required' using errcode = '42501'; end if;
  end if;
  if tg_op = 'DELETE' then return old; end if;
  if tg_op = 'UPDATE' then new.blocked_reason := old.blocked_reason; else new.blocked_reason := null; end if;
  if new.blocked_reason is not null and new.is_available then raise exception 'product_blocked'; end if;
  return new;
end $$;
drop trigger if exists products_access on public.products;
create trigger products_access before insert or update or delete on public.products for each row execute function public.products_access();

create or replace function public.admin_block_product(p_id uuid, p_reason text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed' using errcode = '42501'; end if;
  perform set_config('souq.sys', 'on', true);
  if nullif(trim(coalesce(p_reason, '')), '') is null then
    update public.products set blocked_reason = null where id = p_id;          -- رفع الإخفاء (التاجر يرجعه متوفر بنفسه)
  else
    update public.products set blocked_reason = left(trim(p_reason), 200), is_available = false where id = p_id;
  end if;
  insert into public.admin_log (admin_id, action, target, details)
  values (auth.uid(), case when nullif(trim(coalesce(p_reason, '')), '') is null then 'product.unblock' else 'product.block' end, p_id::text,
          jsonb_build_object('reason', p_reason));
end $$;
grant execute on function public.admin_block_product(uuid, text) to authenticated;

-- التاجر يسمح للدعم (أو يلغي)
create or replace function public.grant_support(p_hours int)
returns timestamptz language plpgsql security definer set search_path = public, pg_temp as $$
declare v timestamptz := case when coalesce(p_hours, 0) > 0 then now() + make_interval(hours => least(p_hours, 72)) end; sid bigint;
begin
  select id into sid from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1;
  if sid is null then raise exception 'no_store'; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set support_until = v where id = sid;
  return v;
end $$;
grant execute on function public.grant_support(int) to authenticated;

-- 4) حذف بيانات النسخة الأولى -------------------------------------------
drop schema if exists v1 cascade;

notify pgrst, 'reload schema';
select 'v30 ok' as result, (select count(*) from pg_namespace where nspname = 'v1') as v1_left;
-- v31: دليل الشركاء للمسجلين بس (الزائر ما يقدر يقراه)
drop policy if exists partners_public on public.partners;
create policy partners_public on public.partners for select to authenticated using (is_active or public.is_admin());
revoke select on public.partners from anon;
select 'v31 ok' as result, (select count(*) from pg_policies where tablename='partners' and policyname='partners_public' and roles = '{authenticated}') as policy_ok;
-- v32: التنبيهات في الموقع والجوال (بدون إيميل)
-- الإرسال يصير من دالة push في Supabase (Edge Function) بمفاتيح VAPID
create extension if not exists pg_net;

-- 1) أجهزة المستخدمين اللي فعّلت التنبيه
create table if not exists public.push_subs (
  id bigserial primary key,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  user_id uuid references auth.users(id) on delete cascade,
  order_id uuid references public.orders(id) on delete cascade,
  created_at timestamptz not null default now()
);
create index if not exists push_subs_user on public.push_subs(user_id);
create index if not exists push_subs_order on public.push_subs(order_id);
alter table public.push_subs enable row level security;
revoke all on public.push_subs from anon, authenticated;

-- 2) طابور التنبيهات
create table if not exists public.notify_queue (
  id bigserial primary key,
  aud text not null check (aud in ('user','store','admins','order')),
  ref text,
  title text not null,
  body text,
  url text,
  tag text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index if not exists notify_queue_unsent on public.notify_queue(id) where sent_at is null;
alter table public.notify_queue enable row level security;
revoke all on public.notify_queue from anon, authenticated;

alter table public.orders add column if not exists seen_at timestamptz;
alter table public.orders add column if not exists reminded_at timestamptz;

-- 3) ينادي دالة الإرسال (بالمفتاح العام، والدالة نفسها تستخدم المفتاح السري من بيئتها)
create or replace function public.push_kick() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  perform net.http_post(
    url := 'https://xyepcwptfihnztgghimx.supabase.co/functions/v1/push',
    body := '{}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json',
      'Authorization', 'Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh5ZXBjd3B0Zmlobnp0Z2doaW14Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY0ODA2OTcsImV4cCI6MjA5MjA1NjY5N30.SZvZjWpih1JiUlv24xLhNwjTvzo9RNsrTiI9fchWldE'));
exception when others then null;  -- التنبيه ما يوقف أي إجراء لو تعطل
end $$;
revoke all on function public.push_kick() from public, anon, authenticated;

create or replace function public.notify(p_aud text, p_ref text, p_title text, p_body text, p_url text, p_tag text default null)
returns void language sql security definer set search_path = public, pg_temp as $$
  insert into public.notify_queue (aud, ref, title, body, url, tag) values (p_aud, p_ref, p_title, p_body, p_url, p_tag);
$$;
revoke all on function public.notify(text,text,text,text,text,text) from public, anon, authenticated;

create or replace function public.notify_queue_kick() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin perform public.push_kick(); return null; end $$;
drop trigger if exists notify_queue_kick on public.notify_queue;
create trigger notify_queue_kick after insert on public.notify_queue for each statement execute function public.notify_queue_kick();

-- 4) الأجهزة: تفعيل وإلغاء وتجربة
create or replace function public.save_push(p_endpoint text, p_p256dh text, p_auth text, p_order_token text default null)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare oid uuid;
begin
  if coalesce(p_endpoint,'') !~ '^https://' or length(p_endpoint) > 1000 then raise exception 'bad_input'; end if;
  if p_order_token is not null then select id into oid from public.orders where token = p_order_token; end if;
  if auth.uid() is null and oid is null then raise exception 'bad_input'; end if;
  insert into public.push_subs (endpoint, p256dh, auth, user_id, order_id)
  values (p_endpoint, p_p256dh, p_auth, auth.uid(), oid)
  on conflict (endpoint) do update set p256dh = excluded.p256dh, auth = excluded.auth,
    user_id = coalesce(excluded.user_id, push_subs.user_id), order_id = coalesce(excluded.order_id, push_subs.order_id);
end $$;
grant execute on function public.save_push(text,text,text,text) to anon, authenticated;

create or replace function public.drop_push(p_endpoint text) returns void
language sql security definer set search_path = public, pg_temp as $$
  delete from public.push_subs where endpoint = p_endpoint;
$$;
grant execute on function public.drop_push(text) to anon, authenticated;

create or replace function public.test_push() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  perform public.notify('user', auth.uid()::text, 'التنبيهات شغالة ✓', 'كذا بيوصلك التنبيه لما يجيك طلب أو رد', '/', 'test');
end $$;
grant execute on function public.test_push() to authenticated;

-- التاجر شاف طلباته الجديدة (يوقف التذكير)
create or replace function public.orders_seen(p_store bigint default null) returns int
language plpgsql security definer set search_path = public, pg_temp as $$
declare n int;
begin
  update public.orders o set seen_at = now()
  from public.stores s
  where s.id = o.store_id and o.status = 'new' and o.seen_at is null
    and (s.owner_id = auth.uid() or (public.is_admin() and s.id = p_store and coalesce(s.support_until > now(), false)))
    and (p_store is null or s.id = p_store);
  get diagnostics n = row_count; return n;
end $$;
grant execute on function public.orders_seen(bigint) to authenticated;

-- 5) دالة الإرسال تاخذ الدفعة وتعلّمها انرسلت (للمفتاح السري بس)
create or replace function public.push_batch(p_limit int default 200)
returns table (endpoint text, p256dh text, auth text, title text, body text, url text, tag text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare q record;
begin
  for q in select * from public.notify_queue where sent_at is null order by id limit p_limit for update skip locked loop
    update public.notify_queue set sent_at = now() where id = q.id;
    return query
      select distinct on (p.endpoint) p.endpoint, p.p256dh, p.auth, q.title, q.body, q.url, q.tag
      from public.push_subs p
      where (q.aud = 'user' and p.user_id::text = q.ref)
         or (q.aud = 'store' and p.user_id = (select owner_id from public.stores where id::text = q.ref))
         or (q.aud = 'admins' and p.user_id in (select user_id from public.admin_users))
         or (q.aud = 'order' and (p.order_id::text = q.ref
               or p.user_id = (select customer_user from public.orders where id::text = q.ref)));
  end loop;
end $$;
revoke all on function public.push_batch(int) from public, anon, authenticated;
grant execute on function public.push_batch(int) to service_role;

create or replace function public.push_gone(p_endpoints text[]) returns void
language sql security definer set search_path = public, pg_temp as $$
  delete from public.push_subs where endpoint = any(p_endpoints);
$$;
revoke all on function public.push_gone(text[]) from public, anon, authenticated;
grant execute on function public.push_gone(text[]) to service_role;

-- 6) متى ينرسل التنبيه
create or replace function public.trg_orders_notify() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare owner uuid; t text; num text := new.number;
begin
  select owner_id into owner from public.stores where id = new.store_id;
  if tg_op = 'INSERT' then
    perform public.notify('store', new.store_id::text, 'طلب جديد ' || num,
      coalesce(new.customer_name, 'عميل') || ' · ' || new.subtotal || ' درهم', '/dashboard/orders', 'order-' || new.id);
    return null;
  end if;
  if new.status is distinct from old.status then
    if new.status = 'cancelled' and auth.uid() is distinct from owner then
      perform public.notify('store', new.store_id::text, 'العميل ألغى الطلب ' || num, null, '/dashboard/orders', 'order-' || new.id);
    else
      t := case new.status
        when 'confirmed' then 'التاجر قبل طلبك'
        when 'preparing' then 'طلبك قيد التجهيز'
        when 'ready' then case when new.fulfillment = 'pickup' then 'طلبك جاهز للاستلام' else 'طلبك جاهز' end
        when 'out' then 'طلبك في الطريق'
        when 'delivered' then 'تم تسليم طلبك، قيّم التجربة'
        when 'declined' then 'التاجر اعتذر عن طلبك'
        when 'cancelled' then 'التاجر ألغى طلبك'
        when 'expired' then 'انتهت مهلة طلبك' end;
      if t is not null then
        perform public.notify('order', new.id::text, t || ' ' || num, null, '/track?t=' || new.token, 'order-' || new.id);
      end if;
    end if;
  end if;
  if new.proposal_status is distinct from old.proposal_status then
    if new.proposal_status = 'pending' then
      perform public.notify('order', new.id::text, 'التاجر اقترح تعديل على طلبك ' || num, 'افتح الطلب ووافق أو ارفض', '/track?t=' || new.token, 'order-' || new.id);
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
end $$;
drop trigger if exists orders_notify on public.orders;
create trigger orders_notify after insert or update on public.orders for each row execute function public.trg_orders_notify();

create or replace function public.trg_misc_notify() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
declare tk public.tickets; who text; n int;
begin
  if tg_table_name = 'order_cases' then
    if tg_op = 'INSERT' then
      perform public.notify('store', new.store_id::text, 'مشكلة على طلب', left(new.details, 120), '/dashboard/reviews', 'case-' || new.id);
      perform public.notify('admins', null, 'مشكلة جديدة على طلب', left(new.details, 120), '/admin/cases', 'case-' || new.id);
    elsif new.status is distinct from old.status and new.status = 'escalated' then
      perform public.notify('admins', null, 'مشكلة تصعّدت للإدارة', left(new.details, 120), '/admin/cases', 'case-' || new.id);
    elsif new.outcome is distinct from old.outcome and new.outcome is not null then
      perform public.notify('order', new.order_id::text, 'الإدارة ردت على مشكلتك', left(new.outcome, 120),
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
    end if;
  end if;
  return null;
end $$;

drop trigger if exists misc_notify on public.order_cases;
create trigger misc_notify after insert or update on public.order_cases for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.ticket_messages;
create trigger misc_notify after insert on public.ticket_messages for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.reports;
create trigger misc_notify after insert on public.reports for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.license_requests;
create trigger misc_notify after insert or update on public.license_requests for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.partner_applications;
create trigger misc_notify after insert on public.partner_applications for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.deletion_requests;
create trigger misc_notify after insert on public.deletion_requests for each row execute function public.trg_misc_notify();
drop trigger if exists misc_notify on public.stores;
create trigger misc_notify after update on public.stores for each row execute function public.trg_misc_notify();

-- 7) التذكير بعد 10 دقايق + تنبيهات يومية
create or replace function public.push_tick() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders;
begin
  for o in select * from public.orders where status = 'new' and seen_at is null and reminded_at is null
             and created_at < now() - interval '10 minutes' for update skip locked loop
    update public.orders set reminded_at = now() where id = o.id;
    perform public.notify('store', o.store_id::text, 'تذكير: طلب ' || o.number || ' ينتظرك',
      'الطلب ينتهي إذا ما رديت خلال 24 ساعة', '/dashboard/orders', 'order-' || o.id);
    perform public.notify('order', o.id::text, 'التاجر ما شاف طلبك للحين',
      'أرسل له الطلب على الواتساب من صفحة الطلب', '/track?t=' || o.token, 'order-' || o.id);
  end loop;
  if exists (select 1 from public.notify_queue where sent_at is null and created_at < now() - interval '1 minute') then
    perform public.push_kick();
  end if;
end $$;

create or replace function public.push_daily() returns void
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', id::text, 'فترة التجربة تخلص بعد يومين', 'ارفع رخصتك عشان يبقى متجرك ظاهر', '/dashboard/license', 'trial-' || id
  from public.stores where owner_id is not null and status = 'active' and approved_at is null and trial_ends_at::date = current_date + 2;
  insert into public.notify_queue (aud, ref, title, body, url, tag)
  select 'store', id::text, 'رخصتك تنتهي بعد ' || (license_expires - current_date) || ' يوم', 'جدّدها وارفعها من لوحتك', '/dashboard/license', 'licexp-' || id
  from public.stores where owner_id is not null and license_status = 'approved' and license_expires - current_date in (30, 7);
end $$;

do $$ begin
  perform cron.unschedule(jobid) from cron.job where jobname in ('souq-push-tick','souq-push-daily');
  perform cron.schedule('souq-push-tick', '* * * * *', 'select public.push_tick()');
  perform cron.schedule('souq-push-daily', '7 5 * * *', 'select public.push_daily()');  -- 9 الصبح بتوقيت الإمارات
end $$;

-- 8) صفحة الطلب: تعرف إذا التاجر شاف الطلب
do $$
declare d text := pg_get_functiondef('public.track_order(text)'::regprocedure);
begin
  if position('''seen''' in d) = 0 then
    d := replace(d, '''can_cancel'', o.status = ''new'',',
      '''seen'', o.seen_at is not null, ''nudge'', o.status = ''new'' and o.seen_at is null and o.created_at < now() - interval ''10 minutes'', ''can_cancel'', o.status = ''new'',');
    execute d;
  end if;
end $$;

-- تنظيف الطابور القديم كل يوم
create or replace function public.push_prune() returns void language sql security definer set search_path = public, pg_temp as $$
  delete from public.notify_queue where created_at < now() - interval '14 days';
$$;
do $$ begin
  perform cron.unschedule(jobid) from cron.job where jobname = 'souq-push-prune';
  perform cron.schedule('souq-push-prune', '41 2 * * *', 'select public.push_prune()');
end $$;

select 'v32 ok' as result,
  (select count(*) from cron.job where jobname like 'souq-push%') as jobs,
  (select count(*) from pg_trigger where tgname in ('orders_notify','misc_notify','notify_queue_kick')) as triggers;
-- v33: التوصيل حسب الإمارة + ساعات العمل + دليل الشركاء للتجار بس
-- 1) أعمدة جديدة
alter table public.stores add column if not exists delivery_fees jsonb;   -- {"دبي":15,"عجمان":40,"الغربية":null} (الفاضي = مجاني)
alter table public.stores add column if not exists hours jsonb;           -- {"0":["16:00","23:00"],...} الأحد=0. فاضي = مفتوح دايماً
alter table public.orders add column if not exists customer_emirate text;
alter table public.orders add column if not exists opens_at timestamptz;  -- إذا انطلب والمتجر مسكّر: وقت الفتح

-- المتاجر اللي تحدد رسوم: تتحول لرسوم لكل إمارة بنفس السعر
update public.stores set delivery_fees = (
  select jsonb_object_agg(e, to_jsonb(fee_amount)) from unnest(case when coalesce(array_length(delivery_emirates,1),0) > 0 then delivery_emirates else array[emirate] end) e)
where delivers and fee_amount is not null and delivery_fees is null and emirate is not null;

-- 2) رسوم التوصيل
create or replace function public.delivery_fee_for(s public.stores, p_emirate text, p_total numeric, p_priced boolean)
returns numeric language plpgsql stable set search_path = public, pg_temp as $$
begin
  if s.delivery_fees is null then  -- متجر ما حدد إمارات: النظام القديم (رسوم وحدة)
    return case when s.free_over is not null and p_priced and p_total >= s.free_over then 0 else s.fee_amount end;
  end if;
  if p_emirate is null or not (s.delivery_fees ? p_emirate) then raise exception 'no_delivery_area'; end if;
  if s.free_over is not null and p_priced and p_total >= s.free_over then return 0; end if;
  return coalesce(nullif(s.delivery_fees->>p_emirate, '')::numeric, 0);
end $$;

-- 3) ساعات العمل: يرجع الوقت نفسه إذا مفتوح، أو وقت الفتح الجاي، أو null إذا ما عنده ساعات
create or replace function public.store_open_at(p_hours jsonb, t timestamptz default now())
returns timestamptz language plpgsql stable set search_path = public, pg_temp as $$
declare d int; day date; r jsonb; st timestamptz; en timestamptz; best timestamptz;
begin
  if p_hours is null or p_hours = '{}'::jsonb then return null; end if;
  for d in -1 .. 7 loop
    day := (t at time zone 'Asia/Dubai')::date + d;
    r := p_hours -> extract(dow from day)::int::text;
    continue when r is null or jsonb_typeof(r) <> 'array' or jsonb_array_length(r) < 2;
    st := (day + (r->>0)::time) at time zone 'Asia/Dubai';
    en := (day + (r->>1)::time) at time zone 'Asia/Dubai';
    if en <= st then en := en + interval '1 day'; end if;
    if t >= st and t < en then return t; end if;
    if st > t and (best is null or st < best) then best := st; end if;
  end loop;
  return best;
end $$;
grant execute on function public.store_open_at(jsonb, timestamptz) to anon, authenticated;

-- 4) الطلب: إمارة العميل، والرسوم حسبها، ووقت الفتح
do $$
declare d text := pg_get_functiondef('public.place_order(bigint,jsonb,text,text,text,text,text,text,text)'::regprocedure);
begin
  d := replace(d, 'p_location text DEFAULT NULL::text)', 'p_location text DEFAULT NULL::text, p_emirate text DEFAULT NULL::text)');
  d := replace(d, 'case when s.free_over is not null and v_priced and v_total >= s.free_over then 0 else s.fee_amount end',
                  'public.delivery_fee_for(s, nullif(trim(coalesce(p_emirate, '''')), ''''), v_total, v_priced)');
  d := replace(d, 'customer_location, customer_user, customer_level', 'customer_location, customer_emirate, opens_at, customer_user, customer_level');
  d := replace(d, 'left(nullif(trim(coalesce(p_location, '''')), ''''), 200),
          auth.uid(), v_level',
     'left(nullif(trim(coalesce(p_location, '''')), ''''), 200),
          left(nullif(trim(coalesce(p_emirate, '''')), ''''), 40), nullif(public.store_open_at(s.hours), now()),
          auth.uid(), v_level');
  if position('p_emirate' in d) = 0 or position('delivery_fee_for' in d) = 0 or position('opens_at, customer_user' in d) = 0 or position('store_open_at(s.hours)' in d) = 0 then
    raise exception 'v33: place_order patch failed';
  end if;
  drop function public.place_order(bigint,jsonb,text,text,text,text,text,text,text);
  execute d;
end $$;
grant execute on function public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text) to anon, authenticated;

-- تعديل العميل لطلبه: نفس حساب الرسوم
do $$
declare f regprocedure; d text;
begin
  select p.oid::regprocedure into f from pg_proc p where p.proname = 'customer_edit_order' and p.pronamespace = 'public'::regnamespace limit 1;
  d := pg_get_functiondef(f);
  if position('delivery_fee_for' in d) = 0 then
    d := regexp_replace(d, 'case when s\.free_over is not null and ([a-z_]+) and ([a-z_]+) >= s\.free_over then 0 else s\.fee_amount end',
                        'public.delivery_fee_for(s, o.customer_emirate, \2, \1)');
    if position('delivery_fee_for' in d) = 0 then raise notice 'v33: customer_edit_order fee unchanged'; else execute d; end if;
  end if;
end $$;

-- 5) المهلة والتذكير يبدؤون من وقت الفتح
do $$
declare d text := pg_get_functiondef('public.expire_orders()'::regprocedure);
begin
  if position('opens_at' in d) = 0 then
    d := replace(d, 'where status = ''new'' and created_at < now() - interval ''24 hours''',
                    'where status = ''new'' and coalesce(opens_at, created_at) < now() - interval ''24 hours''');
    if position('opens_at' in d) = 0 then raise exception 'v33: expire_orders patch failed'; end if;
    execute d;
  end if;
end $$;
do $$
declare d text := pg_get_functiondef('public.push_tick()'::regprocedure);
begin
  if position('opens_at' in d) = 0 then
    d := replace(d, 'and created_at < now() - interval ''10 minutes''', 'and coalesce(opens_at, created_at) < now() - interval ''10 minutes''');
    if position('opens_at' in d) = 0 then raise exception 'v33: push_tick patch failed'; end if;
    execute d;
  end if;
end $$;
do $$
declare d text := pg_get_functiondef('public.track_order(text)'::regprocedure);
begin
  if position('opens_at' in d) = 0 then
    d := replace(d, 'o.seen_at is null and o.created_at < now() - interval ''10 minutes''', 'o.seen_at is null and coalesce(o.opens_at, o.created_at) < now() - interval ''10 minutes''');
    d := replace(d, '''can_cancel'', o.status = ''new'',', '''opens_at'', o.opens_at, ''emirate'', o.customer_emirate, ''can_cancel'', o.status = ''new'',');
    if position('''opens_at''' in d) = 0 then raise exception 'v33: track_order patch failed'; end if;
    execute d;
  end if;
end $$;

-- 6) دليل الشركاء: للتجار والمشرف بس
drop policy if exists partners_public on public.partners;
create policy partners_public on public.partners for select to authenticated
  using ((is_active and exists (select 1 from public.stores s where s.owner_id = auth.uid() and s.status <> 'deleted')) or public.is_admin());

select 'v33 ok' as result,
  (select count(*) from public.stores where delivery_fees is not null) as stores_with_fees,
  (select count(*) from pg_proc where proname = 'place_order') as place_order_fns;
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

select 'v37 ok' as result,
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

select 'v38 ok' as result;

-- ============ v39 ============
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

-- ===== تحديث 41 =====
-- souq-v41: الاستلام من الفرع والتوصيل بمواعيد لكل منطقة، شركة التوصيل ورقم الشحنة
-- يحتاج v39 قبله. يصلح يتشغل أكثر من مرة

-- 1) إعدادات المتجر
-- delivery_plan لكل منطقة: {"دبي":{"m":"self","d":[6,2],"f":"16:00","t":"20:00"}, "العين":{"m":"co","co":"أرامكس","a":1,"b":2}}
alter table public.stores add column if not exists delivery_plan jsonb;
alter table public.stores add column if not exists delivery_lead int not null default 0;
alter table public.stores add column if not exists delivery_cut text;
alter table public.stores add column if not exists pickup_note text;
do $$ begin alter table public.stores add constraint stores_plan_chk check (delivery_plan is null or (jsonb_typeof(delivery_plan) = 'object' and pg_column_size(delivery_plan) < 8000)); exception when duplicate_object then null; end $$;
do $$ begin alter table public.stores add constraint stores_lead_chk check (delivery_lead between 0 and 7); exception when duplicate_object then null; end $$;
do $$ begin alter table public.stores add constraint stores_cut_chk check (delivery_cut is null or delivery_cut ~ '^[0-2][0-9]:[0-5][0-9]$'); exception when duplicate_object then null; end $$;
do $$ begin alter table public.stores add constraint stores_pickup_note_chk check (char_length(pickup_note) <= 160); exception when duplicate_object then null; end $$;

-- خيار "العميل يرسل مندوبه" انشال. اللي كان معتمد عليه بس يصير عنده استلام من الفرع
update public.stores set pickup = true where courier_ok and not delivers and not pickup;
update public.stores set courier_ok = false where courier_ok;

-- 2) الطلب: يوم التوصيل ولقطة من طريقة التوصيل ورقم الشحنة
alter table public.orders add column if not exists delivery_date date;
alter table public.orders add column if not exists delivery_info jsonb;
alter table public.orders add column if not exists tracking_no text;
do $$ begin alter table public.orders add constraint orders_tracking_chk check (char_length(tracking_no) <= 60); exception when duplicate_object then null; end $$;
create index if not exists orders_delivery_date_idx on public.orders (store_id, delivery_date) where delivery_date is not null;

-- 3) هل اليوم من أيام المتجر المتاحة لهالمنطقة؟ (بتوقيت الإمارات)
create or replace function public.delivery_date_ok(s public.stores, p_region text, p_date date, p_prep int)
returns boolean language plpgsql stable set search_path = public, pg_temp as $$
declare pl jsonb := s.delivery_plan->p_region; v_now timestamp := now() at time zone 'Asia/Dubai'; v_cut text; v_min date;
begin
  if pl is null or pl->>'m' is distinct from 'self' or p_date is null then return false; end if;
  if not coalesce(pl->'d', '[]'::jsonb) @> to_jsonb(extract(dow from p_date)::int) then return false; end if;
  v_cut := coalesce(s.delivery_cut, case when s.delivery_lead = 0 then nullif(pl->>'t', '') end);
  v_min := v_now::date + s.delivery_lead + case when v_cut is not null and to_char(v_now, 'HH24:MI') >= v_cut then 1 else 0 end;
  v_min := greatest(v_min, v_now::date + coalesce(p_prep, 0));
  return p_date between v_min and v_now::date + 60;
end $$;

-- 4) إرسال الطلب: يوم التوصيل
do $$
declare d text;
begin
  if to_regprocedure('public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text,date)') is null then
    d := pg_get_functiondef('public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text)'::regprocedure);
    d := replace(d, 'p_emirate text DEFAULT NULL::text)', 'p_emirate text DEFAULT NULL::text, p_date date DEFAULT NULL::date)');
    d := replace(d, 'v_prof public.customer_profiles;', 'v_prof public.customer_profiles; v_plan jsonb;');
    d := replace(d, 'if p_fulfillment = ''courier'' and not s.courier_ok then raise exception ''no_courier''; end if;',
                    'if p_fulfillment = ''courier'' then raise exception ''no_courier''; end if;');
    d := replace(d, '  if auth.uid() is not null then select * into v_prof',
'  if p_fulfillment = ''delivery'' then
    v_plan := s.delivery_plan->trim(coalesce(p_emirate, ''''));
    if p_date is not null and not public.delivery_date_ok(s, trim(coalesce(p_emirate, '''')), p_date, v_prep) then raise exception ''bad_delivery_date''; end if;
  end if;
  if auth.uid() is not null then select * into v_prof');
    d := replace(d, 'preferred_time, earliest_date)', 'preferred_time, earliest_date, delivery_date, delivery_info)');
    d := replace(d, 'case when v_prep > 0 then current_date + v_prep end)', 'case when v_prep > 0 then current_date + v_prep end,
          case when p_fulfillment = ''delivery'' then p_date end, v_plan)');
    if position('delivery_date_ok' in d) = 0 or position('v_plan)' in d) = 0 or position('earliest_date, delivery_date' in d) = 0 or position('p_date date' in d) = 0
       or position('v_plan jsonb' in d) = 0 then raise exception 'v41: place_order patch failed'; end if;
    drop function public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text);
    execute d;
  end if;
end $$;
grant execute on function public.place_order(bigint,jsonb,text,text,text,text,text,text,text,text,date) to anon, authenticated;

-- 5) شركة التوصيل ورقم الشحنة
create or replace function public.set_shipping(p_order uuid, p_company text, p_tracking text)
returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare o public.orders; t text := left(nullif(trim(coalesce(p_tracking, '')), ''), 60); c text := left(nullif(trim(coalesce(p_company, '')), ''), 60);
begin
  select * into o from public.orders where id = p_order for update;
  if not found then raise exception 'order_not_found'; end if;
  if not public.is_admin() and not exists (select 1 from public.stores where id = o.store_id and owner_id = auth.uid()) then raise exception 'not_allowed'; end if;
  if o.fulfillment = 'pickup' or o.status not in ('confirmed','preparing','ready','out') then raise exception 'bad_transition'; end if;
  update public.orders set tracking_no = t, updated_at = now(),
    delivery_info = case when c is null then delivery_info else coalesce(delivery_info, '{}'::jsonb) || jsonb_build_object('m', 'co', 'co', c) end where id = o.id;
  if t is not null and t is distinct from o.tracking_no then
    perform public.notify('order', o.id::text, 'رقم شحنة طلبك ' || o.number, t || coalesce(' · ' || c, ''), '/track?t=' || o.token, 'ship-' || o.id);
  end if;
end $$;
revoke all on function public.set_shipping(uuid, text, text) from public, anon;
grant execute on function public.set_shipping(uuid, text, text) to authenticated;

-- 6) صفحة التتبع
do $$
declare d text := pg_get_functiondef('public.track_order(text)'::regprocedure);
begin
  if position('tracking_no' in d) = 0 then
    d := replace(d, '''opens_at'', o.opens_at,', '''opens_at'', o.opens_at, ''delivery_date'', o.delivery_date, ''delivery_info'', o.delivery_info, ''tracking_no'', o.tracking_no,');
    if position('tracking_no' in d) = 0 then raise exception 'v41: track_order patch failed'; end if;
    execute d;
  end if;
end $$;

-- 7) رسائل العميل: "المتجر" بدل "التاجر"
do $$
declare r record; d text;
begin
  for r in select p.oid from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('case_customer','expire_orders','trg_orders_notify','push_tick','return_action')
             and (p.prosrc like '%التاجر%' or p.prosrc like '%للتاجر%') loop
    d := replace(replace(pg_get_functiondef(r.oid), 'للتاجر', 'للمتجر'), 'التاجر', 'المتجر');
    execute d;
  end loop;
end $$;

notify pgrst, 'reload schema';
select 'v41 ok' as result,
  (select count(*) from pg_proc where pronamespace = 'public'::regnamespace and proname in ('delivery_date_ok','place_order','set_shipping','track_order')) as functions,
  (select count(*) from information_schema.columns where table_schema = 'public' and ((table_name = 'stores' and column_name in ('delivery_plan','delivery_lead','delivery_cut','pickup_note')) or (table_name = 'orders' and column_name in ('delivery_date','delivery_info','tracking_no')))) as cols;

-- ============================================================
-- سوق المشاريع · تحديث 44
-- 1) منع الطلب المكرر   2) المتجر الناقص ما يطلع في الواجهة
-- 3) تحميل أخف (نداء واحد لكل صفحة)   4) نسخ احتياطي يومي
-- آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
begin;

-- يتأكد إن تحديث 41 مركب قبل
do $$ begin
  if not exists (select 1 from information_schema.columns where table_schema = 'public' and table_name = 'stores' and column_name = 'delivery_plan') then
    raise exception 'شغّل update_v41.sql أول، وبعدها هذا الملف';
  end if;
end $$;

-- ---------- 1) منع الطلب المكرر ----------
alter table public.orders add column if not exists req_hash text;
create index if not exists orders_req_idx on public.orders (customer_whatsapp, store_id, created_at desc);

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
  return jsonb_build_object('number', o.number, 'token', o.token, 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;

-- ---------- 2) جاهزية المتجر للواجهة: شعار + منتج واحد متوفر بصورة وسعر ----------
create or replace function public.store_ready(s public.stores) returns boolean
language sql stable security definer set search_path = public, pg_temp as $$
  select s.logo_url is not null and (s.delivers or s.pickup)
     and exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.price is not null and p.images[1] is not null)
$$;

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
  r  jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'img', p.images[1],
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
      'category', coalesce(p.category, s.category),
      'option_name', p.option_name, 'option_values', p.option_values,
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url)) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.name ilike '%' || t || '%' or p.description ilike '%' || t || '%' or s.name ilike '%' || t || '%' or p.section ilike '%' || t || '%')
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed'))
        and (not 'preorder' = any(fl) or p.prep_days > 0)
        and (not 'offers' = any(fl) or p.old_price > p.price or p.section in ('عروض','عرض','العروض'))
        and (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)
        and (not 'front' = any(fl) or (p.price is not null and p.images[1] is not null and s.logo_url is not null))))
    order by
      case when p_store is not null and p_sort = 'top' then p.sort end asc,
      case when p_sort = 'price_asc' then p.price end asc nulls last,
      case when p_sort = 'price_desc' then p.price end desc nulls last,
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
  r  jsonb;
begin
  select coalesce(jsonb_agg(x), '[]'::jsonb) into r from (
    select jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'tagline', s.tagline, 'category', s.category,
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
      'license_status', s.license_status, 'is_featured', s.is_featured, 'level', s.level, 'created_at', s.created_at,
      'rating', case when s.rating_count > 0 then round(s.rating_sum::numeric / s.rating_count, 1) end,
      'rating_count', s.rating_count, 'orders_done', s.orders_done, 'delivers', s.delivers, 'pickup', s.pickup) as x
    from public.stores s
    where s.status = 'active'
      and (p_ids is null or s.id::text = any(p_ids))
      and (t is null or s.name ilike '%' || t || '%' or s.tagline ilike '%' || t || '%' or s.area ilike '%' || t || '%')
      and (p_cat is null or s.category = p_cat
           or exists (select 1 from public.products p where p.store_id = s.id and p.is_available and p.category = p_cat))
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'licensed' = any(fl) or s.license_status = 'approved')
        and (not 'pickup' = any(fl) or s.pickup)
        and (not 'today' = any(fl) or s.mode = 'open')
        and (not 'front' = any(fl) or public.store_ready(s))))
    order by case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $function$;

-- ---------- 3) نداء واحد لكل صفحة ----------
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
    'offer', public.browse_products(p_filter => 'offers,front', p_limit => 1)->0,
    'today', public.browse_products(p_filter => 'today,front', p_sort => 'top', p_limit => 5));
end $$;

-- الدالتين هذي تمشي بصلاحيات الزائر نفسه (RLS)، يعني ما تكشف شي زيادة
create or replace function public.product_page(p_id uuid) returns jsonb
language sql stable security invoker set search_path = public, pg_temp as $$
  select jsonb_build_object('p', to_jsonb(p), 's', to_jsonb(s),
    'more', public.browse_products(p_store => s.id, p_sort => 'new', p_limit => 9),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at, product_ids from public.reviews where store_id = s.id order by created_at desc limit 40) r))
  from public.products p join public.stores s on s.id = p.store_id where p.id = p_id
$$;
create or replace function public.store_page(p_slug text default null, p_id bigint default null) returns jsonb
language sql stable security invoker set search_path = public, pg_temp as $$
  select jsonb_build_object('s', to_jsonb(s),
    'products', public.browse_products(p_store => s.id, p_sort => 'top', p_limit => 60),
    'loc', (select jsonb_build_object('lat', l.lat, 'lng', l.lng, 'note', l.note) from public.store_locations l where l.store_id = s.id limit 1),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at from public.reviews where store_id = s.id order by created_at desc limit 20) r))
  from public.stores s where (p_slug is not null and s.slug = p_slug) or (p_slug is null and s.id = p_id) limit 1
$$;
grant execute on function public.home_feed(), public.product_page(uuid), public.store_page(text, bigint) to anon, authenticated;
revoke execute on function public.store_ready(public.stores) from public, anon;
grant execute on function public.store_ready(public.stores) to authenticated;

-- ---------- 4) النسخ الاحتياطي ----------
-- سكيما خاصة ما يوصلها الموقع ولا المفتاح العام
create schema if not exists backup;
revoke all on schema backup from public, anon, authenticated;
create table if not exists backup.snaps (day date not null, tbl text not null, n int not null, data jsonb not null, at timestamptz not null default now(), primary key (day, tbl));
alter table backup.snaps enable row level security;
revoke all on all tables in schema backup from public, anon, authenticated;

create or replace function backup.run() returns int
language plpgsql security definer set search_path = pg_catalog, pg_temp as $$
declare t text; d date := (now() at time zone 'Asia/Dubai')::date; c int := 0;
begin
  -- الزيارات وطابور التنبيهات واشتراكات الأجهزة ما تنحفظ: كثيرة وما ترجع بفايدة
  for t in select c.relname from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind = 'r'
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views') order by 1 loop
    execute format('insert into backup.snaps(day, tbl, n, data) select %L, %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x
                    on conflict (day, tbl) do update set n = excluded.n, data = excluded.data, at = now()', d, t, t);
    c := c + 1;
  end loop;
  delete from backup.snaps where day < d - 7;
  return c;
end $$;

-- الاسترجاع: يرجّع الصفوف المحذوفة والربط اللي انقطع بس، وما يغيّر الموجود. يشتغل من SQL Editor فقط
create or replace function backup.restore(p_day date, p_tbl text) returns int
language plpgsql set search_path = pg_catalog, pg_temp as $$
declare cols text; pk text; col text; k int; j int;
begin
  if not exists (select 1 from backup.snaps where day = p_day and tbl = p_tbl) then raise exception 'ما فيه نسخة لجدول % بتاريخ %', p_tbl, p_day; end if;
  select string_agg(quote_ident(attname), ', ' order by attnum) into cols from pg_attribute
   where attrelid = format('public.%I', p_tbl)::regclass and attnum > 0 and not attisdropped and attgenerated = '';
  execute format('alter table public.%I disable trigger user', p_tbl);
  execute format('insert into public.%1$I (%2$s) overriding system value
     select %2$s from jsonb_populate_recordset(null::public.%1$I, (select data from backup.snaps where day = $1 and tbl = $2)) on conflict do nothing', p_tbl, cols)
    using p_day, p_tbl;
  get diagnostics k = row_count;
  -- صفوف موجودة بس انقطع ربطها لما انحذف الأصل (مثل فاتورة طلبها انحذف): نرجّع الربط
  select string_agg(format('t.%1$I = s.%1$I', a.attname), ' and ') into pk from pg_index i join pg_attribute a on a.attrelid = i.indrelid and a.attnum = any(i.indkey)
   where i.indrelid = format('public.%I', p_tbl)::regclass and i.indisprimary;
  for col in select distinct a.attname from pg_constraint c join pg_attribute a on a.attrelid = c.conrelid and a.attnum = any(c.conkey)
             where c.conrelid = format('public.%I', p_tbl)::regclass and c.contype = 'f' and not a.attnotnull and c.confdeltype = 'n' loop
    execute format('update public.%1$I t set %2$I = s.%2$I from jsonb_populate_recordset(null::public.%1$I, (select data from backup.snaps where day = $1 and tbl = $2)) s
       where %3$s and t.%2$I is null and s.%2$I is not null', p_tbl, col, pk) using p_day, p_tbl;
    get diagnostics j = row_count; k := k + j;
  end loop;
  execute format('alter table public.%I enable trigger user', p_tbl);
  return k;
end $$;
revoke all on function backup.run(), backup.restore(date, text) from public, anon, authenticated;

-- للإدارة: قائمة النسخ، ونسخة الحين، وتنزيل نسخة على جهازك
create or replace function public.admin_backups() returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return (select coalesce(jsonb_agg(x order by x.day desc), '[]') from (
    select day, max(at) as at, count(*) as tables, sum(n) as rows, pg_size_pretty(sum(pg_column_size(data))::bigint) as size,
           max(n) filter (where tbl = 'orders') as orders, max(n) filter (where tbl = 'stores') as stores, max(n) filter (where tbl = 'products') as products
    from backup.snaps group by day) x);
end $$;
create or replace function public.admin_backup_now() returns int
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return backup.run();
end $$;
create or replace function public.admin_backup_get(p_day date) returns jsonb
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.is_admin() then raise exception 'not_allowed'; end if;
  return (select jsonb_build_object('day', p_day, 'tables', jsonb_object_agg(tbl, data)) from backup.snaps where day = p_day);
end $$;
revoke execute on function public.admin_backups(), public.admin_backup_now(), public.admin_backup_get(date) from public, anon;
grant execute on function public.admin_backups(), public.admin_backup_now(), public.admin_backup_get(date) to authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') or to_regclass('cron.job') is not null then
    perform cron.unschedule(jobid) from cron.job where jobname = 'souq-backup';
    perform cron.schedule('souq-backup', '10 23 * * *', 'select backup.run()');
  end if;
end $$;
commit;

-- أول نسخة الحين، وتحديث المخطط
select backup.run() as "عدد الجداول اللي انحفظت";
notify pgrst, 'reload schema';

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

-- ============================================================
-- سوق المشاريع · تحديث 47
-- إصلاحات رحلة التاجر: المنتجات والمخزون، الرخصة، الإغلاق المؤقت، رابط المتجر
-- شغّل update_v46.sql قبله. آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
begin;
do $$ begin
  if to_regclass('public.push_log') is null or to_regprocedure('public.partners_open()') is null then raise exception 'شغّل update_v46.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v47'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v47-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v47-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost']), '{}') from public.stores s
  union all select 'v47-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v47-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o)), '{}') from public.orders o
  union all select 'v47-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v47-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;

-- ---------- 1) المنتج ما ينزل للعملاء وبياناته ناقصة، حتى من زر "متوفر" ----------
CREATE OR REPLACE FUNCTION public.products_quality()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare g jsonb; v_groups jsonb := '[]'::jsonb; v_vals text[]; v_all text[] := '{}'; v_cat text; v_kind text; v_miss text[] := '{}';
begin
  -- لو جات خيارات بالطريقة القديمة (اسم + قيم) نحولها لمجموعة وحدة
  if jsonb_typeof(new.option_groups) is distinct from 'array' then new.option_groups := '[]'::jsonb; end if;
  if new.option_groups = '[]'::jsonb and cardinality(new.option_values) > 0
     and (tg_op = 'INSERT' or new.option_values is distinct from old.option_values or new.option_name is distinct from old.option_name) then
    new.option_groups := jsonb_build_array(jsonb_build_object('n', coalesce(nullif(trim(new.option_name), ''), 'النوع'), 'v', to_jsonb(new.option_values)));
  end if;
  for g in select * from jsonb_array_elements(new.option_groups) loop
    select array_agg(x order by o) into v_vals from (
      select x, min(o) o from jsonb_array_elements_text(case when jsonb_typeof(g->'v') = 'array' then g->'v' else '[]'::jsonb end) with ordinality as t(x0, o),
             lateral (select left(trim(x0), 40) x) l
      where trim(x0) <> '' group by x) s;
    if coalesce(cardinality(v_vals), 0) = 0 then continue; end if;
    if cardinality(v_vals) > 12 then raise exception 'too_many_options'; end if;
    v_groups := v_groups || jsonb_build_object('n', left(coalesce(nullif(trim(g->>'n'), ''), 'النوع'), 30), 'v', to_jsonb(v_vals));
    v_all := v_all || v_vals;
  end loop;
  new.option_groups := v_groups;
  new.option_values := v_all;
  new.option_name := case when jsonb_array_length(v_groups) > 0 then v_groups->0->>'n' end;

  -- فحص البيانات: للمنتج الجديد، أو لما يتعدل محتواه وهو متوفر
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  if new.is_available and (tg_op = 'INSERT' or not old.is_available
       or new.name is distinct from old.name or new.description is distinct from old.description
       or new.images is distinct from old.images or new.price is distinct from old.price
       or new.ingredients is distinct from old.ingredients or new.option_groups is distinct from old.option_groups) then
    select coalesce(new.category, s.category) into v_cat from public.stores s where s.id = new.store_id;
    v_kind := case when v_cat in ('food','sweets','drinks') then 'food'
                   when v_cat in ('perfume','care','spices') then 'care'
                   when v_cat in ('crafts','gifts','fashion','art','kids') then 'made' else 'other' end;
    if coalesce(cardinality(new.images), 0) = 0 then v_miss := v_miss || 'صورة'::text; end if;
    if char_length(trim(coalesce(new.description, ''))) < 20 then v_miss := v_miss || 'وصف واضح'::text; end if;
    if new.price is null then v_miss := v_miss || 'السعر'::text; end if;
    if v_kind <> 'other' and char_length(trim(coalesce(new.ingredients, ''))) < 3 then
      v_miss := v_miss || (case when v_kind = 'made' then 'الخامات' else 'المكونات' end)::text;
    end if;
    if cardinality(v_miss) > 0 then raise exception 'product_incomplete:%', array_to_string(v_miss, '، '); end if;
  end if;
  return new;
end $function$;

-- ---------- 2) العميل ما استلم: التاجر يقرر إذا البضاعة ترجع للمخزون ----------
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

-- ---------- 3) الرخصة ----------
alter table public.license_requests add column if not exists expires date;
create or replace function public.submit_license(p_path text, p_expires date default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v_req bigint; v_note text := case when p_expires is not null then 'تنتهي: ' || p_expires end;
begin
  select * into s from public.stores where owner_id = auth.uid() and status <> 'deleted';
  if not found then raise exception 'no_store'; end if;
  if split_part(p_path, '/', 1) <> s.id::text then raise exception 'bad_path'; end if;
  if p_expires is not null and p_expires < (now() at time zone 'Asia/Dubai')::date then raise exception 'license_expired'; end if;
  -- رفع ملف غلط؟ الجديد يحل مكان اللي ينتظر المراجعة
  select id into v_req from public.license_requests where store_id = s.id and status = 'pending' order by id desc limit 1;
  if v_req is not null then
    update public.license_requests set file_path = p_path, note = v_note, expires = p_expires, created_at = now() where id = v_req;
  else
    insert into public.license_requests (store_id, file_path, note, expires) values (s.id, p_path, v_note, p_expires);
  end if;
  perform set_config('souq.sys', 'on', true);
  if s.license_status = 'approved' and (s.license_expires is null or s.license_expires >= (now() at time zone 'Asia/Dubai')::date) then
    update public.stores set license_note = null where id = s.id;   -- تجديد: الشارة تبقى لين تنراجع الجديدة
  else
    update public.stores set license_status = 'pending', license_note = null, license_expires = coalesce(p_expires, license_expires) where id = s.id;
  end if;
end $$;
create or replace function public.review_license(p_request bigint, p_approve boolean, p_note text default null) returns void
language plpgsql security definer set search_path = public, pg_temp as $$
declare r public.license_requests; v_live boolean;
begin
  if not public.admin_can('stores') then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.license_requests set status = case when p_approve then 'approved' else 'rejected' end,
         note = p_note, reviewed_at = now() where id = p_request returning * into r;
  if not found then raise exception 'not_found'; end if;
  -- تجديد انرفض والرخصة القديمة سارية: تبقى معتمدة، والتاجر يشوف السبب
  select license_status = 'approved' and (license_expires is null or license_expires >= (now() at time zone 'Asia/Dubai')::date) into v_live
  from public.stores where id = r.store_id;
  update public.stores set
    license_status = case when p_approve or v_live then 'approved' else 'rejected' end,
    license_note = case when p_approve then null else p_note end,
    license_expires = case when p_approve then coalesce(r.expires, license_expires) else license_expires end,
    approved_at = case when p_approve then coalesce(approved_at, now()) else approved_at end,
    -- انرفضت بعد ما خلصت التجربة؟ عنده 3 أيام يصلحها قبل ما يختفي متجره
    trial_ends_at = case when p_approve then null when approved_at is null then greatest(trial_ends_at, now() + interval '3 days') else trial_ends_at end,
    status = case when p_approve and status = 'expired' then 'active' else status end
  where id = r.store_id;
end $$;
create or replace function public.expire_trials() returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare n int;
begin
  update public.stores set status = 'expired', status_reason = 'انتهت فترة التجربة بدون اعتماد الرخصة'
  where status = 'active' and approved_at is null and trial_ends_at < now() and license_status <> 'pending';  -- اللي رفع بوقته ينتظر المراجعة وهو ظاهر
  get diagnostics n = row_count;
  return n;
end $$;

-- ---------- 4) "مغلق لين تاريخ": يفتح بروحه يوم التاريخ ----------
create or replace function public.reopen_stores() returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare s record; n int := 0;
begin
  perform set_config('souq.sys', 'on', true);
  for s in update public.stores set mode = 'open', closed_until = null
           where mode = 'closed' and closed_until <= (now() at time zone 'Asia/Dubai')::date returning id loop
    n := n + 1;
    perform public.notify('store', s.id::text, 'متجرك رجع يستقبل طلبات', 'خلصت مدة الإغلاق اللي حددتها، وفتحناه لك', '/dashboard/status', 'open-' || s.id);
  end loop;
  perform set_config('souq.sys', '', true);
  return n;
end $$;
revoke execute on function public.reopen_stores() from public, anon, authenticated;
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
  if exists (select 1 from public.notify_queue where sent_at is null and created_at < now() - interval '1 minute') then
    perform public.push_kick();
  end if;
end $function$;
revoke execute on function public.push_tick() from public, anon, authenticated;

-- ---------- 5) تغيير رابط المتجر: القديم والـ QR المطبوع يبقون شغالين ----------
create table if not exists public.store_slugs (slug text primary key, store_id bigint not null references public.stores(id) on delete cascade, at timestamptz not null default now());
alter table public.store_slugs enable row level security;
drop policy if exists slugs_read on public.store_slugs;
create policy slugs_read on public.store_slugs for select to anon, authenticated using (true);
revoke all on public.store_slugs from anon, authenticated;
grant select on public.store_slugs to anon, authenticated;
create or replace function public.stores_contact() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if new.slug is distinct from old.slug then
    if exists (select 1 from public.store_slugs where slug = new.slug and store_id <> new.id) then raise exception 'slug_taken'; end if;
    delete from public.store_slugs where slug = new.slug and store_id = new.id;
    if old.slug not like 'tmp-%' then
      insert into public.store_slugs (slug, store_id) values (old.slug, new.id) on conflict (slug) do nothing;
    end if;
  end if;
  -- الطلبات توصل على الواتساب، فما ينمسح
  if auth.uid() is not null and nullif(old.whatsapp, '') is not null and nullif(new.whatsapp, '') is null then raise exception 'whatsapp_required'; end if;
  return new;
end $$;
drop trigger if exists stores_contact on public.stores;
create trigger stores_contact before update of slug, whatsapp on public.stores for each row execute function public.stores_contact();
CREATE OR REPLACE FUNCTION public.store_page(p_slug text DEFAULT NULL::text, p_id bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_build_object('s', to_jsonb(s),
    'products', public.browse_products(p_store => s.id, p_sort => 'top', p_limit => 60),
    'loc', (select jsonb_build_object('lat', l.lat, 'lng', l.lng, 'note', l.note) from public.store_locations l where l.store_id = s.id limit 1),
    'revs', (select coalesce(jsonb_agg(r order by r.created_at desc), '[]') from (
       select rating, comment, author, reply, created_at from public.reviews where store_id = s.id order by created_at desc limit 20) r))
  from public.stores s where (p_slug is not null and (s.slug = p_slug or s.id = (select store_id from public.store_slugs where slug = p_slug))) or (p_slug is null and s.id = p_id) limit 1
$function$;

-- ---------- 6) اللي انحذف متجره يقدر يفتح غيره بنفس الإيميل ----------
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
  -- متجره القديم انحذف: نفكه عن حسابه عشان يقدر يفتح أو يستلم متجر ثاني
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = null, slug = 'x-' || id where owner_id = auth.uid() and status = 'deleted';
  delete from public.store_slugs k using public.stores z where z.id = k.store_id and z.status = 'deleted' and z.slug = 'x-' || z.id;   -- رابطه القديم يرجع متاح له
  perform set_config('souq.sys', '', true);
  if exists (select 1 from public.stores where owner_id = auth.uid()) then raise exception 'has_store'; end if;
  select * into cl from public.store_claims where code = upper(trim(p_code));
  if not found then raise exception 'bad_code'; end if;
  perform set_config('souq.sys', 'on', true);
  update public.stores set owner_id = auth.uid() where id = cl.store_id and owner_id is null returning * into s;
  if not found then raise exception 'already_claimed'; end if;
  delete from public.store_claims where store_id = cl.store_id;
  return s;
end $function$;

-- ---------- 7) المالية من وضع الدعم: المشرف يشوف فواتير المتجر اللي فتحه (قراءة بس) ----------
create or replace function public.fin_view_store(p_store bigint default null) returns bigint
language sql stable security definer set search_path = public, pg_temp as $$
  select case when p_store is not null and public.admin_can('finance') then p_store else public.staff_store('finance') end $$;
revoke execute on function public.fin_view_store(bigint) from public, anon;
grant execute on function public.fin_view_store(bigint) to authenticated;
drop function if exists public.store_invoices(text, integer, integer);
drop function if exists public.store_receivables();
drop function if exists public.sales_by_channel(date, date);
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
           v.tax_mode, v.vat_amount, v.error_reason, v.resolution, v.order_id, o.number as order_number, coalesce(o.token, v.token) as token, public.invoice_paid(v) as paid,
           exists (select 1 from public.fin_entries e where e.order_id = v.order_id and e.category = 'توصيل' and e.kind = 'payment') as courier_paid,
           (select name from public.staff f where f.store_id = v.store_id and f.user_id = v.created_by limit 1) as by_name
    from public.invoices v left join public.orders o on o.id = v.order_id
    where v.store_id = sid and (not mine or v.created_by = auth.uid())
      and (p_filter is null or v.source = p_filter or (p_filter = 'due' and v.status = 'issued' and v.total - public.invoice_paid(v) > 0.009))
    order by v.number desc limit greatest(1, least(p_limit, 500)) offset greatest(p_offset, 0)) x);
end $function$;
CREATE OR REPLACE FUNCTION public.store_receivables(p_store bigint DEFAULT NULL::bigint)
 RETURNS TABLE(invoice_id bigint, number integer, order_number text, channel text, customer_name text, customer_whatsapp text, total numeric, paid numeric, due numeric, issued_at timestamp with time zone, due_date date, token text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select v.id, v.number, o.number, v.channel, v.customer_name, v.customer_whatsapp, v.total, public.invoice_paid(v), v.total - public.invoice_paid(v), v.issued_at, v.due_date, coalesce(o.token, v.token)
  from public.invoices v left join public.orders o on o.id = v.order_id
  where v.store_id = public.fin_view_store(p_store) and v.status = 'issued' and v.total - public.invoice_paid(v) > 0.009
  order by coalesce(v.due_date, v.issued_at::date);
$function$;
CREATE OR REPLACE FUNCTION public.sales_by_channel(p_from date, p_to date, p_store bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select coalesce(jsonb_agg(to_jsonb(x) order by x.total desc), '[]') from (
    select case when source = 'site' then 'من الموقع' else channel end as channel, count(*) as n, sum(total) as total
    from public.invoices where store_id = public.fin_view_store(p_store) and status = 'issued'
      and coalesce(supply_date, (issued_at at time zone 'Asia/Dubai')::date) >= p_from and coalesce(supply_date, (issued_at at time zone 'Asia/Dubai')::date) < p_to
    group by 1) x
$function$;
revoke execute on function public.store_invoices(text, integer, integer, bigint), public.store_receivables(bigint), public.sales_by_channel(date, date, bigint) from public, anon;
grant execute on function public.store_invoices(text, integer, integer, bigint), public.store_receivables(bigint), public.sales_by_channel(date, date, bigint) to authenticated;

-- متاجر انخفت ورخصتها كانت تنتظر المراجعة: نرجعها
update public.stores set status = 'active', status_reason = null where status = 'expired' and license_status = 'pending';
do $$ begin perform public.reopen_stores(); end $$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v47-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v47-chk';
end $$;
commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v47 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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

-- ============================================================
-- سوق المشاريع · تحديث 50
-- البحث الذكي، التوصيل على العميل إذا المتجر ما حدد سعره، المتاجر اللي ما استلمها أصحابها، تنبيه الإدارة عن الطلب المتأخر
-- شغّل update_v47.sql قبله. آمن تشغله أكثر من مرة، وما يحذف أي بيانات.
-- ============================================================
create extension if not exists fuzzystrmatch with schema extensions;
begin;
do $$ begin
  if to_regprocedure('public.fin_view_store(bigint)') is null then raise exception 'شغّل update_v47.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v50'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v50-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v50-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost']), '{}') from public.stores s
  union all select 'v50-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v50-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'admin_told_at'), '{}') from public.orders o
  union all select 'v50-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v50-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;


-- ---------- 1) المتجر ما حدد سعر التوصيل: العميل يختار استلام من الفرع، أو التوصيل على العميل ----------
create or replace function public.delivery_unset(s public.stores) returns boolean language sql stable set search_path = public, pg_temp as $$
  select s.delivery_fees is null and s.fee_amount is null and (s.delivers or not s.pickup) $$;

-- ---------- 2) البحث ----------
-- الكلمة بشكل واحد: بدون همزات وتشكيل، والتاء المربوطة هاء، والألف المقصورة ياء، وبدون "ال"
create or replace function public.ar_norm(p text) returns text language sql immutable parallel safe set search_path = public, pg_temp as $$
  select trim(regexp_replace(regexp_replace(' ' || regexp_replace(translate(regexp_replace(regexp_replace(lower(coalesce(p, '')),
      '[\u064B-\u065F\u0670\u0640\u200c-\u200f]', '', 'g'), '[^\u0621-\u064A\u0671-\u06D30-9a-z٠-٩]+', ' ', 'g'),
      'أإآٱةىؤئگکیپچڤ٠١٢٣٤٥٦٧٨٩', 'ااااهيويككيبجف0123456789'), ' ', '  ', 'g') || ' ', ' (و?)ال(?=[^ ]{3,})', ' \1', 'g'), ' +', ' ', 'g')) $$;

-- الكلمات اللي لها نفس المعنى (عربي وإنجليزي وطرق الكتابة)
create table if not exists public.search_syn (id int primary key, words text not null);
alter table public.search_syn enable row level security;
revoke all on public.search_syn from public, anon, authenticated;
insert into public.search_syn (id, words) values
  (1, 'ماتشا matcha ماتشي'),
  (2, 'رامن ramen رامين'),
  (3, 'سوشي sushi'),
  (4, 'نودلز noodles نودل شعيريه اندومي'),
  (5, 'ادامامي edamame ايدامامي'),
  (6, 'تمبورا tempura تيمبورا'),
  (7, 'قهوه coffee كوفي cafe'),
  (8, 'لاتيه latte لاتي'),
  (9, 'موكا mocha'),
  (10, 'شاي tea كرك karak'),
  (11, 'كيك cake كيكه كعك تورته'),
  (12, 'كوكيز cookies cookie كوكي بسكويت بسكوت biscuit'),
  (13, 'حلويات حلا حلى حلو sweets sweet dessert desserts ديزرت'),
  (14, 'شوكولاته chocolate شوكولا شوكلاته شوكلت شوكليت جوكلت كاكاو'),
  (15, 'فراوله strawberry'),
  (16, 'فانيلا vanilla فانيليا'),
  (17, 'كراميل caramel'),
  (18, 'عطر عطور perfume perfumes بارفان fragrance'),
  (19, 'بخور دخون incense bakhoor bukhoor دخن'),
  (20, 'عود oud oudh'),
  (21, 'لبان frankincense'),
  (22, 'هديه هدايا gift gifts'),
  (23, 'ورد زهور flowers flower roses'),
  (24, 'عبايه عبايات عبي abaya abayas'),
  (25, 'كولا cola coke كوكاكولا كوكاكولا'),
  (26, 'سبرايت sprite'),
  (27, 'فانتا fanta'),
  (28, 'ماء مويه water'),
  (29, 'عصير عصاير عصيرات juice'),
  (30, 'مشروبات مشروب drinks drink'),
  (31, 'برجر burger برغر همبرجر همبرغر'),
  (32, 'بيتزا pizza'),
  (33, 'رز ارز عيش rice'),
  (34, 'دجاج chicken'),
  (35, 'لحم meat beef'),
  (36, 'سمك fish'),
  (37, 'سلمون salmon سالمون'),
  (38, 'تونه tuna'),
  (39, 'كراب crab سلطعون'),
  (40, 'ربيان روبيان shrimp shrimps جمبري قريدس'),
  (41, 'سلطه salad سلطات'),
  (42, 'شوربه soup سوب'),
  (43, 'خيار cucumber'),
  (44, 'عسل honey'),
  (45, 'تمر تمور dates'),
  (46, 'مكسرات nuts'),
  (47, 'بهارات توابل spices'),
  (48, 'تان tan tanning تسمير سمره برونزاج'),
  (49, 'كريم cream لوشن lotion'),
  (50, 'زيت زيوت oil'),
  (51, 'صابون soap'),
  (52, 'شمع شموع candle candles'),
  (53, 'عنايه care skincare بشره'),
  (54, 'العاب لعبه لعب games game toys toy'),
  (55, 'ورق كروت بطاقات cards'),
  (56, 'ملابس لبس clothes fashion ازياء'),
  (57, 'فستان فساتين dress dresses'),
  (58, 'شنطه شنط bag bags حقيبه حقايب'),
  (59, 'نبات نباتات زرع plants plant'),
  (60, 'كوب اكواب cup mug')
on conflict (id) do update set words = excluded.words;

-- كل أشكال كلمة وحدة. p_fuzzy: نقبل غلطة كتابة
create or replace function public.search_alts(w text, p_fuzzy boolean default false) returns text[] language sql stable set search_path = public, extensions, pg_temp as $$
  select array_agg(distinct a) from (
    select w a
    union select left(w, -1) where length(w) >= 4 and w ~ '[هيا]$' and w !~ '[a-z]'
    union select left(w, -2) where length(w) >= 5 and w ~ '(ات|يه|ين)$'
    union select x from public.search_syn s cross join lateral (select string_to_array(public.ar_norm(s.words), ' ') g) z cross join lateral unnest(z.g) x
      where w = any(z.g) or (length(w) >= 4 and exists (select 1 from unnest(z.g) y where length(y) >= 4 and regexp_replace(y, '[هيا]$', '') = regexp_replace(w, '[هيا]$', ''))) or (p_fuzzy and length(w) >= 4 and exists (select 1 from unnest(z.g) y where length(y) >= 4 and levenshtein(left(y, 40), left(w, 40)) <= case when length(w) >= 6 then 2 else 1 end))
  ) q where a <> '' $$;

-- نقاط كلمة وحدة في منتج أو متجر: الاسم أهم شي، وبعده القسم والمتجر، وآخر شي الوصف
create or replace function public.search_points(w text, alts text[], n text, se text, st text, rest text, p_fuzzy boolean) returns real language plpgsql stable set search_path = public, extensions, pg_temp as $$
declare a text; r real := 0; lim int;
begin
  foreach a in array alts loop
    if n = a then r := greatest(r, 20);
    elsif n like '% ' || a || ' %' or n like a || ' %' or n like '% ' || a then r := greatest(r, 15); end if;
    continue when length(a) < 3 and a <> w;                       -- كلمة قصيرة: لازم تطابق بالكامل
    if length(a) >= 3 and (' ' || n) like '% ' || a || '%' then r := greatest(r, 11);
    elsif length(a) < 3 and (' ' || n) like '% ' || a || '%' then r := greatest(r, 5); end if;
    if length(a) >= 3 then
      if (' ' || se) like '% ' || a || '%' or (' ' || se) like '% و' || a || '%' then r := greatest(r, 6); end if;
      if (' ' || st) like '% ' || a || '%' then r := greatest(r, 7); end if;
      if (' ' || rest) like '% ' || a || '%' then r := greatest(r, 2); end if;
    end if;
  end loop;
  if r = 0 and length(w) >= 4 and n like '%' || w || '%' then r := 4; end if;
  if r = 0 and length(w) >= 5 and replace(n || ' ' || st, ' ', '') like '%' || w || '%' then r := 4; end if;  -- "قلوتان" = "قلو تان"
  if r = 0 and p_fuzzy and length(w) >= 4 then
    lim := case when length(w) >= 6 then 2 else 1 end;
    if exists (select 1 from unnest(string_to_array(n || ' ' || se || ' ' || st, ' ')) x where length(x) >= 3 and abs(length(x) - length(w)) <= lim and levenshtein(left(x, 40), left(w, 40)) <= lim) then r := 3; end if;
  end if;
  return r;
end $$;

create or replace function public.search_words(p_q text) returns text[] language sql stable set search_path = public, pg_temp as $$
  with a as (select w, o from unnest(string_to_array(public.ar_norm(left(p_q, 80)), ' ')) with ordinality u(w, o) where w <> ''),
  b as (select w, o from a where w not in ('في','من','مع','عن','على','ابي','ابغي','ابا','اريد','عندكم','the','a','an','and','of','for','with','متجر','محل','منتج','منتجات','store','shop'))
  select coalesce((select array_agg(w order by o) from (select w, min(o) o from b group by w order by 2 limit 6) x), (select array_agg(w order by o) from (select * from a order by o limit 6) y), '{}') $$;

-- المنتجات المطابقة. نبدأ بالمطابق، وإذا ما لقينا نقبل غلطة كتابة، وإذا ما لقينا نكتفي ببعض الكلمات (near = أقرب شي)
create or replace function public.search_products_hits(p_q text, p_store bigint default null) returns table (id uuid, score real, near boolean) language plpgsql stable security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); stage int; need int;
begin
  if cardinality(ws) = 0 then return; end if;
  for stage in 1 .. 3 loop
    continue when stage = 3 and cardinality(ws) < 2;
    need := case when stage = 3 then 1 else cardinality(ws) end;
    return query
      with d as materialized (
        select p.id, public.ar_norm(p.name) n, public.ar_norm(concat_ws(' ', p.section, c.name)) se, public.ar_norm(s.name || ' ' || s.slug) st,
               public.ar_norm(concat_ws(' ', left(p.description, 600), left(p.ingredients, 300), p.option_values::text, s.tagline)) rest
        from public.products p join public.stores s on s.id = p.store_id left join public.categories c on c.slug = coalesce(p.category, s.category)
        where s.status = 'active' and p.is_available and (p_store is null or s.id = p_store)),
      w as materialized (select u.w, public.search_alts(u.w, stage > 1) a from unnest(ws) u(w))
      select d.id, (sum(x.pt) + max(case when d.n like public.ar_norm(p_q) || '%' then 4 else 0 end))::real, stage > 1
      from d cross join w cross join lateral (select public.search_points(w.w, w.a, d.n, d.se, d.st, d.rest, stage > 1) pt) x
      where x.pt > 0 group by d.id having count(*) >= need;
    if found then return; end if;
  end loop;
end $$;

-- المتاجر: اسمها ووصفها ومنطقتها وقسمها، أو عندها منتج يطابق
create or replace function public.search_stores_hits(p_q text) returns table (id bigint, score real, near boolean) language plpgsql stable security definer set search_path = public, pg_temp as $$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); fz boolean;
begin
  if cardinality(ws) = 0 then return; end if;
  foreach fz in array array[false, true] loop
    return query
      with w as materialized (select u.w, public.search_alts(u.w, fz) a from unnest(ws) u(w)),
      own as (
        select s.id, sum(x.pt)::real + 10 sc from public.stores s left join public.categories c on c.slug = s.category cross join w
        cross join lateral (select public.search_points(w.w, w.a, public.ar_norm(s.name), public.ar_norm(c.name), public.ar_norm(s.slug), public.ar_norm(concat_ws(' ', s.tagline, s.emirate, s.area)), fz) pt) x
        where s.status = 'active' and x.pt > 0 group by s.id having count(*) >= cardinality(ws)),
      byp as (select p.store_id id, max(h.score) sc, bool_and(h.near) nr from public.search_products_hits(p_q) h join public.products p on p.id = h.id where fz or not h.near group by p.store_id)
      select coalesce(own.id, byp.id), greatest(coalesce(own.sc, 0), coalesce(byp.sc, 0))::real, fz from own full join byp on byp.id = own.id;
    if found then return; end if;
  end loop;
end $$;

-- الاقتراحات وأنت تكتب
create or replace function public.search_suggest(p_q text) returns jsonb language plpgsql stable security definer set search_path = public, pg_temp as $$
declare ws text[] := public.search_words(p_q); pr jsonb; st jsonb; ct jsonb; n int; nr boolean;
begin
  if cardinality(ws) = 0 or char_length(public.ar_norm(p_q)) < 2 then return '{}'::jsonb; end if;
  with h as materialized (select * from public.search_products_hits(p_q)),
  t as (select p.id, p.name, p.price, p.images[1] img, s.name store, h.score, p.created_at from h join public.products p on p.id = h.id join public.stores s on s.id = p.store_id order by h.score desc, p.created_at desc limit 5)
  select (select count(*) from h), (select coalesce(bool_or(near), false) from h), (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price', t.price, 'img', t.img, 'store', t.store) order by t.score desc, t.created_at desc) from t) into n, nr, pr;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'logo', logo_url) order by score desc) into st from (
    select s.slug, s.name, s.logo_url, sum(x.pt) score from public.stores s cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w, true), public.ar_norm(s.name), '', public.ar_norm(s.slug), '', true) pt) x
    where s.status = 'active' and x.pt > 0 group by s.id having count(*) = cardinality(ws) order by 4 desc limit 3) q;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name)) into ct from (
    select c.slug, c.name from public.categories c cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w), '', public.ar_norm(c.name), '', '', false) pt) x
    where x.pt > 0 and exists (select 1 from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available and coalesce(p.category, s.category) = c.slug)
    group by c.slug, c.name, c.sort having count(*) = cardinality(ws) order by c.sort limit 2) q;
  return jsonb_build_object('n', n, 'near', nr, 'products', coalesce(pr, '[]'), 'stores', coalesce(st, '[]'), 'cats', coalesce(ct, '[]'));
end $$;
revoke execute on function public.search_products_hits(text, bigint), public.search_stores_hits(text), public.search_alts(text, boolean), public.search_points(text, text[], text, text, text, text, boolean), public.search_words(text) from public, anon, authenticated;
revoke execute on function public.search_suggest(text) from public;
grant execute on function public.search_suggest(text) to anon, authenticated;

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
      'prep_days', p.prep_days, 'stock', p.stock, 'available', p.is_available, 'section', p.section,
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
      'emirate', s.emirate, 'area', s.area, 'logo_url', s.logo_url, 'cover_url', s.cover_url, 'mode', s.mode,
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
        and (not 'pickup' = any(fl) or s.pickup or public.delivery_unset(s))
        and (not 'today' = any(fl) or s.mode = 'open')
        and (not 'front' = any(fl) or public.store_ready(s))))
    order by case when t is not null and p_sort = 'top' then hs[array_position(hi, s.id)] end desc nulls last,
             case when em is not null then (s.emirate = any(em))::int end desc,
             case when p_sort = 'new' then s.created_at end desc, public.store_rank(s) desc, s.created_at desc
    limit greatest(1, least(coalesce(p_limit, 24), 60)) offset greatest(0, coalesce(p_offset, 0))
  ) q;
  return r;
end $function$;

-- ---------- 3) الطلب ----------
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

-- ---------- 4) الإدارة تعرف إذا الطلب انتظر نص ساعة وما أحد شافه ----------
alter table public.orders add column if not exists admin_told_at timestamptz;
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
  if exists (select 1 from public.notify_queue where sent_at is null and created_at < now() - interval '1 minute') then
    perform public.push_kick();
  end if;
end $function$;

-- ---------- 5) إذا الجوال ما قدر يفعّل التنبيه، نعرف وين وقف ----------
create table if not exists public.push_issues (id bigint generated always as identity primary key, user_id uuid, step text, error text, ua text, at timestamptz not null default now());
alter table public.push_issues enable row level security;
revoke all on public.push_issues from public, anon, authenticated;
create or replace function public.push_fail(p_step text, p_error text, p_ua text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if auth.uid() is null or (select count(*) from public.push_issues where user_id = auth.uid() and at > now() - interval '1 day') >= 20 then return; end if;
  insert into public.push_issues (user_id, step, error, ua) values (auth.uid(), left(p_step, 20), left(p_error, 200), left(p_ua, 220));
  delete from public.push_issues where at < now() - interval '30 days';
end $$;
revoke execute on function public.push_fail(text, text, text) from public, anon;
grant execute on function public.push_fail(text, text, text) to authenticated;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'admin_told_at' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v50-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v50-chk';
end $$;

commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v50 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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

-- ##################### update_v502.sql #####################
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

-- ##################### update_v51.sql #####################
-- ============================================================
-- سوق المشاريع · تحديث 51
-- سعر لكل اختيار (مثل الحجم)، حد يومي للطلبات، وصورة توضح الطلب
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.order_ref(text,boolean)') is null then raise exception 'شغّل update_v502.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v51'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v51-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v51-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v51-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v51-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'refs'), '{}') from public.orders o
  union all select 'v51-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v51-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;




-- ---------- 1) الخانات الجديدة ----------
alter table public.stores add column if not exists day_cap int;      -- فاضي = بدون حد
alter table public.stores add column if not exists ref_ok boolean;   -- فاضي = حسب التصنيف
alter table public.orders add column if not exists refs text[] not null default '{}';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'stores_day_cap_ok') then alter table public.stores add constraint stores_day_cap_ok check (day_cap is null or day_cap between 1 and 500); end if;
end $$;

-- ---------- 2) سعر لكل اختيار ----------
create or replace function public.price_from(p_groups jsonb) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select exists (select 1 from jsonb_array_elements(case when jsonb_typeof(p_groups) = 'array' then p_groups else '[]'::jsonb end) g
    where jsonb_typeof(g->'p') = 'object' and (select count(distinct v) from jsonb_each_text(g->'p') e(k, v)) > 1) $$;
CREATE OR REPLACE FUNCTION public.products_quality()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_p jsonb; v_min numeric; g jsonb; v_groups jsonb := '[]'::jsonb; v_vals text[]; v_all text[] := '{}'; v_cat text; v_kind text; v_miss text[] := '{}';
begin
  -- لو جات خيارات بالطريقة القديمة (اسم + قيم) نحولها لمجموعة وحدة
  if jsonb_typeof(new.option_groups) is distinct from 'array' then new.option_groups := '[]'::jsonb; end if;
  if new.option_groups = '[]'::jsonb and cardinality(new.option_values) > 0
     and (tg_op = 'INSERT' or new.option_values is distinct from old.option_values or new.option_name is distinct from old.option_name) then
    new.option_groups := jsonb_build_array(jsonb_build_object('n', coalesce(nullif(trim(new.option_name), ''), 'النوع'), 'v', to_jsonb(new.option_values)));
  end if;
  for g in select * from jsonb_array_elements(new.option_groups) loop
    select array_agg(x order by o) into v_vals from (
      select x, min(o) o from jsonb_array_elements_text(case when jsonb_typeof(g->'v') = 'array' then g->'v' else '[]'::jsonb end) with ordinality as t(x0, o),
             lateral (select left(trim(x0), 40) x) l
      where trim(x0) <> '' group by x) s;
    if coalesce(cardinality(v_vals), 0) = 0 then continue; end if;
    if cardinality(v_vals) > 12 then raise exception 'too_many_options'; end if;
    -- سعر لكل اختيار: خيار واحد بس يحدد السعر، ولازم كل اختيار له سعر
    v_p := null;
    if jsonb_typeof(g->'p') = 'object' and g->'p' <> '{}'::jsonb then
      if v_min is not null then raise exception 'one_priced_option'; end if;
      if exists (select 1 from unnest(v_vals) x where not coalesce((g->'p')->>x ~ '^[0-9]{1,6}([.][0-9]+)?$' and round(((g->'p')->>x)::numeric, 2) >= 0.01, false)) then raise exception 'bad_option_price'; end if;
      select jsonb_object_agg(x, round(((g->'p')->>x)::numeric, 2)), min(round(((g->'p')->>x)::numeric, 2)) into v_p, v_min from unnest(v_vals) x;
    end if;
    v_groups := v_groups || (jsonb_build_object('n', left(coalesce(nullif(trim(g->>'n'), ''), 'النوع'), 30), 'v', to_jsonb(v_vals)) || case when v_p is null then '{}'::jsonb else jsonb_build_object('p', v_p) end);
    v_all := v_all || v_vals;
  end loop;
  new.option_groups := v_groups;
  if v_min is not null then new.price := v_min; new.old_price := null; end if;   -- سعر المنتج = أقل سعر، ويطلع "من"
  new.option_values := v_all;
  new.option_name := case when jsonb_array_length(v_groups) > 0 then v_groups->0->>'n' end;

  -- فحص البيانات: للمنتج الجديد، أو لما يتعدل محتواه وهو متوفر
  if current_setting('souq.sys', true) = 'on' or public.is_admin() then return new; end if;
  if new.is_available and (tg_op = 'INSERT' or not old.is_available
       or new.name is distinct from old.name or new.description is distinct from old.description
       or new.images is distinct from old.images or new.price is distinct from old.price
       or new.ingredients is distinct from old.ingredients or new.option_groups is distinct from old.option_groups) then
    select coalesce(new.category, s.category) into v_cat from public.stores s where s.id = new.store_id;
    v_kind := case when v_cat in ('food','sweets','drinks') then 'food'
                   when v_cat in ('perfume','care','spices') then 'care'
                   when v_cat in ('crafts','gifts','fashion','art','kids') then 'made' else 'other' end;
    if coalesce(cardinality(new.images), 0) = 0 then v_miss := v_miss || 'صورة'::text; end if;
    if char_length(trim(coalesce(new.description, ''))) < 20 then v_miss := v_miss || 'وصف واضح'::text; end if;
    if new.price is null then v_miss := v_miss || 'السعر'::text; end if;
    if v_kind <> 'other' and char_length(trim(coalesce(new.ingredients, ''))) < 3 then
      v_miss := v_miss || (case when v_kind = 'made' then 'الخامات' else 'المكونات' end)::text;
    end if;
    if cardinality(v_miss) > 0 then raise exception 'product_incomplete:%', array_to_string(v_miss, '، '); end if;
  end if;
  return new;
end $function$;

-- ---------- 3) الحد اليومي ----------
create or replace function public.day_orders(p_store bigint, p_day date) returns int language sql stable security definer set search_path = public, pg_temp as $$
  select count(*)::int from public.orders where store_id = p_store and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired')
    and coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) = p_day $$;
create or replace function public.full_days(s public.stores) returns date[] language sql stable security definer set search_path = public, pg_temp as $$
  select case when s.day_cap is null then '{}'::date[] else coalesce((select array_agg(d order by d) from (
    select coalesce(delivery_date, (created_at at time zone 'Asia/Dubai')::date) d from public.orders
    where store_id = s.id and created_at > now() - interval '60 days' and status not in ('declined', 'cancelled', 'expired') group by 1 having count(*) >= s.day_cap) x where d >= public.dubai_today()), '{}') end $$;
create or replace function public.day_full(s public.stores) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select s.day_cap is not null and public.day_orders(s.id, public.dubai_today()) >= s.day_cap $$;
-- للمتجر: كم وصله اليوم
create or replace function public.my_day(p_store bigint) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select jsonb_build_object('n', public.day_orders(s.id, public.dubai_today()), 'cap', s.day_cap) from public.stores s where s.id = p_store and (public.can(s.id, 'any') or public.admin_can('any')) $$;
revoke execute on function public.day_orders(bigint, date), public.full_days(public.stores), public.day_full(public.stores), public.my_day(bigint) from public, anon, authenticated;
grant execute on function public.my_day(bigint) to authenticated;

-- ---------- 4) صورة توضح الطلب: مخزن خاص، والرفع بتذكرة ----------
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('refs', 'refs', false, 1048576, array['image/webp', 'image/jpeg'])
  on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
create table if not exists public.ref_files (path text primary key, store_id bigint not null references public.stores(id) on delete cascade, order_id uuid references public.orders(id) on delete set null, at timestamptz not null default now(), gone boolean not null default false);
create index if not exists ref_files_order on public.ref_files (order_id);
alter table public.ref_files enable row level security;
revoke all on public.ref_files from public, anon, authenticated;
-- التصاميم والكيك مفعّلة من البداية، والباقي يفعّلها المتجر إذا يبي
create or replace function public.store_refs(s public.stores) returns boolean language sql immutable set search_path = public, pg_temp as $$
  select coalesce(s.ref_ok, s.category in ('sweets', 'gifts', 'crafts', 'fashion', 'art', 'digital')) $$;
create or replace function public.ref_ticket(p_store bigint, p_n int) returns text[] language plpgsql security definer set search_path = public, pg_temp as $$
declare s public.stores; v text[] := '{}'; i int; p text;
begin
  select * into s from public.stores where id = p_store and status = 'active' and owner_id is not null;
  if not found or s.mode = 'closed' then raise exception 'store_unavailable'; end if;
  if not public.store_refs(s) then raise exception 'refs_off'; end if;
  if p_n is null or p_n not between 1 and 3 then raise exception 'bad_ref'; end if;
  delete from public.find_tries where at < now() - interval '1 hour';
  if (select count(*) from public.find_tries where k = 'r' || coalesce(public.req_ip(), '-')) >= 20
     or (select count(*) from public.ref_files where store_id = p_store and order_id is null and at > now() - interval '1 hour') >= 150 then raise exception 'too_many_tries'; end if;
  insert into public.find_tries (k) values ('r' || coalesce(public.req_ip(), '-'));
  for i in 1 .. p_n loop
    p := p_store || '/' || replace(gen_random_uuid()::text, '-', ''); insert into public.ref_files (path, store_id) values (p, p_store); v := v || p;
  end loop;
  return v;
end $$;
-- الرفع: للتذكرة الجديدة بس. والمشاهدة: موظف الطلبات في المتجر، والعميل بحسابه، والإدارة
create or replace function public.ref_up(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.ref_files where path = p_name and order_id is null and not gone and at > now() - interval '1 hour') $$;
create or replace function public.ref_read(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select public.admin_can('support') or exists (select 1 from public.ref_files r join public.orders o on o.id = r.order_id where r.path = p_name and not r.gone
    and (public.can(o.store_id, 'orders') or (o.customer_user is not null and o.customer_user = auth.uid()))) $$;
create or replace function public.ref_due(p_name text) returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from public.ref_files r left join public.orders o on o.id = r.order_id where r.path = p_name and (r.gone or (o.id is null and r.at < now() - interval '1 day')
    or coalesce(o.delivered_at, o.closed_at) < now() - interval '60 days')) $$;
-- التنظيف: لما المشرف يفتح لوحته، الموقع يحذف الصور اللي خلصت مدتها
create or replace function public.refs_old() returns text[] language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.admin_can('support') then coalesce((select array_agg(path) from (select path from public.ref_files where public.ref_due(path) order by at limit 100) x), '{}') else '{}' end $$;
create or replace function public.refs_done(p_paths text[]) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if not public.admin_can('support') then raise exception 'not_allowed' using errcode = '42501'; end if;
  p_paths := array(select r.path from public.ref_files r where r.path = any(p_paths) and public.ref_due(r.path) and not exists (select 1 from storage.objects x where x.bucket_id = 'refs' and x.name = r.path));
  update public.orders o set refs = '{}' where o.id in (select order_id from public.ref_files where path = any(p_paths));
  delete from public.ref_files where path = any(p_paths);
end $$;
revoke execute on function public.ref_ticket(bigint, int), public.ref_up(text), public.ref_read(text), public.ref_due(text), public.refs_old(), public.refs_done(text[]) from public, anon, authenticated;
grant execute on function public.ref_ticket(bigint, int), public.ref_up(text) to anon, authenticated;
grant execute on function public.ref_read(text), public.ref_due(text), public.refs_old(), public.refs_done(text[]) to authenticated;
drop policy if exists refs_up on storage.objects;
create policy refs_up on storage.objects for insert to anon, authenticated with check (bucket_id = 'refs' and public.ref_up(name));
drop policy if exists refs_read on storage.objects;
create policy refs_read on storage.objects for select to authenticated using (bucket_id = 'refs' and public.ref_read(name));
drop policy if exists refs_del on storage.objects;
create policy refs_del on storage.objects for delete to authenticated using (bucket_id = 'refs' and public.admin_can('support') and public.ref_due(name));

-- ---------- 5) الطلب والصفحات ----------
drop function if exists public.place_order(bigint, jsonb, text, text, text, text, text, text, text, text, date);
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
    if pr.stock is not null then update public.products set stock = stock - q where id = pr.id; end if;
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
          case when v_prep > 0 then current_date + v_prep end,
          case when p_fulfillment = 'delivery' then p_date end, v_plan, v_hash, coalesce(v_refs, '{}'))
  returning * into o;
  if public.req_ip() is not null then insert into public.find_tries (k) values ('o' || public.req_ip()); end if;
  if cardinality(o.refs) > 0 then update public.ref_files set order_id = o.id where path = any(o.refs); end if;
  if s.day_cap is not null and v_n + 1 = s.day_cap then
    perform public.notify('store', s.id::text, 'اكتمل حد الطلبات ' || case when v_day = public.dubai_today() then 'اليوم' else 'ليوم ' || to_char(v_day, 'DD/MM') end,
      'وصلك ' || s.day_cap || '، وما نستقبل غيرها لهذا اليوم. تقدر تزيد الحد من الحالة وساعات العمل', '/dashboard/status', 'cap-' || v_day);
  end if;
  update public.stock_moves set ref = o.number where store_id = p_store and reason = 'طلب من الموقع' and ref is null and at = now();
  return jsonb_build_object('number', o.number, 'token', o.token, 'key', (select key from public.order_keys where order_id = o.id), 'subtotal', v_total, 'fee', v_fee, 'priced', v_priced,
                            'lines', v_lines, 'fulfillment', p_fulfillment, 'earliest_date', o.earliest_date,
                            'store_whatsapp', s.whatsapp, 'store_name', s.name, 'store_slug', s.slug);
end $function$;
grant execute on function public.place_order(bigint, jsonb, text, text, text, text, text, text, text, text, date, text[]) to anon, authenticated;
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
      'store', jsonb_build_object('id', s.id, 'slug', s.slug, 'name', s.name, 'emirate', s.emirate, 'mode', s.mode,
               'licensed', s.license_status = 'approved', 'level', s.level, 'logo_url', s.logo_url, 'full', public.day_full(s))) as x
    from public.products p join public.stores s on s.id = p.store_id
    where s.status = 'active' and p.is_available
      and (p_store is null or s.id = p_store)
      and (p_ids is null or p.id::text = any(p_ids))
      and (t is null or p.id = any(hi))
      and (p_cat is null or coalesce(p.category, s.category) = p_cat)
      and (em is null or s.emirate = any(em) or coalesce(s.delivery_emirates, '{}') && em)
      and (fl is null or (
            (not 'today' = any(fl) or (p.prep_days = 0 and s.mode <> 'closed' and not public.day_full(s)))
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
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || jsonb_build_object('claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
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
CREATE OR REPLACE FUNCTION public.purge_user(p_user uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_email text;
begin
  update public.ref_files set gone = true where order_id in (select id from public.orders where customer_user = p_user);   -- صور طلباته تنحذف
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
           and c.relname not in ('store_events', 'notify_queue', 'push_subs', 'post_views', 'find_tries', 'order_keys', 'ref_files') order by 1 loop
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
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v51-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v51-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v51 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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

-- ##################### update_v52.sql #####################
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

-- ##################### update_v53.sql #####################
-- ============================================================
-- سوق المشاريع · تحديث 53
-- لوحات الشركاء كاملة: المحاسب المستقل، المورد، الشريك الداعم، وسايقين شركة التوصيل
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.driver_page(text)') is null then raise exception 'شغّل update_v52.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v53'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v53-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v53-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok']), '{}') from public.stores s
  union all select 'v53-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p
  union all select 'v53-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - 'refs'), '{}') from public.orders o
  union all select 'v53-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v53-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;






-- ---------- 1) الأساس المشترك ----------
alter table public.partners drop constraint if exists partners_kind_check; alter table public.partners add constraint partners_kind_check check (kind in ('delivery', 'courier', 'supplier', 'sponsor', 'accountant'));
alter table public.partner_applications drop constraint if exists partner_applications_kind_check; alter table public.partner_applications add constraint partner_applications_kind_check check (kind in ('delivery', 'courier', 'supplier', 'sponsor', 'accountant'));
alter table public.partners add column if not exists price_from numeric(10,2);     -- المحاسب: أتعابه الشهرية. المورد: أقل طلب
alter table public.partners add column if not exists stars_sum int not null default 0;
alter table public.partners add column if not exists stars_n int not null default 0;

-- ---------- 2) السايقين ----------
create table if not exists public.partner_drivers (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id) on delete cascade, name text not null check (char_length(name) between 2 and 60),
  phone text not null check (phone ~ '^[0-9]{9,15}$'), is_active boolean not null default true, created_at timestamptz not null default now(), unique (partner_id, phone));

-- ---------- 3) المحاسب المستقل: يشوف ويكتب ملاحظات، وما يعدل ولا يحذف ----------
create table if not exists public.acc_links (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id) on delete cascade, store_id bigint not null references public.stores(id) on delete cascade,
  status text not null default 'asked' check (status in ('asked', 'active', 'declined', 'cancelled', 'ended')), note text, fee numeric(10,2), reason text, asked_at timestamptz not null default now(), started_at timestamptz, ended_at timestamptz, seen_at timestamptz);
create unique index if not exists acc_links_live on public.acc_links (store_id) where status in ('asked', 'active');
create index if not exists acc_links_partner on public.acc_links (partner_id, status);
create table if not exists public.acc_notes (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id) on delete cascade, store_id bigint not null references public.stores(id) on delete cascade, month date not null,
  ref text check (ref in ('inv', 'crn', 'ent')), ref_id bigint, label text, body text not null check (char_length(body) between 3 and 500), status text not null default 'open' check (status in ('open', 'answered', 'closed')),
  reply text, at timestamptz not null default now(), replied_at timestamptz, closed_at timestamptz);
create index if not exists acc_notes_store on public.acc_notes (store_id, month);
create table if not exists public.acc_reviews (store_id bigint not null references public.stores(id) on delete cascade, month date not null, partner_id bigint not null references public.partners(id) on delete cascade, summary jsonb not null, note text, at timestamptz not null default now(), primary key (store_id, month));

-- ---------- 4) المورد: قائمة منتجاته وطلبات عروض السعر ----------
create table if not exists public.supply_items (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id) on delete cascade, name text not null check (char_length(name) between 2 and 80), section text check (char_length(section) <= 40),
  descr text check (char_length(descr) <= 300), price numeric(10,2) check (price >= 0), unit text not null default 'حبة' check (char_length(unit) between 1 and 20), min_qty int not null default 1 check (min_qty between 1 and 100000), image_url text, is_active boolean not null default true,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create index if not exists supply_items_partner on public.supply_items (partner_id);
create table if not exists public.quotes (id bigint generated always as identity (start with 101) primary key, partner_id bigint not null references public.partners(id), store_id bigint references public.stores(id) on delete set null, store_name text, emirate text, area text,
  lines jsonb not null, note text, status text not null default 'asked' check (status in ('asked', 'offered', 'accepted', 'sent', 'done', 'rejected', 'declined', 'cancelled', 'expired')), delivery_fee numeric(10,2) not null default 0, total numeric(12,2), days int, valid_until date,
  reply text, reason text, entry_id bigint, asked_at timestamptz not null default now(), offered_at timestamptz, accepted_at timestamptz, sent_at timestamptz, closed_at timestamptz, reminded_at timestamptz);
create index if not exists quotes_partner on public.quotes (partner_id, status); create index if not exists quotes_store on public.quotes (store_id, id desc);

-- ---------- 5) الشريك الداعم: برامج، والإدارة توافق قبل ما تطلع للمتاجر ----------
create table if not exists public.programs (id bigint generated always as identity primary key, partner_id bigint not null references public.partners(id) on delete cascade, kind text not null check (kind in ('grant', 'training', 'discount', 'event', 'service')), title text not null check (char_length(title) between 3 and 100),
  about text not null check (char_length(about) between 10 and 1500), who text check (char_length(who) <= 300), image_url text, link text check (link ~ '^https://' and char_length(link) <= 300), code text check (char_length(code) <= 40), deadline date, seats int check (seats between 1 and 100000), emirates text[] not null default '{}',
  status text not null default 'review' check (status in ('review', 'live', 'rejected', 'closed')), admin_note text, created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists public.program_joins (id bigint generated always as identity primary key, program_id bigint not null references public.programs(id) on delete cascade, store_id bigint not null references public.stores(id) on delete cascade, note text, status text not null default 'new' check (status in ('new', 'contacted', 'accepted', 'rejected')),
  reply text, at timestamptz not null default now(), replied_at timestamptz, unique (program_id, store_id));

-- تقييم المتجر للشريك، بعد ما يتعامل معه فعلاً
create table if not exists public.partner_rates (partner_id bigint not null references public.partners(id) on delete cascade, store_id bigint not null references public.stores(id) on delete cascade, stars int not null check (stars between 1 and 5), note text, at timestamptz not null default now(), primary key (partner_id, store_id));

do $$ declare t text; begin
  foreach t in array array['partner_drivers', 'acc_links', 'acc_notes', 'acc_reviews', 'supply_items', 'quotes', 'programs', 'program_joins', 'partner_rates'] loop
    execute format('alter table public.%I enable row level security', t); execute format('revoke all on public.%I from public, anon, authenticated', t);
  end loop;
end $$;

-- صورة الشريك: كل شريك في مجلده بس
drop policy if exists media_partner on storage.objects;
create policy media_partner on storage.objects for insert to authenticated with check (bucket_id = 'media' and (storage.foldername(name))[1] = 'pt' || public.my_partner('any')::text);
create or replace function public.pt_img(p_url text, p_id bigint) returns text language sql immutable set search_path = public, pg_temp as $$
  select case when p_url ~ ('^https?://[^ ]+/storage/v1/object/public/media/pt' || p_id || '/[^ ]+$') and char_length(p_url) < 400 then p_url end $$;

-- ---------- 6) لوحة الشريك: الرئيسية والبيانات ----------
create or replace function public.partner_home() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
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
    'todo', (select count(*) from public.acc_links l where l.partner_id = p.id and l.status = 'active' and not exists (select 1 from public.acc_reviews r where r.store_id = l.store_id and r.month = (date_trunc('month', now() at time zone 'Asia/Dubai') - interval '1 month')::date)))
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
  from public.partners p, lateral (select date_trunc('month', now() at time zone 'Asia/Dubai') at time zone 'Asia/Dubai' a) m where p.id = public.my_partner('any') $$;

create or replace function public.partner_save(p jsonb) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('any'); own boolean; kd text; r jsonb := '{}'; k text; v text; ems text[];
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if; own := public.partner_owner() is not distinct from pid; select kind into kd from public.partners where id = pid;
  ems := coalesce(array(select e from jsonb_array_elements_text(case when jsonb_typeof(p->'emirates') = 'array' then p->'emirates' else '[]' end) e where e in ('أبوظبي', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة')), '{}');
  if p ? 'rates' then
    if kd not in ('delivery', 'courier') or public.my_partner('rates') is distinct from pid then raise exception 'not_allowed' using errcode = '42501'; end if;
    for k, v in select * from jsonb_each_text(p->'rates') loop
      if k not in ('أبوظبي', 'العين', 'الغربية', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة') then raise exception 'bad_input'; end if;
      if v !~ '^[0-9]{1,4}([.][0-9]+)?$' or v::numeric > 2000 then raise exception 'bad_amount'; end if;
      r := r || jsonb_build_object(k, round(v::numeric, 2));
    end loop;
    if coalesce((p->>'takes')::boolean, false) and r = '{}'::jsonb then raise exception 'rates_required'; end if;
    if coalesce((p->>'return_fee')::numeric, 0) not between 0 and 2000 then raise exception 'bad_amount'; end if;
    update public.partners set rates = r, takes = coalesce((p->>'takes')::boolean, false), return_fee = coalesce((p->>'return_fee')::numeric, 0), ship_note = left(nullif(trim(coalesce(p->>'ship_note', '')), ''), 200), emirates = ems, updated_at = now() where id = pid;
  end if;
  if p ? 'about' then
    if not own then raise exception 'not_allowed' using errcode = '42501'; end if;
    if coalesce(p->>'whatsapp', '') <> '' and p->>'whatsapp' !~ '^[0-9]{9,15}$' then raise exception 'bad_whatsapp'; end if;
    if kd not in ('delivery', 'courier') and coalesce((p->>'takes')::boolean, false) and coalesce(p->>'whatsapp', '') = '' then raise exception 'wa_required'; end if;
    if coalesce((p->>'price_from')::numeric, 0) not between 0 and 100000 then raise exception 'bad_amount'; end if;
    update public.partners set about = left(nullif(trim(p->>'about'), ''), 600), services = left(nullif(trim(coalesce(p->>'services', '')), ''), 300), phone = left(nullif(trim(coalesce(p->>'phone', '')), ''), 20),
      whatsapp = nullif(p->>'whatsapp', ''), website = left(nullif(trim(coalesce(p->>'website', '')), ''), 120), instagram = left(nullif(trim(coalesce(p->>'instagram', '')), ''), 60),
      logo_url = coalesce(public.pt_img(p->>'logo_url', pid), logo_url),
      price_from = case when kd in ('accountant', 'supplier') then nullif((p->>'price_from')::numeric, 0) end,
      takes = case when kd in ('delivery', 'courier') then takes else coalesce((p->>'takes')::boolean, false) end, emirates = case when kd in ('delivery', 'courier') then emirates else ems end, updated_at = now() where id = pid;
  end if;
end $$;

-- السايقين وأداءهم
create or replace function public.driver_list() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', d.id, 'name', d.name, 'phone', d.phone, 'on', d.is_active, 'live', s.live, 'done', s.done, 'back', s.back, 'cash', s.cash) order by d.is_active desc, d.name), '[]')
  from public.partner_drivers d, lateral (select count(*) filter (where status in ('accepted', 'picked', 'failed')) live, count(*) filter (where status = 'delivered' and closed_at > now() - interval '30 days') done, count(*) filter (where status = 'returned' and closed_at > now() - interval '30 days') back,
    coalesce(sum(collected) filter (where status = 'delivered' and closed_at > now() - interval '30 days'), 0) cash from public.shipments h where h.partner_id = d.partner_id and h.driver_phone = d.phone) s
  where d.partner_id = coalesce(public.my_partner('ship'), public.my_partner('money')) $$;
create or replace function public.driver_save(p_id bigint, p_name text, p_phone text, p_on boolean default true) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('ship'); v bigint;
begin
  if pid is null or not exists (select 1 from public.partners where id = pid and kind in ('delivery', 'courier')) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if char_length(trim(coalesce(p_name, ''))) < 2 or coalesce(p_phone, '') !~ '^[0-9]{9,15}$' then raise exception 'driver_required'; end if;
  if exists (select 1 from public.partner_drivers where partner_id = pid and phone = p_phone and id is distinct from p_id) then raise exception 'driver_exists'; end if;
  if p_id is null then
    if (select count(*) from public.partner_drivers where partner_id = pid) >= 200 then raise exception 'too_many'; end if;
    insert into public.partner_drivers (partner_id, name, phone) values (pid, left(trim(p_name), 60), p_phone) returning id into v;
  else update public.partner_drivers set name = left(trim(p_name), 60), phone = p_phone, is_active = coalesce(p_on, true) where id = p_id and partner_id = pid returning id into v; if v is null then raise exception 'not_found'; end if; end if;
  return v;
end $$;

-- ---------- 7) المحاسب ----------
-- الربط شغال؟ (الشريك ظاهر، والمتجر ما أوقفه)
create or replace function public.acc_ok(p_store bigint) returns bigint language sql stable security definer set search_path = public, pg_temp as $$
  select l.partner_id from public.acc_links l join public.partners p on p.id = l.partner_id and p.is_active and p.kind = 'accountant' where l.store_id = p_store and l.status = 'active' and l.partner_id = public.my_partner('books') $$;
create or replace function public.acc_sum(p_store bigint, p_month date) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  with i as (select * from public.invoices where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= p_month and (issued_at at time zone 'Asia/Dubai')::date < p_month + interval '1 month' and status <> 'void'),
    c as (select * from public.credit_notes where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= p_month and (issued_at at time zone 'Asia/Dubai')::date < p_month + interval '1 month'),
    e as (select * from public.fin_entries where store_id = p_store and entry_date >= p_month and entry_date < p_month + interval '1 month' and status = 'ok')
  select jsonb_build_object('sales', (select coalesce(sum(total), 0) from i), 'inv_n', (select count(*) from i), 'vat', (select coalesce(sum(vat_amount), 0) from i), 'credit', (select coalesce(sum(amount), 0) from c), 'credit_vat', (select coalesce(sum(vat_amount), 0) from c),
    'in', (select coalesce(sum(amount), 0) from e where kind = 'receipt'), 'out', (select coalesce(sum(amount), 0) from e where kind = 'payment'),
    'cats', (select coalesce(jsonb_object_agg(category, s), '{}') from (select coalesce(category, 'أخرى') category, sum(amount) s from e where kind = 'payment' group by 1) q),
    'methods', (select coalesce(jsonb_object_agg(method, s), '{}') from (select coalesce(method, 'أخرى') method, sum(case when kind = 'receipt' then amount else -amount end) s from e group by 1) q),
    'errors', (select count(*) from i where status = 'error') + (select count(*) from public.fin_entries where store_id = p_store and entry_date >= p_month and entry_date < p_month + interval '1 month' and status = 'error')) $$;
create or replace function public.acc_stores() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('link', l.id, 'status', l.status, 'id', s.id, 'name', s.name, 'logo', s.logo_url, 'emirate', s.emirate, 'category', s.category, 'slug', s.slug, 'note', l.note, 'fee', l.fee, 'reason', l.reason, 'asked_at', l.asked_at, 'since', l.started_at, 'ended_at', l.ended_at,
      'whatsapp', case when l.status in ('asked', 'active') then coalesce(s.whatsapp, s.phone) end, 'vat', case when l.status = 'active' then s.vat_status end)
    || case when l.status = 'active' then jsonb_build_object('sum', public.acc_sum(s.id, m.a), 'last', public.acc_sum(s.id, (m.a - interval '1 month')::date), 'open', (select count(*) from public.acc_notes n where n.store_id = s.id and n.partner_id = l.partner_id and n.status = 'open'),
      'answered', (select count(*) from public.acc_notes n where n.store_id = s.id and n.partner_id = l.partner_id and n.status = 'answered'), 'reviewed', exists (select 1 from public.acc_reviews r where r.store_id = s.id and r.month = (m.a - interval '1 month')::date)) else '{}'::jsonb end
    order by case l.status when 'asked' then 0 when 'active' then 1 else 2 end, s.name), '[]')
  from (select * from public.acc_links where partner_id = public.my_partner('books') and (status in ('asked', 'active') or ended_at > now() - interval '60 days') order by id desc limit 300) l
    join public.stores s on s.id = l.store_id, lateral (select date_trunc('month', now() at time zone 'Asia/Dubai')::date a) m where exists (select 1 from public.partners where id = l.partner_id and is_active) $$;
create or replace function public.acc_answer(p_id bigint, p_ok boolean, p_text text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.acc_links; n text;
begin
  select * into l from public.acc_links where id = p_id for update; if not found or l.partner_id is distinct from public.my_partner('books') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if l.status <> 'asked' then raise exception 'bad_transition'; end if; select name into n from public.partners where id = l.partner_id;
  if p_ok then update public.acc_links set status = 'active', started_at = now() where id = l.id; perform public.notify('store', l.store_id::text, n || ' صار محاسب متجرك', 'يشوف فواتيرك وسنداتك، وما يقدر يعدلها', '/dashboard/finance', 'acc-' || l.id);
  else
    if char_length(trim(coalesce(p_text, ''))) < 3 then raise exception 'reason_required'; end if;
    update public.acc_links set status = 'declined', ended_at = now(), reason = left(trim(p_text), 200) where id = l.id; perform public.notify('store', l.store_id::text, n || ' اعتذر عن محاسبة متجرك', left(trim(p_text), 120), '/dashboard/finance', 'acc-' || l.id);
  end if;
end $$;
create or replace function public.acc_leave(p_id bigint, p_text text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.acc_links;
begin
  select * into l from public.acc_links where id = p_id for update; if not found or public.partner_owner() is distinct from l.partner_id then raise exception 'not_allowed' using errcode = '42501'; end if;
  if l.status <> 'active' then raise exception 'bad_transition'; end if; if char_length(trim(coalesce(p_text, ''))) < 3 then raise exception 'reason_required'; end if;
  update public.acc_links set status = 'ended', ended_at = now(), reason = left(trim(p_text), 200) where id = l.id;
  perform public.notify('store', l.store_id::text, 'محاسبك أنهى العمل مع متجرك', left(trim(p_text), 120), '/dashboard/finance', 'acc-' || l.id);
end $$;
create or replace function public.acc_month(p_store bigint, p_month date) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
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
        'paid', (select coalesce(sum(e.amount), 0) from public.fin_entries e where e.store_id = p_store and e.kind = 'receipt' and e.status = 'ok' and (e.invoice_id = i.id or (e.invoice_id is null and e.order_id = i.order_id)))) order by i.issued_at desc, i.id desc), '[]')
      from (select * from public.invoices where store_id = p_store and (issued_at at time zone 'Asia/Dubai')::date >= m and (issued_at at time zone 'Asia/Dubai')::date < m + interval '1 month' order by id desc limit 3000) i),
    'credits', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'number', c.number, 'at', c.issued_at, 'invoice', c.invoice_number, 'amount', c.amount, 'vat', c.vat_amount, 'reason', c.reason) order by c.id desc), '[]') from public.credit_notes c where c.store_id = p_store and (c.issued_at at time zone 'Asia/Dubai')::date >= m and (c.issued_at at time zone 'Asia/Dubai')::date < m + interval '1 month'),
    'entries', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'number', e.number, 'date', e.entry_date, 'amount', e.amount, 'party', e.party, 'category', e.category, 'method', e.method, 'note', e.note, 'status', e.status, 'error', e.error_reason, 'auto', e.auto) order by e.entry_date desc, e.id desc), '[]')
      from (select * from public.fin_entries where store_id = p_store and entry_date >= m and entry_date < m + interval '1 month' order by id desc limit 5000) e),
    'notes', (select coalesce(jsonb_agg(to_jsonb(n) - 'partner_id' - 'store_id' order by n.id desc), '[]') from public.acc_notes n where n.store_id = p_store and n.partner_id = pid and (n.month = m or n.status <> 'closed')),
    'review', (select jsonb_build_object('at', r.at, 'note', r.note, 'changed', r.summary is distinct from s, 'mine', r.partner_id = pid) from public.acc_reviews r where r.store_id = p_store and r.month = m),
    'closed', m < date_trunc('month', now() at time zone 'Asia/Dubai')::date);
end $$;
create or replace function public.acc_note_add(p_store bigint, p_month date, p_ref text, p_ref_id bigint, p_body text) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.acc_ok(p_store); lb text; v bigint;
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if char_length(trim(coalesce(p_body, ''))) < 3 then raise exception 'reason_required'; end if;
  if p_ref = 'inv' then select 'الفاتورة ' || number into lb from public.invoices where id = p_ref_id and store_id = p_store;
  elsif p_ref = 'crn' then select 'إشعار دائن ' || number into lb from public.credit_notes where id = p_ref_id and store_id = p_store;
  elsif p_ref = 'ent' then select case kind when 'receipt' then 'سند قبض ' else 'سند صرف ' end || number into lb from public.fin_entries where id = p_ref_id and store_id = p_store; end if;
  if p_ref is not null and lb is null then raise exception 'not_found'; end if;
  if (select count(*) from public.acc_notes where store_id = p_store and status = 'open') >= 200 then raise exception 'too_many'; end if;
  insert into public.acc_notes (partner_id, store_id, month, ref, ref_id, label, body) values (pid, p_store, date_trunc('month', p_month)::date, p_ref, p_ref_id, lb, left(trim(p_body), 500)) returning id into v;
  perform public.notify('store', p_store::text, 'ملاحظة من محاسبك' || coalesce(' على ' || lb, ''), left(trim(p_body), 120), '/dashboard/finance', 'accn-' || p_store);
  return v;
end $$;
create or replace function public.acc_note_close(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare n public.acc_notes;
begin
  select * into n from public.acc_notes where id = p_id for update; if not found or public.acc_ok(n.store_id) is distinct from n.partner_id then raise exception 'not_allowed' using errcode = '42501'; end if;
  update public.acc_notes set status = 'closed', closed_at = now() where id = p_id;
end $$;
create or replace function public.acc_review(p_store bigint, p_month date, p_note text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.acc_ok(p_store); m date := date_trunc('month', p_month)::date;
begin
  if pid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if m >= date_trunc('month', now() at time zone 'Asia/Dubai')::date then raise exception 'month_open'; end if;
  insert into public.acc_reviews (store_id, month, partner_id, summary, note) values (p_store, m, pid, public.acc_sum(p_store, m), left(nullif(trim(coalesce(p_note, '')), ''), 300))
    on conflict (store_id, month) do update set partner_id = excluded.partner_id, summary = excluded.summary, note = excluded.note, at = now();
  perform public.notify('store', p_store::text, 'محاسبك راجع شهر ' || to_char(m, 'MM/YYYY') || ' ✓', left(nullif(trim(coalesce(p_note, '')), ''), 120), '/dashboard/finance', 'accr-' || p_store);
end $$;
-- جهة المتجر: صاحب المتجر بس يربط ويوقف
create or replace function public.acc_request(p_partner bigint, p_note text default null) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint; v bigint; fe numeric;
begin
  select id into sid from public.stores where owner_id = auth.uid() and status <> 'deleted' limit 1; if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  select price_from into fe from public.partners p where id = p_partner and kind = 'accountant' and is_active and takes and exists (select 1 from public.partner_accounts a where a.partner_id = p.id);
  if not found then raise exception 'partner_off'; end if;
  if exists (select 1 from public.partner_accounts where partner_id = p_partner and user_id = auth.uid()) then raise exception 'own_partner'; end if;
  if exists (select 1 from public.acc_links where store_id = sid and status in ('asked', 'active')) then raise exception 'acc_exists'; end if;
  if (select count(*) from public.acc_links where store_id = sid and asked_at > now() - interval '1 day') >= 5 then raise exception 'too_many'; end if;
  insert into public.acc_links (partner_id, store_id, note, fee) values (p_partner, sid, left(nullif(trim(coalesce(p_note, '')), ''), 300), fe) returning id into v;
  perform public.notify('partner', p_partner::text, 'متجر يبيك محاسب له', (select name from public.stores where id = sid), '/partner#books', 'acc-' || v);
  return v;
end $$;
create or replace function public.acc_stop(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare l public.acc_links;
begin
  select * into l from public.acc_links where id = p_id for update; if not found or not exists (select 1 from public.stores where id = l.store_id and owner_id = auth.uid()) then raise exception 'not_allowed' using errcode = '42501'; end if;
  if l.status not in ('asked', 'active') then raise exception 'bad_transition'; end if;
  update public.acc_links set status = case l.status when 'asked' then 'cancelled' else 'ended' end, ended_at = now(), reason = 'المتجر أوقف الربط' where id = l.id;
  perform public.notify('partner', l.partner_id::text, case l.status when 'asked' then 'المتجر ألغى طلبه' else 'المتجر أوقف الربط معك' end, (select name from public.stores where id = l.store_id), '/partner#books', 'acc-' || l.id);
end $$;
create or replace function public.store_acc(p_store bigint) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.can(p_store, 'finance') then jsonb_build_object(
    'link', (select jsonb_build_object('id', l.id, 'status', l.status, 'partner', p.id, 'name', p.name, 'logo', p.logo_url, 'whatsapp', p.whatsapp, 'fee', l.fee, 'asked_at', l.asked_at, 'since', l.started_at, 'seen_at', l.seen_at) from public.acc_links l join public.partners p on p.id = l.partner_id where l.store_id = p_store and l.status in ('asked', 'active')),
    'last', (select jsonb_build_object('name', p.name, 'status', l.status, 'reason', l.reason, 'at', l.ended_at) from public.acc_links l join public.partners p on p.id = l.partner_id where l.store_id = p_store and l.status in ('declined', 'ended') and l.ended_at > now() - interval '7 days' order by l.id desc limit 1),
    'notes', (select coalesce(jsonb_agg(to_jsonb(n) - 'partner_id' - 'store_id' order by n.id desc), '[]') from (select x.* from public.acc_notes x join public.acc_links l on l.store_id = x.store_id and l.partner_id = x.partner_id and l.status = 'active' where x.store_id = p_store and (x.status <> 'closed' or x.closed_at > now() - interval '30 days') order by x.id desc limit 100) n),
    'reviews', (select coalesce(jsonb_agg(jsonb_build_object('month', r.month, 'at', r.at, 'note', r.note, 'by', p.name) order by r.month desc), '[]') from (select * from public.acc_reviews where store_id = p_store order by month desc limit 12) r join public.partners p on p.id = r.partner_id),
    'any', exists (select 1 from public.partners where kind = 'accountant' and is_active and takes)) end $$;
create or replace function public.acc_note_reply(p_id bigint, p_text text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare n public.acc_notes;
begin
  select * into n from public.acc_notes where id = p_id for update; if not found or not public.can(n.store_id, 'finance') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if n.status = 'closed' then raise exception 'bad_transition'; end if; if char_length(trim(coalesce(p_text, ''))) < 2 then raise exception 'reason_required'; end if;
  update public.acc_notes set status = 'answered', reply = left(trim(p_text), 500), replied_at = now() where id = p_id;
  perform public.notify('partner', n.partner_id::text, 'المتجر رد على ملاحظتك', (select name from public.stores where id = n.store_id) || coalesce(' · ' || n.label, ''), '/partner#books', 'accn-' || n.id);
end $$;

-- ---------- 8) المورد ----------
create or replace function public.item_list(p_partner bigint default null) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(i) - 'partner_id' order by i.is_active desc, i.section nulls last, i.id), '[]') from public.supply_items i
  where case when p_partner is null then i.partner_id = public.my_partner('any') else i.partner_id = p_partner and i.is_active and (public.staff_store('any') is not null or public.admin_can('content')) and exists (select 1 from public.partners where id = p_partner and is_active) end $$;
create or replace function public.item_save(p jsonb) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('items'); v bigint; q int := coalesce((p->>'min_qty')::int, 1); pr numeric := (nullif(p->>'price', ''))::numeric;
begin
  if pid is null or not exists (select 1 from public.partners where id = pid and kind = 'supplier') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if char_length(trim(coalesce(p->>'name', ''))) < 2 then raise exception 'name_required'; end if;
  if pr < 0 or pr > 1000000 then raise exception 'bad_amount'; end if; if q not between 1 and 100000 then raise exception 'bad_input'; end if;
  if nullif(p->>'id', '') is null then
    if (select count(*) from public.supply_items where partner_id = pid) >= 300 then raise exception 'too_many'; end if;
    insert into public.supply_items (partner_id, name, section, descr, price, unit, min_qty, image_url, is_active) values (pid, left(trim(p->>'name'), 80), left(nullif(trim(coalesce(p->>'section', '')), ''), 40), left(nullif(trim(coalesce(p->>'descr', '')), ''), 300), round(pr, 2),
      left(coalesce(nullif(trim(p->>'unit'), ''), 'حبة'), 20), q, public.pt_img(p->>'image_url', pid), coalesce((p->>'is_active')::boolean, true)) returning id into v;
  else
    update public.supply_items set name = left(trim(p->>'name'), 80), section = left(nullif(trim(coalesce(p->>'section', '')), ''), 40), descr = left(nullif(trim(coalesce(p->>'descr', '')), ''), 300), price = round(pr, 2), unit = left(coalesce(nullif(trim(p->>'unit'), ''), 'حبة'), 20), min_qty = q,
      image_url = public.pt_img(p->>'image_url', pid), is_active = coalesce((p->>'is_active')::boolean, true), updated_at = now() where id = (p->>'id')::bigint and partner_id = pid returning id into v;
    if v is null then raise exception 'not_found'; end if;
  end if;
  return v;
end $$;
create or replace function public.item_delete(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin delete from public.supply_items where id = p_id and partner_id = public.my_partner('items'); if not found then raise exception 'not_allowed' using errcode = '42501'; end if; end $$;

create or replace function public.quote_ask(p_partner bigint, p_lines jsonb, p_note text default null) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.staff_store('products'); s public.stores; x jsonb; ls jsonb := '[]'; it public.supply_items; q numeric; v bigint;
begin
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if not exists (select 1 from public.partners p where id = p_partner and kind = 'supplier' and is_active and takes and exists (select 1 from public.partner_accounts a where a.partner_id = p.id)) then raise exception 'partner_off'; end if;
  if exists (select 1 from public.partner_accounts where partner_id = p_partner and user_id = auth.uid()) then raise exception 'own_partner'; end if;
  if jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) not between 1 and 30 then raise exception 'lines_required'; end if;
  if (select count(*) from public.quotes where store_id = sid and partner_id = p_partner and status = 'asked') >= 3 or (select count(*) from public.quotes where store_id = sid and asked_at > now() - interval '1 day') >= 20 then raise exception 'too_many'; end if;
  for x in select * from jsonb_array_elements(p_lines) loop
    q := (x->>'qty')::numeric; if q is null or q <= 0 or q > 100000 then raise exception 'bad_qty'; end if; it := null;
    if nullif(x->>'item', '') is not null then select * into it from public.supply_items where id = (x->>'item')::bigint and partner_id = p_partner and is_active; if it.id is null then raise exception 'item_gone'; end if; end if;
    if it.id is null and char_length(trim(coalesce(x->>'name', ''))) < 2 then raise exception 'lines_required'; end if;
    ls := ls || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item', it.id, 'name', left(coalesce(it.name, trim(x->>'name')), 80), 'unit', left(coalesce(it.unit, nullif(trim(coalesce(x->>'unit', '')), ''), 'حبة'), 20), 'qty', q, 'list', it.price)));
  end loop;
  select * into s from public.stores where id = sid;
  insert into public.quotes (partner_id, store_id, store_name, emirate, area, lines, note) values (p_partner, sid, s.name, s.emirate, s.area, ls, left(nullif(trim(coalesce(p_note, '')), ''), 500)) returning id into v;
  perform public.notify('partner', p_partner::text, 'طلب عرض سعر من ' || s.name, jsonb_array_length(ls) || ' أصناف' || coalesce(' · ' || s.emirate, ''), '/partner#quotes', 'quote-' || v);
  return v;
end $$;
create or replace function public.quote_offer(p_id bigint, p_prices jsonb, p_fee numeric, p_days int, p_valid date, p_text text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare q public.quotes; ls jsonb := '[]'; x jsonb; i int := 0; pr numeric; t numeric := 0; hit boolean := false; td date := (now() at time zone 'Asia/Dubai')::date;
begin
  select * into q from public.quotes where id = p_id for update; if not found or q.partner_id is distinct from public.my_partner('quotes') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if q.status not in ('asked', 'offered') then raise exception 'bad_transition'; end if;
  if coalesce(p_fee, 0) not between 0 and 100000 then raise exception 'bad_amount'; end if; if p_days is null or p_days not between 0 and 365 then raise exception 'days_required'; end if;
  if p_valid is null or p_valid < td or p_valid > td + 90 then raise exception 'bad_date'; end if;
  for x in select * from jsonb_array_elements(q.lines) loop   -- السعر الفاضي = ما عندنا هذا الصنف
    pr := nullif(p_prices->>i, '')::numeric; if pr < 0 or pr > 1000000 then raise exception 'bad_amount'; end if;
    ls := ls || jsonb_build_array((x - 'price') || case when pr is null then '{}'::jsonb else jsonb_build_object('price', round(pr, 2)) end);
    if pr is not null then hit := true; t := t + round(pr * (x->>'qty')::numeric, 2); end if; i := i + 1;
  end loop;
  if not hit then raise exception 'price_required'; end if;
  update public.quotes set status = 'offered', lines = ls, delivery_fee = round(coalesce(p_fee, 0), 2), total = t + round(coalesce(p_fee, 0), 2), days = p_days, valid_until = p_valid, reply = left(nullif(trim(coalesce(p_text, '')), ''), 500), offered_at = now() where id = q.id;
  perform public.notify('store', q.store_id::text, 'وصلك عرض سعر من ' || (select name from public.partners where id = q.partner_id), 'الإجمالي ' || (t + round(coalesce(p_fee, 0), 2)) || ' درهم', '/dashboard/partners?t=quotes', 'quote-' || q.id);
end $$;
create or replace function public.quote_act(p_id bigint, p_action text, p jsonb default '{}') returns void language plpgsql security definer set search_path = public, pg_temp as $$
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
  elsif st and p_action = 'cancel' and q.status in ('asked', 'offered', 'accepted') then
    if q.status = 'accepted' and txt is null then raise exception 'reason_required'; end if;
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
  elsif pt and p_action = 'cancel' and q.status = 'accepted' then
    if txt is null then raise exception 'reason_required'; end if;
    update public.quotes set status = 'cancelled', reason = 'المورد: ' || txt, closed_at = now() where id = q.id; perform public.notify('store', q.store_id::text, pn || ' ألغى طلب التوريد', txt, '/dashboard/partners?t=quotes', 'quote-' || q.id);
  else raise exception 'bad_transition'; end if;
end $$;
create or replace function public.partner_quotes(p_tab text) returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(q) - 'partner_id' - 'entry_id' || jsonb_build_object('slug', s.slug, 'logo', s.logo_url, 'whatsapp', coalesce(s.whatsapp, s.phone), 'lat', case when q.status in ('accepted', 'sent') then l.lat end, 'lng', case when q.status in ('accepted', 'sent') then l.lng end) order by coalesce(q.closed_at, q.asked_at) desc), '[]')
  from (select * from public.quotes where partner_id = public.my_partner('quotes') and case p_tab when 'new' then status = 'asked' when 'wait' then status = 'offered' when 'live' then status in ('accepted', 'sent') else status in ('done', 'rejected', 'declined', 'cancelled', 'expired') end order by id desc limit 200) q
    left join public.stores s on s.id = q.store_id left join public.store_locations l on l.store_id = q.store_id $$;

-- ---------- 9) الشريك الداعم ----------
create or replace function public.program_list() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(to_jsonb(g) - 'partner_id' || (select jsonb_build_object('joins', count(*), 'fresh', count(*) filter (where status = 'new'), 'ok', count(*) filter (where status = 'accepted')) from public.program_joins j where j.program_id = g.id) order by g.id desc), '[]') from public.programs g where g.partner_id = public.my_partner('any') $$;
create or replace function public.program_save(p jsonb) returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare pid bigint := public.my_partner('programs'); g public.programs; n public.programs; v bigint; td date := (now() at time zone 'Asia/Dubai')::date;
begin
  if pid is null or not exists (select 1 from public.partners where id = pid and kind = 'sponsor') then raise exception 'not_allowed' using errcode = '42501'; end if;
  n.kind := p->>'kind'; n.title := left(trim(coalesce(p->>'title', '')), 100); n.about := left(trim(coalesce(p->>'about', '')), 1500); n.who := left(nullif(trim(coalesce(p->>'who', '')), ''), 300); n.link := nullif(trim(coalesce(p->>'link', '')), ''); n.code := left(nullif(trim(coalesce(p->>'code', '')), ''), 40);
  n.deadline := nullif(p->>'deadline', '')::date; n.seats := nullif(p->>'seats', '')::int; n.image_url := public.pt_img(p->>'image_url', pid);
  n.emirates := coalesce(array(select e from jsonb_array_elements_text(case when jsonb_typeof(p->'emirates') = 'array' then p->'emirates' else '[]' end) e where e in ('أبوظبي', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة')), '{}');
  if n.kind is null or n.kind not in ('grant', 'training', 'discount', 'event', 'service') then raise exception 'bad_input'; end if;
  if char_length(n.title) < 3 then raise exception 'title_required'; end if; if char_length(n.about) < 10 then raise exception 'about_required'; end if;
  if n.link is not null and n.link !~ '^https://' then raise exception 'bad_link'; end if; if n.kind = 'discount' and n.code is null then raise exception 'code_required'; end if;
  if nullif(p->>'id', '') is null then
    if n.deadline < td then raise exception 'bad_date'; end if;
    if (select count(*) from public.programs where partner_id = pid and status <> 'closed') >= 30 then raise exception 'too_many'; end if;
    insert into public.programs (partner_id, kind, title, about, who, image_url, link, code, deadline, seats, emirates) values (pid, n.kind, n.title, n.about, n.who, n.image_url, n.link, n.code, n.deadline, n.seats, n.emirates) returning id into v;
  else
    select * into g from public.programs where id = (p->>'id')::bigint and partner_id = pid for update; if not found then raise exception 'not_found'; end if;
    -- تغيير الكلام أو الرابط يرجع للمراجعة. الموعد والمقاعد والإمارات لا
    update public.programs set kind = n.kind, title = n.title, about = n.about, who = n.who, image_url = n.image_url, link = n.link, code = n.code, deadline = n.deadline, seats = n.seats, emirates = n.emirates, updated_at = now(),
      status = case when g.status in ('live', 'closed') and (g.kind, g.title, g.about, coalesce(g.who, ''), coalesce(g.link, ''), coalesce(g.image_url, ''), coalesce(g.code, '')) = (n.kind, n.title, n.about, coalesce(n.who, ''), coalesce(n.link, ''), coalesce(n.image_url, ''), coalesce(n.code, '')) then g.status else 'review' end where id = g.id returning id into v;
  end if;
  if (select status from public.programs where id = v) = 'review' then perform public.notify('admins', null, 'برنامج ينتظر موافقتك: ' || n.title, (select name from public.partners where id = pid), '/admin/partners', 'prog-' || v); end if;
  return v;
end $$;
-- إغلاق وفتح: اللي انوافق عليه من قبل يرجع بدون مراجعة
create or replace function public.program_toggle(p_id bigint) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare s text;
begin
  update public.programs set status = case status when 'live' then 'closed' else 'live' end, updated_at = now() where id = p_id and partner_id = public.my_partner('programs') and status in ('live', 'closed') returning status into s;
  if s is null then raise exception 'not_allowed' using errcode = '42501'; end if; return s;
end $$;
create or replace function public.admin_programs() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.admin_can('content') then coalesce(jsonb_agg(to_jsonb(g) || jsonb_build_object('partner', p.name, 'joins', (select count(*) from public.program_joins j where j.program_id = g.id)) order by g.status <> 'review', g.id desc), '[]') end from public.programs g join public.partners p on p.id = g.partner_id $$;
create or replace function public.admin_program(p_id bigint, p_ok boolean, p_note text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare g public.programs;
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into g from public.programs where id = p_id for update; if not found then raise exception 'not_found'; end if;
  if not p_ok and char_length(trim(coalesce(p_note, ''))) < 3 then raise exception 'reason_required'; end if;
  update public.programs set status = case when p_ok then 'live' else 'rejected' end, admin_note = case when p_ok then null else left(trim(p_note), 200) end, updated_at = now() where id = p_id;
  perform public.notify('partner', g.partner_id::text, case when p_ok then 'برنامجكم طلع للمتاجر ✓' else 'برنامجكم يحتاج تعديل' end, g.title || case when p_ok then '' else ': ' || left(trim(p_note), 100) end, '/partner#programs', 'prog-' || p_id);
end $$;
create or replace function public.programs_open() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select case when public.staff_store('any') is not null then coalesce(jsonb_agg(jsonb_build_object('id', g.id, 'kind', g.kind, 'title', g.title, 'about', g.about, 'who', g.who, 'image_url', g.image_url, 'link', g.link, 'deadline', g.deadline, 'emirates', g.emirates, 'has_code', g.code is not null, 'code', case when j.status = 'accepted' then g.code end,
      'left', case when g.seats is not null then greatest(0, g.seats - c.n) end, 'partner', p.name, 'logo', p.logo_url, 'pid', p.id, 'whatsapp', p.whatsapp, 'live', g.status = 'live', 'join', case when j.id is not null then jsonb_build_object('status', j.status, 'reply', j.reply, 'at', j.at) end) order by j.id is null, g.id desc), '[]') end
  from public.programs g join public.partners p on p.id = g.partner_id and p.is_active left join public.program_joins j on j.program_id = g.id and j.store_id = public.staff_store('any'), lateral (select count(*) n from public.program_joins x where x.program_id = g.id and x.status <> 'rejected') c
  where (g.status = 'live' and (g.deadline is null or g.deadline >= (now() at time zone 'Asia/Dubai')::date) and (cardinality(g.emirates) = 0 or (select emirate from public.stores where id = public.staff_store('any')) = any(g.emirates))) or j.id is not null $$;
create or replace function public.program_join(p_id bigint, p_note text default null) returns text language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.staff_store('store'); g public.programs; em text; s text;
begin
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  select x.* into g from public.programs x join public.partners p on p.id = x.partner_id and p.is_active where x.id = p_id and x.status = 'live' for update of x; if not found or g.deadline < (now() at time zone 'Asia/Dubai')::date then raise exception 'program_off'; end if;
  select emirate into em from public.stores where id = sid; if cardinality(g.emirates) > 0 and not coalesce(em = any(g.emirates), false) then raise exception 'program_off'; end if;
  if exists (select 1 from public.program_joins where program_id = g.id and store_id = sid) then raise exception 'joined'; end if;
  if g.seats is not null and (select count(*) from public.program_joins where program_id = g.id and status <> 'rejected') >= g.seats then raise exception 'program_full'; end if;
  s := case when g.kind = 'discount' then 'accepted' else 'new' end;
  insert into public.program_joins (program_id, store_id, note, status) values (g.id, sid, left(nullif(trim(coalesce(p_note, '')), ''), 500), s);
  perform public.notify('partner', g.partner_id::text, case when g.kind = 'discount' then 'متجر أخذ الخصم' else 'متجر سجل في برنامجكم' end, (select name from public.stores where id = sid) || ' · ' || g.title, '/partner#joins', 'join-' || g.id);
  return case when g.kind = 'discount' then g.code end;
end $$;
create or replace function public.program_leave(p_id bigint) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin delete from public.program_joins where program_id = p_id and store_id = public.staff_store('store') and status in ('new', 'contacted'); if not found then raise exception 'bad_transition'; end if; end $$;
create or replace function public.join_list() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', j.id, 'program', g.id, 'title', g.title, 'kind', g.kind, 'status', j.status, 'note', j.note, 'reply', j.reply, 'at', j.at, 'store', s.name, 'slug', s.slug, 'logo', s.logo_url, 'emirate', s.emirate, 'category', s.category, 'whatsapp', coalesce(s.whatsapp, s.phone), 'licensed', s.license_status = 'approved') order by j.status <> 'new', j.id desc), '[]')
  from public.program_joins j join public.programs g on g.id = j.program_id join public.stores s on s.id = j.store_id where g.partner_id = public.my_partner('joins') $$;
create or replace function public.join_act(p_id bigint, p_status text, p_reply text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare j public.program_joins; g public.programs; t text := left(nullif(trim(coalesce(p_reply, '')), ''), 300);
begin
  select * into j from public.program_joins where id = p_id for update; select * into g from public.programs where id = j.program_id;
  if g.id is null or g.partner_id is distinct from public.my_partner('joins') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if p_status not in ('contacted', 'accepted', 'rejected') then raise exception 'bad_input'; end if; if p_status = 'rejected' and t is null then raise exception 'reason_required'; end if;
  update public.program_joins set status = p_status, reply = coalesce(t, reply), replied_at = now() where id = j.id;
  perform public.notify('store', j.store_id::text, case p_status when 'accepted' then 'انقبلت في: ' when 'rejected' then 'ما انقبل طلبك في: ' else 'رد على تسجيلك في: ' end || g.title, t, '/dashboard/partners?t=programs', 'join-' || j.id);
end $$;
-- أسماء الداعمين للصفحات العامة
create or replace function public.sponsors_public() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('name', name, 'logo', logo_url, 'website', website, 'about', left(about, 160)) order by is_featured desc, id), '[]') from (select * from public.partners where kind = 'sponsor' and is_active order by is_featured desc, id limit 24) p $$;

-- ---------- 10) جهة المتجر: كل تعاملاته مع الشركاء ----------
create or replace function public.store_partners() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select case when s.id is null then null else jsonb_build_object(
    'quotes', case when public.can(s.id, 'products') or public.can(s.id, 'finance') then (select coalesce(jsonb_agg(to_jsonb(q) - 'store_id' || jsonb_build_object('partner', p.name, 'logo', p.logo_url, 'whatsapp', p.whatsapp) order by q.id desc), '[]') from (select * from public.quotes where store_id = s.id order by id desc limit 100) q join public.partners p on p.id = q.partner_id) else '[]' end,
    'worked', (select coalesce(jsonb_agg(distinct x), '[]') from (select partner_id x from public.shipments where store_id = s.id and status in ('delivered', 'returned') union select partner_id from public.quotes where store_id = s.id and status = 'done' union select partner_id from public.acc_links where store_id = s.id and started_at is not null
      union select g.partner_id from public.program_joins j join public.programs g on g.id = j.program_id where j.store_id = s.id and j.status = 'accepted') w),
    'rates', (select coalesce(jsonb_object_agg(partner_id, jsonb_build_object('stars', stars, 'note', note)), '{}') from public.partner_rates where store_id = s.id),
    'acc', (select jsonb_build_object('partner', partner_id, 'status', status) from public.acc_links where store_id = s.id and status in ('asked', 'active')),
    'offers', (select count(*) from public.quotes where store_id = s.id and status = 'offered' and public.can(s.id, 'products')),
    'accnotes', (select count(*) from public.acc_notes n join public.acc_links l on l.store_id = n.store_id and l.partner_id = n.partner_id and l.status = 'active' where n.store_id = s.id and n.status = 'open' and public.can(s.id, 'finance')),
    'programs', (select count(*) from jsonb_array_elements(public.programs_open()) g where g->'join' = 'null'::jsonb)) end
  from (select public.staff_store('any') id) s $$;
create or replace function public.partner_rate(p_partner bigint, p_stars int, p_note text default null) returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare sid bigint := public.staff_store('store'); old int;
begin
  if sid is null then raise exception 'not_allowed' using errcode = '42501'; end if; if p_stars is null or p_stars not between 1 and 5 then raise exception 'bad_input'; end if;
  if not exists (select 1 from jsonb_array_elements_text(public.store_partners()->'worked') w where w::bigint = p_partner) then raise exception 'not_worked'; end if;
  if exists (select 1 from public.partner_accounts where partner_id = p_partner and user_id = auth.uid()) then raise exception 'own_partner'; end if;
  perform 1 from public.partners where id = p_partner for update;
  select stars into old from public.partner_rates where partner_id = p_partner and store_id = sid;
  insert into public.partner_rates (partner_id, store_id, stars, note) values (p_partner, sid, p_stars, left(nullif(trim(coalesce(p_note, '')), ''), 200)) on conflict (partner_id, store_id) do update set stars = excluded.stars, note = excluded.note, at = now();
  update public.partners set stars_sum = stars_sum + p_stars - coalesce(old, 0), stars_n = stars_n + case when old is null then 1 else 0 end where id = p_partner;
end $$;
create or replace function public.partner_reviews() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_agg(jsonb_build_object('store', s.name, 'stars', r.stars, 'note', r.note, 'at', r.at) order by r.at desc), '[]') from public.partner_rates r join public.stores s on s.id = r.store_id where r.partner_id = public.my_partner('any') $$;

-- تذكير المورد، وانتهاء العروض
create or replace function public.partner_tick() returns void language plpgsql security definer set search_path = public, pg_temp as $$
declare q record;
begin
  for q in select * from public.quotes where status = 'asked' and reminded_at is null and asked_at < now() - interval '24 hours' for update skip locked loop
    update public.quotes set reminded_at = now() where id = q.id; perform public.notify('partner', q.partner_id::text, 'تذكير: طلب عرض سعر ينتظر ردك', q.store_name, '/partner#quotes', 'quote-' || q.id);
  end loop;
  for q in select * from public.quotes where (status = 'offered' and valid_until < (now() at time zone 'Asia/Dubai')::date) or (status = 'asked' and asked_at < now() - interval '14 days') for update skip locked loop
    update public.quotes set status = 'expired', closed_at = now(), reason = case when q.status = 'asked' then 'ما رد المورد خلال 14 يوم' else 'انتهت مدة العرض' end where id = q.id;
  end loop;
end $$;

do $$ declare r record; begin
  for r in select p.oid::regprocedure g, proname from pg_proc p where pronamespace = 'public'::regnamespace and proname in ('pt_img','partner_home','partner_save','driver_list','driver_save','acc_ok','acc_sum','acc_stores','acc_answer','acc_leave','acc_month','acc_note_add','acc_note_close','acc_review','acc_request','acc_stop','store_acc','acc_note_reply',
    'item_list','item_save','item_delete','quote_ask','quote_offer','quote_act','partner_quotes','program_list','program_save','program_toggle','admin_programs','admin_program','programs_open','program_join','program_leave','join_list','join_act','sponsors_public','store_partners','partner_rate','partner_reviews','partner_tick') loop
    execute format('revoke execute on function %s from public, anon, authenticated', r.g);
    if r.proname = 'sponsors_public' then execute format('grant execute on function %s to anon, authenticated', r.g);
    elsif r.proname not in ('pt_img', 'acc_ok', 'acc_sum', 'partner_tick') then execute format('grant execute on function %s to authenticated', r.g); end if;
  end loop;
end $$;

-- ---------- 11) الموظفين والتنبيهات والجدولة ----------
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
    ok := case (select kind from public.partners where id = pid) when 'accountant' then array['books'] when 'supplier' then array['quotes','items'] when 'sponsor' then array['programs','joins'] else array['ship','rates','money'] end;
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
CREATE OR REPLACE FUNCTION public.submit_partner(p_kind text, p_org text, p_contact text, p_emirate text, p_phone text, p_email text, p_details text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if p_kind not in ('delivery','courier','supplier','sponsor','accountant') then raise exception 'bad_kind'; end if;
  if coalesce(p_phone, '') = '' and coalesce(p_email, '') = '' then raise exception 'contact_required'; end if;
  if (select count(*) from public.partner_applications where (phone = p_phone or email = p_email) and created_at > now() - interval '1 day') >= 3 then raise exception 'too_many'; end if;
  insert into public.partner_applications (kind, org_name, contact_name, emirate, phone, email, details)
  values (p_kind, trim(p_org), left(p_contact, 80), p_emirate, left(p_phone, 20), left(p_email, 120), left(p_details, 1500));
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
               or p.user_id in (select f.user_id from public.staff f where f.store_id::text = q.ref and f.status = 'active' and case split_part(split_part(coalesce(q.url, ''), '/', 3), '?', 1)
                    when 'partners' then 'products' when 'finance' then 'finance' when 'reviews' then 'reviews' when 'support' then 'reviews' when 'products' then 'products' when 'orders' then 'orders' else 'owner' end = any(f.perms))))
         or (q.aud = 'admins' and p.user_id in (select a.user_id from public.admin_users a where a.perms is null or case split_part(coalesce(q.url, ''), '/', 3)
                    when 'finance' then 'finance' when 'cases' then 'orders' when 'orders' then 'orders' when 'stores' then 'stores' when 'licenses' then 'stores'
                    when 'partners' then 'content' when 'blog' then 'content' when 'tickets' then 'support' when 'reports' then 'support' else 'owner' end = any(a.perms)))
         or (q.aud = 'partner' and (p.user_id = (select user_id from public.partner_accounts where partner_id::text = q.ref)
               or p.user_id in (select f.user_id from public.staff f where f.partner_id::text = q.ref and f.status = 'active' and case split_part(coalesce(q.url, ''), '#', 2) when '' then 'ship' when 'staff' then 'owner' else split_part(q.url, '#', 2) end = any(f.perms))))
         or (q.aud = 'order' and (p.order_id::text = q.ref
               or p.user_id = (select customer_user from public.orders where id::text = q.ref)));
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public.admin_partner_link(p_id bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
declare p public.partners; c text; em text;
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  select * into p from public.partners where id = p_id; if not found then raise exception 'not_found'; end if;
  select u.email into em from public.partner_accounts a join auth.users u on u.id = a.user_id where a.partner_id = p_id;
  if em is not null then return jsonb_build_object('email', em); end if;
  insert into public.partner_claims (partner_id, code) values (p_id, encode(extensions.gen_random_bytes(12), 'hex')) on conflict (partner_id) do nothing;
  select code into c from public.partner_claims where partner_id = p_id;
  return jsonb_build_object('code', c);
end $function$;
CREATE OR REPLACE FUNCTION public.admin_partner_unlink(p_id bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if not public.admin_can('content') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if exists (select 1 from public.shipments where partner_id = p_id and status in ('sent','accepted','picked','failed'))
    or exists (select 1 from public.quotes where partner_id = p_id and status in ('accepted','sent')) then raise exception 'partner_busy'; end if;
  update public.acc_links set status = 'ended', ended_at = now(), reason = 'الإدارة أوقفت حساب المحاسب' where partner_id = p_id and status in ('asked','active');
  update public.quotes set status = 'cancelled', closed_at = now(), reason = 'الإدارة أوقفت حساب المورد' where partner_id = p_id and status in ('asked','offered');
  delete from public.partner_accounts where partner_id = p_id; delete from public.partner_claims where partner_id = p_id;
  update public.staff set status = 'stopped', stopped_at = now() where partner_id = p_id and status <> 'stopped';
  update public.partners set takes = false where id = p_id;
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
    'programs_review', (select count(*) from public.programs where status = 'review'),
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
  where license_status = 'approved' and license_expires is not null and license_expires < current_date;
  return n;
end $function$;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) from public.products p
    union all select 'orders', id::text, to_jsonb(o) - 'refs' from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v53-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v53-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v53 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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

-- ##################### update_v54.sql #####################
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

-- ##################### update_v55.sql #####################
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

-- ##################### update_v56.sql #####################
-- ============================================================
-- سوق المشاريع · تحديث 56
-- النسخة الإنجليزية: اسم ووصف إنجليزي (اختياري) للمتجر والمنتج والمدونة، التنبيهات بلغة الجهاز، والبحث بالإنجليزي
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.no_contact(public.stores)') is null or position('over_cap' in (select prosrc from pg_proc where proname = 'order_action' and pronamespace = 'public'::regnamespace)) = 0 then raise exception 'شغّل update_v55.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v56'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v56-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v56-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','name_en','tagline_en']), '{}') from public.stores s
  union all select 'v56-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p) - array['name_en','description_en']), '{}') from public.products p
  union all select 'v56-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v56-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v56-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;


-- ---------- 1) خانات إنجليزية اختيارية ----------
alter table public.stores add column if not exists name_en text, add column if not exists tagline_en text;
alter table public.products add column if not exists name_en text, add column if not exists description_en text;
alter table public.posts add column if not exists title_en text, add column if not exists excerpt_en text, add column if not exists body_en text;
alter table public.push_subs add column if not exists lang text not null default 'ar';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'stores_en_len') then alter table public.stores add constraint stores_en_len check (char_length(name_en) <= 60 and char_length(tagline_en) <= 120); end if;
  if not exists (select 1 from pg_constraint where conname = 'products_en_len') then alter table public.products add constraint products_en_len check (char_length(name_en) <= 80 and char_length(description_en) <= 600); end if;
end $$;
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || case when public.store_off(s) then jsonb_build_object('mode', 'closed', 'no_wa', true) else '{}'::jsonb end || jsonb_build_object('phone', case when coalesce(s.whatsapp, '') = '' then s.phone end, 'claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','name_en','tagline_en','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $function$;

-- الأسماء الإنجليزية الظاهرة، يطلبها الموقع مرة وحدة في النسخة الإنجليزية
create or replace function public.en_texts() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_object_agg(a, e), '{}') from (select distinct on (a) a, e from (
    select trim(name) a, trim(name_en) e from public.stores where status = 'active'
    union all select trim(tagline), trim(tagline_en) from public.stores where status = 'active'
    union all select trim(p.name), trim(p.name_en) from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available
    union all select trim(title), trim(title_en) from public.posts where status = 'published'
    union all select trim(excerpt), trim(excerpt_en) from public.posts where status = 'published') q
  where coalesce(a, '') <> '' and coalesce(e, '') <> '' order by a, e) z $$;
revoke all on function public.en_texts() from public;
grant execute on function public.en_texts() to anon, authenticated;

-- ---------- 2) التنبيهات بلغة الجهاز ----------
create table if not exists public.push_en (id int generated always as identity primary key, ord int not null, re text not null, en text not null);
alter table public.push_en enable row level security;
revoke all on public.push_en from public, anon, authenticated;
truncate public.push_en;
insert into public.push_en (ord, re, en) values
(0,'أبوظبي','Abu Dhabi'),
(0,'العين','Al Ain'),
(0,'الغربية','Al Dhafra'),
(0,'دبي','Dubai'),
(0,'الشارقة','Sharjah'),
(0,'عجمان','Ajman'),
(0,'أم القيوين','Umm Al Quwain'),
(0,'رأس الخيمة','Ras Al Khaimah'),
(0,'الفجيرة','Fujairah'),
(0,'مبيعات طلب','Order sale'),
(0,'مبيعات خارج الموقع','Sale outside the site'),
(0,'عربون','Deposit'),
(0,'رأس مال','Capital'),
(0,'سلفة','Loan'),
(0,'أخرى','Other'),
(0,'مواد خام','Raw materials'),
(0,'تغليف','Packaging'),
(0,'توصيل','Delivery'),
(0,'إعلانات','Advertising'),
(0,'أدوات ومعدات','Tools and equipment'),
(0,'رسوم ورخص','Fees and licences'),
(0,'مرتجعات','Refunds'),
(0,'كاش','Cash'),
(0,'تحويل بنكي','Bank transfer'),
(0,'بطاقة','Card'),
(0,'مع شركة التوصيل','With the courier company'),
(0,'كمية جديدة','New stock'),
(0,'تالف أو منتهي','Damaged or expired'),
(0,'عينة أو هدية','Sample or gift'),
(0,'جرد','Stock count'),
(0,'واتساب','WhatsApp'),
(0,'انستقرام','Instagram'),
(0,'تيك توك','TikTok'),
(0,'المحل أو البيت','Shop or home'),
(0,'معرض أو سوق','Exhibition or market'),
(0,'بائع','Salesperson'),
(0,'مجهز طلبات','Order preparer'),
(0,'محاسب','Accountant'),
(0,'مدير','Manager'),
(0,'دعم فني','Support agent'),
(0,'مراجع رخص','Licence reviewer'),
(0,'محتوى','Content'),
(0,'منسق توصيل','Delivery coordinator'),
(0,'محاسب مساعد','Assistant accountant'),
(0,'مبيعات','Sales'),
(0,'منسق','Coordinator'),
(0,'حبة','piece'),
(0,'خلصت الكمية','Out of stock'),
(0,'ما أقدر ألحق على الموعد','I can’t make it in time'),
(0,'ما أوصل لمنطقتك','I don’t deliver to your area'),
(0,'المتجر مقفل هالفترة','The store is closed at the moment'),
(0,'إلغاء بالاتفاق مع العميل','Cancelled in agreement with the customer'),
(0,'العميل طلب الإلغاء','The customer asked to cancel'),
(0,'ظرف طارئ','An emergency'),
(0,'تعذر التوصيل','Couldn’t be delivered'),
(0,'ما رد على الاتصال','Didn’t answer calls'),
(0,'رفض الاستلام','Refused to receive it'),
(0,'العنوان غلط','Wrong address'),
(0,'السعر غالي','The price is high'),
(0,'التوصيل بعيد','Delivery takes too long'),
(0,'لقيت مورد ثاني','I found another supplier'),
(0,'ما وصل','It didn’t arrive'),
(0,'وصل غلط ورجعته','It arrived wrong and I returned it'),
(0,'ما عاد أحتاجه','I no longer need it'),
(0,'تأخر المورد','The supplier is late'),
(0,'العميل ما يرد','The customer isn’t answering'),
(0,'العميل طلب موعد ثاني','The customer asked for another time'),
(0,'العميل رفض يستلم','The customer refused to receive it'),
(0,'ما عندي وقت لمتاجر جديدة','I don’t have time for new stores'),
(0,'نوع النشاط ما يناسبني','This type of business doesn’t suit me'),
(0,'ما اتفقنا على الأتعاب','We didn’t agree on fees'),
(0,'انتهى الاتفاق','The agreement ended'),
(0,'ما عندي وقت','I don’t have time'),
(0,'ما عندنا سايق متوفر','No driver available'),
(0,'المنطقة بعيدة','The area is too far'),
(0,'الموعد ما يناسب','The time doesn’t suit us'),
(0,'ما قدرنا نوصل للعميل','We couldn’t reach the customer'),
(0,'الكمية أقل من الحد','The quantity is below the minimum'),
(0,'ما نوصل لهالمنطقة','We don’t deliver to this area'),
(0,'الصنف خلص عندنا','We’ve run out of this item'),
(0,'المتجر ما استلم','The store didn’t receive it'),
(0,'رجع لنا الطلب','The order was returned to us'),
(0,'الصنف خلص','The item ran out'),
(0,'تأخر علينا التوريد','Our supply is late'),
(0,'المبلغ غلط','The amount is wrong'),
(0,'الكمية غلط','The quantity is wrong'),
(0,'العميل ما دفع أو دفع ناقص','The customer didn’t pay or paid less'),
(0,'العميل رجّع شي','The customer returned something'),
(0,'مسجلة مرتين','Recorded twice'),
(0,'غيره','Something else'),
(0,'طلب حذف الحساب والمتجر','Request to delete account and store'),
(0,'تقدر تلغي قبل ما نأكد الطلب. بعد التأكيد ما نقدر نلغي لأننا نبدأ التحضير.','You can cancel before we confirm the order. After confirmation we can’t cancel because we start preparing.'),
(0,'تقدر تلغي لين قبل الموعد بيوم. الطلبات الخاصة (مناسبات، تصميم خاص) ما تنلغي بعد التأكيد.','You can cancel up to one day before the delivery time. Special orders (events, custom designs) can’t be cancelled after confirmation.'),
(0,'الإلغاء بالاتفاق معنا في أي وقت قبل التحضير.','Cancel by agreement with us at any time before preparation starts.'),
(0,'إذا وصلك المنتج تالف أو مختلف عن الوصف، كلمنا خلال 48 ساعة مع صورة ونعوضك أو نرجع المبلغ.','If the product arrives damaged or different from its description, contact us within 48 hours with a photo and we’ll make it up to you or refund you.'),
(0,'الأكل ما يسترجع بعد الاستلام، بس إذا فيه مشكلة في الجودة كلمنا خلال يوم ونحلها.','Food can’t be returned after you receive it, but if there’s a quality problem, contact us within a day and we’ll solve it.'),
(0,'إذا فيه مشكلة في المنتج، كلمنا خلال 48 ساعة من الاستلام مع صورة، ونستبدله أو نرجّع المبلغ.','If there’s a problem with the product, contact us within 48 hours of receiving it with a photo, and we’ll replace it or refund you.'),
(0,'حلويات','Sweets'),
(0,'أكل بيت','Homemade food'),
(0,'مشروبات وقهوة','Drinks & coffee'),
(0,'عطور وبخور','Perfume & incense'),
(0,'عناية وتجميل','Beauty & care'),
(0,'ملابس وأزياء','Fashion'),
(0,'يدويات','Handmade'),
(0,'هدايا','Gifts'),
(0,'عطارة','Herbs & spices'),
(0,'فنون','Art'),
(0,'نباتات','Plants'),
(0,'ألعاب وترفيه','Toys & games'),
(0,'خدمات رقمية','Digital services'),
(0,'أدوات ومستلزمات','Tools & supplies'),
(0,'عروض','Offers'),
(0,'عرض','Offer'),
(0,'العروض','Offers'),
(0,'تصحيح','Correction'),
(0,'تصحيح محاسب','Accountant correction'),
(0,'عميل','Customer'),
(0,'إدارة سوق المشاريع','Souq Almasharie team'),
(0,'النوع','Type'),
(0,'المندوب','Courier'),
(0,'المتجر أوقف الربط','The store ended the link'),
(0,'الإدارة أوقفت حساب المحاسب','The Souq team suspended the accountant’s account'),
(0,'الإدارة أوقفت حساب المورد','The Souq team suspended the supplier’s account'),
(0,'السعر المتفق عليه','Agreed price'),
(0,'فرق السعر المتفق عليه','Agreed price difference'),
(0,'انحلت مع المتجر','Solved with the store'),
(0,'فاتورة يدوية','Manual invoice'),
(0,'خلصت أيام التجربة على حسابك. ارفع رخصتك ويرجع متجرك يظهر','Your account’s trial days are over. Upload your licence and your store will appear again'),
(0,'ألغى العميل','Cancelled by the customer'),
(0,'العميل عدّل طلبه','The customer changed the order'),
(0,'ما وصل رد العميل على تعديل المتجر خلال 24 ساعة','The customer didn’t reply to the store’s change within 24 hours'),
(0,'ما رد المتجر خلال 24 ساعة','The store didn’t reply within 24 hours'),
(0,'انتهت فترة التجربة بدون اعتماد الرخصة','The trial ended without an approved licence'),
(0,'طلب من الموقع','Site order'),
(0,'العميل ما استلم','The customer didn’t collect it'),
(0,'ما رد المورد خلال 14 يوم','The supplier didn’t reply within 14 days'),
(0,'انتهت مدة العرض','The quote expired'),
(0,'المتجر ألغى الطلب','The store cancelled the request'),
(0,'رجعت من فاتورة ملغية','Returned from a voided invoice'),
(0,'رجعت من طلب','Returned from an order'),
(0,'من الموقع','From the site'),
(0,'المتجر ألغى','Cancelled by the store'),
(0,'ما ردت الشركة خلال 12 ساعة','The company didn’t reply within 12 hours'),
(0,'المتجر كمّل الطلب بنفسه','The store completed the order itself'),
(0,'المتجر أقفل الطلب بنفسه','The store closed the order itself'),
(0,'تعديل من صفحة المنتج','Changed on the product page'),
(0,'فيه أصناف بدون سعر','Some items have no price'),
(0,'مجموع الفاتورة صفر','The invoice total is zero'),
(0,'أغلق الدعم التذكرة','Support closed the ticket'),
(0,'أغلق صاحب التذكرة التذكرة','The ticket owner closed the ticket'),
(0,'طلب حذف الحساب','Account deletion request'),
(0,'طلب حذف حساب','Account deletion request'),
(0,'مشكلة في الحساب','Account problem'),
(0,'مشكلة في طلب','Order problem'),
(0,'سؤال عن المتجر','Store question'),
(0,'خلل في الموقع','Site problem'),
(0,'سؤال','Question'),
(0,'حذفنا حسابك وبياناتك نهائياً. شكراً لك.','We permanently deleted your account and data. Thank you.'),
(0,'صورة','a photo'),
(0,'وصف واضح','a clear description'),
(0,'السعر','the price'),
(0,'الخامات','the materials'),
(0,'المكونات','the ingredients'),
(0,'أكد الطلب','Confirmed the order'),
(0,'بدأ تحضير الطلب','Started preparing the order'),
(0,'جهّز الطلب','Marked the order as ready'),
(0,'طلّع الطلب للتوصيل','Sent the order out for delivery'),
(0,'سلّم الطلب','Delivered the order'),
(0,'اعتذر عن الطلب','Declined the order'),
(0,'ألغى الطلب','Cancelled the order'),
(0,'سجّل إن العميل ما استلم','Recorded that the customer didn’t collect'),
(0,'اقترح تعديل على الطلب','Suggested a change to the order'),
(0,'أضاف منتج','Added a product'),
(0,'حذف منتج','Deleted a product'),
(0,'عدّل منتج','Edited a product'),
(1,'^غيّر سعر منتج من (.+?) إلى (.+?)$','Changed a product price from {1} to {2}'),
(0,'بدون','none'),
(2,'^غيّر حالة المتجر إلى (.+?)$','Changed the store status to: {1}'),
(0,'يستقبل طلبات','taking orders'),
(0,'مشغول','busy'),
(0,'مغلق مؤقتاً','closed for now'),
(0,'عدّل بيانات المتجر','Edited the store details'),
(3,'^أصدر فاتورة بمبلغ (.+?)$','Issued an invoice for {1}'),
(4,'^ألغى فاتورة بمبلغ (.+?)$','Voided an invoice for {1}'),
(0,'علّم فاتورة فيها خطأ','Marked an invoice as having a mistake'),
(5,'^أرسل الطلب لشركة (.+?)$','Sent the order to {1}'),
(0,'انضم للمتجر','Joined the store'),
(6,'^الفاتورة ([\w./-]+)$','Invoice {1}'),
(7,'^فاتورة ([\w./-]+)$','Invoice {1}'),
(8,'^إشعار دائن ([\w./-]+)$','Credit note {1}'),
(9,'^سند قبض ([\w./-]+)$','Receipt voucher {1}'),
(10,'^سند صرف ([\w./-]+)$','Payment voucher {1}'),
(11,'^سند ([\w./-]+)$','Voucher {1}'),
(12,'^عربون فاتورة ([\w./-]+)$','Deposit for invoice {1}'),
(13,'^تحصيل فاتورة ([\w./-]+)$','Payment for invoice {1}'),
(14,'^سداد فاتورة ([\w./-]+) · طلب ([\w./-]+)$','Payment for invoice {1} · order {2}'),
(15,'^سداد فاتورة ([\w./-]+)$','Payment for invoice {1}'),
(16,'^تحصيل طلب ([\w./-]+) بعد التصحيح$','Collection for order {1} after correction'),
(17,'^تحصيل طلب ([\w./-]+)$','Collection for order {1}'),
(18,'^توصيل طلب ([\w./-]+)$','Delivery of order {1}'),
(19,'^رسوم رجوع طلب ([\w./-]+)$','Return fee for order {1}'),
(20,'^استرجاع مبلغ طلب ([\w./-]+)$','Refund for order {1}'),
(21,'^إرجاع مبلغ فاتورة ([\w./-]+)$','Refund for invoice {1}'),
(22,'^طلب توريد ([\w./-]+)$','Supply request {1}'),
(23,'^انلغى مع الفاتورة ([\w./-]+)$','Voided with invoice {1}'),
(24,'^من المحاسب: (.+?)$','From the accountant: {1}'),
(25,'^تصحيح مبلغ السايق: (.+?)$','Driver amount correction: {1}'),
(26,'^إلغاء الفاتورة: (.+?)$','Invoice voided: {1}'),
(27,'^مرتجع: (.+?)$','Return: {1}'),
(28,'^ألغى العميل: (.+?)$','Cancelled by the customer: {1}'),
(29,'^المورد: (.+?)$','Supplier: {1}'),
(30,'^المتجر: (.+?)\. كلمه على الواتساب$','Store: {1}. Message them on WhatsApp'),
(31,'^المتجر: (.+?)$','Store: {1}'),
(32,'^تنتهي: ([\w./-]+)$','Expires: {1}'),
(33,'^(.+?) · وصل مع تسوية (.+?)$','{1} · received with settlement {2}'),
(34,'^فرق الكاش ([\w./-]+) · فرق الحساب ([\w./-]+)$','Cash difference {1} · account difference {2}'),
(35,'^فرق الكاش ([\w./-]+)$','Cash difference {1}'),
(36,'^فرق الحساب ([\w./-]+)$','Account difference {1}'),
(37,'^(.+?) صار محاسب متجرك$','{1} is now your store’s accountant'),
(0,'يشوف فواتيرك وسنداتك، وما يقدر يعدلها','They can see your invoices and vouchers but can’t edit them'),
(38,'^(.+?) اعتذر عن محاسبة متجرك$','{1} declined to be your store’s accountant'),
(0,'محاسبك أنهى العمل مع متجرك','Your accountant ended work with your store'),
(39,'^ملاحظة من محاسبك على (.+?)$','Note from your accountant on: {1}'),
(0,'ملاحظة من محاسبك','Note from your accountant'),
(0,'المتجر رد على ملاحظتك','The store replied to your note'),
(0,'متجر يبيك محاسب له','A store wants you as its accountant'),
(40,'^محاسبك راجع شهر (.+?) ✓$','Your accountant reviewed {1} ✓'),
(0,'المتجر ألغى طلبه','The store cancelled its request'),
(0,'المتجر أوقف الربط معك','The store ended the link with you'),
(0,'برنامجكم طلع للمتاجر ✓','Stores can now see your programme ✓'),
(0,'برنامجكم يحتاج تعديل','Your programme needs changes'),
(0,'اكتمل حد الطلبات اليوم','Today’s order limit is reached'),
(41,'^اكتمل حد الطلبات ليوم (.+?)$','The order limit for {1} is reached'),
(42,'^وصلك (.+?)، وما نستقبل غيرها لهذا اليوم\. تقدر تزيد الحد من الحالة وساعات العمل$','You received {1}, and we won’t take more for this day. You can raise the limit under Status and working hours'),
(0,'فاتورة يدوية بمبلغ كبير','Manual invoice for a large amount'),
(43,'^(.+?) · (.+?) درهم$','{1} · AED {2}'),
(0,'معاملة مالية فيها خطأ','A transaction has a mistake'),
(44,'^انقبلت في: (.+?)$','You were accepted in: {1}'),
(45,'^ما انقبل طلبك في: (.+?)$','You weren’t accepted in: {1}'),
(46,'^رد على تسجيلك في: (.+?)$','Reply to your registration in: {1}'),
(47,'^شريك فتح لوحته: (.+?)$','A partner opened their dashboard: {1}'),
(48,'^(.+?) حولت لك (.+?) درهم$','{1} transferred AED {2} to you'),
(49,'^(.+?) سجّلت إنك دفعت (.+?) درهم$','{1} recorded that you paid AED {2}'),
(0,'أكّد من المالية','Confirm it in Finance'),
(0,'تذكير: طلب عرض سعر ينتظر ردك','Reminder: a quote request is waiting for your reply'),
(0,'متجر أخذ الخصم','A store took the discount'),
(0,'متجر سجل في برنامجكم','A store registered in your programme'),
(50,'^برنامج ينتظر موافقتك: (.+?)$','A programme is waiting for your approval: {1}'),
(0,'فترة التجربة تخلص بعد يومين','Your trial ends in two days'),
(0,'ارفع رخصتك عشان يبقى متجرك ظاهر','Upload your licence to keep your store visible'),
(51,'^رخصتك تنتهي بعد ([\w./-]+) يوم$','Your licence expires in {1} days'),
(0,'جدّدها وارفعها من لوحتك','Renew it and upload it from your dashboard'),
(52,'^تذكير: طلب (.+?) ينتظرك$','Reminder: order {1} is waiting for you'),
(0,'الطلب ينتهي إذا ما رديت خلال 24 ساعة','The order expires if you don’t reply within 24 hours'),
(0,'المتجر ما شاف طلبك للحين','The store hasn’t seen your order yet'),
(0,'أرسل له الطلب على الواتساب من صفحة الطلب','Send them the order on WhatsApp from the order page'),
(53,'^طلب (.+?) ما أحد شافه من نص ساعة$','Nobody has opened order {1} for half an hour'),
(54,'^(.+?) وافق على عرضك ✓$','{1} accepted your quote ✓'),
(55,'^الإجمالي (.+?) درهم\. جهّز الطلب$','Total AED {1}. Prepare the order'),
(56,'^الإجمالي (.+?) درهم$','Total AED {1}'),
(57,'^(.+?) ما ناسبه العرض$','Your quote didn’t suit {1}'),
(58,'^(.+?) ألغى طلبه$','{1} cancelled their request'),
(59,'^(.+?) استلم الطلب ✓$','{1} received the order ✓'),
(60,'^(.+?) اعتذر عن طلبك$','{1} declined your request'),
(0,'طلب التوريد في الطريق','Your supply order is on its way'),
(61,'^(.+?)\. أول ما يوصلك اضغط "استلمته"$','{1}. Press “I received it” when it arrives'),
(62,'^(.+?) ألغى طلب التوريد$','{1} cancelled the supply order'),
(63,'^طلب عرض سعر من (.+?)$','Quote request from {1}'),
(64,'^(.+?) أصناف · (.+?)$','{1} items · {2}'),
(65,'^(.+?) أصناف$','{1} items'),
(66,'^(.+?)، أقل كمية (.+?)$','{1}, minimum quantity {2}'),
(67,'^وصلك عرض سعر من (.+?)$','You received a quote from {1}'),
(0,'متجرك رجع يستقبل طلبات','Your store is taking orders again'),
(0,'خلصت مدة الإغلاق اللي حددتها، وفتحناه لك','The closing period you set is over, so we opened it for you'),
(68,'^طلب إرجاع على (.+?)$','Return request on {1}'),
(0,'رقم ضريبي يحتاج مراجعة','A tax number needs review'),
(0,'المتجر قبل الإرجاع','The store accepted the return'),
(0,'رجّع المنتج للمتجر، وبعدها يرجّع لك المبلغ','Return the product to the store, then they refund you'),
(0,'المتجر رفض الإرجاع','The store rejected the return'),
(0,'المتجر رجّع لك المبلغ','The store refunded you'),
(0,'المتجر أكمل الإرجاع','The store completed the return'),
(0,'أكد إنه وصلك من صفحة الطلب','Confirm you received it on the order page'),
(0,'ما كان فيه مبلغ مدفوع يرجع','There was no paid amount to refund'),
(0,'مرتجع تصعّد للإدارة','A return was passed to the Souq team'),
(0,'الإدارة ردت على المرتجع','The Souq team replied about the return'),
(0,'متأخر في إرجاع مبلغ','A refund is overdue'),
(0,'فيه مرتجع مقبول وما رجّعت المبلغ للحين','You accepted a return but haven’t refunded the amount yet'),
(0,'انعتمد رقمك الضريبي','Your tax number was approved'),
(0,'رقمك الضريبي يحتاج تعديل','Your tax number needs changes'),
(0,'فواتيرك من الحين تطلع فاتورة ضريبية مبسطة','From now on your invoices are simplified tax invoices'),
(69,'^رقم شحنة طلبك (.+?)$','Tracking number for your order {1}'),
(0,'المتجر أكّد الحساب ✓','The store confirmed the account ✓'),
(0,'المتجر يقول الحساب مب صحيح','The store says the account isn’t correct'),
(0,'المتجر ألغى طلب التوصيل','The store cancelled the delivery request'),
(70,'^(.+?) صححت مبلغ (.+?)$','{1} corrected the amount of {2}'),
(71,'^من (.+?) إلى (.+?) درهم\. (.+?)$','From {1} to {2} AED. {3}'),
(72,'^(.+?) قبلت توصيل (.+?)$','{1} accepted the delivery of {2}'),
(73,'^(.+?) اعتذرت عن توصيل (.+?)$','{1} declined the delivery of {2}'),
(74,'^(.+?)\. اختر شركة ثانية$','{1}. Choose another company'),
(75,'^طلبك في الطريق مرة ثانية (.+?)$','Your order {1} is on its way again'),
(76,'^(.+?) استلمت الطلب (.+?)$','{1} picked up order {2}'),
(0,'وهو في الطريق للعميل','It’s on its way to the customer'),
(77,'^تسلّم الطلب (.+?)$','Order {1} was delivered'),
(0,'بدون تحصيل','Nothing to collect'),
(78,'^والسايق حصّل (.+?) درهم$','The driver collected AED {1}'),
(79,'^السايق حصّل (.+?) بدل (.+?) درهم$','The driver collected {1} instead of {2} AED'),
(80,'^ما تسلّم الطلب (.+?)$','Order {1} wasn’t delivered'),
(81,'^(.+?)\. الشركة بتحاول مرة ثانية أو ترجعه لك$','{1}. The company will try again or return it to you'),
(82,'^رجع لك الطلب (.+?)$','Order {1} was returned to you'),
(0,'أرسله مرة ثانية، أو سجّل إن العميل ما استلم','Send it again, or record that the customer didn’t collect it'),
(0,'طلب توصيل جديد','New delivery request'),
(83,'^(.+?) إلى (أبوظبي|العين|الغربية|دبي|الشارقة|عجمان|أم القيوين|رأس الخيمة|الفجيرة)$','{1} to {2}'),
(84,'^(.+?) ما ردت على توصيل (.+?)$','{1} didn’t reply about the delivery of {2}'),
(0,'انلغى طلب التوصيل، اختر شركة ثانية','The delivery request was cancelled. Choose another company'),
(85,'^(.+?) ما ردت للحين على (.+?)$','{1} hasn’t replied yet about {2}'),
(0,'تقدر تلغي وتختار غيرها','You can cancel and choose another'),
(0,'تذكير: طلب توصيل ينتظر ردك','Reminder: a delivery request is waiting for your reply'),
(86,'^(.+?) انضم لمتجرك$','{1} joined your store'),
(87,'^(.+?) انضم لفريقك$','{1} joined your team'),
(0,'تقدر تعدل صلاحياته من الموظفين','You can change their permissions under Staff'),
(0,'فرق في صندوق متجر','A difference in a store’s cash box'),
(0,'التنبيهات شغالة ✓','Notifications are working ✓'),
(0,'كذا بيوصلك التنبيه لما يجيك طلب أو رد','This is how you’ll be notified when you get an order or a reply'),
(0,'الإدارة راجعت معاملة في ماليتك','The Souq team reviewed one of your transactions'),
(0,'انلغت','Voided'),
(0,'انعتمدت','Approved'),
(88,'^انلغت: (.+?)$','Voided: {1}'),
(89,'^انعتمدت: (.+?)$','Approved: {1}'),
(0,'مشكلة على طلب','An issue on an order'),
(0,'مشكلة جديدة على طلب','New issue on an order'),
(0,'مشكلة تصعّدت للإدارة','An issue was passed to the Souq team'),
(0,'العميل حوّل المشكلة للإدارة','The customer passed the issue to the Souq team'),
(0,'الإدارة ردت على مشكلتك','The Souq team replied to your issue'),
(0,'قرار الإدارة في مشكلة طلب','The Souq team’s decision on an order issue'),
(0,'العميل قال إن المشكلة انحلت ✓','The customer said the issue is solved ✓'),
(0,'المتجر رد على مشكلتك','The store replied to your issue'),
(0,'الدعم رد على تذكرتك','Support replied to your ticket'),
(0,'تذكرة دعم جديدة','New support ticket'),
(0,'رد جديد على تذكرة','New reply on a ticket'),
(0,'اقتراح جديد','New suggestion'),
(0,'شكوى جديدة','New complaint'),
(0,'بلاغ جديد','New report'),
(0,'رخصة جديدة للمراجعة','New licence to review'),
(0,'انقبلت رخصتك ✓','Your licence was approved ✓'),
(0,'رخصتك تحتاج تعديل','Your licence needs changes'),
(0,'طلب شراكة جديد','New partner request'),
(0,'متجرك انوقف من الإدارة','The Souq team suspended your store'),
(0,'متجرك رجع للسوق ✓','Your store is back in the market ✓'),
(0,'العملاء يشوفونه من الحين','Customers can see it now'),
(90,'^تقييم جديد: (.+?) من 5$','New review: {1} out of 5'),
(91,'^تقدر ترجّع المنتج: (.+?)$','You can bring back the product: {1}'),
(92,'^الإدارة أخفت منتج: (.+?)$','The Souq team hid a product: {1}'),
(0,'انشال الإيقاف. خله متوفر من صفحة المنتجات','It’s no longer hidden. Make it available from the products page'),
(93,'^طلب جديد (.+?)$','New order {1}'),
(94,'^(.+?) · (.+?) درهم مع التوصيل$','{1} · AED {2} with delivery'),
(95,'^(.+?) · (.+?) درهم، ومعه أصناف حسب الاتفاق$','{1} · AED {2}, plus items priced on request'),
(96,'^(.+?) · السعر حسب الاتفاق$','{1} · price on request'),
(97,'^العميل ألغى الطلب (.+?)$','The customer cancelled order {1}'),
(98,'^المتجر قبل طلبك (.+?)$','The store accepted your order {1}'),
(99,'^طلبك قيد التجهيز (.+?)$','Your order {1} is being prepared'),
(100,'^طلبك جاهز للاستلام (.+?)$','Your order {1} is ready for pickup'),
(101,'^طلبك جاهز (.+?)$','Your order {1} is ready'),
(102,'^طلبك في الطريق (.+?)$','Your order {1} is on its way'),
(103,'^تم تسليم طلبك، قيّم التجربة (.+?)$','Your order {1} was delivered. Leave a review'),
(104,'^المتجر اعتذر عن طلبك (.+?)$','The store declined your order {1}'),
(105,'^المتجر ألغى طلبك (.+?)$','The store cancelled your order {1}'),
(106,'^انتهت مهلة طلبك (.+?)$','Your order {1} expired'),
(0,'المتجر قبل طلبك','The store accepted your order'),
(0,'طلبك قيد التجهيز','Your order is being prepared'),
(0,'طلبك جاهز للاستلام','Your order is ready for pickup'),
(0,'طلبك جاهز','Your order is ready'),
(0,'طلبك في الطريق','Your order is on its way'),
(0,'تم تسليم طلبك، قيّم التجربة','Your order was delivered. Leave a review'),
(0,'المتجر اعتذر عن طلبك','The store declined your order'),
(0,'المتجر ألغى طلبك','The store cancelled your order'),
(0,'انتهت مهلة طلبك','Your order expired'),
(107,'^انتهت مهلة الطلب (.+?)$','Order {1} expired'),
(0,'العميل ما رد على التعديل خلال 24 ساعة، فانلغى بروحه','The customer didn’t reply to the change within 24 hours, so it was cancelled automatically'),
(0,'ما انرد عليه خلال 24 ساعة، فانلغى بروحه. كلم العميل إذا تقدر تجهزه','There was no reply within 24 hours, so it was cancelled automatically. Contact the customer if you can prepare it'),
(108,'^المتجر اقترح تعديل على طلبك (.+?)$','The store suggested a change to your order {1}'),
(0,'افتح الطلب ووافق أو ارفض','Open the order to agree or reject'),
(109,'^المتجر سجّل موافقتك على تعديل (.+?)$','The store recorded your approval of the change to {1}'),
(0,'إذا ما وافقت، كلم المتجر أو افتح مشكلة من صفحة الطلب','If you didn’t agree, contact the store or open an issue from the order page'),
(110,'^العميل وافق على التعديل (.+?)$','The customer agreed to the change to {1}'),
(111,'^العميل رفض التعديل (.+?)$','The customer rejected the change to {1}'),
(112,'^العميل عدّل الطلب (.+?)$','The customer changed order {1}'),
(113,'^تغيّر المبلغ في (.+?)$','The amount changed for {1}'),
(114,'^السايق يحصّل (.+?) بدل (.+?) درهم$','The driver collects {1} instead of {2} AED'),
(115,'^المتجر يعدّل الطلب (.+?)$','The store is changing order {1}'),
(0,'لا تستلمونه لين يوافق العميل','Don’t pick it up until the customer agrees'),
(116,'^المتجر أقفل الطلب (.+?)$','The store closed order {1}'),
(0,'ما عاد يحتاج توصيل منكم','It no longer needs delivery from you'),
(117,'^كتب إنكم حصّلتوا (.+?) درهم\. إذا المبلغ غلط صححوه من الحساب$','They wrote that you collected AED {1}. If the amount is wrong, correct it in Accounts'),
(0,'كتب إنه ما تسلّم. رجّعوه له، وتنحسب لكم رسوم الرجوع','They wrote that it wasn’t delivered. Return it to them, and the return fee is counted for you'),
(118,'^خلصت كمية (.+?)$','Out of stock: {1}'),
(119,'^قربت تخلص كمية (.+?)$','Running low: {1}'),
(0,'ما يقدر العميل يطلبه لين تزيد الكمية','Customers can’t order it until you add stock'),
(120,'^باقي ([\w./-]+)$','{1} left'),
(0,'إلغاء فواتير كثير','Many voided invoices'),
(121,'^(.+?) · (.+?) فواتير في أسبوع$','{1} · {2} invoices in a week');
create or replace function public.en_tr(t text) returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r record; m text[]; x text; i int;
begin
  if t is null or t !~ '[ء-ي]' then return t; end if;
  select en into x from public.push_en where ord = 0 and re = trim(t) limit 1; if found then return x; end if;
  if length(t) > 400 then return t; end if;
  for r in select re, en from public.push_en where ord > 0 order by ord loop
    m := regexp_match(trim(t), r.re); continue when m is null;
    x := r.en; for i in 1 .. cardinality(m) loop x := replace(x, '{' || i || '}', coalesce(public.en_tr(m[i]), '')); end loop;
    return x;
  end loop;
  return t;
end $$;
revoke all on function public.en_tr(text) from public, anon, authenticated;
create or replace function public.push_lang(p_endpoint text, p_lang text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_lang not in ('ar', 'en') then raise exception 'bad_input'; end if;
  update public.push_subs set lang = p_lang where endpoint = p_endpoint;   -- عنوان الجهاز طويل وعشوائي، ما يعرفه إلا صاحبه
end $$;
revoke all on function public.push_lang(text, text) from public;
grant execute on function public.push_lang(text, text) to anon, authenticated;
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
      select distinct on (p.endpoint) p.endpoint, p.p256dh, p.auth, case p.lang when 'en' then public.en_tr(q.title) else q.title end, case p.lang when 'en' then public.en_tr(q.body) else q.body end, q.url, q.tag
      from public.push_subs p
      where (q.aud = 'user' and p.user_id::text = q.ref)
         or (q.aud = 'store' and (p.user_id = (select owner_id from public.stores where id::text = q.ref)
               or p.user_id in (select f.user_id from public.staff f where f.store_id::text = q.ref and f.status = 'active' and case split_part(split_part(coalesce(q.url, ''), '/', 3), '?', 1)
                    when 'partners' then 'products' when 'finance' then 'finance' when 'reviews' then 'reviews' when 'support' then 'reviews' when 'products' then 'products' when 'orders' then 'orders' else 'owner' end = any(f.perms))))
         or (q.aud = 'admins' and p.user_id in (select a.user_id from public.admin_users a where a.perms is null or case split_part(coalesce(q.url, ''), '/', 3)
                    when 'finance' then 'finance' when 'cases' then 'orders' when 'orders' then 'orders' when 'stores' then 'stores' when 'licenses' then 'stores'
                    when 'partners' then 'content' when 'blog' then 'content' when 'tickets' then 'support' when 'reports' then 'support' else 'owner' end = any(a.perms)))
         or (q.aud = 'partner' and (p.user_id = (select user_id from public.partner_accounts where partner_id::text = q.ref)
               or p.user_id in (select f.user_id from public.staff f where f.partner_id::text = q.ref and f.status = 'active' and case split_part(coalesce(q.url, ''), '#', 2) when '' then 'ship' when 'staff' then 'owner' else split_part(q.url, '#', 2) end = any(f.perms))))
         or (q.aud = 'order' and (p.order_id::text = q.ref
               or p.user_id = (select customer_user from public.orders where id::text = q.ref)));
  end loop;
end $function$;

-- ---------- 3) البحث بالاسم الإنجليزي ----------
CREATE OR REPLACE FUNCTION public.search_products_hits(p_q text, p_store bigint DEFAULT NULL::bigint)
 RETURNS TABLE(id uuid, score real, near boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); stage int; need int;
begin
  if cardinality(ws) = 0 then return; end if;
  for stage in 1 .. 3 loop
    continue when stage = 3 and cardinality(ws) < 2;
    need := case when stage = 3 then 1 else cardinality(ws) end;
    return query
      with d as materialized (
        select p.id, public.ar_norm(p.name) n, public.ar_norm(concat_ws(' ', p.section, c.name, p.name_en)) se, public.ar_norm(concat_ws(' ', s.name, s.slug, s.name_en)) st,
               public.ar_norm(concat_ws(' ', left(p.description, 600), left(p.description_en, 600), left(p.ingredients, 300), p.option_values::text, s.tagline)) rest
        from public.products p join public.stores s on s.id = p.store_id left join public.categories c on c.slug = coalesce(p.category, s.category)
        where s.status = 'active' and p.is_available and (p_store is null or s.id = p_store)),
      w as materialized (select u.w, public.search_alts(u.w, stage > 1) a from unnest(ws) u(w))
      select d.id, (sum(x.pt) + max(case when d.n like public.ar_norm(p_q) || '%' then 4 else 0 end))::real, stage > 1
      from d cross join w cross join lateral (select public.search_points(w.w, w.a, d.n, d.se, d.st, d.rest, stage > 1) pt) x
      where x.pt > 0 group by d.id having count(*) >= need;
    if found then return; end if;
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public.search_suggest(p_q text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ws text[] := public.search_words(p_q); pr jsonb; st jsonb; ct jsonb; n int; nr boolean;
begin
  if cardinality(ws) = 0 or char_length(public.ar_norm(p_q)) < 2 then return '{}'::jsonb; end if;
  with h as materialized (select * from public.search_products_hits(p_q)),
  t as (select p.id, p.name, p.price, p.images[1] img, s.name store, h.score, p.created_at from h join public.products p on p.id = h.id join public.stores s on s.id = p.store_id order by h.score desc, p.created_at desc limit 5)
  select (select count(*) from h), (select coalesce(bool_or(near), false) from h), (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price', t.price, 'img', t.img, 'store', t.store) order by t.score desc, t.created_at desc) from t) into n, nr, pr;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'logo', logo_url) order by score desc) into st from (
    select s.slug, s.name, s.logo_url, sum(x.pt) score from public.stores s cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w, true), public.ar_norm(s.name), '', public.ar_norm(concat_ws(' ', s.slug, s.name_en)), '', true) pt) x
    where s.status = 'active' and x.pt > 0 group by s.id having count(*) = cardinality(ws) order by 4 desc limit 3) q;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name)) into ct from (
    select c.slug, c.name from public.categories c cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w), '', public.ar_norm(c.name), '', '', false) pt) x
    where x.pt > 0 and exists (select 1 from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available and coalesce(p.category, s.category) = c.slug)
    group by c.slug, c.name, c.sort having count(*) = cardinality(ws) order by c.sort limit 2) q;
  return jsonb_build_object('n', n, 'near', nr, 'products', coalesce(pr, '[]'), 'stores', coalesce(st, '[]'), 'cats', coalesce(ct, '[]'));
end $function$;
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'معجنات فطاير pastry pastries pie pies' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('pastry pastries pie pies', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'خبز bread' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('bread', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'كنافه kunafa knafeh kunafeh' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('kunafa knafeh kunafeh', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'لقيمات luqaimat' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('luqaimat', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'اكسسوارات مجوهرات jewelry jewellery accessories accessory' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('jewelry jewellery accessories accessory', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'ميداليه ميداليات keychain keychains' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('keychain keychains', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'لوحه لوحات painting paintings canvas' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('painting paintings canvas', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'مبخره مباخر burner burners' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('burner burners', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'صينيه صواني tray trays' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('tray trays', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'ديكور decor decoration' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('decor decoration', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'عروض عرض خصم offers offer discount deals' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('offers offer discount deals', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'تصميم design' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('design', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'اكل طعام food meal meals وجبه وجبات' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('food meal meals', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'يدوي يدويات handmade crafts' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('handmade crafts', ' '));

-- ---------- 4) مواضيع المدونة بالإنجليزي ----------
update public.posts set title_en = 'Which service would you like on Souq Almasharie?', excerpt_en = 'Send us your suggestions, whether you’re a customer, a store owner or a partner. We read every comment.', body_en = $en$We’re building Souq Almasharie with you.

**Customers:** what would make ordering easier for you?

**Store owners:** what would save you time or bring you more orders?

**Courier companies and suppliers:** how can we make your work with stores easier?

Write your suggestions in the comments, and vote on the topic if you want us to give it priority.$en$ where slug = 'discussion-features' and title_en is null;
update public.posts set title_en = 'Plans: what suits you as store owners?', excerpt_en = 'The market is completely free right now. We want your opinion before we decide on any plans in the future.', body_en = $en$The market is **completely free** right now for every store, with every feature.

Before we decide anything about plans, we want to hear from you:

- Would you prefer a fixed monthly subscription, or no subscription at all?
- Which feature would be worth paying for? (higher placement, statistics, delivery, online payment…)
- What price seems fair to you for a home business?

Vote below if you support keeping the market free, and write your opinion in the comments.$en$ where slug = 'discussion-plans' and title_en is null;
update public.posts set title_en = 'The complete guide to home business licences in the UAE (all seven emirates)', excerpt_en = 'Licences, authorities, fees and required documents in Abu Dhabi, Dubai, Sharjah, Ajman, Umm Al Quwain, Ras Al Khaimah and Fujairah.', body_en = $en$**Last updated: April 2026**

This guide explains the licence requirements for home businesses in the United Arab Emirates. It covers all seven emirates and is based on the laws and regulations issued by the economic departments, municipalities and federal authorities.

**⚠ Legal warning:** working without a licence in any emirate can lead to fines starting at AED 5,000 and reaching AED 100,000 under Cabinet Resolution No. 200 of 2025, along with penalties that can include closure, and deportation for residents.

## 1. The federal legal framework

Home businesses are subject to these federal laws:

- **Federal Commercial Companies Law No. 32 of 2021, amended by Law No. 20 of 2025** requires every commercial activity to be licensed.

- **Federal Labour Law No. 33 of 2021** regulates freelance and remote work.

- **The federal e-commerce law** requires prior approval from TDRA.

- **The federal food safety law** sets the requirements for home food businesses.

Local laws in each emirate also apply and set the detailed procedures.

## 2. Abu Dhabi licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Tajer Abu Dhabi” licence | Abu Dhabi Registration Authority (ADRA) through TAMM | Citizens, residents and GCC nationals | AED 790 to 5,500 a year | More than 1,200 activities, no physical premises needed, renewed online |
| “Mobdea” licence | Abu Dhabi Businesswomen Council | Emirati women only (living in Abu Dhabi) | Fully exempt | 50 creative activities, no hiring of workers and no retail sales from home |
| Freelance licence | Abu Dhabi Department of Economic Development (ADDED) | Citizens and residents | From AED 2,500 | More than 1,500 professional activities (consulting, design, technology) |
| Virtual licence | ADDED | Foreign investors who aren’t residents | Depends on the activity | Set up a company remotely without being present |
**Official sources:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

## 3. Dubai licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| E-Trader licence | Dubai Department of Economy and Tourism (DET) through DED Cafe | Citizens and residents (with sponsor approval) | AED 1,370 a year (1,070 + 300 for Dubai Chamber) | Revenue limit of AED 375,000, required for social media stores |
| Intelaq licence | DET, “Invest in Dubai” portal | Entrepreneurs living in Dubai | AED 1,070 a year | For home and online businesses, no sponsor needed for citizens |
| Freelance permit | Free zones such as DMC, Dubai South and Creative Zone | Everyone | From AED 7,500 (visa optional) | Gives a two-year residence visa and lets you work with several clients |
**Official sources:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

## 4. Sharjah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Eitimad” licence | Sharjah Economic Development Department (SEDD) | Citizens only | AED 1 a year (token fee) | For home and online businesses, you must live in Sharjah |
| “Ruwad” licence (free zones) | Ruwad Establishment | Citizens and residents | Depends on the activity | Supports new businesses, with the option of a visa |
| E-commerce licence | SEDD | Citizens and residents | About AED 1,500 | 75 licences were issued in the first quarter of 2026 |
**Official sources:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

## 5. Ajman licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Bedayat” licence | Ajman Department of Economic Development (Ajman DED) | Citizens | From AED 1,000 a year | The business must be at the home of the owner or a first-degree relative |
| Freelance licence | Ajman DED | Residents (with sponsor approval) | About AED 2,500 | For freelance work and services (design, marketing, consulting) |
**Official sources:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

## 6. Umm Al Quwain licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| Home business licence | Umm Al Quwain Department of Economic Development (UAQ DED) | Citizens and residents | From AED 1,200 a year | Covers crafts and light food activities with municipality approval |
| Free zone licence (UAQ FTZ) | Umm Al Quwain Free Trade Zone | Everyone | From AED 5,000 | Optional residence visa, suitable for e-commerce |
**Official sources:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

## 7. Ras Al Khaimah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Virtual Trader” licence | Ras Al Khaimah Department of Economic Development (RAK DED) | Citizens and residents (18 or older) | AED 1,000 to issue + AED 800 yearly renewal | For trading through social media and websites |
| “Forsa” licence | RAK DED | Citizens and residents | From AED 1,500 | For small and medium home businesses |
| Free zone licence (RAKEZ) | RAKEZ | Everyone | From AED 6,000 | Optional residence, one of the leading free zones for new companies |
**Official sources:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

## 8. Fujairah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| Home business licence (online shopping) | Fujairah Department of Economic Development (Fujairah DED) | Citizens and residents | From AED 1,500 a year | Municipality approval required for food or health activities |
| Fujairah free zone licence (FZCO) | Fujairah Free Zone | Everyone | From AED 4,500 | Covers e-commerce, logistics and consulting |
**Official sources:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

## 9. Federal requirements (all emirates)

- **Telecommunications and Digital Government Regulatory Authority (TDRA):** a no-objection certificate is required for every e-commerce activity, website or app. You apply through the TDRA platform. [tdra.gov.ae](https://tdra.gov.ae)

- **UAE Media Council:** an “Advertiser” permit is required for content creators and influencers who publish paid advertising. [nmc.gov.ae](https://nmc.gov.ae)

- **Each emirate’s municipality:** any food activity (such as home cooking, sweets and meals) needs approval from the emirate’s municipality and must meet the health requirements (kitchen inspection, health certificate, food safety courses).

- **Ministry of Human Resources and Emiratisation (MOHRE):** if the business will hire workers (even one), an employment contract must be registered.

## 10. Documents usually required (all home licences)
| Document | Notes |
|---|---|
| Copy of Emirates ID (valid) | For citizens and residents |
| Copy of passport (valid) | Residents: include the residence page |
| Recent personal photo | White background |
| No-objection certificate (NOC) | Residents: from the sponsor or employer (a basic condition in Dubai and Abu Dhabi) |
| Home tenancy contract (Ejari or equivalent) | To prove your address (the activity must be at the same address) |
| Short business plan | Shows the activity, target customers and financial expectations |
| TDRA approval | Required for any online activity (before the trade licence is issued) |
| Municipality approval | For food or health activities (after the trade licence is issued) |
## 11. Fees and penalties in detail (2025-2026)
| Fee / penalty | Approximate cost | Reference |
|---|---|---|
| E-Trader licence (Dubai) | AED 1,370 a year | DET |
| “Tajer Abu Dhabi” licence | AED 790 to 5,500 | TAMM |
| “Virtual Trader” licence (Ras Al Khaimah) | AED 1,000 to issue + 800 to renew | RAK DED |
| “Bedayat” licence (Ajman) | From AED 1,000 | Ajman DED |
| “Eitimad” licence (Sharjah) | AED 1 a year | SEDD |
| Fine for working without a licence (federal) | Up to AED 100,000 (Cabinet Resolution 200/2025) | Ministry of Economy |
| Fine for an unlicensed activity (Sharjah, local) | AED 2,000 | SEDD |
| Late renewal fees for expired licences | AED 250 to 1,000 a month (depends on the emirate) | Each economic department |
| Operating without TDRA approval | Fine of up to AED 50,000 | TDRA |
## 12. Steps to get a licence (in any emirate)

- **Choose the business activity** and make sure it’s on the list allowed for home businesses in your emirate (lists are on the economic departments’ websites).

- **If the activity is online:** apply for a TDRA no-objection certificate on their website (usually 3 to 5 working days).

- **Apply through the online platform** of the authority in your emirate (such as TAMM for Abu Dhabi, DED Cafe for Dubai and SEDD for Sharjah).

- **Upload the documents** (ID, passport, NOC, tenancy contract, and TDRA approval if you have it).

- **Pay the fees** and receive the licence online (immediately or within 24 to 48 hours).

- **For food activities:** after the trade licence is issued, apply to the emirate’s municipality for a “home catering permit” and pass the inspection.

- **Renew every year** at least 30 days before it expires to avoid late fees.

**Tip:** if you find the procedures difficult, government service centres or approved business service offices can do them for you for a small fee.

### Full list of official sources (by emirate)

- **Abu Dhabi:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

- **Dubai:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

- **Sharjah:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

- **Ajman:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

- **Umm Al Quwain:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

- **Ras Al Khaimah:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

- **Fujairah:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

- **Federal authorities:** [tdra.gov.ae](https://tdra.gov.ae) | [nmc.gov.ae](https://nmc.gov.ae) | [u.ae](https://u.ae)

This information was collected and updated in April 2026 from the official sources listed. We recommend checking directly with them before you take any step, because fees and procedures can change by government decision. This guide is for general information and doesn’t replace legal advice.$en$ where slug = 'home-business-licenses-uae' and title_en is null;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','name_en','tagline_en'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) - array['name_en','description_en'] from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v56-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v56-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v56 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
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
