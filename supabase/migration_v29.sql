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
