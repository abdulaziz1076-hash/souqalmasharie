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
