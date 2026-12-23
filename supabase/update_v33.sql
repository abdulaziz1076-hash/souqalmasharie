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
