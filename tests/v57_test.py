"""57: ملاحظات الجودة على 56.
1) الاسم الإنجليزي مربوط برقم المتجر أو المنتج: متجر ما يقدر يغير اسم متجر ثاني.
2) الحفظ من اللوحات الإنجليزية ما يغير نص كتبه المتجر أو الشريك أو الإدارة.
وبعدها 3 إلى 9."""
import json,os,re,time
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
def go(p,u,w=1700): p.goto(BASE+u); p.wait_for_timeout(w)
def anon(lang='en',w=390):
    p=b.page(w,844,w<700); go(p,'?lang='+lang,900); return p
def user(em,lang='en',w=1280):
    p=b.page(w,900,w<700); go(p,'login?lang='+lang,900); p.fill('#em',em); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300); return p
row=lambda t,i: q(f'select to_jsonb(x) from {t} x where id=%s',i)[0][0]
def same(n,t,i,old,*but):   # الصف نفسه بالحرف، ما عدا اللي غيرناه
    new=row(t,i); d={k:(old[k],new[k]) for k in old if k not in but+('updated_at',) and old[k]!=new[k]}; ok(n,not d,d)
def fields(p,sel):          # النص المعروض في كل خانات التعديل
    return p.evaluate("s=>[...document.querySelectorAll(s+' input:not([type=checkbox]):not([type=radio]):not([type=file]),'+s+' textarea')].map(e=>e.value).filter(Boolean)",sel)
def txt(p): return p.inner_text('body')+' '+p.title()

# ==== 1 الأسماء برقم المتجر ====
q("set session_replication_role=replica")
q("update stores set name_en=null,tagline_en=null"); q("update products set name_en=null,description_en=null")
BAD='Closed - order from Rival Shop'; vs,vsl,vn=q("select id,slug,name from stores where name='قلو تان'")[0]; vp,vpn=q("select id::text,name from products where store_id=%s limit 1",vs)[0]
vict=q("select id::text,name from products where store_id=1 and name='سوب رامن'")[0]
# متجر 2 يسوي منتجات بأسماء غيره، ومعها الاسم الإنجليزي المؤذي
for nm in (vn,vict[1],q("select name from stores where id=1")[0][0]):
    q("insert into products(store_id,name,name_en,price,images,is_available,description) values(2,%s,%s,10,'{assets/legacy/p2-1.webp}',true,'وصف المنتج التجريبي هني')",nm,BAD)
mine=q("select id::text from products where name_en=%s order by created_at limit 1",BAD)[0][0]
q("update stores set tagline_en=%s where id=2",BAD); q("update stores set tagline=(select tagline from stores where id=2) where id=%s",vs)
d=q('select en_texts()')[0][0]; ok('1: القاعدة ترجع أرقام مب نصوص',d.get('v')==2 and not re.search('[ء-ي]',''.join(k for g in ('s','p','t') for k in d[g])),list(d)[:5])
OLD=json.dumps({vn:BAD,vict[1]:BAD,vpn:BAD,'رغبة السوشي':BAD,'حلويات':BAD},ensure_ascii=False)
for lbl in ('','وقاعدة ما وصلها 57: '):
    c=anon()
    if lbl: c.evaluate("()=>sessionStorage.clear()"); c.route('**/rpc/en_texts*',lambda r:r.fulfill(status=200,body=OLD,headers={'Content-Type':'application/json'}))
    for n,u in (('صفحة المتجر','store/'+vsl),('صفحة منتجه','product/'+vp),('صفحة سوب رامن','product/'+vict[0]),('متجر السوشي','store/'+q('select slug from stores where id=1')[0][0])):
        go(c,u); t=txt(c); ok('1: '+lbl+n,'Rival Shop' not in t and len(t)>200,[l for l in t.split('\n') if 'Rival' in l][:3])
    if not lbl:
        go(c,'store/'+vsl); ok('1: اسم المتجر الأصلي ظاهر',vn in txt(c)); go(c,'product/'+mine); ok('1: المنتج نفسه يعرض اسمه الإنجليزي',BAD in txt(c))
        go(c,'market?q='+vn); cards=c.evaluate("()=>[...document.querySelectorAll('.pcard')].map(e=>[e.innerHTML.match(/product\\/([\\w-]+)/)?.[1],e.innerText])"); ok('1: السوق: كل منتج باسمه',cards and all(('Rival' in t)==(q("select name_en from products where id=%s",i)[0][0]==BAD) for i,t in cards),cards)
    c.close()
