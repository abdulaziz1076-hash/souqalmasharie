import sys, json, re, time
import os; os.makedirs('/tmp/e21',exist_ok=True)
from harness import B, BASE
import psycopg2
db=psycopg2.connect(dbname=__import__('os').environ.get('DB','souq3'),user=os.environ.get('PGUSER','root'),host='/var/run/postgresql'); db.autocommit=True
def q(sql,*a):
    c=db.cursor(); c.execute(sql,a)
    try: return c.fetchall()
    except Exception: return None
b=B(); ERR=[]
def P(w=390,mob=True):
    pg=b.page(w,900,mob); return pg
def chk(pg,tag):
    if pg.errors: ERR.append((tag,pg.errors[:4])); print('ERR',tag,pg.errors[:4])
def shot(pg,name,full=True): pg.screenshot(path=f'/tmp/e21/{name}.png',full_page=full)
def signup(pg,email,name):
    pg.goto(BASE+'login.html?mode=signup'); pg.wait_for_timeout(800)
    pg.fill('#nm',name); pg.fill('#em',email); pg.fill('#pw','password123'); pg.click('#f button.btn-p'); pg.wait_for_timeout(2000)

# 1) merchant account + own store 1
m=P(1280,False); signup(m,'merchant@test.ae','تاجر السوشي')
uid=q("select id from auth.users where email='merchant@test.ae'")[0][0]
q("update stores set owner_id=%s where id=1",uid)
m.goto(BASE+'dashboard.html#home'); m.wait_for_timeout(2500); shot(m,'m_home',False); chk(m,'m_home')
print('merchant url', m.url)

# 2) guest customer: product -> option -> cart -> send
c=P(); pid=q("select id from products where name='تمبورا باك'")[0][0]
c.goto(BASE+'product.html?id='+pid); c.wait_for_timeout(1500)
c.click('.sticky-buy [data-buy]'); c.wait_for_timeout(500)
print('toast need option:', c.locator('.toast').inner_text() if c.locator('.toast').count() else None)
c.click('[data-opt="حار"]'); c.click('.sticky-buy [data-q="1"]'); c.click('.sticky-buy [data-buy]'); c.wait_for_timeout(600)
c.click('.sheet a.btn-p'); c.wait_for_timeout(2000)
shot(c,'c_cart'); chk(c,'cart')
c.check('input[name=f1][value=delivery]'); c.wait_for_timeout(400); c.select_option('#cem','أبوظبي'); c.wait_for_timeout(500); c.fill('#cname','سارة علي'); c.fill('#cwa','0501234567'); c.fill('#carea','خليفة أ'); c.fill('#cwhen','بكرة العصر')
c.check('[data-agree="1"]'); c.click('[data-send="1"]'); c.wait_for_timeout(2000)
shot(c,'c_sent',False); chk(c,'send')
num=q("select number, token, subtotal, delivery_fee, fulfillment, customer_level from orders order by created_at desc limit 1")[0]; print('order',num)
tok=num[1]
c.click('.sheet a[href^="/track"]'); c.wait_for_timeout(2000); shot(c,'c_track_new'); chk(c,'track new')
print('stock after', q("select stock from products where id=%s",pid))

# 3) merchant confirms
m.goto(BASE+'dashboard.html#orders'); m.wait_for_timeout(2500); shot(m,'m_orders_new'); chk(m,'m_orders')
oid=q("select id from orders where token=%s",tok)[0][0]
m.click(f'[data-act="confirm"][data-o="{oid}"]'); m.wait_for_timeout(1500)
print('after confirm sheet:', m.locator('.sheet').count()); shot(m,'m_after_confirm',False)
m.click('.sheet [data-close]'); m.wait_for_timeout(300)
# propose
m.click('[data-t="active"]'); m.wait_for_timeout(1500)
m.click(f'[data-act="propose"][data-o="{oid}"]'); m.wait_for_timeout(500)
m.fill('#pn','الحار خلص، نسويه عادي بنفس السعر؟'); m.fill('#pt','95'); m.click('#pf button'); m.wait_for_timeout(1500)
m.click('.sheet [data-close]') if m.locator('.sheet').count() else None
# customer accepts
c.goto(BASE+'track.html?t='+tok); c.wait_for_timeout(1500); shot(c,'c_track_proposal'); c.click('#pAcc'); c.wait_for_timeout(1500)
print('after accept', q("select status, proposal_status, subtotal from orders where id=%s",oid))
# merchant progress
m.goto(BASE+'dashboard.html#orders'); m.wait_for_timeout(1000); m.click('[data-t="active"]'); m.wait_for_timeout(1500)
for act in ['preparing','ready','courier','out']:
    if act=='courier':
        m.click(f'[data-act="courier"][data-o="{oid}"]'); m.wait_for_timeout(1200); shot(m,'m_courier',False); m.click('.sheet [data-close]'); m.wait_for_timeout(300); continue
    m.click(f'[data-act="{act}"][data-o="{oid}"]'); m.wait_for_timeout(1500)
    if m.locator('.sheet [data-close]').count(): m.click('.sheet [data-close]'); m.wait_for_timeout(300)
    m.click('[data-t="active"]'); m.wait_for_timeout(1200)
    print(act, q("select status from orders where id=%s",oid))
