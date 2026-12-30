"""59: خانة إنجليزي لكل نص يكتبه المتجر.
1) اللوحة: مطوية، وتنحفظ، والعربي وباقي البيانات ما تتغير  2) الزائر الإنجليزي يشوفها، والفاضي يطلع بالعربي، والزائر العربي ما يتغير عليه شي
3) مربوطة برقم المنتج والمتجر  4) الطلب ورسالته للمتجر بالعربي  5) علامة "ترجمة تلقائية"  6) الحماية في القاعدة
7) متجر ما استلمه صاحبه: العميل يعرف طريقة الطلب من صفحة المتجر والمنتج قبل السلة"""
import json,os,time,urllib.parse
from harness import B,BASE,overflow
import psycopg2
db=psycopg2.connect(dbname=os.environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host=os.environ.get('PGHOST','/var/run/postgresql')); db.autocommit=True
def q(s,*a):
    c=db.cursor(); c.execute(s,a or None)
    try: return c.fetchall()
    except psycopg2.ProgrammingError: return None
b=B(); F=[]; N=str(int(time.time()))[-5:]
def ok(n,c,x=''):
    print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
def go(p,u,w=1900): p.goto(BASE+u); p.wait_for_timeout(w)
def anon(lang='en',w=390):
    p=b.page(w,844,w<700); go(p,'?lang='+lang,900); return p
def user(em,lang='ar',w=390):
    p=b.page(w,844,w<700); go(p,'login?lang='+lang,900); p.fill('#em',em); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300); return p
row=lambda t,i: q(f'select to_jsonb(x) from {t} x where id=%s',i)[0][0]
EN={'en','en_auto','name_en','tagline_en','description_en','updated_at'}
def same(n,t,i,old):
    new=row(t,i); d={k:(old[k],new[k]) for k in old if k not in EN and old[k]!=new[k]}; ok(n,not d,d)
txt=lambda p:p.inner_text('body')
def bad(f,*a):
    try: q(f,*a); return False
    except psycopg2.Error: return True

# ==== بيانات المتجر 1 ====
AR=dict(tagline='سوشي يومي',about='نبذة عربية عن المتجر',area='حي النخيل',notice='رسالة عربية للعملاء',pickup_note='من العصر لليل',delivery_note='نتصل قبل نوصل',pay_note='التحويل قبل التجهيز',prep_time='يوم كامل',deposit_note='عربون ثلاثين بالمية',return_terms='بتغليفه الأصلي',policy_cancel='الإلغاء قبل التجهيز بيوم',policy_return='صور المنتج وكلمنا')
q("set session_replication_role=replica")
q("update stores set name_en=null,tagline_en=null,en='{}',en_auto='{}',"+','.join(k+'=%s' for k in AR)+""",return_ok=true,return_days=3,pay_methods='{cod}',mode='open',hours=null,status='active',min_order=null,day_cap=null,delivers=true,pickup=true,fee_amount=null,
  delivery_fees='{"دبي":20,"العين":30}',delivery_plan='{"دبي":{"m":"co","co":"سهم السريع","a":1,"b":2},"العين":{"m":"self","d":[0,1,2,3,4,5,6]}}',delivery_emirates='{دبي,أبوظبي}' where id=1""",*AR.values())
q("delete from store_locations where store_id=1"); q("insert into store_locations(store_id,lat,lng,note,is_public) values(1,25.2,55.3,'جنب المسجد الكبير',true)")
def prod(name,sec):
    return q("""insert into products(store_id,name,section,description,price,images,is_available,ingredients,option_groups,option_name,option_values) values(1,%s,%s,'وصف عربي طويل للمنتج التجريبي',45,'{assets/legacy/p2-1.webp}',true,'رز وسلمون طازج',
     '[{"n":"نوع الصوص","v":["حار جدا","عادي جدا"]},{"n":"قياس الصحن","v":["صغير جدا","كبير جدا"],"p":{"صغير جدا":45,"كبير جدا":60}}]','نوع الصوص','{"حار جدا","عادي جدا","صغير جدا","كبير جدا"}') returning id::text""",name,sec)[0][0]
