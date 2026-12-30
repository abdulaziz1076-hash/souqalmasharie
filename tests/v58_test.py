"""58: ملاحظات الجودة على 57.
1) بيع من 12 إلى 4 الفجر ينكتب بتاريخ الإمارات في كل ملف Excel، مثل صفحة الفاتورة.
2) العميل يقرا بالإنجليزي إن التوصيل عليه هو، واللوحات تقراه عن العميل.
3) صفحة الشركاء ما فيها كلام عن رسوم أو نسبة."""
import csv,datetime as dt,html,io,os,re,time,zipfile
from harness import B,BASE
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
def user(em):
    p=b.page(1280,900,False,tz='Asia/Dubai'); go(p,'login?lang=en',900); p.fill('#em',em); p.fill('#pw','password123'); p.click('#f button.btn-p'); p.wait_for_timeout(2300); return p
def down(p,sel):
    with p.expect_download() as d: p.locator(sel).first.click()
    r=open(d.value.path(),'rb').read()
    if r[:2]==b'PK': z=zipfile.ZipFile(io.BytesIO(r)); return html.unescape(' '.join(z.read(n).decode() for n in z.namelist() if 'sharedStrings' in n or 'worksheets/' in n))
    return r.decode('utf-8-sig')
# 10 الليل بتوقيت UTC = 2 الفجر في الإمارات، اليوم اللي بعده
u=(dt.datetime.now(dt.timezone.utc)-dt.timedelta(days=3)).replace(hour=22,minute=0,second=0,microsecond=0); OLD=u.strftime('%Y-%m-%d'); d=u+dt.timedelta(hours=4); DAY=d.strftime('%Y-%m-%d')
q("set session_replication_role=replica")
inv=q("insert into invoices(store_id,number,customer_name,items,subtotal,total,vat_amount,issued_at,token) values(1,%s,'عميل الفجر','[{\"name\":\"بيع\",\"qty\":1,\"price\":100}]',100,100,0,%s,gen_random_uuid()) returning id,token::text",int('70'+N),u)[0]
q("insert into credit_notes(store_id,number,invoice_id,invoice_number,issued_at,amount,vat_amount,reason) values(1,%s,%s,%s,%s,10,0,'رجع')",int('80'+N),inv[0],int('70'+N),u)
m=user('merchant@test.ae'); go(m,'dashboard/finance',2600); m.evaluate("()=>[...document.querySelectorAll('#view [role=tab],#view .tabs button')].find(e=>/Invoices/.test(e.innerText))?.click()"); m.wait_for_timeout(1500)
R=list(csv.reader(io.StringIO(down(m,'#invCsv')))); ri=[r for r in R if len(r)>2 and r[1]=='70'+N]; rc=[r for r in R if len(r)>2 and r[1]=='80'+N]
ok('1: فاتورة 2 الفجر في الملف',len(ri)==1 and ri[0][2]==DAY,(DAY,ri)); ok('1: وإشعارها الدائن',len(rc)==1 and rc[0][2]==DAY,(DAY,rc))
go(m,'invoice?t='+inv[1]); t=m.inner_text('body'); ok('1: نفس تاريخ صفحة الفاتورة',f"{d.day} {d.strftime('%B %Y')}" in t,t[:300])
def partner(kind):
    i=q("insert into partners(kind,name,is_active,takes) values(%s,%s,true,true) returning id",kind,'شريك '+N)[0][0]; e=f'{kind}58{N}@t.ae'
    us=q("insert into auth.users(email,encrypted_password,raw_user_meta_data,email_confirmed_at) select %s,encrypted_password,'{}',now() from auth.users where email='merchant@test.ae' returning id",e)[0][0]; q("insert into partner_accounts(partner_id,user_id) values(%s,%s)",i,us); return i,e
