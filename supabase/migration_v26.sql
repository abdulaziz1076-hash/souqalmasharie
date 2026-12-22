-- سوق المشاريع v2.6: المشرف يقدر يغير حالة البلاغات والشكاوي وطلبات الشركاء
-- (الحماية باقية: سياسات RLS تسمح للمشرف بس)
grant update on public.reports to authenticated;
grant update on public.partner_applications to authenticated;
notify pgrst, 'reload schema';
select 'v26 ok' as result;
