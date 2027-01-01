#!/bin/bash
# يبني قاعدة اختبار نظيفة من supabase/install_original.sql، ويشغل نسخة محلية من الموقع، ويجرب المسار الأساسي كامل.
# ما يلمس القاعدة الحية ولا الموقع الحي. التشغيل: bash tests/run.sh
set -u; cd "$(dirname "$0")"; node ../tools/en/build.mjs --check || { echo "النسخة الإنجليزية قديمة أو ناقصها ترجمة: شغّل node tools/en/build.mjs"; exit 1; }; DB=souq3; P="psql -q -d $DB -v ON_ERROR_STOP=1"; export DB AUTOCONFIRM=1; W=$(mktemp -d)
dropdb --if-exists --force $DB 2>/dev/null; createdb $DB || exit 1
$P -f base.sql >/dev/null 2>&1 || { echo "ما انبنت الأساسيات"; exit 1; }
# بدايل محلية للأشياء اللي ما توجد إلا في Supabase
$P >/dev/null <<'S' || exit 1
create schema if not exists net; create or replace function net.http_post(url text, body jsonb default '{}', params jsonb default '{}', headers jsonb default '{}', timeout_milliseconds int default 5000) returns bigint language sql as $$ select 1::bigint $$;
create table if not exists net._http_response(id bigint, status_code int, content text, error_msg text);
create table if not exists auth.mfa_factors(id uuid primary key default gen_random_uuid(), user_id uuid references auth.users(id) on delete cascade, friendly_name text, factor_type text default 'totp', status text default 'unverified', created_at timestamptz default now());
create schema if not exists extensions; alter extension pgcrypto set schema extensions; grant usage on schema extensions to public;
S
psql -q -d $DB -c "alter database $DB set search_path = public, extensions"
sed -E 's/^create extension if not exists pg_net;/-- &/' ../supabase/install_original.sql > $W/install.sql
$P -f $W/install.sql > $W/install.log 2>&1 || { echo "ملف القاعدة ما ركب:"; grep -A3 ERROR $W/install.log | head; exit 1; }
# آخر تحديث لازم يشتغل مرة ثانية بدون خطأ
L=$(ls ../supabase/update_v*.sql | sed -E 's/.*update_v([0-9]+)\.sql/\1 &/' | awk '{k=$1; if (k>=100) k=k/10; print k, $2}' | sort -n | tail -1 | cut -d' ' -f2)
$P -f "$L" > $W/again.log 2>&1 || { echo "إعادة $L فشلت:"; grep -A3 ERROR $W/again.log | head; exit 1; }
echo "القاعدة ركبت، و$(basename "$L") انعاد بدون خطأ"
$P >/dev/null -f seed.sql || exit 1
cp -r ../site $W/site; python3 gateway.py $W/site 8801 > $W/gw.log 2>&1 & G=$!; trap 'kill $G 2>/dev/null; rm -rf $W anon.txt' EXIT; sleep 3; head -1 $W/gw.log | awk '{print $2}' > anon.txt
K=$(cat anon.txt); sed -i -E "s#https://[a-z]+\.supabase\.co/rest#http://127.0.0.1:8801/rest#; s#K='eyJ[^']+'#K='$K'#" $W/site/*.html
# e2e أول دايماً: هو اللي يسوي حسابات التجربة
S="${*:-v502_test v52_test v53_test v54_test v55_test v56_test v57_test v58_test v59_test v60_test v61_test v62_test v63_test}"; F=0; for t in e2e ${S//e2e/}; do
  timeout 600 python3 $t.py > $W/$t.log 2>&1; if { [ $t = e2e ] && grep -q '^ERRORS \[\]' $W/$t.log; } || grep -q '^=== FAIL 0' $W/$t.log; then echo "✓ $t"; else echo "✗ $t"; grep -E '^FAIL|^ERR|SQLERR|Error' $W/$t.log | cut -c1-600 | head -20; tail -3 $W/$t.log | cut -c1-300; F=1; fi
done; exit $F
