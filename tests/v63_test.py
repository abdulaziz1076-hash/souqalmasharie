"""63: عناوين Google بالإنجليزي، وسؤال قبل ما تتبدل نسخة اليوم بنسخة أصغر، والاسترجاع بعد الإصلاح"""
import os
from harness import B,BASE
import psycopg2
db=psycopg2.connect(dbname=os.environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host=os.environ.get('PGHOST','/var/run/postgresql')); db.autocommit=True
def q(s,*a):
    c=db.cursor(); c.execute(s,a or None)
    try: return c.fetchall()
    except psycopg2.ProgrammingError: return None
b=B(); F=[]
def ok(n,c,x=''): print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
S=' · Souq Almasharie'
def see(u,w=2300):
    p=b.page(1280,900,False); p.goto(BASE+u); p.wait_for_timeout(w)
    return p,p.title(),p.evaluate("()=>document.querySelector('meta[name=description]').content")
for u,t,d in (('market?lang=en','Shop from home businesses in the UAE','Browse products'),('market?v=stores&lang=en','Home business stores in the UAE','Stores run by'),
  ('market?cat=perfume&lang=en','Bakhoor and oud from UAE home businesses','Bakhoor, oud'),('market?cat=food&lang=en','Homemade food from UAE home businesses','Homemade food'),
  ('market?cat=drinks&lang=en','Matcha and drinks from UAE home businesses','Matcha'),('merchants?lang=en','Free online store for home businesses','Open a store'),
  ('blog?lang=en','Home business blog for the UAE','Guides'),('guide?lang=en','How to order and home business guide','How to order'),('partners?lang=en','Partner with home businesses in the UAE','Join'),
  ('terms?lang=en','Terms of use','How orders'),('privacy?lang=en','Privacy policy','What information'),('post/home-business-licenses-uae?lang=en','UAE home business licence: types and fees','Home business licences')):
    p,T,D=see(u); ok(u,T==t+S and D.startswith(d) and not p.errors,(T,D,p.errors[:2]))
    if 'perfume' in u: ok('عنوان الصفحة نفسها ما تغير',p.inner_text('#title')=='Perfume & incense',p.inner_text('#title'))
p,T,D=see('market?cat=food'); ok('العربي مثل ما هو',T.startswith('أكل بيتي') and D.startswith('أكل من'),T)
p,T,D=see('partners'); ok('الشركاء عربي',T=='الشركاء · سوق المشاريع',T)
# النسخة
day="(now() at time zone 'Asia/Dubai')::date"
q('select backup.run()'); snap=lambda t: q(f"select n from backup.snaps where day={day} and tbl=%s",t)[0][0]
n0=snap('products'); keep=q("select to_jsonb(p) from products p order by id")
def admin(lang):
    p=b.page(1280,900,False); p.goto(BASE+'login?lang='+lang); p.wait_for_timeout(900); p.fill('#em','admin@test.ae'); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300)
    p.goto(BASE+'admin/log'); p.wait_for_timeout(2300); return p
a=admin('ar'); a.click('#bkNow'); a.wait_for_timeout(1800); ok('العدد نفسه: بدون سؤال',a.locator('[data-ok]').count()==0 and 'خذ نسخة الحين' in a.inner_text('#bk'),a.inner_text('body')[-300:])
q('set session_replication_role=replica'); q('delete from products where id in (select id from products order by id limit 3)'); q('set session_replication_role=origin')
a.click('#bkNow'); a.wait_for_timeout(1500); m=a.inner_text('.sheet') if a.locator('.sheet').count() else a.inner_text('body')[-400:]
ok('ناقص: يسأل ويقول العددين','نسخة اليوم فيها' in m and str(n0) in m and str(n0-3) in m,m)
a.locator('[data-close]:visible').last.click(); a.wait_for_timeout(900); ok('رجوع: نسخة اليوم باقية',snap('products')==n0,snap('products'))
e=admin('en'); e.click('#bkNow'); e.wait_for_timeout(1500); ok('السؤال بالإنجليزي','Today’s backup has' in e.inner_text('body') and 'نسخة' not in e.inner_text('.sheet'),e.inner_text('body')[-300:])
r=q(f"select tbl,added,missing from backup.restore(backup.day({day}))"); ok('الاسترجاع يرجع المنتجات',('products',3,0) in r and q("select to_jsonb(p) from products p order by id")==keep,r)
q('set session_replication_role=replica'); q('delete from products where id in (select id from products order by id limit 1)'); q('set session_replication_role=origin')
e.reload(); e.wait_for_timeout(2300); e.click('#bkNow'); e.wait_for_timeout(1500); e.click('[data-ok]'); e.wait_for_timeout(1800); ok('بعد الموافقة تتبدل',snap('products')==n0-1,snap('products'))
ok('أخطاء',not a.errors and not e.errors,(a.errors[:2],e.errors[:2]))
print('=== FAIL',len(F),F); raise SystemExit(bool(F))
