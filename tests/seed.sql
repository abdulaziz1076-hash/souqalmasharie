-- بيانات تجربة للاختبار المحلي بس
create or replace function public.admin_requires_mfa() returns boolean language sql immutable as $$ select false $$;
set session_replication_role = replica;
update products set option_name='النوع', option_values=array['حار','عادي'], option_groups='[{"n":"النوع","v":["حار","عادي"]}]', ingredients='تيمبورا روبيان، رز، صوص حار، جبن', allergens=array['seafood','wheat','milk'], stock=10 where name='تمبورا باك';
update products set old_price=35 where name='سوب رامن'; update products set prep_days=1 where name='كيكة سوشي';
update stores set fee_amount=15, free_over=150, pickup=true, policy_cancel='تقدر تلغي قبل ما نأكد الطلب.', delivery_emirates=array['أبوظبي'] where id=1;
