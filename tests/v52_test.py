import os; os.makedirs('/tmp/v52',exist_ok=True)
import subprocess,json,random
exec(open('v502_test.py').read().split("n=random.randint")[0].split('"""',2)[2])
from harness import overflow
E=[]; b=B(); n=random.randint(1000,9999)
def page(w=390):
    p=b.page(w,844,w<700); p.on('pageerror',lambda e:E.append(str(e))); return p
def login(e,w=390):
    p=page(w); p.goto(BASE+'login'); p.wait_for_timeout(900); p.fill('#em',e); p.fill('#pw','password123'); p.click('#f .btn-p'); p.wait_for_timeout(2500); return p
T=lambda p:p.inner_text('body'); shot=lambda p,x,f=True:p.screenshot(path=f'/tmp/v52/{x}.png',full_page=f)
def tok(e): return http('auth/v1/token?grant_type=password',{'email':e,'password':'password123'})['access_token']
mt=tok('merchant@test.ae'); at=tok('admin@test.ae')
sid=q("select id from stores where owner_id=(select id from auth.users where email='merchant@test.ae')")
q(f"set session_replication_role=replica; update stores set mode='open',pickup=true,delivers=true,emirate='دبي',delivery_plan=null,delivery_fees='{{\"دبي\":20,\"الشارقة\":30}}',category='sweets',whatsapp='971501234567',day_cap=null,min_order=null,hours=null where id={sid}")
for t in 'program_joins programs quotes supply_items acc_reviews acc_notes acc_links partner_rates'.split(): q('delete from '+t)
q("delete from shipments; delete from partner_settles; delete from fin_counts"); q("delete from partners")
pid=q(f"insert into products(store_id,name,price,is_available,description,images,ingredients) values({sid},'صندوق {n}',100,true,'وصف طويل كفاية للمنتج','{{assets/img/icon-512.png}}','طحين') returning id")
cnt=[0]
def order(st='confirmed',em='دبي'):
    cnt[0]+=1; r=rpc('place_order',{'p_store':int(sid),'p_items':[{'id':pid,'qty':1}],'p_phone':f'0503{n}{cnt[0]:02d}','p_name':'سارة العلي','p_fulfillment':'delivery','p_emirate':em,'p_area':'البرشاء 1','p_location':'https://maps.google.com/?q=25.1,55.2'})
    assert not er(r),r
    i=q(f"select id from orders where store_id={sid} order by created_at desc limit 1")
    if st!='new':
        for a in ['confirm','preparing','ready']:
            x=rpc('order_action',{'p_order':i,'p_action':a,'p_due':'2027-01-20T12:00:00Z','p_text':None,'p_total':None},mt); assert not er(x),(a,x)
            if {'confirm':'confirmed'}.get(a,a)==st: break
    return i