pid=prod('صحن '+N,'أطباق خاصة'); p2=prod('صحن ثاني '+N,'أطباق خاصة'); sl=q('select slug from stores where id=1')[0][0]

# ==== 1 اللوحة ====
m=user('merchant@test.ae')
def panel(tab,vals,name):
    o=row('stores',1); go(m,'dashboard/'+tab,2500); f=m.locator('#view .enb'); ok(f'1: {name}: زر واحد ومطوي',f.count()==1 and f.get_attribute('open') is None and not m.locator('#view [data-ek]').first.is_visible(),f.count())
    f.locator('summary').click(); m.wait_for_timeout(200)
    for k,v in vals.items(): m.fill(f'[data-ek="{k}"]',v)
    ok(f'1: {name}: بدون طفح',not overflow(m),overflow(m)); m.locator('#view .savebar .btn-p').click(); m.wait_for_timeout(1900); same(f'1: {name}: العربي والبيانات ما تغيرت','stores',1,o)
    er=[m.inner_text(x) for x in ('#oerr','#serr') if m.locator(x).count()]; ok(f'1: {name}: انحفظ بدون خطأ',not any(er),er)
S1={'name':'Crave House','tagline':'Daily sushi','about':'About us in English','area':'Palm District'}; panel('store',S1,'بيانات المتجر')
S2={'pickup_note':'From afternoon to night','delivery_note':'We call before arriving','loc_note':'Next to the big mosque','co:سهم السريع':'Fast Arrow'}; panel('delivery',S2,'التوصيل')
S3={'pay_note':'Transfer before we start','prep_time':'One full day','deposit_note':'Thirty percent deposit','policy_cancel':'Cancel a day before','return_terms':'In original packaging','policy_return':'Take photos and message us'}; panel('policies',S3,'الدفع والسياسات')
S4={'notice':'English notice for customers'}; panel('status',S4,'الحالة')
s=row('stores',1); w={**{k:v for d in (S1,S2,S3,S4) for k,v in d.items() if ':' not in k and k not in ('name','tagline','loc_note')},'co':{'سهم السريع':'Fast Arrow'}}
ok('1: كل النماذج انحفظت مع بعض',s['en']==w and s['name_en']=='Crave House' and s['tagline_en']=='Daily sushi',s['en']); ok('1: وصف المكان في جدول الموقع',q('select note,note_en from store_locations where store_id=1')==[('جنب المسجد الكبير','Next to the big mosque')])
go(m,'dashboard/policies',2300); m.locator('.enb summary').click(); m.fill('#en_pay_note','IBAN 1234 5678 9012'); m.locator('#view .savebar .btn-p').click(); m.wait_for_timeout(1200); ok('1: رقم الحساب ممنوع بالإنجليزي بعد','شيل رقم الحساب' in m.inner_text('#oerr') and row('stores',1)['en']['pay_note']==S3['pay_note'])
o=row('products',pid); go(m,'dashboard/products',2600); m.locator(f'[data-ed="{pid}"]').first.click(); m.wait_for_timeout(900); f=m.locator('.ovl .enb'); ok('1: المنتج: زر واحد ومطوي',f.count()==1 and f.get_attribute('open') is None,f.count()); f.locator('summary').click()
P1={'name':'Dish '+N,'description':'English description','section':'Special plates','ingredients':'Rice and fresh salmon','opts:نوع الصوص':'Sauce','opts:حار جدا':'Extra hot','opts:قياس الصحن':'Plate size','opts:كبير جدا':'Very large'}
for k,v in P1.items(): m.fill(f'.ovl [data-ek="{k}"]',v)
ok('1: المنتج: بدون طفح',not overflow(m),overflow(m)); m.click('#psave'); m.wait_for_timeout(1700); same('1: المنتج: العربي والخيارات والأسعار ما تغيرت','products',pid,o); r=row('products',pid)
ok('1: المنتج: انحفظ',r['en']=={'section':'Special plates','ingredients':'Rice and fresh salmon','opts':{'نوع الصوص':'Sauce','حار جدا':'Extra hot','قياس الصحن':'Plate size','كبير جدا':'Very large'}} and r['name_en']=='Dish '+N and r['description_en']=='English description',r['en'])