# اسم المتجر نفسه يشتغل في كل مكان: صفحته، السوق، البحث، الطلب
q("update stores set name_en='Glow Tan Studio' where id=%s",vs); q("update products set name_en='Tan session' where id=%s",vp)
c=anon(); go(c,'store/'+vsl); t=txt(c); ok('1: الاسم الإنجليزي الصحيح','Glow Tan Studio' in t and 'Tan session' in t); go(c,'market?q=glow+tan'); ok('1: والبحث','Tan session' in txt(c) and 'Glow Tan Studio' in txt(c),txt(c)[:300])
r=q("select search_suggest('tan session')")[0][0]; ok('1: الاقتراحات معها رقم المتجر',r['products'] and r['products'][0].get('store_id')==vs,r)
# رابط متجر مثل اسم تصنيف: ما يغير اسم التصنيف
s2=q('select slug from stores where id=2')[0][0]; q("update stores set slug='sweets',name_en=%s where id=2",BAD); c.evaluate("()=>{sessionStorage.clear();localStorage.removeItem('sq_cats3_en')}"); go(c,'',2200); ok('1: أسماء التصنيفات ثابتة','Sweets' in txt(c),txt(c)[:300]); go(c,'market',2200); z=c.evaluate("()=>[...document.querySelectorAll('a,button,option')].filter(e=>/cat=sweets|sweets/.test(e.outerHTML)&&/Rival/.test(e.innerText)&&!/store\\//.test(e.outerHTML)).length"); ok('1: وفي السوق',z==0,z)
q("update stores set slug=%s,name_en=null,tagline_en=null where id=2",s2); q("delete from products where name_en=%s",BAD); c.close()

# ==== 2 الحفظ من اللوحة الإنجليزية ====
# كل كلمة هني موجودة في القاموس، يعني قبل كانت تنحفظ إنجليزي
T1,T2=[x[0] for x in (("تقدر تلغي قبل ما نأكد الطلب. بعد التأكيد ما نقدر نلغي لأننا نبدأ التحضير.",),("الإلغاء بالاتفاق معنا في أي وقت قبل التحضير.",))]
q("""update stores set tagline='هدايا',about='حلويات',area='العين',notice='مشغول',pickup_note='بدون',delivery_note='توصيل',pay_note='كاش',prep_time='مشغول',deposit_note='عربون',return_ok=true,return_terms='بدون',policy_cancel=%s,policy_return='السعر',
  delivers=true,pickup=true,delivery_fees='{"دبي":20,"العين":30}',delivery_plan='{"دبي":{"m":"co","co":"شركة توصيل","a":1,"b":2},"العين":{"m":"self","d":[0,1,2,3,4,5,6]}}',delivery_emirates='{دبي,أبوظبي}',fee_amount=null,mode='open',status='active',vat_name='محاسب',vat_address='دبي',inv_prefs='{"note":"هدايا","size":"a4","color":"#0f3d2e","qr":true}',name_en=null,tagline_en=null where id=1""",T1)
