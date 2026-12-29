-- ============================================================
-- سوق المشاريع · تحديث 56
-- النسخة الإنجليزية: اسم ووصف إنجليزي (اختياري) للمتجر والمنتج والمدونة، التنبيهات بلغة الجهاز، والبحث بالإنجليزي
-- الموقع لازم يكون نزل قبله. آمن تشغله أكثر من مرة، وما يغير بيانات أي متجر أو منتج أو طلب أو فاتورة.
-- ============================================================
begin;
do $$ begin
  if to_regprocedure('public.no_contact(public.stores)') is null or position('over_cap' in (select prosrc from pg_proc where proname = 'order_action' and pronamespace = 'public'::regnamespace)) = 0 then raise exception 'شغّل update_v55.sql أول، وبعدها هذا الملف'; end if;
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
    execute format('insert into backup.pre (ver, tbl, n, data) select ''v56'', %L, count(*), coalesce(jsonb_agg(to_jsonb(x)), ''[]'') from public.%I x on conflict do nothing', t, t);
  end loop;
end $$;
-- صورة من البيانات قبل التغيير، نقارن فيها في الآخر (بدون جدول مؤقت، لأن محرر Supabase يتلخبط فيه)
delete from backup.pre where ver = 'v56-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'v56-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','name_en','tagline_en']), '{}') from public.stores s
  union all select 'v56-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p) - array['name_en','description_en']), '{}') from public.products p
  union all select 'v56-chk', 'orders', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(o) - array['refs','stock_held']), '{}') from public.orders o
  union all select 'v56-chk', 'invoices', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(i)), '{}') from public.invoices i
  union all select 'v56-chk', 'fin_entries', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(f)), '{}') from public.fin_entries f;


-- ---------- 1) خانات إنجليزية اختيارية ----------
alter table public.stores add column if not exists name_en text, add column if not exists tagline_en text;
alter table public.products add column if not exists name_en text, add column if not exists description_en text;
alter table public.posts add column if not exists title_en text, add column if not exists excerpt_en text, add column if not exists body_en text;
alter table public.push_subs add column if not exists lang text not null default 'ar';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'stores_en_len') then alter table public.stores add constraint stores_en_len check (char_length(name_en) <= 60 and char_length(tagline_en) <= 120); end if;
  if not exists (select 1 from pg_constraint where conname = 'products_en_len') then alter table public.products add constraint products_en_len check (char_length(name_en) <= 80 and char_length(description_en) <= 600); end if;
end $$;
CREATE OR REPLACE FUNCTION public.pub_store(s stores)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'pg_temp'
AS $function$
  select jsonb_object_agg(e.key, e.value) || case when public.store_off(s) then jsonb_build_object('mode', 'closed', 'no_wa', true) else '{}'::jsonb end || jsonb_build_object('phone', case when coalesce(s.whatsapp, '') = '' then s.phone end, 'claimed', s.owner_id is not null, 'ref_ok', public.store_refs(s), 'full_days', to_jsonb(public.full_days(s)))
  from jsonb_each(to_jsonb(s)) e where e.key = any(array['id','slug','name','tagline','name_en','tagline_en','about','category','emirate','area','coverage','logo_url','cover_url',
    'whatsapp','instagram','tiktok','snapchat','website','public_email','mode','closed_until','notice','hours','prep_time','status','license_status','is_featured','plan','level',
    'created_at','updated_at','delivers','pickup','pickup_note','delivery_note','delivery_fee','fee_amount','free_over','min_order','delivery_emirates','delivery_fees','delivery_plan',
    'delivery_lead','delivery_cut','courier_ok','policy_cancel','policy_return','deposit_note','return_ok','return_days','refund_days','return_terms','pay_methods','pay_note',
    'vat_status','orders_done','rating_sum','rating_count']) $function$;

-- الأسماء الإنجليزية الظاهرة، يطلبها الموقع مرة وحدة في النسخة الإنجليزية
create or replace function public.en_texts() returns jsonb language sql stable security definer set search_path = public, pg_temp as $$
  select coalesce(jsonb_object_agg(a, e), '{}') from (select distinct on (a) a, e from (
    select trim(name) a, trim(name_en) e from public.stores where status = 'active'
    union all select trim(tagline), trim(tagline_en) from public.stores where status = 'active'
    union all select trim(p.name), trim(p.name_en) from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available
    union all select trim(title), trim(title_en) from public.posts where status = 'published'
    union all select trim(excerpt), trim(excerpt_en) from public.posts where status = 'published') q
  where coalesce(a, '') <> '' and coalesce(e, '') <> '' order by a, e) z $$;
revoke all on function public.en_texts() from public;
grant execute on function public.en_texts() to anon, authenticated;

