"""60: ترجمة تلقائية للي ما كتبه المتجر بالإنجليزي.
1) الروبوت: يترجم الناقص بس، ويرفض الترجمة الغلط، وما يعيد اللي خلص  2) الزائر الإنجليزي يشوفها، وكلام المتجر يسبقها، والعربي ما يتغير عليه شي
3) المكونات معها النص العربي  4) إذا تغير العربي القديمة ما تطلع  5) اللوحة: العلامة وزر التعديل  6) الطلب بالعربي  7) الملف مب موجود: الموقع عادي"""
import json,os,re,subprocess,tempfile,threading,time
from http.server import BaseHTTPRequestHandler,HTTPServer
from harness import B,BASE,anon as KEY,overflow
import psycopg2
db=psycopg2.connect(dbname=os.environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host=os.environ.get('PGHOST','/var/run/postgresql')); db.autocommit=True
def q(s,*a):
    c=db.cursor(); c.execute(s,a or None)
    try: return c.fetchall()
    except psycopg2.ProgrammingError: return None
b=B(); F=[]; N=str(int(time.time()))[-5:]; ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
def ok(n,c,x=''):
    print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
def go(p,u,w=1900): p.goto(BASE+u); p.wait_for_timeout(w)
txt=lambda p:p.inner_text('body')

# ==== البيانات: متجر 1 بدون إنجليزي، ومعه خانتين كتبهم بنفسه ====
q("set session_replication_role=replica"); q("update stores set name_en='X',tagline_en='X',en='{\"about\":\"X\"}'"); q("update products set name_en='X',description_en='X',en='{\"section\":\"X\",\"ingredients\":\"X\"}',option_groups='[]'")
q("""update stores set name='مطبخ الهيل',name_en=null,tagline='أكل بيتي',tagline_en='Owner tagline',about='نبذة المطبخ',area=null,notice='مسكرين الجمعة',pickup_note=null,delivery_note='نتصل قبل نوصل',pay_note=null,prep_time=null,deposit_note=null,return_terms='بتغليفه الأصلي',return_ok=true,policy_cancel=null,policy_return=null,en='{}',en_auto='{}',
  mode='open',hours=null,day_cap=null,min_order=null,pay_methods='{cod}',delivers=true,pickup=true,fee_amount=null,delivery_fees='{"دبي":20}',delivery_plan='{"دبي":{"m":"co","co":"سهم السريع","a":1,"b":2}}',delivery_emirates='{دبي}' where id=1""")
q("delete from store_locations where store_id=1"); q("insert into store_locations(store_id,lat,lng,note,is_public) values(1,25.2,55.3,'جنب المسجد',true)")
def prod(name,ing): return q("""insert into products(store_id,name,section,description,price,images,is_available,ingredients,option_groups,option_name,option_values,allergens) values(1,%s,'أطباق اليوم','وصف الطبق البيتي مثل ما نسويه كل يوم',45,'{assets/legacy/p2-1.webp}',true,%s,'[{"n":"قياس الصحن","v":["صغير جدا","كبير جدا"]}]','قياس الصحن','{"صغير جدا","كبير جدا"}','{nuts}') returning id::text""",name,ing)[0][0]
p1=prod('مجبوس '+N,'رز، كاجو، حليب'); p2=prod('ثريد '+N,'خبز، فول سوداني'); sl=q('select slug from stores where id=1')[0][0]

# ==== 1 الروبوت مع نموذج وهمي ====
EN={'مطبخ الهيل':'Cardamom Kitchen','نبذة المطبخ':'About the kitchen','مسكرين الجمعة':'Closed on Friday','نتصل قبل نوصل':'We call before we arrive','بتغليفه الأصلي':'In its original packaging','سهم السريع':'Fast Arrow','جنب المسجد':'Next to the mosque','أطباق اليوم':'Dishes of the day','وصف الطبق البيتي مثل ما نسويه كل يوم':'Home dish description, the way we make it every day',
  'مجبوس '+N:'Machboos '+N,'ثريد '+N:'Thareed '+N,'رز، كاجو، حليب':'Rice, cashew, milk','خبز، فول سوداني':'Bread, beans','قياس الصحن':'Plate size','صغير جدا':'Very small','كبير جدا':'كبير'}
