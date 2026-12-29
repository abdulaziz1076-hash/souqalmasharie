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
