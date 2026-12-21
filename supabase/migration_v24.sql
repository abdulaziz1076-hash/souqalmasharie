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