S=lambda i,c: q(f"select {c} from shipments where order_id='{i}' order by sent_at desc limit 1")
O=lambda i,c: q(f"select {c} from orders where id='{i}'")
# ---- الشريك والربط
p1=q("insert into partners(kind,name,whatsapp,is_active,emirates) values('delivery','سريع للتوصيل','971505555555',true,'{}') returning id"); p2=q("insert into partners(kind,name,is_active) values('courier','مندوب خالد',true) returning id"); ps=q("insert into partners(kind,name,is_active) values('supplier','مورد',true) returning id")
lk=lambda p,t=at: rpc('admin_partner_link',{'p_id':int(p)},t)
ok('الرابط للإدارة بس','not_allowed' in er(lk(p1,mt)),lk(p1,mt)); c=lk(p1); ok('الكود ثابت',c['code'] and c==lk(p1),c); ok('المورد له رابط',bool(lk(ps).get('code')))
o1=order(); ok('ما فيه شركات قبل الربط',rpc('ship_offers',{'p_order':o1},mt)==[])
pt,pu=user(f'co{n}@t.ae'); cl=lambda code,yes,t: rpc('partner_claim',{'p_code':code,'p_ok':yes},t)
ok('كود غلط',cl('abc',True,pt) is None); ok('الاسم قبل الموافقة',cl(c['code'],False,pt)=='سريع للتوصيل' and q('select count(*) from partner_accounts')=='0')
ok('زائر ما يقدر',er(cl(c['code'],True,None))!=''); ok('ربط',cl(c['code'],True,pt)=='سريع للتوصيل'); xt,xu=user(f'x{n}@t.ae'); ok('مرة وحدة',cl(c['code'],True,xt) is None); ok('الإدارة تشوف الإيميل',lk(p1).get('email')==f'co{n}@t.ae')
r=rpc('my_role',{},pt); ok('الدور',r['partner']['name']=='سريع للتوصيل' and not r['store'],r); ok('الغريب بلا لوحة',rpc('partner_home',{},xt) is None)
for _ in range(11): z=cl('zzz',True,xt)
ok('حد المحاولات','too_many_tries' in er(z),z)
# ---- الأسعار
sv=lambda d,t=pt: rpc('partner_save',{'p':d},t)
ok('يستقبل بدون أسعار: يرفض','rates_required' in er(sv({'rates':{},'takes':True}))); ok('منطقة غلط','bad_input' in er(sv({'rates':{'قطر':5},'takes':True}))); ok('سعر سالب','bad_amount' in er(sv({'rates':{'دبي':-5},'takes':True})))
x=sv({'rates':{'دبي':15,'الشارقة':25.5},'takes':True,'return_fee':10,'ship_note':'سيارات مبردة','emirates':['دبي']}); ok('حفظ',not er(x),x); ok('المتجر ما يعدل',er(sv({'rates':{'دبي':1},'takes':True},mt))!='')
of=rpc('ship_offers',{'p_order':o1},mt); ok('العرض',len(of)==1 and float(of[0]['price'])==15 and float(of[0]['return_fee'])==10,of); ok('غيره ما يشوف العروض',er(rpc('ship_offers',{'p_order':o1},xt))!='')
q(f"set session_replication_role=replica; update stores set emirate='عجمان' where id={sid}"); ok('من إمارة ثانية ما تطلع',rpc('ship_offers',{'p_order':o1},mt)==[]); q(f"set session_replication_role=replica; update stores set emirate='دبي' where id={sid}")
# ---- الإرسال
send=lambda o,col=120,pr=15,p=None,t=mt,nt=None: rpc('ship_send',{'p_order':o,'p_partner':int(p or p1),'p_collect':col,'p_price':pr,'p_note':nt},t)
on=order('new'); ok('طلب ما تأكد','bad_transition' in er(send(on))); ok('سعر تغير','price_changed' in er(send(o1,pr=14))); ok('شريك بدون لوحة','partner_off' in er(send(o1,p=p2))); ok('مبلغ سالب','bad_amount' in er(send(o1,-1))); ok('غريب','not_allowed' in er(send(o1,t=xt)))
s1=send(o1,nt='لا تنقلب'); ok('انرسل',not er(s1),s1); ok('مرتين يرفض','ship_exists' in er(send(o1))); ok('تنبيه الشركة',q("select count(*) from notify_queue where aud='partner' and title='طلب توصيل جديد'")!='0')
ls=lambda t,k=pt: rpc('partner_ships',{'p_tab':t},k)
v=ls('new'); ok('قبل القبول: بدون بيانات العميل',len(v)==1 and v[0]['customer'] is None and v[0]['store']['lat'] is None and '0503' not in json.dumps(v) and '97150300' not in json.dumps(v),v); ok('غريب ما يشوف',ls('new',xt)==[])
import urllib.request,urllib.error
def get(path,tk=None):
    try: return json.loads(urllib.request.urlopen(urllib.request.Request(BASE+'rest/v1/'+path,headers={'apikey':anon(),'Authorization':'Bearer '+(tk or anon())})).read())
    except urllib.error.HTTPError as e: return {'err':e.read().decode() or 'x'}