# ==== 2 الزائر ====
c=anon(); go(c,'store/'+sl,2300); t=txt(c)
for k,v in {**S1,**S2,**S3,**S4}.items():
    ok('2: صفحة المتجر: '+k,v in t)
left=[x for x in list(AR.values())+['سهم السريع','جنب المسجد الكبير'] if x in t]; ok('2: ما بقى عربي من نصوص المتجر',not left,left)
z=c.locator('#secs').inner_text() if c.locator('#secs').count() else ''; ok('2: القسم زر واحد بالإنجليزي',z.count('Special plates')==1 and 'أطباق خاصة' not in z,z); c.locator('[data-sec="أطباق خاصة"]').click(); c.wait_for_timeout(400); t=c.inner_text('#prods'); ok('2: القسم يجمع المترجم وغيره','Dish '+N in t and 'صحن ثاني '+N in t,t[:200]); ok('2: بدون طفح',not overflow(c),overflow(c))
go(c,'product/'+pid,2200); t=txt(c); miss=[v for v in P1.values() if v not in t]; ok('2: صفحة المنتج كلها بالإنجليزي',not miss,miss); ok('2: الفاضي يطلع بالعربي','عادي جدا' in t and 'صغير جدا' in t)
go(c,'product/'+p2,2000); t=txt(c); ok('3: منتج ثاني بنفس الكلام ما ياخذ ترجمة غيره','حار جدا' in t and 'Extra hot' not in t and 'رز وسلمون' in t)
a=anon('ar'); go(a,'store/'+sl,2000); t=txt(a); lk=[v for v in {**S1,**S2,**S3,**S4}.values() if v in t]; ok('2: الزائر العربي ما يشوف الإنجليزي',not lk and all(v in t for k,v in AR.items()),(lk,[v for v in AR.values() if v not in t])); go(a,'product/'+pid,1900); t=txt(a); ok('2: وفي المنتج',not [v for v in P1.values() if v in t] and 'حار جدا' in t)

# ==== 4 الطلب ====
go(c,'product/'+pid,2000); c.click('[data-opt="حار جدا"]'); c.click('[data-opt="كبير جدا"]'); c.fill('#pnote','No wasabi'); c.locator('[data-buy] >> visible=true').first.click(); c.wait_for_timeout(700); ok('4: نافذة السلة بالإنجليزي','Sauce: Extra hot · Plate size: Very large' in c.inner_text('.ovl'),c.inner_text('.ovl')[:200])
go(c,'cart',2300); t=txt(c); ok('4: السلة بالإنجليزي','Sauce: Extra hot · Plate size: Very large' in t and 'Dish '+N in t,t[:400]); ok('4: ملاحظة المنتج باسمه العربي',c.input_value('#n1')==f'صحن {N}: No wasabi',c.input_value('#n1'))
c.check('input[name=f1][value=pickup]'); c.wait_for_timeout(500); c.fill('#cname','En '+N); c.fill('#cwa','05099'+N); c.check('[data-agree="1"]'); c.click('[data-send="1"]'); c.wait_for_timeout(2600)
o=q("select items->0->>'name',items->0->>'opt',(items->0->>'price')::float,token,id::text from orders where customer_name=%s",'En '+N); ok('4: الطلب في القاعدة بالعربي',bool(o) and o[0][:3]==('صحن '+N,'نوع الصوص: حار جدا · قياس الصحن: كبير جدا',60.0),(o,txt(c)[-300:]))
h=c.evaluate("()=>[...document.querySelectorAll('.ovl a[href*=\"wa.me\"],.ovl a[href*=\"whatsapp\"]')].map(e=>decodeURIComponent(e.href))"); ok('4: رسالة الواتساب للمتجر: المنتج وخياره بالعربي',h and 'صحن '+N+' (نوع الصوص: حار جدا · قياس الصحن: كبير جدا)' in h[0].replace('+',' '),h)
q("update orders set status='confirmed',confirmed_at=now(),due_at=now()+interval '1 day' where id=%s",o[0][4]); go(c,'track?t='+o[0][3],2300); c.evaluate("()=>document.querySelectorAll('details').forEach(d=>d.open=true)"); t=txt(c); ok('4: التتبع بالإنجليزي','Sauce: Extra hot · Plate size: Very large' in t and 'Dish '+N in t and 'Next to the big mosque' in t and S3['policy_cancel'] in t,[l for l in t.split('\n') if 'Dish' in l or 'cancel' in l.lower()])
q("update orders set fulfillment='delivery',delivery_info='{\"m\":\"co\",\"co\":\"سهم السريع\",\"a\":1,\"b\":2}',status='delivered',delivered_at=now() where id=%s",o[0][4]); go(c,'track?t='+o[0][3],2300); c.evaluate("()=>document.querySelectorAll('details').forEach(d=>d.open=true)"); t=txt(c); ok('4: شروط الإرجاع في التتبع',S3['return_terms'] in t and AR['return_terms'] not in t,[l for l in t.split('\n') if 'return' in l.lower()])
q("update orders set status='out',delivered_at=null where id=%s",o[0][4]); go(c,'track?t='+o[0][3],2300); t=txt(c); ok('4: شركة التوصيل في التتبع','Fast Arrow' in t and 'سهم السريع' not in t,[l for l in t.split('\n') if 'سهم' in l])
go(m,'dashboard/orders',2600); m.locator('[data-t="active"]').click(); m.wait_for_timeout(1400); t=txt(m); ok('4: المتجر يشوف طلبه بالعربي','حار جدا' in t and 'Extra hot' not in t and 'Dish '+N not in t)