shot(m,'m_orders_out')
m.click(f'[data-act="delivered"][data-o="{oid}"]'); m.wait_for_timeout(600); m.click('#dlf button.btn-p'); m.wait_for_timeout(1500)
print('delivered', q("select status, delivered_at is not null from orders where id=%s",oid), q("select orders_done, points, confirms_total, confirms_fast from stores where id=1"))
# customer reviews + case
c.goto(BASE+'track.html?t='+tok); c.wait_for_timeout(1500)
print('guest review form', c.locator('#rvf').count(), 'login link', c.locator('text=ادخل وقيّم').count())
signup(c,'reviewer@test.ae','عميل يقيّم'); c.goto(BASE+'track.html?t='+tok); c.wait_for_timeout(1800)
c.click('[data-r="4"]'); c.fill('#rvc','طعم حلو، بس وصل متأخر شوي'); c.click('#rvf button.btn-p'); c.wait_for_timeout(1500)
c.evaluate("Object.keys(localStorage).filter(k=>k.includes('auth')||k.startsWith('sb-')).forEach(k=>localStorage.removeItem(k))"); c.reload(); c.wait_for_timeout(1500)
c.click('#caseBtn'); c.wait_for_timeout(500); c.select_option('#kk','not_as_described'); c.fill('#kd','الكمية أقل من الصورة'); c.click('#kf button'); c.wait_for_timeout(1500)
shot(c,'c_track_done'); chk(c,'track done')
# merchant replies case + review
m.goto(BASE+'dashboard.html#reviews'); m.wait_for_timeout(2000); shot(m,'m_reviews'); chk(m,'m_reviews')
m.fill('[data-cf] textarea','نعتذر منك، بنعوضك في طلبك الجاي'); m.click('[data-cf] button.btn-p'); m.wait_for_timeout(1500)
m.fill('[data-rf] input','شكراً لك، نسعد بخدمتك'); m.click('[data-rf] button'); m.wait_for_timeout(1200)
# customer escalates
c.goto(BASE+'track.html?t='+tok); c.wait_for_timeout(1500); c.click('#cEsc'); c.wait_for_timeout(1200)
print('case', q("select status, merchant_reply from order_cases"))
# 4) partner applies, admin approves
pp=P(); pp.goto(BASE+'partners.html#join'); pp.wait_for_timeout(1200); pp.check('[name=jk][value=courier]'); pp.fill('#org','مندوب أبو خالد'); pp.select_option('#em2','أبوظبي'); pp.fill('#ph','0559998877'); pp.fill('#dt','توصيل داخل أبوظبي والعين'); pp.check('#ok'); pp.click('#pf button.btn-p'); pp.wait_for_timeout(1500); chk(pp,'partner apply')
a=P(1280,False); signup(a,'admin@test.ae','المشرف'); aid=q("select id from auth.users where email='admin@test.ae'")[0][0]; q("insert into admin_users values (%s) on conflict do nothing",aid)
a.goto(BASE+'admin.html'); a.wait_for_timeout(2500); shot(a,'a_home',False); chk(a,'admin home')
a.goto(BASE+'admin.html#partners'); a.wait_for_timeout(2000); a.click('[data-ap]'); a.wait_for_timeout(2000); a.fill('#psv','توصيل نفس اليوم'); a.click('#ptf button.btn-p'); a.wait_for_timeout(1500); shot(a,'a_partners',False); chk(a,'admin partners')
a.goto(BASE+'admin.html#cases'); a.wait_for_timeout(2000); shot(a,'a_cases',False); a.click('[data-dec]'); a.wait_for_timeout(500); a.select_option('#ds','resolved'); a.fill('#do','التاجر عوض العميل'); a.click('#df button'); a.wait_for_timeout(1500); chk(a,'admin cases')
a.goto(BASE+'admin.html#log'); a.wait_for_timeout(1500); shot(a,'a_log',False); chk(a,'admin log')
print('log', q("select action, target from admin_log order by id"))
# merchant courier sheet now lists partner
m.goto(BASE+'partners.html'); m.wait_for_timeout(1500); shot(m,'partners_dir',False)
# 5) customer account
c2=P(); c2.goto(BASE+'product.html?id='+pid); c2.wait_for_timeout(1200); c2.click('.gallery .favb'); c2.wait_for_timeout(300)
signup(c2,'cust@test.ae','نورة'); print('cust url', c2.url); c2.wait_for_timeout(1500); shot(c2,'c_account'); chk(c2,'account')
print('fav server', q("select kind, ref from favorites"))
print('profile', q("select name, points, level from customer_profiles"))
# merchant product editor
m.goto(BASE+'dashboard.html#products'); m.wait_for_timeout(2000); m.click('[data-ed]'); m.wait_for_timeout(800); shot(m,'m_prod_edit',False); chk(m,'prod edit')
m.goto(BASE+'dashboard.html#delivery'); m.wait_for_timeout(2000); shot(m,'m_ops'); chk(m,'ops')
m.click('#of button.btn-p'); m.wait_for_timeout(1500); chk(m,'ops save')
for vv in ['policies','status','license','store','finance']:
    m.goto(BASE+'dashboard.html#'+vv); m.wait_for_timeout(1800); shot(m,'m_'+vv); chk(m,vv)
