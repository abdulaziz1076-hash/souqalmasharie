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
