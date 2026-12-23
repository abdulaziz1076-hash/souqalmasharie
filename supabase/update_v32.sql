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
