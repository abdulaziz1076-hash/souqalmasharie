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
