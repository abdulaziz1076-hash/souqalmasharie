-- تحديث v3.0: أرقام المنصة + تعديل الطلب + إخفاء المنتج + دخول الدعم بإذن + حذف بيانات v1 (آمن تعيده)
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
