-- =====================================================================
--  تركيب النسخة الجديدة على قاعدة النسخة الأصلية (xyepcwptfihnztgghimx)
--
--  وش يسوي هذا الجزء:
--  1) ينقل جداول ودوال النسخة الأولى كلها إلى مجلد اسمه v1 داخل نفس القاعدة.
--     ما ينحذف أي صف. البيانات القديمة تبقى محفوظة في v1، ومخفية عن الموقع.
--  2) يوقف المهام المجدولة القديمة (حذف التجارب المنتهية وإغلاق التذاكر)
--     لأنها مكتوبة للجداول القديمة.
--  3) يشيل قواعد التخزين القديمة، ويرجّع مجلد الرخص خاص (كان عام).
--  الحسابات (الإيميلات وكلمات المرور) ما تتغير، فكل واحد يدخل بحسابه القديم.
--
--  للرجوع للنسخة القديمة لاحقاً: انقل الجداول من v1 إلى public (موجود في README).
--  آمن تعيد تشغيل الملف كامل: إذا لقى النسخة الجديدة مركبة، يتخطى النقل.
-- =====================================================================

create schema if not exists v1;
revoke all on schema v1 from public, anon, authenticated;

do $$
declare r record; v_new boolean := to_regclass('public.stores') is null;
begin
  if not v_new then
    raise notice 'النسخة الجديدة موجودة من قبل، ما ننقل شي';
    return;
  end if;

  -- الجداول والعروض (views)
  for r in
    select c.relname, c.relkind from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r','p','v','m','f')
      and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype = 'e')
  loop
    if to_regclass('v1.' || quote_ident(r.relname)) is not null then
      execute format('alter table v1.%I rename to %I', r.relname, r.relname || '_old_' || to_char(now(), 'YYYYMMDDHH24MISS'));
    end if;
    if r.relkind = 'v' then execute format('alter view public.%I set schema v1', r.relname);
    elsif r.relkind = 'm' then execute format('alter materialized view public.%I set schema v1', r.relname);
    elsif r.relkind = 'f' then execute format('alter foreign table public.%I set schema v1', r.relname);
    else execute format('alter table public.%I set schema v1', r.relname);
    end if;
  end loop;

  -- التسلسلات المستقلة (اللي مو تابعة لجدول)
  for r in
    select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'S'
      and not exists (select 1 from pg_depend d where d.objid = c.oid and d.deptype in ('a','i','e'))
  loop
    execute format('alter sequence public.%I set schema v1', r.relname);
  end loop;

  -- الدوال
  for r in
    select p.oid, p.proname, pg_get_function_identity_arguments(p.oid) as args, p.prokind
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
  loop
    execute format('alter %s public.%I(%s) set schema v1',
      case r.prokind when 'p' then 'procedure' when 'a' then 'aggregate' else 'function' end, r.proname, r.args);
  end loop;

  -- الأنواع (enum وغيرها) اللي مو تابعة لجدول
  for r in
    select t.typname from pg_type t join pg_namespace n on n.oid = t.typnamespace
    where n.nspname = 'public' and t.typtype in ('e','d','c') and (t.typrelid = 0 or (select relkind from pg_class where oid = t.typrelid) = 'c')
      and not exists (select 1 from pg_depend d where d.objid = t.oid and d.deptype = 'e')
  loop
    execute format('alter type public.%I set schema v1', r.typname);
  end loop;

  raise notice 'نقلنا النسخة الأولى إلى v1';
end $$;

-- التسجيل التلقائي القديم على جدول الحسابات (كان ينشئ مشروع في الجداول القديمة)
do $$ begin
  execute 'drop trigger if exists on_auth_user_confirmed on auth.users';
exception when others then raise notice 'ما قدرنا نشيل on_auth_user_confirmed: %', sqlerrm;
end $$;

-- المهام المجدولة القديمة
do $$ begin
  if exists (select 1 from pg_namespace where nspname = 'cron') then
    perform cron.unschedule(jobid) from cron.job where jobname in ('delete-expired-trials', 'close-stale-tickets');
  end if;
exception when others then raise notice 'cron: %', sqlerrm;
end $$;

-- قواعد التخزين القديمة (قواعد بس، الملفات نفسها تبقى)
do $$ declare r record; begin
  for r in select policyname from pg_policies where schemaname = 'storage' and tablename = 'objects'
           and policyname not in ('media_read','media_write','media_update','media_delete','licenses_write','licenses_read')
  loop execute format('drop policy if exists %I on storage.objects', r.policyname); end loop;
exception when others then raise notice 'storage policies: %', sqlerrm;
end $$;