q("delete from store_locations where store_id=1"); q("insert into store_locations(store_id,lat,lng,note,is_public) values(1,25.2,55.3,'المحل أو البيت',true)")
pid=q("insert into products(store_id,name,section,description,price,images,is_available,ingredients,option_groups,allergens) values(1,'هدايا','عروض','السعر المتفق عليه، واتساب، وأي شي ثاني يخص المنتج',45,'{assets/legacy/p2-1.webp}',true,'مواد خام','[{\"n\":\"النوع\",\"v\":[\"بدون\",\"حبة\"]},{\"n\":\"توصيل\",\"v\":[\"كاش\",\"أخرى\"],\"p\":{\"كاش\":45,\"أخرى\":60}}]','{milk}') returning id::text")[0][0]
m=user('merchant@test.ae')
old=row('products',pid); go(m,'dashboard/products',2600); ok('2: القسم بالعربي في القائمة','عروض' in m.inner_text('#view') and 'Offers' not in m.inner_text('#view'))
m.locator(f'[data-ed="{pid}"]').first.click(); m.wait_for_timeout(900); fs=fields(m,'.ovl'); ok('2: خانات المنتج بالنص الأصلي',all(x in fs for x in ('هدايا','عروض','مواد خام','النوع','بدون، حبة' if 'بدون، حبة' in fs else 'بدون, حبة')) and not any(re.search('Offers|Gifts|none|piece|Cash|Raw',x) for x in fs),fs)
m.fill('.ovl [data-ogpv="كاش"]','47'); m.click('#psave'); m.wait_for_timeout(1500); ok('2: السعر تغير',float(row('products',pid)['price'])==47,m.inner_text('.ovl')[-200:] if m.locator('.ovl').count() else ''); same('2: المنتج: غير السعر بس','products',pid,old,'price','option_groups','option_name','option_values')
g0,g1=old['option_groups'],row('products',pid)['option_groups']; ok('2: الخيارات نفسها',[(x['n'],x['v']) for x in g0]==[(x['n'],x['v']) for x in g1] and set(g1[1]['p'])=={'كاش','أخرى'},g1)
def panel(tab,btn,need,name):
    o=row('stores',1); lo=q('select note from store_locations where store_id=1'); go(m,'dashboard/'+tab,2300); fs=fields(m,'#view'); ok(f'2: {name}: النص الأصلي',all(x in fs for x in need),[x for x in need if x not in fs]+fs)
    m.locator(btn).last.click(); m.wait_for_timeout(1800); same(f'2: {name}: الحفظ ما غير شي','stores',1,o); ok(f'2: {name}: انحفظ بدون خطأ',not (m.locator('#oerr').count() and m.inner_text('#oerr')) and not (m.locator('#serr').count() and m.inner_text('#serr')),''); ok(f'2: {name}: وصف المكان نفسه',lo==q('select note from store_locations where store_id=1'))
