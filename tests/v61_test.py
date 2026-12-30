"""61: ملاحظات الجودة على 59 و60.
1) العربي تغير والإنجليزي المكتوب باقي: المتجر يتنبه وقت الحفظ (يمسحه، يعدله، يخليه)  3) فحص الحساسية: واو العطف، وبدون، وكلمات أكثر  4) اللي ما نجحت ترجمته يبين للمتجر"""
import json,os,subprocess,time
from harness import B,BASE,overflow
import psycopg2
db=psycopg2.connect(dbname=os.environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host=os.environ.get('PGHOST','/var/run/postgresql')); db.autocommit=True
def q(s,*a):
    c=db.cursor(); c.execute(s,a or None)
    try: return c.fetchall()
    except psycopg2.ProgrammingError: return None
b=B(); F=[]; ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..')
def ok(n,c,x=''):
    print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
def go(p,u,w=2300): p.goto(BASE+u); p.wait_for_timeout(w)
# ==== 3 فحص الحساسية ====
T='''[['حليب ولوز','Milk',1],['حليب ولوز','Milk and almonds',0],['تمر وجبن وجوز','Dates',1],['تمر وجبن وجوز','Dates, cheese and walnuts',0],['بدون مكسرات','With nuts',1],['بدون مكسرات','Without nuts',0],['بدون مكسرات','Nut-free',0],['خالي من الجلوتين','Contains gluten',1],['خالي من الجلوتين','Gluten-free',0],['خالي من الجلوتين','Free from gluten',0],['كيكة بالمكسرات','Cake without nuts',1],
['سمن وصنوبر','Ghee',1],['سمن وصنوبر','Ghee and pine nuts',0],['بيكان','Pecans',0],['شوفان وشعير','Oats and barley',0],['شوفان وشعير','Oats',1],['خبز ومايونيز','Bread and mayonnaise',0],['خبز وموزاريلا','Bread',1],['محار وحبار','Oysters and squid',0],['محار وحبار','Seafood',1],['كيكة شوكولاتة بالبندق','Chocolate cake with hazelnut',0],['روبيان ورز','Shrimp and rice',0],['جوز الهند','Coconut',0],['لبان عماني','Omani frankincense',0],['علبة بيضاء','White box',0],
['كيك بدون بيض ومعه حليب','Egg-free cake with milk',0],['كيك بدون بيض ومعه حليب','Egg-free and milk-free cake',1],['بدون سكر وبالحليب','Sugar free',1],['بدون سكر وبالحليب','Sugar free, with milk',0],['غير حار وفيه حليب','Contains milk and is not spicy',0],['غير حار وفيه حليب','Not spicy',1],['بدون حليب وبيض','Without milk and eggs',0],['بدون حليب وبيض','Without milk, with eggs',1],['بدون حليب وفيه بيض','Without milk or eggs',1],['قد يحتوي على آثار فول سوداني ومكسرات','May contain traces of peanuts and nuts',0],['هدية فستق مجانية','Free pistachio gift',0],['والحليب والبيض','And milk and eggs',0],['فستق حلبي','Pistachio',0],['ما فيه حليب','Contains milk',1],['ما فيه حليب','It has no milk',0]]'''
r=subprocess.run(['node','--input-type=module','-e',"const {bad}=await import('./.github/scripts/translate.mjs');const T="+T+";console.log(JSON.stringify(T.filter(([a,e,b])=>!!bad({f:'description',a},e)!==!!b)))"],cwd=ROOT,capture_output=True,text=True); ok('3: فحص الحساسية',r.stdout.strip()=='[]',r.stdout+r.stderr[-300:])
# ==== 1 ====
q("set session_replication_role=replica"); q("""update stores set name='مطبخ الهيل',name_en='Cardamom Kitchen',tagline='أكل بيتي',tagline_en='Home food',about='نبذة',policy_cancel='الإلغاء قبل بيوم',notice='مسكرين الجمعة',delivery_note='نتصل قبل نوصل',delivers=false,pickup=true,delivery_fees=null,delivery_plan=null,fee_amount=null,mode='open',hours=null,
  en='{"about":"About","policy_cancel":"Cancel one day before","notice":"Closed Friday","delivery_note":"We call first"}' where id=1""")
q("delete from store_locations where store_id=1"); q("insert into store_locations(store_id,lat,lng,note,note_en,is_public) values(1,25.2,55.3,'جنب المسجد','Next to the mosque',true)")
pid=q("""insert into products(store_id,name,name_en,section,description,description_en,price,images,is_available,ingredients,en,option_groups,option_name,option_values) values(1,'كنافة بالجبن','Cheese kunafa','حلويات','كنافة طازة نسويها يوم الطلب','Fresh kunafa',45,'{assets/legacy/p2-1.webp}',true,'جبن، سميد','{"ingredients":"Cheese, semolina","section":"Sweets"}','[{"n":"الحجم","v":["صغير جدا"]}]','الحجم','{"صغير جدا"}') returning id::text""")[0][0]
R=lambda t,i:q(f'select to_jsonb(x) from {t} x where id=%s',i)[0][0]
AU={'v':1,'s':{},'p':{pid:{'opts':{'الحجم':'Size','صغير جدا':None}}}}
def page(lang):
    p=b.page(390,844); p.route('**/assets/auto-en.json',lambda r:r.fulfill(status=200,body=json.dumps(AU),headers={'Content-Type':'application/json'})); go(p,'login?lang='+lang,900); p.fill('#em','merchant@test.ae'); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300); return p