CALLS=[]
class H(BaseHTTPRequestHandler):
    def do_POST(s):
        u=json.loads(s.rfile.read(int(s.headers['Content-Length'])))['messages'][1]['content'].split('Arabic text to translate:\n')[1]; CALLS.append(u); r=json.dumps({'choices':[{'message':{'content':json.dumps({'en':EN.get(u,'unknown')})}}]}).encode()
        s.send_response(200); s.send_header('Content-Type','application/json'); s.end_headers(); s.wfile.write(r)
    def log_message(*a): pass
srv=HTTPServer(('127.0.0.1',9922),H); threading.Thread(target=srv.serve_forever,daemon=True).start()
T=tempfile.mktemp('.json'); open(T,'w').write('{"v":1,"s":{},"p":{}}')
def bot(m='run'): r=subprocess.run(['node','.github/scripts/translate.mjs',m],cwd=ROOT,capture_output=True,text=True,env={**os.environ,'SB_URL':'http://127.0.0.1:8801','SB_KEY':KEY(),'LLM_URL':'http://127.0.0.1:9922','TR_FILE':T,'GITHUB_OUTPUT':''}); return r.stdout+r.stderr[-300:]
L=bot(); J=json.load(open(T)); s1=J['s'].get('1',{}); a1=J['p'].get(p1,{}); a2=J['p'].get(p2,{})
ok('1: ترجم الناقص بس',set(CALLS)==set(EN) and s1.get('name',[0,0])[1]=='Cardamom Kitchen' and 'tagline' not in s1 and list(J['s'])==['1'] and set(J['p'])=={p1,p2},(set(CALLS)^set(EN),L[-300:],list(J['s'])))
ok('1: مكون حساسية ناقص ينرفض',a1.get('ingredients',[0,0])[1]=='Rice, cashew, milk' and a2.get('ingredients',[0,1])[1] is None,(a1,a2)); ok('1: ترجمة فيها عربي تنرفض',a1['opts']=={'قياس الصحن':'Plate size','صغير جدا':'Very small','كبير جدا':None},a1.get('opts'))
n=len(CALLS); L=bot(); ok('1: ما يعيد اللي خلص ولا اللي ما نجح',len(CALLS)==n and json.load(open(T))==J,(len(CALLS)-n,L[-200:]))

# ==== 2 الزائر ====
FILE=[open(T).read()]
def page(lang,w=390):
    p=b.page(w,844,True); p.route('**/assets/auto-en.json',lambda r:r.fulfill(status=200 if FILE[0] else 404,body=FILE[0] or '',headers={'Content-Type':'application/json'})); go(p,'?lang='+lang,900); return p