-- ---------- 2) التنبيهات بلغة الجهاز ----------
create table if not exists public.push_en (id int generated always as identity primary key, ord int not null, re text not null, en text not null);
alter table public.push_en enable row level security;
revoke all on public.push_en from public, anon, authenticated;
truncate public.push_en;
insert into public.push_en (ord, re, en) values
(0,'أبوظبي','Abu Dhabi'),
(0,'العين','Al Ain'),
(0,'الغربية','Al Dhafra'),
(0,'دبي','Dubai'),
(0,'الشارقة','Sharjah'),
(0,'عجمان','Ajman'),
(0,'أم القيوين','Umm Al Quwain'),
(0,'رأس الخيمة','Ras Al Khaimah'),
(0,'الفجيرة','Fujairah'),
(0,'مبيعات طلب','Order sale'),
(0,'مبيعات خارج الموقع','Sale outside the site'),
(0,'عربون','Deposit'),
(0,'رأس مال','Capital'),
(0,'سلفة','Loan'),
(0,'أخرى','Other'),
(0,'مواد خام','Raw materials'),
(0,'تغليف','Packaging'),
(0,'توصيل','Delivery'),
(0,'إعلانات','Advertising'),
(0,'أدوات ومعدات','Tools and equipment'),
(0,'رسوم ورخص','Fees and licences'),
(0,'مرتجعات','Refunds'),
(0,'كاش','Cash'),
(0,'تحويل بنكي','Bank transfer'),
(0,'بطاقة','Card'),
(0,'مع شركة التوصيل','With the courier company'),
(0,'كمية جديدة','New stock'),
(0,'تالف أو منتهي','Damaged or expired'),
(0,'عينة أو هدية','Sample or gift'),
(0,'جرد','Stock count'),
(0,'واتساب','WhatsApp'),
(0,'انستقرام','Instagram'),
(0,'تيك توك','TikTok'),
(0,'المحل أو البيت','Shop or home'),
(0,'معرض أو سوق','Exhibition or market'),
(0,'بائع','Salesperson'),
(0,'مجهز طلبات','Order preparer'),
(0,'محاسب','Accountant'),
(0,'مدير','Manager'),
(0,'دعم فني','Support agent'),
(0,'مراجع رخص','Licence reviewer'),
(0,'محتوى','Content'),
(0,'منسق توصيل','Delivery coordinator'),
(0,'محاسب مساعد','Assistant accountant'),
(0,'مبيعات','Sales'),
(0,'منسق','Coordinator'),
(0,'حبة','piece'),
(0,'خلصت الكمية','Out of stock'),
(0,'ما أقدر ألحق على الموعد','I can’t make it in time'),
(0,'ما أوصل لمنطقتك','I don’t deliver to your area'),
(0,'المتجر مقفل هالفترة','The store is closed at the moment'),
(0,'إلغاء بالاتفاق مع العميل','Cancelled in agreement with the customer'),
(0,'العميل طلب الإلغاء','The customer asked to cancel'),
(0,'ظرف طارئ','An emergency'),
(0,'تعذر التوصيل','Couldn’t be delivered'),
(0,'ما رد على الاتصال','Didn’t answer calls'),
(0,'رفض الاستلام','Refused to receive it'),
(0,'العنوان غلط','Wrong address'),
(0,'السعر غالي','The price is high'),
(0,'التوصيل بعيد','Delivery takes too long'),
(0,'لقيت مورد ثاني','I found another supplier'),
(0,'ما وصل','It didn’t arrive'),
(0,'وصل غلط ورجعته','It arrived wrong and I returned it'),
(0,'ما عاد أحتاجه','I no longer need it'),
(0,'تأخر المورد','The supplier is late'),
(0,'العميل ما يرد','The customer isn’t answering'),
(0,'العميل طلب موعد ثاني','The customer asked for another time'),
(0,'العميل رفض يستلم','The customer refused to receive it'),
(0,'ما عندي وقت لمتاجر جديدة','I don’t have time for new stores'),
(0,'نوع النشاط ما يناسبني','This type of business doesn’t suit me'),
(0,'ما اتفقنا على الأتعاب','We didn’t agree on fees'),
(0,'انتهى الاتفاق','The agreement ended'),
(0,'ما عندي وقت','I don’t have time'),
(0,'ما عندنا سايق متوفر','No driver available'),
(0,'المنطقة بعيدة','The area is too far'),
(0,'الموعد ما يناسب','The time doesn’t suit us'),
(0,'ما قدرنا نوصل للعميل','We couldn’t reach the customer'),
(0,'الكمية أقل من الحد','The quantity is below the minimum'),
(0,'ما نوصل لهالمنطقة','We don’t deliver to this area'),
(0,'الصنف خلص عندنا','We’ve run out of this item'),
(0,'المتجر ما استلم','The store didn’t receive it'),
(0,'رجع لنا الطلب','The order was returned to us'),
(0,'الصنف خلص','The item ran out'),
(0,'تأخر علينا التوريد','Our supply is late'),
(0,'المبلغ غلط','The amount is wrong'),
(0,'الكمية غلط','The quantity is wrong'),
(0,'العميل ما دفع أو دفع ناقص','The customer didn’t pay or paid less'),
(0,'العميل رجّع شي','The customer returned something'),
(0,'مسجلة مرتين','Recorded twice'),
(0,'غيره','Something else'),
(0,'طلب حذف الحساب والمتجر','Request to delete account and store'),
(0,'تقدر تلغي قبل ما نأكد الطلب. بعد التأكيد ما نقدر نلغي لأننا نبدأ التحضير.','You can cancel before we confirm the order. After confirmation we can’t cancel because we start preparing.'),
(0,'تقدر تلغي لين قبل الموعد بيوم. الطلبات الخاصة (مناسبات، تصميم خاص) ما تنلغي بعد التأكيد.','You can cancel up to one day before the delivery time. Special orders (events, custom designs) can’t be cancelled after confirmation.'),
(0,'الإلغاء بالاتفاق معنا في أي وقت قبل التحضير.','Cancel by agreement with us at any time before preparation starts.'),
(0,'إذا وصلك المنتج تالف أو مختلف عن الوصف، كلمنا خلال 48 ساعة مع صورة ونعوضك أو نرجع المبلغ.','If the product arrives damaged or different from its description, contact us within 48 hours with a photo and we’ll make it up to you or refund you.'),
(0,'الأكل ما يسترجع بعد الاستلام، بس إذا فيه مشكلة في الجودة كلمنا خلال يوم ونحلها.','Food can’t be returned after you receive it, but if there’s a quality problem, contact us within a day and we’ll solve it.'),
(0,'إذا فيه مشكلة في المنتج، كلمنا خلال 48 ساعة من الاستلام مع صورة، ونستبدله أو نرجّع المبلغ.','If there’s a problem with the product, contact us within 48 hours of receiving it with a photo, and we’ll replace it or refund you.'),
(0,'حلويات','Sweets'),
(0,'أكل بيت','Homemade food'),
(0,'مشروبات وقهوة','Drinks & coffee'),
(0,'عطور وبخور','Perfume & incense'),
(0,'عناية وتجميل','Beauty & care'),
(0,'ملابس وأزياء','Fashion'),
(0,'يدويات','Handmade'),
(0,'هدايا','Gifts'),
(0,'عطارة','Herbs & spices'),
(0,'فنون','Art'),
(0,'نباتات','Plants'),
(0,'ألعاب وترفيه','Toys & games'),
(0,'خدمات رقمية','Digital services'),
(0,'أدوات ومستلزمات','Tools & supplies'),
(0,'عروض','Offers'),
(0,'عرض','Offer'),
(0,'العروض','Offers'),
(0,'تصحيح','Correction'),
(0,'تصحيح محاسب','Accountant correction'),
(0,'عميل','Customer'),
(0,'إدارة سوق المشاريع','Souq Almasharie team'),
(0,'النوع','Type'),
(0,'المندوب','Courier'),
(0,'المتجر أوقف الربط','The store ended the link'),
(0,'الإدارة أوقفت حساب المحاسب','The Souq team suspended the accountant’s account'),
(0,'الإدارة أوقفت حساب المورد','The Souq team suspended the supplier’s account'),
(0,'السعر المتفق عليه','Agreed price'),
(0,'فرق السعر المتفق عليه','Agreed price difference'),
(0,'انحلت مع المتجر','Solved with the store'),
(0,'فاتورة يدوية','Manual invoice'),
(0,'خلصت أيام التجربة على حسابك. ارفع رخصتك ويرجع متجرك يظهر','Your account’s trial days are over. Upload your licence and your store will appear again'),
(0,'ألغى العميل','Cancelled by the customer'),
(0,'العميل عدّل طلبه','The customer changed the order'),
(0,'ما وصل رد العميل على تعديل المتجر خلال 24 ساعة','The customer didn’t reply to the store’s change within 24 hours'),
(0,'ما رد المتجر خلال 24 ساعة','The store didn’t reply within 24 hours'),
(0,'انتهت فترة التجربة بدون اعتماد الرخصة','The trial ended without an approved licence'),
(0,'طلب من الموقع','Site order'),
(0,'العميل ما استلم','The customer didn’t collect it'),
(0,'ما رد المورد خلال 14 يوم','The supplier didn’t reply within 14 days'),
(0,'انتهت مدة العرض','The quote expired'),
(0,'المتجر ألغى الطلب','The store cancelled the request'),
(0,'رجعت من فاتورة ملغية','Returned from a voided invoice'),
(0,'رجعت من طلب','Returned from an order'),
(0,'من الموقع','From the site'),
(0,'المتجر ألغى','Cancelled by the store'),
(0,'ما ردت الشركة خلال 12 ساعة','The company didn’t reply within 12 hours'),
(0,'المتجر كمّل الطلب بنفسه','The store completed the order itself'),
(0,'المتجر أقفل الطلب بنفسه','The store closed the order itself'),
(0,'تعديل من صفحة المنتج','Changed on the product page'),
(0,'فيه أصناف بدون سعر','Some items have no price'),
(0,'مجموع الفاتورة صفر','The invoice total is zero'),
(0,'أغلق الدعم التذكرة','Support closed the ticket'),
(0,'أغلق صاحب التذكرة التذكرة','The ticket owner closed the ticket'),
(0,'طلب حذف الحساب','Account deletion request'),
(0,'طلب حذف حساب','Account deletion request'),
(0,'مشكلة في الحساب','Account problem'),
(0,'مشكلة في طلب','Order problem'),
(0,'سؤال عن المتجر','Store question'),
(0,'خلل في الموقع','Site problem'),
(0,'سؤال','Question'),
(0,'حذفنا حسابك وبياناتك نهائياً. شكراً لك.','We permanently deleted your account and data. Thank you.'),
(0,'صورة','a photo'),
(0,'وصف واضح','a clear description'),
(0,'السعر','the price'),
(0,'الخامات','the materials'),
(0,'المكونات','the ingredients'),
(0,'أكد الطلب','Confirmed the order'),
(0,'بدأ تحضير الطلب','Started preparing the order'),
(0,'جهّز الطلب','Marked the order as ready'),
(0,'طلّع الطلب للتوصيل','Sent the order out for delivery'),
(0,'سلّم الطلب','Delivered the order'),
(0,'اعتذر عن الطلب','Declined the order'),
(0,'ألغى الطلب','Cancelled the order'),
(0,'سجّل إن العميل ما استلم','Recorded that the customer didn’t collect'),
(0,'اقترح تعديل على الطلب','Suggested a change to the order'),
(0,'أضاف منتج','Added a product'),
(0,'حذف منتج','Deleted a product'),
(0,'عدّل منتج','Edited a product'),
(1,'^غيّر سعر منتج من (.+?) إلى (.+?)$','Changed a product price from {1} to {2}'),
(0,'بدون','none'),
(2,'^غيّر حالة المتجر إلى (.+?)$','Changed the store status to: {1}'),
(0,'يستقبل طلبات','taking orders'),
(0,'مشغول','busy'),
(0,'مغلق مؤقتاً','closed for now'),
(0,'عدّل بيانات المتجر','Edited the store details'),
(3,'^أصدر فاتورة بمبلغ (.+?)$','Issued an invoice for {1}'),
(4,'^ألغى فاتورة بمبلغ (.+?)$','Voided an invoice for {1}'),
(0,'علّم فاتورة فيها خطأ','Marked an invoice as having a mistake'),
(5,'^أرسل الطلب لشركة (.+?)$','Sent the order to {1}'),
(0,'انضم للمتجر','Joined the store'),
(6,'^الفاتورة ([\w./-]+)$','Invoice {1}'),
(7,'^فاتورة ([\w./-]+)$','Invoice {1}'),
(8,'^إشعار دائن ([\w./-]+)$','Credit note {1}'),
(9,'^سند قبض ([\w./-]+)$','Receipt voucher {1}'),
(10,'^سند صرف ([\w./-]+)$','Payment voucher {1}'),
(11,'^سند ([\w./-]+)$','Voucher {1}'),
(12,'^عربون فاتورة ([\w./-]+)$','Deposit for invoice {1}'),
(13,'^تحصيل فاتورة ([\w./-]+)$','Payment for invoice {1}'),
(14,'^سداد فاتورة ([\w./-]+) · طلب ([\w./-]+)$','Payment for invoice {1} · order {2}'),
(15,'^سداد فاتورة ([\w./-]+)$','Payment for invoice {1}'),
(16,'^تحصيل طلب ([\w./-]+) بعد التصحيح$','Collection for order {1} after correction'),
(17,'^تحصيل طلب ([\w./-]+)$','Collection for order {1}'),
(18,'^توصيل طلب ([\w./-]+)$','Delivery of order {1}'),
(19,'^رسوم رجوع طلب ([\w./-]+)$','Return fee for order {1}'),
(20,'^استرجاع مبلغ طلب ([\w./-]+)$','Refund for order {1}'),
(21,'^إرجاع مبلغ فاتورة ([\w./-]+)$','Refund for invoice {1}'),
(22,'^طلب توريد ([\w./-]+)$','Supply request {1}'),
(23,'^انلغى مع الفاتورة ([\w./-]+)$','Voided with invoice {1}'),
(24,'^من المحاسب: (.+?)$','From the accountant: {1}'),
(25,'^تصحيح مبلغ السايق: (.+?)$','Driver amount correction: {1}'),
(26,'^إلغاء الفاتورة: (.+?)$','Invoice voided: {1}'),
(27,'^مرتجع: (.+?)$','Return: {1}'),
(28,'^ألغى العميل: (.+?)$','Cancelled by the customer: {1}'),
(29,'^المورد: (.+?)$','Supplier: {1}'),
(30,'^المتجر: (.+?)\. كلمه على الواتساب$','Store: {1}. Message them on WhatsApp'),
(31,'^المتجر: (.+?)$','Store: {1}'),
(32,'^تنتهي: ([\w./-]+)$','Expires: {1}'),
(33,'^(.+?) · وصل مع تسوية (.+?)$','{1} · received with settlement {2}'),
(34,'^فرق الكاش ([\w./-]+) · فرق الحساب ([\w./-]+)$','Cash difference {1} · account difference {2}'),
(35,'^فرق الكاش ([\w./-]+)$','Cash difference {1}'),
(36,'^فرق الحساب ([\w./-]+)$','Account difference {1}'),
(37,'^(.+?) صار محاسب متجرك$','{1} is now your store’s accountant'),
(0,'يشوف فواتيرك وسنداتك، وما يقدر يعدلها','They can see your invoices and vouchers but can’t edit them'),
(38,'^(.+?) اعتذر عن محاسبة متجرك$','{1} declined to be your store’s accountant'),
(0,'محاسبك أنهى العمل مع متجرك','Your accountant ended work with your store'),
(39,'^ملاحظة من محاسبك على (.+?)$','Note from your accountant on: {1}'),
(0,'ملاحظة من محاسبك','Note from your accountant'),
(0,'المتجر رد على ملاحظتك','The store replied to your note'),
(0,'متجر يبيك محاسب له','A store wants you as its accountant'),
(40,'^محاسبك راجع شهر (.+?) ✓$','Your accountant reviewed {1} ✓'),
(0,'المتجر ألغى طلبه','The store cancelled its request'),
(0,'المتجر أوقف الربط معك','The store ended the link with you'),
(0,'برنامجكم طلع للمتاجر ✓','Stores can now see your programme ✓'),
(0,'برنامجكم يحتاج تعديل','Your programme needs changes'),
(0,'اكتمل حد الطلبات اليوم','Today’s order limit is reached'),
(41,'^اكتمل حد الطلبات ليوم (.+?)$','The order limit for {1} is reached'),
(42,'^وصلك (.+?)، وما نستقبل غيرها لهذا اليوم\. تقدر تزيد الحد من الحالة وساعات العمل$','You received {1}, and we won’t take more for this day. You can raise the limit under Status and working hours'),
(0,'فاتورة يدوية بمبلغ كبير','Manual invoice for a large amount'),
(43,'^(.+?) · (.+?) درهم$','{1} · AED {2}'),
(0,'معاملة مالية فيها خطأ','A transaction has a mistake'),
(44,'^انقبلت في: (.+?)$','You were accepted in: {1}'),
(45,'^ما انقبل طلبك في: (.+?)$','You weren’t accepted in: {1}'),
(46,'^رد على تسجيلك في: (.+?)$','Reply to your registration in: {1}'),
(47,'^شريك فتح لوحته: (.+?)$','A partner opened their dashboard: {1}'),
(48,'^(.+?) حولت لك (.+?) درهم$','{1} transferred AED {2} to you'),
(49,'^(.+?) سجّلت إنك دفعت (.+?) درهم$','{1} recorded that you paid AED {2}'),
(0,'أكّد من المالية','Confirm it in Finance'),
(0,'تذكير: طلب عرض سعر ينتظر ردك','Reminder: a quote request is waiting for your reply'),
(0,'متجر أخذ الخصم','A store took the discount'),
(0,'متجر سجل في برنامجكم','A store registered in your programme'),
(50,'^برنامج ينتظر موافقتك: (.+?)$','A programme is waiting for your approval: {1}'),
(0,'فترة التجربة تخلص بعد يومين','Your trial ends in two days'),
(0,'ارفع رخصتك عشان يبقى متجرك ظاهر','Upload your licence to keep your store visible'),
(51,'^رخصتك تنتهي بعد ([\w./-]+) يوم$','Your licence expires in {1} days'),
(0,'جدّدها وارفعها من لوحتك','Renew it and upload it from your dashboard'),
(52,'^تذكير: طلب (.+?) ينتظرك$','Reminder: order {1} is waiting for you'),
(0,'الطلب ينتهي إذا ما رديت خلال 24 ساعة','The order expires if you don’t reply within 24 hours'),
(0,'المتجر ما شاف طلبك للحين','The store hasn’t seen your order yet'),
(0,'أرسل له الطلب على الواتساب من صفحة الطلب','Send them the order on WhatsApp from the order page'),
(53,'^طلب (.+?) ما أحد شافه من نص ساعة$','Nobody has opened order {1} for half an hour'),
(54,'^(.+?) وافق على عرضك ✓$','{1} accepted your quote ✓'),
(55,'^الإجمالي (.+?) درهم\. جهّز الطلب$','Total AED {1}. Prepare the order'),
(56,'^الإجمالي (.+?) درهم$','Total AED {1}'),
(57,'^(.+?) ما ناسبه العرض$','Your quote didn’t suit {1}'),
(58,'^(.+?) ألغى طلبه$','{1} cancelled their request'),
(59,'^(.+?) استلم الطلب ✓$','{1} received the order ✓'),
(60,'^(.+?) اعتذر عن طلبك$','{1} declined your request'),
(0,'طلب التوريد في الطريق','Your supply order is on its way'),
(61,'^(.+?)\. أول ما يوصلك اضغط "استلمته"$','{1}. Press “I received it” when it arrives'),
(62,'^(.+?) ألغى طلب التوريد$','{1} cancelled the supply order'),
(63,'^طلب عرض سعر من (.+?)$','Quote request from {1}'),
(64,'^(.+?) أصناف · (.+?)$','{1} items · {2}'),
(65,'^(.+?) أصناف$','{1} items'),
(66,'^(.+?)، أقل كمية (.+?)$','{1}, minimum quantity {2}'),
(67,'^وصلك عرض سعر من (.+?)$','You received a quote from {1}'),
(0,'متجرك رجع يستقبل طلبات','Your store is taking orders again'),
(0,'خلصت مدة الإغلاق اللي حددتها، وفتحناه لك','The closing period you set is over, so we opened it for you'),
(68,'^طلب إرجاع على (.+?)$','Return request on {1}'),
(0,'رقم ضريبي يحتاج مراجعة','A tax number needs review'),
(0,'المتجر قبل الإرجاع','The store accepted the return'),
(0,'رجّع المنتج للمتجر، وبعدها يرجّع لك المبلغ','Return the product to the store, then they refund you'),
(0,'المتجر رفض الإرجاع','The store rejected the return'),
(0,'المتجر رجّع لك المبلغ','The store refunded you'),
(0,'المتجر أكمل الإرجاع','The store completed the return'),
(0,'أكد إنه وصلك من صفحة الطلب','Confirm you received it on the order page'),
(0,'ما كان فيه مبلغ مدفوع يرجع','There was no paid amount to refund'),
(0,'مرتجع تصعّد للإدارة','A return was passed to the Souq team'),
(0,'الإدارة ردت على المرتجع','The Souq team replied about the return'),
(0,'متأخر في إرجاع مبلغ','A refund is overdue'),
(0,'فيه مرتجع مقبول وما رجّعت المبلغ للحين','You accepted a return but haven’t refunded the amount yet'),
(0,'انعتمد رقمك الضريبي','Your tax number was approved'),
(0,'رقمك الضريبي يحتاج تعديل','Your tax number needs changes'),
(0,'فواتيرك من الحين تطلع فاتورة ضريبية مبسطة','From now on your invoices are simplified tax invoices'),
(69,'^رقم شحنة طلبك (.+?)$','Tracking number for your order {1}'),
(0,'المتجر أكّد الحساب ✓','The store confirmed the account ✓'),
(0,'المتجر يقول الحساب مب صحيح','The store says the account isn’t correct'),
(0,'المتجر ألغى طلب التوصيل','The store cancelled the delivery request'),
(70,'^(.+?) صححت مبلغ (.+?)$','{1} corrected the amount of {2}'),
(71,'^من (.+?) إلى (.+?) درهم\. (.+?)$','From {1} to {2} AED. {3}'),
(72,'^(.+?) قبلت توصيل (.+?)$','{1} accepted the delivery of {2}'),
(73,'^(.+?) اعتذرت عن توصيل (.+?)$','{1} declined the delivery of {2}'),
(74,'^(.+?)\. اختر شركة ثانية$','{1}. Choose another company'),
(75,'^طلبك في الطريق مرة ثانية (.+?)$','Your order {1} is on its way again'),
(76,'^(.+?) استلمت الطلب (.+?)$','{1} picked up order {2}'),
(0,'وهو في الطريق للعميل','It’s on its way to the customer'),
(77,'^تسلّم الطلب (.+?)$','Order {1} was delivered'),
(0,'بدون تحصيل','Nothing to collect'),
(78,'^والسايق حصّل (.+?) درهم$','The driver collected AED {1}'),
(79,'^السايق حصّل (.+?) بدل (.+?) درهم$','The driver collected {1} instead of {2} AED'),
(80,'^ما تسلّم الطلب (.+?)$','Order {1} wasn’t delivered'),
(81,'^(.+?)\. الشركة بتحاول مرة ثانية أو ترجعه لك$','{1}. The company will try again or return it to you'),
(82,'^رجع لك الطلب (.+?)$','Order {1} was returned to you'),
(0,'أرسله مرة ثانية، أو سجّل إن العميل ما استلم','Send it again, or record that the customer didn’t collect it'),
(0,'طلب توصيل جديد','New delivery request'),
(83,'^(.+?) إلى (أبوظبي|العين|الغربية|دبي|الشارقة|عجمان|أم القيوين|رأس الخيمة|الفجيرة)$','{1} to {2}'),
(84,'^(.+?) ما ردت على توصيل (.+?)$','{1} didn’t reply about the delivery of {2}'),
(0,'انلغى طلب التوصيل، اختر شركة ثانية','The delivery request was cancelled. Choose another company'),
(85,'^(.+?) ما ردت للحين على (.+?)$','{1} hasn’t replied yet about {2}'),
(0,'تقدر تلغي وتختار غيرها','You can cancel and choose another'),
(0,'تذكير: طلب توصيل ينتظر ردك','Reminder: a delivery request is waiting for your reply'),
(86,'^(.+?) انضم لمتجرك$','{1} joined your store'),
(87,'^(.+?) انضم لفريقك$','{1} joined your team'),
(0,'تقدر تعدل صلاحياته من الموظفين','You can change their permissions under Staff'),
(0,'فرق في صندوق متجر','A difference in a store’s cash box'),
(0,'التنبيهات شغالة ✓','Notifications are working ✓'),
(0,'كذا بيوصلك التنبيه لما يجيك طلب أو رد','This is how you’ll be notified when you get an order or a reply'),
(0,'الإدارة راجعت معاملة في ماليتك','The Souq team reviewed one of your transactions'),
(0,'انلغت','Voided'),
(0,'انعتمدت','Approved'),
(88,'^انلغت: (.+?)$','Voided: {1}'),
(89,'^انعتمدت: (.+?)$','Approved: {1}'),
(0,'مشكلة على طلب','An issue on an order'),
(0,'مشكلة جديدة على طلب','New issue on an order'),
(0,'مشكلة تصعّدت للإدارة','An issue was passed to the Souq team'),
(0,'العميل حوّل المشكلة للإدارة','The customer passed the issue to the Souq team'),
(0,'الإدارة ردت على مشكلتك','The Souq team replied to your issue'),
(0,'قرار الإدارة في مشكلة طلب','The Souq team’s decision on an order issue'),
(0,'العميل قال إن المشكلة انحلت ✓','The customer said the issue is solved ✓'),
(0,'المتجر رد على مشكلتك','The store replied to your issue'),
(0,'الدعم رد على تذكرتك','Support replied to your ticket'),
(0,'تذكرة دعم جديدة','New support ticket'),
(0,'رد جديد على تذكرة','New reply on a ticket'),
(0,'اقتراح جديد','New suggestion'),
(0,'شكوى جديدة','New complaint'),
(0,'بلاغ جديد','New report'),
(0,'رخصة جديدة للمراجعة','New licence to review'),
(0,'انقبلت رخصتك ✓','Your licence was approved ✓'),
(0,'رخصتك تحتاج تعديل','Your licence needs changes'),
(0,'طلب شراكة جديد','New partner request'),
(0,'متجرك انوقف من الإدارة','The Souq team suspended your store'),
(0,'متجرك رجع للسوق ✓','Your store is back in the market ✓'),
(0,'العملاء يشوفونه من الحين','Customers can see it now'),
(90,'^تقييم جديد: (.+?) من 5$','New review: {1} out of 5'),
(91,'^تقدر ترجّع المنتج: (.+?)$','You can bring back the product: {1}'),
(92,'^الإدارة أخفت منتج: (.+?)$','The Souq team hid a product: {1}'),
(0,'انشال الإيقاف. خله متوفر من صفحة المنتجات','It’s no longer hidden. Make it available from the products page'),
(93,'^طلب جديد (.+?)$','New order {1}'),
(94,'^(.+?) · (.+?) درهم مع التوصيل$','{1} · AED {2} with delivery'),
(95,'^(.+?) · (.+?) درهم، ومعه أصناف حسب الاتفاق$','{1} · AED {2}, plus items priced on request'),
(96,'^(.+?) · السعر حسب الاتفاق$','{1} · price on request'),
(97,'^العميل ألغى الطلب (.+?)$','The customer cancelled order {1}'),
(98,'^المتجر قبل طلبك (.+?)$','The store accepted your order {1}'),
(99,'^طلبك قيد التجهيز (.+?)$','Your order {1} is being prepared'),
(100,'^طلبك جاهز للاستلام (.+?)$','Your order {1} is ready for pickup'),
(101,'^طلبك جاهز (.+?)$','Your order {1} is ready'),
(102,'^طلبك في الطريق (.+?)$','Your order {1} is on its way'),
(103,'^تم تسليم طلبك، قيّم التجربة (.+?)$','Your order {1} was delivered. Leave a review'),
(104,'^المتجر اعتذر عن طلبك (.+?)$','The store declined your order {1}'),
(105,'^المتجر ألغى طلبك (.+?)$','The store cancelled your order {1}'),
(106,'^انتهت مهلة طلبك (.+?)$','Your order {1} expired'),
(0,'المتجر قبل طلبك','The store accepted your order'),
(0,'طلبك قيد التجهيز','Your order is being prepared'),
(0,'طلبك جاهز للاستلام','Your order is ready for pickup'),
(0,'طلبك جاهز','Your order is ready'),
(0,'طلبك في الطريق','Your order is on its way'),
(0,'تم تسليم طلبك، قيّم التجربة','Your order was delivered. Leave a review'),
(0,'المتجر اعتذر عن طلبك','The store declined your order'),
(0,'المتجر ألغى طلبك','The store cancelled your order'),
(0,'انتهت مهلة طلبك','Your order expired'),
(107,'^انتهت مهلة الطلب (.+?)$','Order {1} expired'),
(0,'العميل ما رد على التعديل خلال 24 ساعة، فانلغى بروحه','The customer didn’t reply to the change within 24 hours, so it was cancelled automatically'),
(0,'ما انرد عليه خلال 24 ساعة، فانلغى بروحه. كلم العميل إذا تقدر تجهزه','There was no reply within 24 hours, so it was cancelled automatically. Contact the customer if you can prepare it'),
(108,'^المتجر اقترح تعديل على طلبك (.+?)$','The store suggested a change to your order {1}'),
(0,'افتح الطلب ووافق أو ارفض','Open the order to agree or reject'),
(109,'^المتجر سجّل موافقتك على تعديل (.+?)$','The store recorded your approval of the change to {1}'),
(0,'إذا ما وافقت، كلم المتجر أو افتح مشكلة من صفحة الطلب','If you didn’t agree, contact the store or open an issue from the order page'),
(110,'^العميل وافق على التعديل (.+?)$','The customer agreed to the change to {1}'),
(111,'^العميل رفض التعديل (.+?)$','The customer rejected the change to {1}'),
(112,'^العميل عدّل الطلب (.+?)$','The customer changed order {1}'),
(113,'^تغيّر المبلغ في (.+?)$','The amount changed for {1}'),
(114,'^السايق يحصّل (.+?) بدل (.+?) درهم$','The driver collects {1} instead of {2} AED'),
(115,'^المتجر يعدّل الطلب (.+?)$','The store is changing order {1}'),
(0,'لا تستلمونه لين يوافق العميل','Don’t pick it up until the customer agrees'),
(116,'^المتجر أقفل الطلب (.+?)$','The store closed order {1}'),
(0,'ما عاد يحتاج توصيل منكم','It no longer needs delivery from you'),
(117,'^كتب إنكم حصّلتوا (.+?) درهم\. إذا المبلغ غلط صححوه من الحساب$','They wrote that you collected AED {1}. If the amount is wrong, correct it in Accounts'),
(0,'كتب إنه ما تسلّم. رجّعوه له، وتنحسب لكم رسوم الرجوع','They wrote that it wasn’t delivered. Return it to them, and the return fee is counted for you'),
(118,'^خلصت كمية (.+?)$','Out of stock: {1}'),
(119,'^قربت تخلص كمية (.+?)$','Running low: {1}'),
(0,'ما يقدر العميل يطلبه لين تزيد الكمية','Customers can’t order it until you add stock'),
(120,'^باقي ([\w./-]+)$','{1} left'),
(0,'إلغاء فواتير كثير','Many voided invoices'),
(121,'^(.+?) · (.+?) فواتير في أسبوع$','{1} · {2} invoices in a week');
create or replace function public.en_tr(t text) returns text language plpgsql stable security definer set search_path = public, pg_temp as $$
declare r record; m text[]; x text; i int;
begin
  if t is null or t !~ '[ء-ي]' then return t; end if;
  select en into x from public.push_en where ord = 0 and re = trim(t) limit 1; if found then return x; end if;
  if length(t) > 400 then return t; end if;
  for r in select re, en from public.push_en where ord > 0 order by ord loop
    m := regexp_match(trim(t), r.re); continue when m is null;
    x := r.en; for i in 1 .. cardinality(m) loop x := replace(x, '{' || i || '}', coalesce(public.en_tr(m[i]), '')); end loop;
    return x;
  end loop;
  return t;