m.goto(BASE+'dashboard.html#home'); m.wait_for_timeout(2000); shot(m,'m_home2'); chk(m,'home2')
c.goto(BASE+'orders.html'); c.wait_for_timeout(2000); shot(c,'c_orders'); chk(c,'orders')

# 6) blog: customer votes + comments, admin posts + hides, merchant comment badge
c2.goto(BASE+'post.html?s=discussion-plans'); c2.wait_for_timeout(1800)
c2.click('[data-v="1"]'); c2.wait_for_timeout(800); c2.fill('#cb','أفضل يبقى مجاني للبداية'); c2.click('#cf button'); c2.wait_for_timeout(1500); chk(c2,'blog vote+comment'); shot(c2,'c_post')
print('votes', q("select votes_up, votes_down, comments_count from posts where slug='discussion-plans'"), q("select author, role from post_comments"))
c2.click('[data-v="1"]'); c2.wait_for_timeout(800); print('unvote', q("select votes_up from posts where slug='discussion-plans'"))
m.goto(BASE+'post.html?s=discussion-plans'); m.wait_for_timeout(1500); m.fill('#cb','كتاجر أبي تقارير أكثر'); m.click('#cf button'); m.wait_for_timeout(1500); chk(m,'merchant comment')
print('comments', q("select author, role from post_comments order by id"))
a.goto(BASE+'admin.html#blog'); a.wait_for_timeout(2000); chk(a,'admin blog'); a.click('#np'); a.wait_for_timeout(600)
a.select_option('#bk','news'); a.fill('#bt','إطلاق النسخة الجديدة'); a.fill('#bsl','launch-v2'); a.fill('#be','وش الجديد في سوق المشاريع'); a.fill('#bb','## الجديد\n\n- تتبع الطلب\n- **تقييمات**\n\n| أ | ب |\n|---|---|\n| 1 | 2 |'); a.wait_for_timeout(300)
a.click('#bf button.btn-p'); a.wait_for_timeout(1500); chk(a,'admin post create'); shot(a,'a_blog',False)
a.click('[data-bt="cm"]'); a.wait_for_timeout(1200); a.click('[data-hc]'); a.wait_for_timeout(1200); chk(a,'admin hide comment')
print('posts', q("select slug, kind, status, published_at is not null from posts order by id"), 'hidden', q("select count(*) from post_comments where hidden"), q("select comments_count from posts where slug='discussion-plans'"))
c.goto(BASE+'blog.html'); c.wait_for_timeout(1500); shot(c,'blog'); chk(c,'blog list')
c.goto(BASE+'post.html?s=launch-v2'); c.wait_for_timeout(1500); print('rendered table', c.locator('.prose table').count(), 'li', c.locator('.prose li').count()); chk(c,'post render')
# 7) merchant QR with logo + no plans
m.set_viewport_size({'width':390,'height':860})
m.goto(BASE+'dashboard.html#share'); m.wait_for_timeout(2500); chk(m,'share qr'); shot(m,'m_share')
print('qr drawn', m.evaluate("(()=>{const c=document.querySelector('#qrc'); if(!c) return null; const d=c.getContext('2d').getImageData(c.width/2,c.width/2,1,1).data; return [c.width,c.height,Array.from(d)]})()"))
print('plan nav', m.locator('a[href="#plan"]').count())
m.goto(BASE+'dashboard.html#orders'); m.wait_for_timeout(2000); shot(m,'m_orders_phone'); chk(m,'orders phone')
m.set_viewport_size({'width':1280,'height':900})
# 8) guest cancel restocks
def guest_order(pg, opt):
    pg.goto(BASE+'product.html?id='+pid); pg.wait_for_timeout(1500); pg.click(f'[data-opt="{opt}"]'); pg.click('.sticky-buy [data-buy]'); pg.wait_for_timeout(600)
    pg.goto(BASE+'cart.html'); pg.wait_for_timeout(1500)
    pg.check('input[name=f1][value=delivery]'); pg.wait_for_timeout(400); pg.select_option('#cem','أبوظبي'); pg.wait_for_timeout(500); pg.fill('#cname','سالم'); pg.fill('#cwa','0501112233'); pg.fill('#carea','خليفة أ'); pg.locator('input[name=d1]').count() and pg.locator('input[name=d1]').first.evaluate('e=>e.click()'); pg.check('[data-agree="1"]'); pg.click('[data-send="1"]'); pg.wait_for_timeout(2000)
    return q("select token from orders order by created_at desc limit 1")[0][0]