# ==== 5 الترجمة التلقائية، والحفظ من لوحة إنجليزي ====
q("update products set en_auto='{name,section,\"opts:حار جدا\"}',name_en='Gifts' where id=%s",pid); q("update stores set en_auto='{about,area}',en=en||'{\"area\":\"Cash\"}' where id=1")
e=user('merchant@test.ae','en'); go(e,'dashboard/products',2600); o=row('products',pid); e.locator(f'[data-ed="{pid}"]').first.click(); e.wait_for_timeout(900); e.locator('.ovl .enb summary').click(); g=e.locator('.ovl [data-eauto]'); ok('5: العلامة على خاناتها بس',g.count()==3 and 'auto' in g.first.inner_text().lower(),g.count())
e.fill('.ovl [data-ek="section"]','My plates'); e.click('#psave'); e.wait_for_timeout(1700); r=row('products',pid); same('5: لوحة إنجليزي: العربي ما تغير','products',pid,o); ok('5: العلامة تنشال من اللي تعدل بس',sorted(r['en_auto'])==sorted(['name','opts:حار جدا']) and r['en']['section']=='My plates',r['en_auto']); ok('5: الإنجليزي ما ينقلب عربي',r['name_en']=='Gifts',r['name_en'])
o=row('stores',1); go(e,'dashboard/store',2500); e.locator('#view .savebar .btn-p').click(); e.wait_for_timeout(1700); r=row('stores',1); d={k:(o[k],r[k]) for k in o if k!='updated_at' and o[k]!=r[k]}; ok('5: حفظ بدون تعديل ما يغير ولا خانة',not d,d)