panel('store','#sf .savebar .btn-p',['هدايا','حلويات','العين'],'بيانات المتجر')
panel('delivery','#of .savebar .btn-p',['بدون','توصيل','شركة توصيل','المحل أو البيت'],'التوصيل')
panel('policies','#of .savebar .btn-p',['كاش','مشغول','عربون','بدون','السعر',T1],'الدفع والسياسات')
panel('status','#of .savebar .btn-p',['مشغول'],'الحالة')
panel('look','#lf .btn-p',['هدايا'],'شكل الفاتورة')
go(m,'dashboard/policies',2200); m.select_option('#pcT','2'); ok('2: القالب يطلع بلغة اللوحة','Cancel by agreement' in m.input_value('#pc')); m.locator('#of .savebar .btn-p').click(); m.wait_for_timeout(1500); ok('2: والقالب الجاهز ينحفظ عربي',row('stores',1)['policy_cancel']==T2,row('stores',1)['policy_cancel'])
go(m,'dashboard/policies',2000); m.fill('#pn' if m.locator('#pn').count() else '#pyn','Cash'); m.locator('#of .savebar .btn-p').click(); m.wait_for_timeout(1500); ok('2: واللي يكتبه بالإنجليزي يبقى إنجليزي',row('stores',1)['pay_note']=='Cash',row('stores',1)['pay_note'])
# الزائر العربي يشوف قسم واحد، والإنجليزي يشوفه مترجم للعرض
q("update products set section='عروض' where id=%s",pid); sl=q('select slug from stores where id=1')[0][0]
a=anon('ar'); go(a,'store/'+sl); z=a.locator('#secs').inner_text() if a.locator('#secs').count() else ''; ok('2: العربي: قسم عروض واحد','Offers' not in txt(a) and z.count('عروض')==1,z); a.close()
# خيار اسمه "بدون": الطلب بالإنجليزي يوصل
c=anon(); go(c,'product/'+pid,2000); it=c.evaluate("()=>[...document.querySelectorAll('[data-opt]')].map(e=>e.dataset.opt)"); ok('2: خيارات العميل بالنص الأصلي',it==['بدون','حبة','كاش','أخرى'],it)
for w in ('بدون','كاش'): c.click(f'[data-opt="{w}"]')
c.locator('[data-buy] >> visible=true').first.click(); c.wait_for_timeout(700); go(c,'cart',2200); c.check('input[name=f1][value=pickup]'); c.wait_for_timeout(500); c.fill('#cname','Gifts '+N); c.fill('#cwa','05088'+N); c.check('[data-agree="1"]'); c.click('[data-send="1"]'); c.wait_for_timeout(2400)
o=q("select items->0->>'name',items->0->>'opt',token,id::text from orders where customer_name=%s",'Gifts '+N); ok('2: طلب بخيار "بدون" من الإنجليزي',bool(o) and o[0][0]=='هدايا' and 'بدون' in o[0][1],(o,txt(c)[-300:]))
# لوحات الشركاء والإدارة
def partner(kind,**k):
    i=q("insert into partners(kind,name,is_active,takes,about,services,ship_note,whatsapp,emirates) values(%s,'هدايا',true,true,'حلويات','توصيل','كاش','971501234567','{دبي}') returning id",kind)[0][0]
    u=q("insert into auth.users(email,encrypted_password,raw_user_meta_data,email_confirmed_at) select %s,encrypted_password,'{}',now() from auth.users where email='merchant@test.ae' returning id",f'{kind}{N}@t.ae')[0][0]; q("insert into partner_accounts(partner_id,user_id) values(%s,%s)",i,u); return i,user(f'{kind}{N}@t.ae')
