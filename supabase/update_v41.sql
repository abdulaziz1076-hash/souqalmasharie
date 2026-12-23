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
