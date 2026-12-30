"""56: النسخة الإنجليزية. طلب كامل بالإنجليزي، والقاعدة تبقى عربي، والعربي ما يتغير"""
import json,os,re,sys,time
from harness import B,BASE,overflow
import psycopg2
db=psycopg2.connect(dbname=os.environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host=os.environ.get('PGHOST','/var/run/postgresql')); db.autocommit=True
def q(s,*a):
    c=db.cursor(); c.execute(s,a)
    try: return c.fetchall()
    except psycopg2.ProgrammingError: return None
b=B(); F=[]; N=str(int(time.time()))[-5:]
def ok(n,c,x=''):
    print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
def go(p,u,w=1500): p.goto(BASE+u); p.wait_for_timeout(w)
def user(em,lang='en',w=1280):
    p=b.page(w,900,w<700); go(p,'login?lang='+lang,900); p.fill('#em',em); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300); return p
AR=re.compile('[ء-ي]')
# بيانات
q("update stores set name_en='Sushi Crave',tagline_en='Creative Japanese dishes',day_cap=null,mode='open',hours='{}',delivers=true,delivery_fees='{\"أبوظبي\":15,\"دبي\":20}',delivery_plan='{}' where id=1")
q("update stores set hours=null,delivery_plan=null where id=1")
pid=str(q("select id from products where store_id=1 and is_available and option_groups='[]' and price is not null order by sort limit 1")[0][0])
q("update products set name_en='Tuna bucket',description_en='Fresh tuna with rice',stock=null,prep_days=0 where id=%s",pid); arn=q("select name from products where id=%s",pid)[0][0]
# 1) اختيار اللغة
c=b.page(390,844); go(c,''); ok('الافتراضي عربي',c.evaluate("()=>document.documentElement.dir+document.documentElement.lang")=='rtlar')
ok('زر English موجود',c.locator('.hdr [data-lang]').inner_text().strip()=='English'); c.click('.hdr [data-lang]'); c.wait_for_timeout(1800)
ok('تحولت إنجليزي',c.evaluate("()=>document.documentElement.dir+document.documentElement.lang")=='ltren'); ok('عنوان الصفحة',c.title().startswith('Souq Almasharie'),c.title())
ok('ما حملت ملفات العربي',c.evaluate("()=>!performance.getEntriesByType('resource').some(r=>/assets\\/js\\/(core|pages)/.test(r.name))"))
go(c,'store/'+q('select slug from stores where id=1')[0][0]); t=c.inner_text('#app'); ok('اسم المتجر الإنجليزي','Sushi Crave' in t and 'Creative Japanese dishes' in t); ok('اسم المنتج الإنجليزي','Tuna bucket' in t)
go(c,'market?q=tuna+bucket'); ok('البحث بالاسم الإنجليزي','Tuna bucket' in c.inner_text('#app'),c.inner_text('#app')[:200])
go(c,'market?em=Abu+Dhabi'); ok('فلتر الإمارة من الرابط',c.locator('.pcard').count()>0)
go(c,'product/'+pid); t=c.inner_text('#app'); ok('وصف المنتج','Fresh tuna with rice' in t); er=lambda p:[x for x in p.errors if '404' not in x]; ok('بدون أخطاء',not er(c),er(c)[:2])
# 2) طلب كامل
c.click('.sticky-buy [data-buy]'); c.wait_for_timeout(600); go(c,'cart',2200)
c.check('input[name=f1][value=delivery]'); c.wait_for_timeout(500); c.select_option('#cem','Dubai'); c.wait_for_timeout(600); ok('سعر التوصيل لدبي','20' in c.inner_text('#app'))
c.fill('#cname','Sara '+N); c.fill('#cwa','05066'+N); c.fill('#carea','Marina, Tower 2'); c.check('[data-agree="1"]'); ok('ما فيه طفح في السلة',not overflow(c),overflow(c)); c.click('[data-send="1"]'); c.wait_for_timeout(2300)
o=q("select id,token,customer_emirate,items->0->>'name',number,delivery_fee from orders where customer_name=%s","Sara "+N)
ok('الطلب وصل والإمارة بالعربي في القاعدة',o and o[0][2]=='دبي',o); ok('اسم المنتج في الطلب عربي',o and o[0][3]==arn,o); oid,tok,_,_,num,fee=o[0]; ok('أجرة التوصيل',float(fee or 0)==20)
go(c,'track?t='+tok,2000); t=c.inner_text('#app'); ok('صفحة المتابعة إنجليزي','Waiting for the store to confirm' in t and not AR.search(t.replace(arn,'')),t[:300])
# 3) المتجر بالإنجليزي يعتذر بسبب جاهز
m=user('merchant@test.ae'); go(m,'dashboard/orders',2500); ok('اللوحة إنجليزي',m.locator('h1,h2').first.inner_text()=='Orders',m.locator('h1,h2').first.inner_text())
m.click(f'[data-act="decline"][data-o="{oid}"]'); m.wait_for_timeout(700); s=m.locator('.ovl'); ok('الأسباب إنجليزي','Out of stock' in s.inner_html())
s.locator('#rr').fill('Out of stock'); s.locator('#rf button.btn-bad').click(); m.wait_for_timeout(1500)
r=q('select status,decline_reason from orders where id=%s',oid)[0]; ok('السبب انحفظ بالعربي',r==('declined','خلصت الكمية'),r)
go(c,'track?t='+tok,1800); ok('العميل يشوف السبب بالإنجليزي','Out of stock' in c.inner_text('#app'))
c2=b.page(390,844); go(c2,'track?t='+tok,1800); t=c2.inner_text('#app'); ok('العميل بالعربي يشوفه عربي','خلصت الكمية' in t and 'Out of stock' not in t)
# 4) سند مصروف: التصنيف والطريقة عربي في القاعدة
go(m,'dashboard/finance',2500); m.get_by_role('tab',name='Vouchers').click(); m.wait_for_timeout(1200); m.get_by_role('button',name=re.compile('Payment voucher')).first.click(); m.wait_for_timeout(800)
m.select_option('#vc',label='Packaging'); m.fill('.ovl input[inputmode=decimal]','37.5'); x=m.locator('.ovl'); 
if x.locator('#vp').count(): x.locator('#vp').fill('Box shop')
x.locator('button.btn-p').last.click(); m.wait_for_timeout(1500)
r=q("select category,method from fin_entries where store_id=1 and kind='payment' and amount=37.5 order by id desc limit 1"); ok('السند انحفظ بالعربي',r and r[0][0]=='تغليف' and r[0][1] in ('كاش','تحويل بنكي','بطاقة','أخرى'),(r,x.inner_text()[-200:] if x.count() else ''))
ok('السند يطلع إنجليزي','Packaging' in m.inner_text('#view'))
# 5) الأسماء الإنجليزية من لوحة المتجر، والأصل ما يتغير
go(m,'dashboard/store',2000); ok('خانة الاسم الإنجليزي',m.input_value('#snE')=='Sushi Crave'); n0=q('select name,emirate,category from stores where id=1')[0]; ok('الاسم العربي ما تبدل في الخانة',m.input_value('#sn')==n0[0])
m.click('#sf .enb summary'); m.fill('#snE','Sushi Crave UAE'); m.click('#sf .btn-p'); m.wait_for_timeout(1500); ok('انحفظ الإنجليزي والعربي نفسه',q('select name_en,name,emirate,category from stores where id=1')[0]==('Sushi Crave UAE',)+n0,q('select name_en,name,emirate,category from stores where id=1'))
ok('اللوحة بدون أخطاء',not er(m),er(m)[:2])
# 6) تسجيل متجر جديد بالإنجليزي
e=f'en{N}@t.ae'; p=b.page(390,844); go(p,'signup?lang=en',1500); p.fill('#n','English Shop'); p.select_option('#c','gifts'); p.select_option('#e','Sharjah'); p.fill('#w','05077'+N); p.locator('form button.btn-p').click(); p.wait_for_timeout(900)
p.fill('#em',e); p.fill('#pw','password123'); p.locator('form button.btn-p').click(); p.wait_for_timeout(4500)
r=q("select s.emirate,s.name,u.raw_user_meta_data->>'lang' from stores s join auth.users u on u.id=s.owner_id where u.email=%s",e); ok('المتجر انفتح والإمارة بالعربي',r and r[0][0]=='الشارقة',(r,p.url,p.inner_text('body')[:200])); ok('لغة الإيميلات انحفظت',bool(r) and r[0][2]=='en',r)
# 7) التنبيه بلغة الجهاز
u=q("select owner_id from stores where id=1")[0][0]; q("delete from notify_queue"); q("delete from push_subs")
q("insert into push_subs(endpoint,p256dh,auth,user_id,lang) values('https://x/en','a','b',%s,'en'),('https://x/ar','a','b',%s,'ar')",u,u)
q("select public.notify('store','1','طلب جديد SQ-9','سالم · 60 درهم مع التوصيل','/dashboard/orders','t')")
r={x[0][-2:]:x[1:] for x in q('select endpoint,title,body from public.push_batch(10)')}; ok('تنبيه إنجليزي',r.get('en')==('New order SQ-9','سالم · AED 60 with delivery'),r); ok('تنبيه عربي مثل ما هو',r.get('ar')==('طلب جديد SQ-9','سالم · 60 درهم مع التوصيل'),r)
q("delete from push_subs")
# 8) العربي ما تغير، والصفحات العامة ما فيها طفح
for u in ('','market','merchants','partners','guide','terms','privacy','login','signup','blog','post/home-business-licenses-uae'):
    go(c,u,900); ok('إنجليزي بدون طفح '+(u or 'home'),not overflow(c),overflow(c)); go(c2,u,700); ok('عربي بدون طفح '+(u or 'home'),not overflow(c2),overflow(c2))
go(c,'post/home-business-licenses-uae'); ok('نص المقال','The federal legal framework' in c.inner_text('#app'))
c.click('.hdr [data-lang]'); c.wait_for_timeout(1500); ok('يرجع عربي بضغطة',c.evaluate("()=>document.documentElement.dir")=='rtl' and 'الإطار القانوني' in c.inner_text('#app'))
q('update stores set day_cap=null where id=1')
print('=== FAIL',len(F),F)