# ==== 6 القاعدة ====
q("set session_replication_role=origin")
ok('6: خانة مب معروفة تنرفض',bad("update stores set en='{\"whatsapp\":\"1\"}' where id=1")); ok('6: نص طويل ينرفض',bad("update stores set en=jsonb_build_object('notice',repeat('x',201)) where id=1")); ok('6: رقم حساب ينرفض',bad("update stores set en='{\"pay_note\":\"AE12 3456 7890\"}' where id=1")); ok('6: نوع غلط ينرفض',bad("update products set en='{\"opts\":{\"a\":{}}}' where id=%s",pid) and bad("update products set en='[]' where id=%s",pid))
q("update store_locations set is_public=false where store_id=1"); d=json.dumps(q("select store_page(p_id=>1)")[0][0],ensure_ascii=False); ok('6: الموقع المخفي ما يطلع وصفه','big mosque' not in d and 'جنب المسجد' not in d)
# موظف معه "الطلبات" بس: رسالة العملاء بس
u=q("select id::text,email from auth.users where email like 'gift%%' or email='customer@test.ae' limit 1"); u=u or q("insert into auth.users(email,encrypted_password,raw_user_meta_data,email_confirmed_at) select %s,encrypted_password,'{}',now() from auth.users where email='merchant@test.ae' returning id::text,email",f'st{N}@t.ae'); uid=u[0][0]
def as_staff(sql):
    c=db.cursor(); c.execute('begin'); 
    try:
        c.execute("select set_config('request.jwt.claims',%s,true),set_config('request.jwt.claim.sub',%s,true)",(json.dumps({'sub':uid,'role':'authenticated'}),uid)); c.execute('set local role authenticated'); c.execute(sql); n=c.rowcount; c.execute('commit'); return n
    except psycopg2.Error as x: c.execute('rollback'); return str(x)[:80]
try:
    q("insert into staff(scope,store_id,user_id,email,name,status,perms) values('store',1,%s,%s,'موظف','active','{orders}')",uid,u[0][1])
    x=as_staff("update stores set en=en||'{\"notice\":\"Staff notice\"}' where id=1"); ok('6: موظف الطلبات يعدل الرسالة الإنجليزي',x==1,x); x=as_staff("update stores set en=en||'{\"about\":\"hack\"}' where id=1"); ok('6: وما يعدل غيرها','not_allowed' in str(x),x)
except psycopg2.Error as x: ok('6: موظف الطلبات',False,str(x)[:200])
q("delete from staff where user_id=%s",uid); q("update stores set name_en=null,tagline_en=null,en='{}',en_auto='{}' where id=1"); q("delete from store_locations where store_id=1")
# ==== 7 طريقة الطلب قبل السلة ====
q("set session_replication_role=replica"); us,usl=q("select id,slug from stores where owner_id is null and coalesce(whatsapp,'')<>'' and status='active' and exists(select 1 from products p where p.store_id=stores.id and p.is_available) limit 1")[0]; up=q("select id::text from products where store_id=%s and is_available limit 1",us)[0][0]; w0=q("select whatsapp,instagram from stores where id=%s",us)[0]
via=lambda p:p.locator('[data-via]').all_inner_texts()
AW='هذا المتجر يستقبل طلباته على الواتساب للحين. نجهز لك الرسالة وأنت ترسلها.'; EW='This store takes orders on WhatsApp for now. We prepare the message and you send it.'
for p,t,n in ((a,AW,'عربي'),(c,EW,'إنجليزي')):
    for u in ('store/'+usl,'product/'+up): go(p,u); z=via(p); ok(f'7: {n}: {u.split("/")[0]}',len(z)==1 and z[0].strip()==t and not overflow(p),(z,overflow(p)))
    ok(f'7: {n}: متجر مستلم ما يطلع عنده',all((go(p,u),not via(p))[1] for u in ('store/'+sl,'product/'+pid)))
q("update stores set whatsapp=null,instagram='shop.test' where id=%s",us); go(a,'product/'+up); go(c,'store/'+usl); ok('7: بدون واتساب: اسم قناته',via(a) and 'على الانستا للحين' in via(a)[0] and via(c) and 'on Instagram for now' in via(c)[0],(via(a),via(c)))
q("update stores set owner_id=gen_random_uuid() where id=%s",us); go(a,'product/'+up); go(c,'store/'+usl); ok('7: يختفي لما صاحبه يستلمه',not via(a) and not via(c)); q("update stores set owner_id=null,whatsapp=%s,instagram=%s where id=%s",*w0,us)
er=lambda p:[x for x in p.errors if '404' not in x]
for n,p in (('المتجر',m),('المتجر إنجليزي',e),('العميل',c),('العميل عربي',a)): ok('بدون أخطاء: '+n,not er(p),er(p)[:2])
print('=== FAIL',len(F),F)