ok('الجداول مقفولة',get('shipments?select=id',pt)==[] and len(get('shipments?select=id',mt))>0 and er(get('shipments?select=id'))!='' and all(er(get(x+'?select=*',mt))!='' for x in ('ship_keys','partner_claims','partner_accounts')),get('shipments?select=id'))
act=lambda i,a,p={},t=pt: rpc('ship_act',{'p_id':i,'p_action':a,'p':p},t)
ok('غريب ما يحرك',er(act(s1,'accept',{},xt))!=''); ok('يستلم قبل القبول: يرفض','bad_transition' in er(act(s1,'picked'))); ok('قبول',not er(act(s1,'accept')),''); v=ls('live')[0]; ok('بعد القبول: العميل يطلع',v['customer']['name']=='سارة العلي' and v['customer']['location'],v); ok('اسم الشركة في الطلب',O(o1,"delivery_info->>'co'")=='سريع للتوصيل')
ok('الدالة الداخلية مقفولة',er(rpc('ship_move',{'p_id':s1,'p_action':'delivered','p':{'amount':0},'p_driver':False},pt))!='')
ok('سايق بدون جوال','driver_required' in er(act(s1,'driver',{'name':'علي','phone':'1'}))); act(s1,'driver',{'name':'علي','phone':'971509999999'}); k1=ls('live')[0]['key']; act(s1,'driver',{'name':'علي محمد','phone':'971509999999'}); ok('نفس السايق نفس الرابط',ls('live')[0]['key']==k1); act(s1,'driver',{'name':'سعيد','phone':'971508888888'}); k2=ls('live')[0]['key']
dp=lambda k: rpc('driver_page',{'p_key':k}); da=lambda k,a,p={}: rpc('driver_act',{'p_key':k,'p_action':a,'p':p})
ok('السايق القديم وقف',k1!=k2 and dp(k1) is None and 'link_gone' in er(da(k1,'picked'))); d=dp(k2); ok('صفحة السايق',float(d['collect'])==120 and d['customer']['phone'].startswith('9715') and d['note']=='لا تنقلب',d); ok('السايق ما يقبل أو يرجع','bad_input' in er(da(k2,'returned')))
ok('استلم',not er(da(k2,'picked')) and O(o1,'status')=='out' and S(o1,'status')=='picked'); tk=O(o1,'token'); tr=rpc('track_order',{'p_token':tk}); ok('العميل يشوف السايق',tr['ship']['driver']=='سعيد',tr.get('ship'))
ok('المتجر ما يقفله','with_courier' in er(rpc('order_action',{'p_order':o1,'p_action':'delivered','p_due':None,'p_text':None,'p_total':None},mt)) and 'with_courier' in er(rpc('deliver_order',{'p_order':o1,'p_paid':1,'p_method':'كاش'},mt))); ok('ما ينلغي بعد الاستلام','ship_late' in er(rpc('ship_cancel',{'p_id':s1},mt)))
ok('ما تسلم بدون سبب','reason_required' in er(da(k2,'failed'))); da(k2,'failed',{'text':'ما يرد'}); ok('فشل',S(o1,'status')=='failed' and O(o1,'status')=='out'); da(k2,'picked'); ok('محاولة ثانية',S(o1,"status||tries")=='picked2')
od=q(f"select orders_done from stores where id={sid}"); ok('مبلغ غلط','bad_amount' in er(da(k2,'delivered',{'amount':-1}))); x=da(k2,'delivered',{'amount':120}); ok('تسلّم',not er(x) and O(o1,'status')=='delivered' and S(o1,"collected||'/'||charge")=='120.00/15.00',(x,S(o1,"collected||'/'||charge")))
ok('مرتين يرفض','bad_transition' in er(da(k2,'delivered',{'amount':120}))); d=dp(k2); ok('بعد التسليم: بدون بيانات','customer' not in d and d['status']=='delivered',d); ok('نقاط المتجر',q(f"select orders_done from stores where id={sid}")==str(int(od)+1))
fe=q(f"select string_agg(kind||amount||method,',' order by kind) from fin_entries where order_id='{o1}'"); ok('السندات',fe=='payment15.00مع شركة التوصيل,receipt120.00مع شركة التوصيل',fe); ok('الفاتورة',q(f"select count(*) from invoices where order_id='{o1}'")=='1')
# ---- الرجوع والإلغاء والاعتذار
o2=order('ready','الشارقة'); s2=send(o2,130,25.5); act(s2,'reject',{'text':'ما عندنا سايق'}); ok('اعتذار',S(o2,'status')=='rejected' and O(o2,'status')=='ready'); i0=O(o2,'delivery_info'); s2=send(o2,130,25.5); act(s2,'accept'); x=rpc('order_action',{'p_order':o2,'p_action':'out','p_due':None,'p_text':None,'p_total':None},mt); ok('المتجر سلّمه للشركة',not er(x) and S(o2,'status')=='picked',x)
act(s2,'failed',{'text':'رفض'}); act(s2,'returned'); ok('رجع برسوم',S(o2,"status||charge")=='returned10.00' and O(o2,'status')=='out'); ok('اسم الشركة ينشال',O(o2,'delivery_info')==i0,(i0,O(o2,'delivery_info'))); s3=send(o2,130,25.5); ok('إرسال ثاني',not er(s3),s3); rpc('ship_cancel',{'p_id':s3},mt); ok('إلغاء المتجر',S(o2,'status')=='cancelled')
x=rpc('order_action',{'p_order':o2,'p_action':'no_show','p_due':None,'p_text':'رفض','p_total':None},mt); ok('ما استلم بعد الرجوع',not er(x) and O(o2,'status')=='no_show',x)
o3=order(); s3=send(o3); act(s3,'accept'); act(s3,'driver',{'name':'علي','phone':'971509999999'}); k3=ls('live')[0]['key']; rpc('order_action',{'p_order':o3,'p_action':'cancel','p_due':None,'p_text':'ظرف','p_total':None},mt); ok('إلغاء الطلب يلغي الشحنة',S(o3,'status')=='cancelled' and dp(k3) is None)
o4=order('ready'); s4=send(o4); act(s4,'accept'); act(s4,'picked'); q(f"update shipments set picked_at=now()-interval '13 hours' where id='{s4}'"); x=rpc('deliver_order',{'p_order':o4,'p_paid':120,'p_method':'كاش'},mt); ok('بعد 12 ساعة المتجر يقفل',not er(x) and S(o4,"status||collected||charge")=='delivered120.0015.00',(x,S(o4,"status||collected||charge")))
# ---- المهلة
o5=order(); s5=send(o5); q(f"update shipments set sent_at=now()-interval '40 minutes' where id='{s5}'"); q('select ship_tick()'); ok('تذكير',S(o5,'reminded_at is not null')=='t'); q(f"update shipments set sent_at=now()-interval '3 hours' where id='{s5}'"); q('select ship_tick()'); ok('خبر المتجر',S(o5,'told_at is not null')=='t'); q(f"update shipments set sent_at=now()-interval '13 hours' where id='{s5}'"); q('select expire_orders()'); ok('إلغاء بعد 12 ساعة',S(o5,'status')=='cancelled')
# ---- الحساب
q(f"insert into fin_counts(store_id,cash,bank,opening,counted_at) values({sid},100,100,true,now()-interval '1 day')"); q(f"update fin_entries set created_at=now()-interval '3 days' where store_id={sid} and method<>'مع شركة التوصيل'")
x=rpc('submit_count',{'p_cash':100,'p_bank':100},mt); ok('العد يتجاهل اللي عند الشركة',x.get('ok') is True,x)
mo=rpc('partner_money',{},pt); ok('الحساب 120-15-10',len(mo['stores'])==1 and float(mo['stores'][0]['net'])==200,mo['stores']); du=rpc('store_ship_money',{'p_store':int(sid)},mt); ok('المتجر يشوف نفسه',float(du['due'][0]['net'])==200,du); ok('غريب ما يشوف',rpc('store_ship_money',{'p_store':int(sid)},xt) is None)
st=lambda a,m='تحويل بنكي',t=pt: rpc('partner_settle',{'p_store':int(sid),'p_net':a,'p_method':m,'p_note':'حوالة 55'},t)
ok('مبلغ تغير','net_changed' in er(st(90))); t1=st(200); ok('تسوية',not er(t1),t1); ok('مرتين','nothing_due' in er(st(200))); rp=lambda i,y,nt=None,t=mt: rpc('settle_reply',{'p_id':i,'p_ok':y,'p_note':nt},t)
ok('الشركة ما تأكد عن المتجر',er(rp(t1,True,None,pt))!=''); ok('اعتراض بسبب','reason_required' in er(rp(t1,False))); rp(t1,False,'ما وصل المبلغ'); ok('رجعت مفتوحة',float(rpc('partner_money',{},pt)['stores'][0]['net'])==200); t2=st(200); ok('تأكيد',not er(rp(t2,True)) and 'bad_transition' in er(rp(t2,True)))
fe=q(f"select string_agg(distinct method,',') from fin_entries where order_id in ('{o1}','{o2}')"); ok('السندات صارت بنكي',fe=='تحويل بنكي',fe); x=rpc('submit_count',{'p_cash':100,'p_bank':300},mt); ok('العد بعد التأكيد',x.get('ok') is True,x)
# ---- الموظف
r=rpc('staff_save',{'p_id':None,'p_scope':'partner','p_name':'منى','p_email':f'w{n}@t.ae','p_perms':['ship']},pt); ok('دعوة موظف',not er(r),r); ok('المتجر ما يضيف موظف شركة',er(rpc('staff_save',{'p_id':None,'p_scope':'partner','p_name':'م','p_email':'a@a.ae','p_perms':['ship']},mt))!='')
wt,wu=user(f'w{n}@t.ae'); iv=rpc('my_role',{},wt)['invites']; ok('الدعوة باسم الشركة',iv and iv[0]['store']=='سريع للتوصيل',iv); x=rpc('staff_accept',{'p_code':iv[0]['code']},wt); ok('قبل',x.get('scope')=='partner',x); ok('يشوف التوصيل بس',isinstance(ls('done',wt),list) and len(ls('done',wt))>0 and rpc('partner_money',{},wt)['stores']==[] and er(sv({'rates':{'دبي':1},'takes':True},wt))!='')
o6=order(); s6=send(o6); ok('الموظف يقبل',not er(act(s6,'accept',{},wt)))
rpc('staff_stop',{'p_id':int(q(f"select id from staff where email='w{n}@t.ae'"))},pt); ok('الموقوف يطلع',rpc('partner_home',{},wt) is None and er(act(s6,'reject',{'text':'x'},wt))!='')
ok('فك الربط وعنده شحنات','partner_busy' in er(rpc('admin_partner_unlink',{'p_id':int(p1)},at)))
# ---- الشاشات
g=login(f'co{n}@t.ae'); ok('يدخل على لوحته','/partner' in g.url,g.url); g.wait_for_timeout(1200); shot(g,'p_home'); g.goto(BASE+'partner#ship'); g.reload(); g.wait_for_timeout(1800); shot(g,'p_new'); ok('العنوان','لوحة سريع' in g.title(),g.title())
o7=order('ready'); m=login('merchant@test.ae'); m.goto(BASE+'dashboard/orders'); m.wait_for_timeout(2500); m.click('[role=tab]:has-text("جارية")'); m.wait_for_timeout(1500); shot(m,'m_orders'); m.click(f'[data-act="shipto"][data-o="{o7}"]'); m.wait_for_timeout(1200); shot(m,'m_send',False); ok('المتجر: السعر والمبلغ','سريع للتوصيل' in T(m) and m.input_value('#stc')=='120'); m.click('#stp .btn-p'); m.wait_for_timeout(1500); ok('انرسل من الشاشة',S(o7,'status')=='sent',T(m)[-300:]); shot(m,'m_sent')
g.reload(); g.wait_for_timeout(2200); shot(g,'p_new2'); g.click('[data-a="accept"]'); g.wait_for_timeout(1600); shot(g,'p_live'); g.locator(f'article:has-text("{O(o7,"number")}") [data-a="driver"]').first.click(); g.wait_for_timeout(500); shot(g,'p_driver',False); g.fill('#dn','راشد'); g.fill('#dp','0507777777'); g.click('#df .btn-p'); g.wait_for_timeout(1800); shot(g,'p_link',False); href=g.get_attribute('.ovl .btn-wa','href'); ok('رابط السايق','driver%3Fk%3D' in href and href.startswith('https://wa.me/971507777777'),href)
k=q(f"select key from ship_keys where ship_id='{S(o7,'id')}'"); d=page(); d.goto(BASE+'driver?k='+k); d.wait_for_timeout(1800); shot(d,'d1'); ok('السايق يشوف','استلم من' in T(d) and 'سارة العلي' in T(d)); d.click('#pk'); d.wait_for_timeout(400); d.locator('.ovl button:has-text("نعم")').click(); d.wait_for_timeout(1500); shot(d,'d2'); ok('في الطريق','في الطريق للعميل' in T(d))
tr=page(); tr.goto(BASE+'track?t='+O(o7,'token')); tr.wait_for_timeout(1800); shot(tr,'t'); ok('العميل: السايق','راشد' in T(tr))
m.goto(BASE+'dashboard/orders'); m.wait_for_timeout(2300); m.click('[role=tab]:has-text("جارية")'); m.wait_for_timeout(1500); shot(m,'m_picked'); ok('المتجر: ما يقفله',m.locator(f'[data-act="delivered"][data-o="{o7}"]').count()==0 and 'يتقفل بروحه' in T(m))
d.click('#dl'); d.wait_for_timeout(400); shot(d,'d3',False); d.fill('#xa','100'); d.click('#xf .btn-p'); d.wait_for_timeout(400); d.locator('.ovl button:has-text("هذا الصحيح")').click(); d.wait_for_timeout(1800); shot(d,'d4'); ok('تقفل','تم التسليم' in T(d) and 'سارة' not in T(d) and S(o7,'collected')=='100.00',T(d)); d.goto(BASE+'driver?k=bad'); d.wait_for_timeout(1000); ok('رابط غلط','ما عاد يشتغل' in T(d))
g.goto(BASE+'partner#money'); g.reload(); g.wait_for_timeout(1800); shot(g,'p_money'); g.click('[data-s]'); g.wait_for_timeout(400); g.click('#sf .btn-p'); g.wait_for_timeout(1500); ok('سجّل التحويل',q("select count(*) from partner_settles where status='sent'")=='1')
m.goto(BASE+'dashboard/finance'); m.wait_for_timeout(3500); m.locator('#shipM').scroll_into_view_if_needed(); shot(m,'m_fin'); m.click('[data-sok]'); m.wait_for_timeout(400); m.locator('.ovl button:has-text("نعم")').last.click(); m.wait_for_timeout(1500); ok('المتجر أكد',q("select count(*) from partner_settles where status='ok'")=='2')
for h in ('rates','staff','info','drivers','home','ship'): g.goto(BASE+'partner#'+h); g.reload(); g.wait_for_timeout(1500); shot(g,'p_'+h); ok('عرض '+h,not overflow(g),overflow(g))
g.goto(BASE+'partner#rates'); g.reload(); g.wait_for_timeout(1300); g.fill('[data-r="العين"]','45'); g.click('#rf .btn-p'); g.wait_for_timeout(1200); ok('حفظ من الشاشة',q(f"select rates->>'العين' from partners where id={p1}") in('45','45.00')); g.click('#more'); g.wait_for_timeout(400); shot(g,'p_more',False)
gd=b.page(1280,850,False); 
a=login('admin@test.ae',1280); a.goto(BASE+'admin/partners'); a.wait_for_timeout(2500); a.click('[data-pt="dir"]'); a.wait_for_timeout(900); a.click(f'[data-ed="{p2}"]'); a.wait_for_timeout(1200); shot(a,'a_partner',False); code=q(f'select code from partner_claims where partner_id={p2}'); ok('الإدارة: رابط',a.locator('#paC').count()==1 and code); a.goto(BASE+'admin/orders'); a.wait_for_timeout(2500)
c2=page(); c2.goto(BASE+'account?partner='+code); c2.wait_for_timeout(1500); shot(c2,'acc_guest'); ok('زائر برابط','رابط لوحة الشريك' in T(c2)); c2.click('a:has-text("حساب جديد")'); c2.wait_for_timeout(1000); c2.fill('#nm','خالد'); c2.fill('#em',f'k{n}@t.ae'); c2.fill('#pw','password123'); c2.click('#f button.btn-p'); c2.wait_for_timeout(3000); shot(c2,'acc_claim'); ok('يرجع للرابط بعد التسجيل',c2.locator('#pcOk').count()==1,c2.url); c2.click('#pcOk'); c2.wait_for_timeout(2500); ok('انفتحت لوحته','/partner' in c2.url and 'مندوب خالد' in T(c2),c2.url); shot(c2,'p_empty')
print('ERRORS',E,[e for p in (g,m,d,tr,a,c2) for e in p.errors][:6]); print('=== FAIL',bad)
