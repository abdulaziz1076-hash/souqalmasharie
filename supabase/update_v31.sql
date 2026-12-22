-- v31: دليل الشركاء للمسجلين بس (الزائر ما يقدر يقراه)
drop policy if exists partners_public on public.partners;
create policy partners_public on public.partners for select to authenticated using (is_active or public.is_admin());
revoke select on public.partners from anon;
select 'v31 ok' as result, (select count(*) from pg_policies where tablename='partners' and policyname='partners_public' and roles = '{authenticated}') as policy_ok;