m=page('ar')
def edit(ing): go(m,'dashboard/products',2600); m.locator(f'[data-ed="{pid}"]').first.click(); m.wait_for_timeout(900); m.fill('#pi',ing); m.click('#psave'); m.wait_for_timeout(1300)
edit('جبن، سميد، فستق، بيض'); t=m.inner_text('#stEn') if m.locator('#stEn').count() else ''; ok('1: المكونات: تنبيه قبل الحفظ','المكونات أو الخامات' in t and 'حساسية' in t and 'الوصف' not in t,t); ok('1: ما انحفظ لين يختار',R('products',pid)['ingredients']=='جبن، سميد'); ok('1: بدون طفح',not overflow(m),overflow(m))
m.click('[data-st="edit"]'); m.wait_for_timeout(500); ok('1: أعدله بنفسي: يفتح الخانة',m.locator('#en_ingredients').is_visible() and R('products',pid)['ingredients']=='جبن، سميد'); m.fill('#en_ingredients','Cheese, semolina, pistachio, egg'); m.click('#psave'); m.wait_for_timeout(1500); r=R('products',pid); ok('1: عدله: ينحفظ بدون سؤال',r['en']['ingredients']=='Cheese, semolina, pistachio, egg' and 'بيض' in r['ingredients'],r['en'])
edit('جبن، سميد، حليب'); m.click('[data-st="new"]'); m.wait_for_timeout(1500); r=R('products',pid); ok('1: امسح القديم: ينشال ويبقى الباقي','ingredients' not in r['en'] and r['en'].get('section')=='Sweets' and r['name_en']=='Cheese kunafa' and r['ingredients']=='جبن، سميد، حليب',r['en'])
edit('جبن، سميد، حليب، سمن'); ok('1: بدون إنجليزي ما يسأل',not m.locator('#stEn').count() and 'سمن' in R('products',pid)['ingredients'])
def form(tab,sel,val,k):
    go(m,'dashboard/'+tab); m.fill(sel,val); m.locator('#view .savebar .btn-p').click(); m.wait_for_timeout(900); return m.locator('#stEn').count()
n=form('policies','#pc','الإلغاء قبل 3 أيام','policy_cancel'); m.click('[data-st="new"]'); m.wait_for_timeout(1600); s=R('stores',1); ok('1: سياسة الإلغاء',n==1 and s['policy_cancel']=='الإلغاء قبل 3 أيام' and 'policy_cancel' not in s['en'] and s['en']['about']=='About',s['en'])
n=form('status','#nt','مسكرين السبت','notice'); m.click('[data-st="keep"]'); m.wait_for_timeout(1600); s=R('stores',1); ok('1: رسالة العملاء: خله',n==1 and s['notice']=='مسكرين السبت' and s['en']['notice']=='Closed Friday',s['en'])
n=form('store','#st','أكل بيتي وحلويات','tagline'); m.click('[data-st="new"]'); m.wait_for_timeout(1600); s=R('stores',1); ok('1: الوصف القصير',n==1 and s['tagline_en'] is None and s['name_en']=='Cardamom Kitchen',s['tagline_en'])
n=form('delivery','#ln','جنب المدرسة','loc'); m.click('[data-st="new"]'); m.wait_for_timeout(2000); l=q('select note,note_en from store_locations where store_id=1')[0]; ok('1: وصف المكان',n==1 and l==('جنب المدرسة',None),(n,l))
go(m,'dashboard/store'); m.locator('#view .savebar .btn-p').click(); m.wait_for_timeout(1200); ok('1: بدون تغيير ما يسأل',not m.locator('#stEn').count())
# ==== 4 ====
go(m,'dashboard/products',2600); m.locator(f'[data-ed="{pid}"]').first.click(); m.wait_for_timeout(900); m.locator('.ovl .enb summary').click(); g=m.locator('.ovl [data-eno]'); ok('4: علامة اللي ما نجح',g.count()==1 and 'اكتبها بنفسك' in g.first.inner_text(),g.count()); ok('4: بدون طفح',not overflow(m),overflow(m))
e=page('en'); go(e,'dashboard/products',2600); e.locator(f'[data-ed="{pid}"]').first.click(); e.wait_for_timeout(900); e.fill('#pn','كنافة ثانية'); e.click('#psave'); e.wait_for_timeout(1200); t=e.inner_text('#stEn') if e.locator('#stEn').count() else ''; ok('1: واللوحة الإنجليزي','out of date' in e.inner_text('body') and 'Product name' in t,t)
q("update stores set name_en=null,tagline_en=null,en='{}' where id=1")
er=lambda p:[x for x in p.errors if '404' not in x]
for n,p in (('عربي',m),('إنجليزي',e)): ok('بدون أخطاء: '+n,not er(p),er(p)[:2])
print('=== FAIL',len(F),F)