end $$;
revoke all on function public.en_tr(text) from public, anon, authenticated;
create or replace function public.push_lang(p_endpoint text, p_lang text) returns void language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_lang not in ('ar', 'en') then raise exception 'bad_input'; end if;
  update public.push_subs set lang = p_lang where endpoint = p_endpoint;   -- عنوان الجهاز طويل وعشوائي، ما يعرفه إلا صاحبه
end $$;
revoke all on function public.push_lang(text, text) from public;
grant execute on function public.push_lang(text, text) to anon, authenticated;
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
      select distinct on (p.endpoint) p.endpoint, p.p256dh, p.auth, case p.lang when 'en' then public.en_tr(q.title) else q.title end, case p.lang when 'en' then public.en_tr(q.body) else q.body end, q.url, q.tag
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

-- ---------- 3) البحث بالاسم الإنجليزي ----------
CREATE OR REPLACE FUNCTION public.search_products_hits(p_q text, p_store bigint DEFAULT NULL::bigint)
 RETURNS TABLE(id uuid, score real, near boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
#variable_conflict use_column
declare ws text[] := public.search_words(p_q); stage int; need int;
begin
  if cardinality(ws) = 0 then return; end if;
  for stage in 1 .. 3 loop
    continue when stage = 3 and cardinality(ws) < 2;
    need := case when stage = 3 then 1 else cardinality(ws) end;
    return query
      with d as materialized (
        select p.id, public.ar_norm(p.name) n, public.ar_norm(concat_ws(' ', p.section, c.name, p.name_en)) se, public.ar_norm(concat_ws(' ', s.name, s.slug, s.name_en)) st,
               public.ar_norm(concat_ws(' ', left(p.description, 600), left(p.description_en, 600), left(p.ingredients, 300), p.option_values::text, s.tagline)) rest
        from public.products p join public.stores s on s.id = p.store_id left join public.categories c on c.slug = coalesce(p.category, s.category)
        where s.status = 'active' and p.is_available and (p_store is null or s.id = p_store)),
      w as materialized (select u.w, public.search_alts(u.w, stage > 1) a from unnest(ws) u(w))
      select d.id, (sum(x.pt) + max(case when d.n like public.ar_norm(p_q) || '%' then 4 else 0 end))::real, stage > 1
      from d cross join w cross join lateral (select public.search_points(w.w, w.a, d.n, d.se, d.st, d.rest, stage > 1) pt) x
      where x.pt > 0 group by d.id having count(*) >= need;
    if found then return; end if;
  end loop;
end $function$;
CREATE OR REPLACE FUNCTION public.search_suggest(p_q text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare ws text[] := public.search_words(p_q); pr jsonb; st jsonb; ct jsonb; n int; nr boolean;
begin
  if cardinality(ws) = 0 or char_length(public.ar_norm(p_q)) < 2 then return '{}'::jsonb; end if;
  with h as materialized (select * from public.search_products_hits(p_q)),
  t as (select p.id, p.name, p.price, p.images[1] img, s.name store, h.score, p.created_at from h join public.products p on p.id = h.id join public.stores s on s.id = p.store_id order by h.score desc, p.created_at desc limit 5)
  select (select count(*) from h), (select coalesce(bool_or(near), false) from h), (select jsonb_agg(jsonb_build_object('id', t.id, 'name', t.name, 'price', t.price, 'img', t.img, 'store', t.store) order by t.score desc, t.created_at desc) from t) into n, nr, pr;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name, 'logo', logo_url) order by score desc) into st from (
    select s.slug, s.name, s.logo_url, sum(x.pt) score from public.stores s cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w, true), public.ar_norm(s.name), '', public.ar_norm(concat_ws(' ', s.slug, s.name_en)), '', true) pt) x
    where s.status = 'active' and x.pt > 0 group by s.id having count(*) = cardinality(ws) order by 4 desc limit 3) q;
  select jsonb_agg(jsonb_build_object('slug', slug, 'name', name)) into ct from (
    select c.slug, c.name from public.categories c cross join unnest(ws) w
    cross join lateral (select public.search_points(w, public.search_alts(w), '', public.ar_norm(c.name), '', '', false) pt) x
    where x.pt > 0 and exists (select 1 from public.products p join public.stores s on s.id = p.store_id where s.status = 'active' and p.is_available and coalesce(p.category, s.category) = c.slug)
    group by c.slug, c.name, c.sort having count(*) = cardinality(ws) order by c.sort limit 2) q;
  return jsonb_build_object('n', n, 'near', nr, 'products', coalesce(pr, '[]'), 'stores', coalesce(st, '[]'), 'cats', coalesce(ct, '[]'));