c=page('en'); go(c,'store/'+sl,2300); t=txt(c); W=['Cardamom Kitchen','Owner tagline','About the kitchen','Closed on Friday','We call before we arrive','In its original packaging','via Fast Arrow','Next to the mosque','Machboos '+N,'Dishes of the day']
ok('2: صفحة المتجر',not [x for x in W if x not in t],[x for x in W if x not in t]); ok('2: ما بقى عربي',not re.search('[ء-ي]',re.sub('العربية','',c.evaluate("()=>[...document.querySelectorAll('.review')].map(e=>e.remove())&&document.querySelector('#app').innerText"))),re.findall('[ء-ي ]{3,}',c.inner_text('#app'))[:5])
go(c,'product/'+p1,2100); t=txt(c); ok('2: صفحة المنتج',all(x in t for x in ('Machboos '+N,'Home dish description, the way we make it every day','Plate size','Very small')) and 'كبير جدا' in t,t[:500]); i=t.find('Rice, cashew, milk'); ok('3: المكونات معها العلامة والعربي',i>0 and 'Automatic translation' in t[i:i+80] and 'رز، كاجو، حليب' in t[i:i+120],t[i:i+120]); ok('2: بدون طفح',not overflow(c),overflow(c))
go(c,'product/'+p2,1900); t=txt(c); ok('3: اللي انرفضت تبقى عربي بس','خبز، فول سوداني' in t and 'beans' not in t and 'Thareed' in t)
a=page('ar'); go(a,'store/'+sl); t=txt(a); ok('2: العربي ما يتغير',not [x for x in W+['Owner tagline'] if x in t] and 'مطبخ الهيل' in t); a.close()
# ==== 6 الطلب ====
go(c,'product/'+p1,1900); c.click('[data-opt="صغير جدا"]'); c.locator('[data-buy] >> visible=true').first.click(); c.wait_for_timeout(700); go(c,'cart',2300); t=txt(c); ok('6: السلة بالإنجليزي','Plate size: Very small' in t and 'Machboos '+N in t,t[:300])
c.check('input[name=f1][value=pickup]'); c.wait_for_timeout(500); c.fill('#cname','Au '+N); c.fill('#cwa','05066'+N); c.check('[data-agree="1"]'); c.click('[data-send="1"]'); c.wait_for_timeout(2600)
o=q("select items->0->>'name',items->0->>'opt',token from orders where customer_name=%s",'Au '+N); ok('6: الطلب بالعربي',bool(o) and o[0][:2]==('مجبوس '+N,'قياس الصحن: صغير جدا'),(o,txt(c)[-200:]))
if o: go(c,'track?t='+o[0][2],2300); t=txt(c); ok('6: التتبع بالإنجليزي','Plate size: Very small' in t and 'Machboos '+N in t and 'Cardamom Kitchen' in t,t[:400])
# ==== 4 العربي تغير، والمتجر كتب بنفسه ====
q("update products set name=%s where id=%s",'اسم جديد '+N,p1); q("update stores set en='{\"about\":\"Owner about\"}' where id=1"); go(c,'store/'+sl,2300); t=txt(c); ok('4: ترجمة نص قديم ما تطلع','اسم جديد '+N in t and 'Machboos '+N not in t); ok('4: كلام المتجر يسبق','Owner about' in t and 'About the kitchen' not in t)
EN['اسم جديد '+N]='New name '+N; bot(); J=json.load(open(T)); ok('4: الروبوت يترجم الجديد ويشيل اللي كتبه المتجر',J['p'][p1]['name'][1]=='New name '+N and 'about' not in J['s']['1'],J['s']['1']); FILE[0]=open(T).read()
# ==== 5 اللوحة ====
m=page('ar'); go(m,'login?lang=ar',900); m.fill('#em','merchant@test.ae'); m.fill('#pw','password123'); m.click('#f button.btn-p'); m.wait_for_timeout(2300); old=q("select to_jsonb(p) from products p where id=%s",p1)[0][0]
go(m,'dashboard/products',2600); m.locator(f'[data-ed="{p1}"]').first.click(); m.wait_for_timeout(900); m.locator('.ovl .enb summary').click(); g=m.locator('.ovl [data-eauto]'); ok('5: العلامة على المترجم',g.count()==6 and m.get_attribute('#pnE','placeholder')=='New name '+N and m.input_value('#pnE')=='',(g.count(),m.get_attribute('#pnE','placeholder')))
ok('5: بدون طفح',not overflow(m),overflow(m)); m.click('#psave'); m.wait_for_timeout(1600); r=q("select to_jsonb(p) from products p where id=%s",p1)[0][0]; d={k:(old[k],r[k]) for k in old if k!='updated_at' and old[k]!=r[k]}; ok('5: الحفظ بدون لمسها ما يكتب شي',not d and not m.locator('.ovl #psave').count(),d)
go(m,'dashboard/products',2400); m.locator(f'[data-ed="{p1}"]').first.click(); m.wait_for_timeout(900); m.locator('.ovl .enb summary').click(); m.click('.ovl [data-euse="pnE"]'); ok('5: زر التعديل يعبي الخانة',m.input_value('#pnE')=='New name '+N); m.fill('#pnE','Owner name '+N); m.click('#psave'); m.wait_for_timeout(1600); r=q("select name,name_en from products where id=%s",p1)[0]; ok('5: كلام المتجر انحفظ',r==('اسم جديد '+N,'Owner name '+N),r)
# ==== 7 ====
FILE[0]=''; c2=page('en'); go(c2,'store/'+sl,2300); t=txt(c2); ok('7: بدون الملف: الموقع عادي بالعربي','مطبخ الهيل' in t and 'Owner tagline' in t)
q("update stores set name_en=null,tagline_en=null,en='{}' where id=1")
er=lambda p:[x for x in p.errors if '404' not in x]
for n,p in (('العميل',c),('المتجر',m),('بدون الملف',c2)): ok('بدون أخطاء: '+n,not er(p),er(p)[:2])
print('=== FAIL',len(F),F)