def one(n,p,sel): x=down(p,sel); ok('1: '+n,DAY in x and OLD not in x,(DAY,re.findall(r'\d{4}-\d\d-\d\d',x)))
o=q("select id from orders where store_id=1 order by created_at limit 1")[0][0]
i,e=partner('delivery'); q("insert into shipments(order_id,store_id,partner_id,status,region,price,collected,charge,sent_at,closed_at) values(%s,1,%s,'delivered','دبي',20,50,20,%s,%s)",o,i,u,u)
p=user(e); go(p,'partner#ship',2300); p.click('[data-t="done"]'); p.wait_for_timeout(1300); one('ملف شركة التوصيل',p,'#xl'); go(p,'partner#money',2300); one('كشف حساب المتجر',p,'[data-x="0"]')
i,e=partner('supplier'); q("insert into quotes(partner_id,store_id,store_name,lines,status,total,asked_at,closed_at) values(%s,1,'متجر','[{\"name\":\"علب\",\"qty\":5}]','rejected',10,%s,%s)",i,u,u)
s=user(e); go(s,'partner#quotes',2300); s.click('[data-t="done"]'); s.wait_for_timeout(1300); one('ملف المورد',s,'#xl')
i,e=partner('sponsor'); g=q("insert into programs(partner_id,kind,title,about,status) values(%s,'training','دورة','تفاصيل الدورة','live') returning id",i)[0][0]; q("insert into program_joins(program_id,store_id,status,at) values(%s,1,'new',%s)",g,u)
j=user(e); go(j,'partner#joins',2300); one('ملف الداعم',j,'#xl')
# ==== 2 التوصيل على العميل
q("update stores set delivers=true,delivery_fees=null,delivery_plan=null,fee_amount=null,free_over=null,delivery_note=null,status='active' where id=1"); sl=q("select slug from stores where id=1")[0][0]; pr=q("select id::text from products where store_id=1 and is_available limit 1")[0][0]
c=b.page(); go(c,'store/'+sl+'?lang=en',2300); t=c.inner_text('#app'); ok('2: صفحة المتجر','Delivery paid by you' in t and 'Paid by customer' not in t,[l for l in t.split('\n') if 'aid by' in l])
go(c,'product/'+pr); t=c.inner_text('#app'); ok('2: صفحة المنتج','customer' not in ' '.join(l for l in t.split('\n') if 'aid by' in l),[l for l in t.split('\n') if 'aid by' in l])
q("update orders set status='new',proposal_status=null,fulfillment='delivery',delivery_fee=null,created_at=now() where id=%s",o); tk=q("select token::text from orders where id=%s",o)[0][0]
go(c,'track?t='+tk,2200); t=c.inner_text('#app'); ok('2: صفحة التتبع','Paid by you' in t and 'Paid by customer' not in t,[l for l in t.split('\n') if 'aid by' in l]); go(m,'dashboard/orders',2600); ok('2: لوحة المتجر تبقى عن العميل','Paid by customer' in m.inner_text('#view'),m.inner_text('#view')[:300])
a=b.page(); go(a,'store/'+sl+'?lang=ar',2300); ok('2: العربي مثل ما كان','على العميل' in a.inner_text('#app'))
# ==== 3 صفحة الشركاء بدون كلام عن الرسوم أو النسبة
for l,w in (('en',r'\bfees?\b|percentage|commission'),('ar','رسوم|نسبة|عمولة')): go(a if l=='ar' else c,'partners?lang='+l,1700); t=(a if l=='ar' else c).inner_text('#app'); ok('3: صفحة الشركاء '+l,len(t)>300 and not re.search(w,t,re.I),re.findall('.{0,30}(?:'+w+').{0,30}',t,re.I))
er=lambda p:[x for x in p.errors if '404' not in x]
for n,p_ in (('المتجر',m),('التوصيل',p),('المورد',s),('الداعم',j),('العميل',c)): ok('بدون أخطاء: '+n,not er(p_),er(p_)[:2])
print('=== FAIL',len(F),F)