end $function$;
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'معجنات فطاير pastry pastries pie pies' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('pastry pastries pie pies', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'خبز bread' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('bread', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'كنافه kunafa knafeh kunafeh' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('kunafa knafeh kunafeh', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'لقيمات luqaimat' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('luqaimat', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'اكسسوارات مجوهرات jewelry jewellery accessories accessory' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('jewelry jewellery accessories accessory', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'ميداليه ميداليات keychain keychains' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('keychain keychains', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'لوحه لوحات painting paintings canvas' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('painting paintings canvas', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'مبخره مباخر burner burners' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('burner burners', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'صينيه صواني tray trays' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('tray trays', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'ديكور decor decoration' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('decor decoration', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'عروض عرض خصم offers offer discount deals' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('offers offer discount deals', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'تصميم design' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('design', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'اكل طعام food meal meals وجبه وجبات' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('food meal meals', ' '));
insert into public.search_syn (id, words) select (select coalesce(max(id), 0) + 1 from public.search_syn), 'يدوي يدويات handmade crafts' where not exists (select 1 from public.search_syn where string_to_array(words, ' ') && string_to_array('handmade crafts', ' '));

-- ---------- 4) مواضيع المدونة بالإنجليزي ----------
update public.posts set title_en = 'Which service would you like on Souq Almasharie?', excerpt_en = 'Send us your suggestions, whether you’re a customer, a store owner or a partner. We read every comment.', body_en = $en$We’re building Souq Almasharie with you.

**Customers:** what would make ordering easier for you?

**Store owners:** what would save you time or bring you more orders?

**Courier companies and suppliers:** how can we make your work with stores easier?

Write your suggestions in the comments, and vote on the topic if you want us to give it priority.$en$ where slug = 'discussion-features' and title_en is null;
update public.posts set title_en = 'Plans: what suits you as store owners?', excerpt_en = 'The market is completely free right now. We want your opinion before we decide on any plans in the future.', body_en = $en$The market is **completely free** right now for every store, with every feature.

Before we decide anything about plans, we want to hear from you:

- Would you prefer a fixed monthly subscription, or no subscription at all?
- Which feature would be worth paying for? (higher placement, statistics, delivery, online payment…)
- What price seems fair to you for a home business?

Vote below if you support keeping the market free, and write your opinion in the comments.$en$ where slug = 'discussion-plans' and title_en is null;
update public.posts set title_en = 'The complete guide to home business licences in the UAE (all seven emirates)', excerpt_en = 'Licences, authorities, fees and required documents in Abu Dhabi, Dubai, Sharjah, Ajman, Umm Al Quwain, Ras Al Khaimah and Fujairah.', body_en = $en$**Last updated: April 2026**

This guide explains the licence requirements for home businesses in the United Arab Emirates. It covers all seven emirates and is based on the laws and regulations issued by the economic departments, municipalities and federal authorities.

**⚠ Legal warning:** working without a licence in any emirate can lead to fines starting at AED 5,000 and reaching AED 100,000 under Cabinet Resolution No. 200 of 2025, along with penalties that can include closure, and deportation for residents.

## 1. The federal legal framework

Home businesses are subject to these federal laws:

- **Federal Commercial Companies Law No. 32 of 2021, amended by Law No. 20 of 2025** requires every commercial activity to be licensed.

- **Federal Labour Law No. 33 of 2021** regulates freelance and remote work.

- **The federal e-commerce law** requires prior approval from TDRA.

- **The federal food safety law** sets the requirements for home food businesses.

Local laws in each emirate also apply and set the detailed procedures.

## 2. Abu Dhabi licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Tajer Abu Dhabi” licence | Abu Dhabi Registration Authority (ADRA) through TAMM | Citizens, residents and GCC nationals | AED 790 to 5,500 a year | More than 1,200 activities, no physical premises needed, renewed online |
| “Mobdea” licence | Abu Dhabi Businesswomen Council | Emirati women only (living in Abu Dhabi) | Fully exempt | 50 creative activities, no hiring of workers and no retail sales from home |
| Freelance licence | Abu Dhabi Department of Economic Development (ADDED) | Citizens and residents | From AED 2,500 | More than 1,500 professional activities (consulting, design, technology) |
| Virtual licence | ADDED | Foreign investors who aren’t residents | Depends on the activity | Set up a company remotely without being present |
**Official sources:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

## 3. Dubai licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| E-Trader licence | Dubai Department of Economy and Tourism (DET) through DED Cafe | Citizens and residents (with sponsor approval) | AED 1,370 a year (1,070 + 300 for Dubai Chamber) | Revenue limit of AED 375,000, required for social media stores |
| Intelaq licence | DET, “Invest in Dubai” portal | Entrepreneurs living in Dubai | AED 1,070 a year | For home and online businesses, no sponsor needed for citizens |
| Freelance permit | Free zones such as DMC, Dubai South and Creative Zone | Everyone | From AED 7,500 (visa optional) | Gives a two-year residence visa and lets you work with several clients |
**Official sources:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

## 4. Sharjah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Eitimad” licence | Sharjah Economic Development Department (SEDD) | Citizens only | AED 1 a year (token fee) | For home and online businesses, you must live in Sharjah |
| “Ruwad” licence (free zones) | Ruwad Establishment | Citizens and residents | Depends on the activity | Supports new businesses, with the option of a visa |
| E-commerce licence | SEDD | Citizens and residents | About AED 1,500 | 75 licences were issued in the first quarter of 2026 |
**Official sources:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

## 5. Ajman licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Bedayat” licence | Ajman Department of Economic Development (Ajman DED) | Citizens | From AED 1,000 a year | The business must be at the home of the owner or a first-degree relative |
| Freelance licence | Ajman DED | Residents (with sponsor approval) | About AED 2,500 | For freelance work and services (design, marketing, consulting) |
**Official sources:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

## 6. Umm Al Quwain licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| Home business licence | Umm Al Quwain Department of Economic Development (UAQ DED) | Citizens and residents | From AED 1,200 a year | Covers crafts and light food activities with municipality approval |
| Free zone licence (UAQ FTZ) | Umm Al Quwain Free Trade Zone | Everyone | From AED 5,000 | Optional residence visa, suitable for e-commerce |
**Official sources:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

## 7. Ras Al Khaimah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| “Virtual Trader” licence | Ras Al Khaimah Department of Economic Development (RAK DED) | Citizens and residents (18 or older) | AED 1,000 to issue + AED 800 yearly renewal | For trading through social media and websites |
| “Forsa” licence | RAK DED | Citizens and residents | From AED 1,500 | For small and medium home businesses |
| Free zone licence (RAKEZ) | RAKEZ | Everyone | From AED 6,000 | Optional residence, one of the leading free zones for new companies |
**Official sources:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

## 8. Fujairah licences
| Licence type | Authority | Who it’s for | Fees (approx.) | Notes |
|---|---|---|---|---|
| Home business licence (online shopping) | Fujairah Department of Economic Development (Fujairah DED) | Citizens and residents | From AED 1,500 a year | Municipality approval required for food or health activities |
| Fujairah free zone licence (FZCO) | Fujairah Free Zone | Everyone | From AED 4,500 | Covers e-commerce, logistics and consulting |
**Official sources:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

## 9. Federal requirements (all emirates)

- **Telecommunications and Digital Government Regulatory Authority (TDRA):** a no-objection certificate is required for every e-commerce activity, website or app. You apply through the TDRA platform. [tdra.gov.ae](https://tdra.gov.ae)

- **UAE Media Council:** an “Advertiser” permit is required for content creators and influencers who publish paid advertising. [nmc.gov.ae](https://nmc.gov.ae)

- **Each emirate’s municipality:** any food activity (such as home cooking, sweets and meals) needs approval from the emirate’s municipality and must meet the health requirements (kitchen inspection, health certificate, food safety courses).

- **Ministry of Human Resources and Emiratisation (MOHRE):** if the business will hire workers (even one), an employment contract must be registered.

## 10. Documents usually required (all home licences)
| Document | Notes |
|---|---|
| Copy of Emirates ID (valid) | For citizens and residents |
| Copy of passport (valid) | Residents: include the residence page |
| Recent personal photo | White background |
| No-objection certificate (NOC) | Residents: from the sponsor or employer (a basic condition in Dubai and Abu Dhabi) |
| Home tenancy contract (Ejari or equivalent) | To prove your address (the activity must be at the same address) |
| Short business plan | Shows the activity, target customers and financial expectations |
| TDRA approval | Required for any online activity (before the trade licence is issued) |
| Municipality approval | For food or health activities (after the trade licence is issued) |
## 11. Fees and penalties in detail (2025-2026)
| Fee / penalty | Approximate cost | Reference |
|---|---|---|
| E-Trader licence (Dubai) | AED 1,370 a year | DET |
| “Tajer Abu Dhabi” licence | AED 790 to 5,500 | TAMM |
| “Virtual Trader” licence (Ras Al Khaimah) | AED 1,000 to issue + 800 to renew | RAK DED |
| “Bedayat” licence (Ajman) | From AED 1,000 | Ajman DED |
| “Eitimad” licence (Sharjah) | AED 1 a year | SEDD |
| Fine for working without a licence (federal) | Up to AED 100,000 (Cabinet Resolution 200/2025) | Ministry of Economy |
| Fine for an unlicensed activity (Sharjah, local) | AED 2,000 | SEDD |
| Late renewal fees for expired licences | AED 250 to 1,000 a month (depends on the emirate) | Each economic department |
| Operating without TDRA approval | Fine of up to AED 50,000 | TDRA |
## 12. Steps to get a licence (in any emirate)

- **Choose the business activity** and make sure it’s on the list allowed for home businesses in your emirate (lists are on the economic departments’ websites).

- **If the activity is online:** apply for a TDRA no-objection certificate on their website (usually 3 to 5 working days).

- **Apply through the online platform** of the authority in your emirate (such as TAMM for Abu Dhabi, DED Cafe for Dubai and SEDD for Sharjah).

- **Upload the documents** (ID, passport, NOC, tenancy contract, and TDRA approval if you have it).

- **Pay the fees** and receive the licence online (immediately or within 24 to 48 hours).

- **For food activities:** after the trade licence is issued, apply to the emirate’s municipality for a “home catering permit” and pass the inspection.

- **Renew every year** at least 30 days before it expires to avoid late fees.

**Tip:** if you find the procedures difficult, government service centres or approved business service offices can do them for you for a small fee.

### Full list of official sources (by emirate)

- **Abu Dhabi:** [tamm.abudhabi](https://tamm.abudhabi) | [added.gov.ae](https://added.gov.ae) | [adbusinesswomen.ae](https://adbusinesswomen.ae)

- **Dubai:** [dedcafe.ae](https://dedcafe.ae) | [invest.dubai.ae](https://invest.dubai.ae)

- **Sharjah:** [sedd.ae](https://sedd.ae) | [roaad.ae](https://roaad.ae)

- **Ajman:** [ajman.ae](https://ajman.ae) | [ajmanded.ae](https://ajmanded.ae)

- **Umm Al Quwain:** [uaq.ae](https://uaq.ae) | [uaqftz.ae](https://uaqftz.ae)

- **Ras Al Khaimah:** [rak.ae](https://rak.ae) | [rakez.com](https://rakez.com)

- **Fujairah:** [fujairah.ae](https://fujairah.ae) | [fujairahfreezone.com](https://fujairahfreezone.com)

- **Federal authorities:** [tdra.gov.ae](https://tdra.gov.ae) | [nmc.gov.ae](https://nmc.gov.ae) | [u.ae](https://u.ae)

This information was collected and updated in April 2026 from the official sources listed. We recommend checking directly with them before you take any step, because fees and procedures can change by government decision. This guide is for general information and doesn’t replace legal advice.$en$ where slug = 'home-business-licenses-uae' and title_en is null;

-- الفحص: أي فرق في بيانات متجر أو منتج أو طلب أو فاتورة يلغي التحديث كله
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) - array['mode','closed_until','status','status_reason','updated_at','level','boost','day_cap','ref_ok','name_en','tagline_en'] j from public.stores s
    union all select 'products', id::text, to_jsonb(p) - array['name_en','description_en'] from public.products p
    union all select 'orders', id::text, to_jsonb(o) - array['refs','stock_held'] from public.orders o
    union all select 'invoices', id::text, to_jsonb(i) from public.invoices i
    union all select 'fin_entries', id::text, to_jsonb(f) from public.fin_entries f) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'v56-chk') c using (tbl, id) where a.j is distinct from c.j;
  if bad > 0 then raise exception 'وقفنا التحديث وما تغير شي: % سجل اختلفت بياناته. أرسل هالرسالة للدعم', bad; end if;
  delete from backup.pre where ver = 'v56-chk';
end $$;


commit;

-- كشف المتاجر: وش وضع كل واحد، ووش ناقصه
select 'v56 ok' as "النتيجة", s.name as "المتجر", case s.status when 'active' then 'ظاهر' when 'expired' then 'مخفي: خلصت التجربة' when 'disabled' then 'مخفي بطلبه' else s.status end as "الحالة",
  case when s.owner_id is null then 'ما استلمه صاحبه' else coalesce('آخر دخول ' || to_char(u.last_sign_in_at at time zone 'Asia/Dubai', 'MM/DD HH24:MI'), 'مستلم') end as "الصاحب",
  p.n as "المنتجات", p.bad as "ناقصة", (select count(*) from public.orders o where o.store_id = s.id) as "الطلبات",
  coalesce(nullif(concat_ws('، ', case when coalesce(trim(concat(s.whatsapp, s.phone, s.instagram, s.tiktok, s.snapchat, s.website, s.public_email)), '') = '' then 'قناة تواصل' end, case when s.logo_url is null then 'الشعار' end, case when p.n = 0 then 'منتجات' end,
    case when p.bad > 0 then 'بيانات منتجات (' || p.miss || ')' end, case when cardinality(s.pay_methods) = 0 then 'طرق الدفع' end,
    case when not s.pickup and (not s.delivers or s.delivery_plan is null) then 'التوصيل ومواعيده' end, case when s.license_status not in ('approved', 'pending') then 'الرخصة' end), ''), 'كامل ✓') as "وش ناقصه"
from public.stores s left join auth.users u on u.id = s.owner_id
cross join lateral (select count(*) n, count(*) filter (where m <> '') bad, string_agg(distinct nullif(m, ''), ' / ') miss from (
  select concat_ws('، ', case when coalesce(cardinality(x.images), 0) = 0 then 'صورة' end, case when char_length(trim(coalesce(x.description, ''))) < 20 then 'وصف' end, case when x.price is null then 'سعر' end,
    case when coalesce(x.category, s.category) in ('food','sweets','drinks','perfume','care','spices','crafts','gifts','fashion','art','kids') and char_length(trim(coalesce(x.ingredients, ''))) < 3 then 'مكونات' end) m
  from public.products x where x.store_id = s.id and x.is_available) y) p
where s.status <> 'deleted' order by s.owner_id is null, s.id;
notify pgrst, 'reload schema';