g=P(); st0=q("select stock from products where id=%s",pid)[0][0]
tok=guest_order(g,'عادي'); chk(g,'guest order 2')
print('stock', st0, '->', q("select stock from products where id=%s",pid))
g.goto(BASE+'track.html?t='+tok); g.wait_for_timeout(1500); g.click('#cancel'); g.wait_for_timeout(400); g.click('#cf button'); g.wait_for_timeout(1500); chk(g,'guest cancel')
print('after cancel', q("select status from orders where token=%s",tok), q("select stock from products where id=%s",pid))
# 9) expire job
tok2=guest_order(g,'حار')
q("update orders set created_at=now()-interval '25 hours' where token=%s",tok2); q("select public.expire_orders()")
print('expired', q("select status from orders where token=%s",tok2), q("select orders_declined, stock from stores, products where stores.id=1 and products.id=%s",pid))
# 10) claim link for store 2
q("select set_config('request.jwt.claims', json_build_object('sub', %s::text,'role','authenticated','aal','aal2')::text, false)", str(aid))
code=q("select public.admin_claim_code(2)")[0][0]; print('claim code', code)
cl=P(); cl.goto(BASE+'signup.html?claim='+code); cl.wait_for_timeout(1200); cl.fill('#em','owner2@test.ae'); cl.fill('#pw','password123'); cl.click('#f button.btn-p'); cl.wait_for_timeout(3000); chk(cl,'claim')
print('claim url', cl.url, q("select s.id from stores s join auth.users u on u.id=s.owner_id where u.email='owner2@test.ae'"))
# 11) customer deletes data
c2.goto(BASE+'account.html'); c2.wait_for_timeout(1800); c2.click('#del'); c2.wait_for_timeout(400); c2.click('.sheet .btn-bad'); c2.wait_for_timeout(1500); chk(c2,'delete data')
print('deleted', q("select count(*) from customer_profiles"), q("select count(*) from deletion_requests"))
b.close(); print('ERRORS', ERR)