si,s=partner('supplier'); o=row('partners',si); go(s,'partner#info',2300); fs=fields(s,'#view'); ok('2: بيانات المورد: النص الأصلي','حلويات' in fs and 'توصيل' in fs,fs); s.locator('#nf .btn-p').last.click(); s.wait_for_timeout(1500); same('2: بيانات المورد: الحفظ ما غير شي','partners',si,o)
ii=q("insert into supply_items(partner_id,name,section,descr,price,unit) values(%s,'تغليف','عروض','بدون',5,'حبة') returning id",si)[0][0]; o=row('supply_items',ii); go(s,'partner#items',2300); ok('2: الوحدة مترجمة للعرض','piece' in s.inner_text('#view'),s.inner_text('#view')[:200]); s.click(f'[data-i="{ii}"]'); s.wait_for_timeout(700); fs=fields(s,'.ovl'); ok('2: منتج المورد: النص الأصلي',all(x in fs for x in('تغليف','عروض','بدون','حبة')),fs); s.fill('#i3','6'); s.locator('#if .btn-p').click(); s.wait_for_timeout(1500); same('2: منتج المورد: غير السعر بس','supply_items',ii,o,'price'); ok('2: وسعره تغير',float(row('supply_items',ii)['price'])==6)
s.click('#iN'); s.wait_for_timeout(500); s.fill('#i1','Box'); s.locator('#if .btn-p').click(); s.wait_for_timeout(1400); ok('2: الوحدة الجاهزة لمنتج جديد عربي',q("select unit from supply_items where partner_id=%s and name='Box'",si)==[('حبة',)],q("select unit from supply_items where partner_id=%s and name='Box'",si))
di,dl=partner('delivery'); o=row('partners',di); go(dl,'partner#rates',2300); fs=fields(dl,'#view'); ok('2: ملاحظة شركة التوصيل: النص الأصلي','كاش' in fs,fs); dl.locator('#view form .btn-p').last.click(); dl.wait_for_timeout(1500); same('2: أسعار التوصيل: الحفظ ما غير الملاحظة','partners',di,o,'rates')
pi,sp=partner('sponsor'); gi=q("insert into programs(partner_id,kind,title,about,who,status,emirates) values(%s,'training','محتوى',%s,'مدير','live','{دبي}') returning id",pi,T2)[0][0]; o=row('programs',gi); go(sp,'partner#programs',2300); sp.click(f'[data-g="{gi}"]'); sp.wait_for_timeout(700); fs=fields(sp,'.ovl'); ok('2: البرنامج: النص الأصلي',all(x in fs for x in('محتوى',T2,'مدير')),fs); sp.locator('.ovl form .btn-p').last.click(); sp.wait_for_timeout(1500); same('2: البرنامج: الحفظ ما غير شي','programs',gi,o,'status')
ad=user('admin@test.ae'); q("update stores set status_reason='انتهت فترة التجربة بدون اعتماد الرخصة' where id=2"); o=row('stores',2); go(ad,'admin/stores',2600); ad.click('[data-s="2"]'); ad.wait_for_timeout(1000)
ok('2: الإدارة: سبب الحالة بالنص الأصلي',ad.locator('#xr').count() and ad.input_value('#xr')==o['status_reason'],ad.locator('#xr').count() and ad.input_value('#xr'))
pp=q("select id from posts where slug='discussion-plans'")[0][0]; q("update posts set title='محتوى',excerpt='هدايا' where id=%s",pp); o=row('posts',pp); go(ad,'admin/blog',2400)
ad.click(f'[data-pe="{pp}"]'); ad.wait_for_timeout(900); fs=fields(ad,'.ovl'); ok('2: الإدارة: المقال بالنص الأصلي','محتوى' in fs and 'هدايا' in fs and o['body'] in fs,fs[:4]); ad.locator('.ovl form .btn-p,.ovl .btn-p').last.click(); ad.wait_for_timeout(1500); same('2: المقال: الحفظ ما غير شي','posts',pp,o)

# ==== 3 إلى 9 ====
q("update partners set rates='{\"دبي\":25}',emirates='{}' where id=%s",di); ac=q("insert into partners(kind,name,is_active,takes,price_from) values('accountant','مكتب الحساب',true,true,300) returning id")[0][0]
go(m,'dashboard/partners',2600); seen=m.inner_text('#view')
for k in m.locator('#view .pt-tabs button').all(): k.click(); m.wait_for_timeout(1100); seen+='\n'+m.inner_text('#view')
ok('3: السعر from',re.search(r'Delivery prices from\W+25',seen) and 'out of' not in seen,[l for l in seen.split('\n') if '25' in l or 'out of' in l][:6]); ok('3: وأتعاب المحاسب',re.search(r'Fees from\W+300',seen),[l for l in seen.split('\n') if '300' in l])
c.close(); c=anon(); go(c,'store/'+sl,2200); t=c.inner_text('#app'); hs=c.evaluate("()=>[...document.querySelectorAll('h1,h2,h3')].map(e=>e.innerText.trim())"); ok('4: عنوان الخريطة Location','Location' in hs and 'Website' not in hs,hs)
ok('5: a courier company','via a courier company' in t and 'شركة توصيل' not in t,[l for l in t.split('\n') if 'via' in l]); ok('6: Store policy','Store policy' in hs,hs)
go(c,'product/'+pid,1900); ok('6: وفي المنتج','Store policy' in c.evaluate("()=>[...document.querySelectorAll('h2')].map(e=>e.innerText.trim())")); go(c,'privacy'); ok('6: Privacy policy',c.inner_text('h1').strip()=='Privacy policy',c.inner_text('h1'))
if o and q("select 1 from orders where customer_name=%s",'Gifts '+N): go(c,'track?t='+q("select token from orders where customer_name=%s",'Gifts '+N)[0][0],2000); ok('6: وفي التتبع','Store policy' in c.inner_text('#app'))
pos=lambda p:p.evaluate("()=>[...document.querySelectorAll('.dlv-r')].map(r=>[r.querySelector('span').getBoundingClientRect().left,r.querySelector('b').getBoundingClientRect().left])")
go(c,'store/'+sl,2000); z=pos(c); ok('7: الإمارة أول والسعر بعدها',z and all(a<b_ for a,b_ in z),z); ok('7: بدون طفح',not overflow(c),overflow(c)); a=anon('ar'); go(a,'store/'+sl,2000); z=pos(a); ok('7: العربي مثل ما كان',z and all(a_<b_ for a_,b_ in z),z)
for kind in ('accountant','sponsor','supplier','delivery'):
    if kind=='accountant': u=q("insert into auth.users(email,encrypted_password,raw_user_meta_data,email_confirmed_at) select %s,encrypted_password,'{}',now() from auth.users where email='merchant@test.ae' returning id",f'acc{N}@t.ae')[0][0]; q("insert into partner_accounts(partner_id,user_id) values(%s,%s)",ac,u)
    p=user(f"{'acc' if kind=='accountant' else kind}{N}@t.ae",'en',390); go(p,'partner',2400); h=p.evaluate("()=>[...document.querySelectorAll('.botnav a,.botnav button')].map(e=>{const t=[...e.childNodes].find(n=>n.nodeType==3&&n.data.trim()),r=document.createRange();r.selectNodeContents(t);return [t.data.trim(),new Set([...r.getClientRects()].map(x=>Math.round(x.top))).size]})"); ok(f'8: الشريط السفلي سطر واحد: {kind}',len(h)>=4 and all(x[1]==1 for x in h),h); p.close()
# 9 كلمات القاموس المعتمدة: Balance due وDelivery or pickup time. وملف الطلب عند الإدارة
oid=q("select id::text from orders where customer_name=%s",'Gifts '+N)[0][0]; m3=user('merchant@test.ae','en',390); go(m3,'dashboard/orders',2600); lb=m3.locator(f'label[for="due{oid}"]'); ok('9: شاشة التأكيد',lb.count()==1 and lb.inner_text().startswith('Delivery or pickup time'),lb.count() and lb.inner_text()); ok('9: بدون طفح على الجوال',not overflow(m3),overflow(m3))
q("set session_replication_role=replica"); q("update orders set status='ready',due_at=now()+interval '1 day',customer_location='https://maps.google.com/?q=25,55' where id=%s",oid)
go(m3,'dashboard/orders',2600); b9=m3.locator(f'[data-act="delivered"][data-o="{oid}"]')
m3.click('[data-t="active"]'); m3.wait_for_timeout(1400)
b9.first.click(); m3.wait_for_timeout(700); ok('9: شاشة تسجيل الدفعة','balance due' in m3.inner_text('.ovl'),m3.inner_text('.ovl')[:200]); m3.close()
go(ad,'admin/orders',2600); ad.click(f'[data-o="{oid}"]'); ad.wait_for_timeout(800); t=ad.inner_text('.ovl'); ok('9 و4: ملف الطلب عند الإدارة','Delivery or pickup time' in t and 'Location' in t and 'Website' not in t,t[:500])
er=lambda p:[x for x in p.errors if '404' not in x]
for n,p in (('المتجر',m),('المورد',s),('التوصيل',dl),('الداعم',sp),('الإدارة',ad),('العميل',c)): ok('بدون أخطاء: '+n,not er(p),er(p)[:2])
print('=== FAIL',len(F),F)
