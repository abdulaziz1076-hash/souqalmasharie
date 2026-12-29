src=open('v52_test.py').read(); exec(src.split("# ---- الأسعار")[0].replace("/tmp/v52/","/tmp/v54/"))
import os; os.makedirs('/tmp/v54',exist_ok=True)
num=lambda x: float(x or 0)
rpc('partner_save',{'p':{'rates':{'دبي':15,'الشارقة':25},'takes':True,'return_fee':10}},pt)
act=lambda i,a,p={},t=pt: rpc('ship_act',{'p_id':i,'p_action':a,'p':p},t)
def prod(name,price,stock=None,cap=None): return q(f"set session_replication_role=replica; insert into products(store_id,name,price,stock,is_available,description,images,ingredients) values({sid},'{name}',{price if price is not None else 'null'},{stock if stock is not None else 'null'},true,'وصف طويل كفاية للمنتج','{{assets/img/icon-512.png}}','طحين') returning id")
def place(items,ful='delivery',tkn=None,ph=None,store=None):
    cnt[0]+=1; r=rpc('place_order',{'p_store':int(store or sid),'p_items':items,'p_phone':ph or f'0504{n}{cnt[0]:02d}','p_name':'سارة العلي','p_fulfillment':ful,'p_emirate':'دبي','p_area':'البرشاء','p_location':'https://maps.google.com/?q=25.1,55.2'},tkn)
    return r if er(r) else q(f"select id from orders where store_id={store or sid} order by created_at desc limit 1")
oact=lambda i,a,txt=None,tot=None: rpc('order_action',{'p_order':i,'p_action':a,'p_due':'2027-01-20T12:00:00Z','p_text':txt,'p_total':tot},mt)
def go(i,upto='ready'):
    for a in ['confirm','preparing','ready']:
        x=oact(i,a); assert not er(x),(a,x)
        if a==upto: break
def deliver(i,paid): x=rpc('deliver_order',{'p_order':i,'p_paid':paid,'p_method':'كاش'},mt); assert not er(x),x
ct,cu=user(f'cust{n}@t.ae')
q(f"set session_replication_role=replica; update stores set return_ok=true,return_days=7,refund_days=3,vat_status='none',pickup=true where id={sid}")
def agree(i,tot):
    x=oact(i,'propose','تعديل السعر',tot); assert not er(x),x
    x=rpc('respond_proposal',{'p_token':O(i,'token'),'p_accept':True},ct); assert not er(x),x
def ret(i,qty=[1]): 
    x=rpc('request_return',{'p_token':O(i,'token'),'p_qty':qty,'p_reason':'ما ناسبني'},ct); return x if er(x) else q(f"select id from returns where order_id='{i}' order by id desc limit 1")
rv=lambda r,c: q(f"select {c} from returns where id={r}")
A=prod('منتج أ',100); U=prod('منتج بدون سعر',None)
# ==== 1 الإرجاع
i=place([{'id':A,'qty':1}],'pickup',ct); agree(i,80); go(i); deliver(i,80); r=ret(i); ok('1أ: اتفقوا على 80',num(rv(r,'amount'))==80,rv(r,'amount||reason'))
rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); x=rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); ok('1أ: السند 80',not er(x) and num(q(f"select amount from fin_entries where return_id={r}"))==80,x)
i=place([{'id':U,'qty':1}],'pickup',ct); agree(i,200); go(i); deliver(i,200); r=ret(i); ok('1ب: بدون سعر واتفقوا على 200',num(rv(r,'amount'))==200,rv(r,'amount'))
i=place([{'id':A,'qty':1}],'delivery',ct); q(f"set session_replication_role=replica; update orders set delivery_fee=30 where id='{i}'"); go(i); deliver(i,50); r=ret(i); ok('1ج: دفع 50 من 130: قيمة 100 ويرجع 20 (التوصيل 30 عليه)',num(rv(r,'value'))==100 and num(rv(r,'amount'))==20,rv(r,"value||'/'||amount"))
inv=q(f"select id from invoices where order_id='{i}'"); x=rpc('pay_invoice',{'p_id':int(inv),'p_amount':80,'p_method':'كاش'},mt); ok('1ج: دفع الباقي بعد الطلب: يرجع 100',num(rv(r,'amount'))==100,(x,rv(r,'amount')))
rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); x=rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); L=rpc('store_invoices',{'p_filter':'due'},mt); ok('1ج: الفاتورة مقفلة بعدها',not er(x) and all(v['id']!=int(inv) for v in L),x)
i=place([{'id':A,'qty':1}],'delivery',ct); q(f"set session_replication_role=replica; update orders set delivery_fee=30 where id='{i}'"); go(i); deliver(i,50); r=ret(i); rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); inv=int(q(f"select id from invoices where order_id='{i}'")); ok('1ج: ما يطلع باقي وهمي',num(q(f"select invoice_due(v) from invoices v where id={inv}"))==0 and all(v['invoice_id']!=inv for v in (rpc('store_receivables',{},mt) or [])),q(f"select invoice_due(v) from invoices v where id={inv}"))
i=place([{'id':A,'qty':2}],'pickup',ct); go(i); deliver(i,200); r=ret(i,[1]); ok('1د: حبة من ثنتين',num(rv(r,'amount'))==100)
i=place([{'id':A,'qty':1}],'pickup',ct); go(i); deliver(i,0); r=ret(i); ok('1هـ: ما دفع شي',num(rv(r,'amount'))==0); rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); x=rpc('return_action',{'p_id':int(r),'p_action':'refunded'},mt); ok('1هـ: يتقفل بدون سند',not er(x) and q(f"select count(*) from fin_entries where return_id={r}")=='0' and num(q(f"select invoice_due(v) from invoices v where order_id='{i}'"))==0,x)
d=http('rest/v1/rpc/invoice_by_token',{'p_token':q(f"select token from orders where id='{i}'")}); ok('الفاتورة للعميل: الباقي',num(d.get('due'))==0,d)
# ==== 2 و3 المحاسب
pa=q("insert into partners(kind,name,is_active,takes) values('accountant','محاسب',true,true) returning id"); aat,aau=user(f'acc{n}@t.ae'); q(f"insert into partner_accounts(partner_id,user_id) values({pa},'{aau}')")
q(f"insert into acc_links(store_id,partner_id,status,started_at) values({sid},{pa},'active',now())")
m=q("select to_char(dubai_today(),'YYYY-MM-01')"); pm_=q("select to_char(dubai_today()-interval '1 month','YYYY-MM-01')")
clean=lambda: q(f"set session_replication_role=replica; delete from credit_notes where store_id={sid}; delete from fin_entries where store_id={sid}; delete from returns where store_id={sid}; delete from invoices where store_id={sid}")
summ=lambda: q(f"select acc_sum({sid},'{m}')") and json.loads(q(f"select acc_sum({sid},'{m}')"))
clean(); q(f"set session_replication_role=replica; update stores set vat_status='ok',vat_trn='100000000000003',vat_name='متجر',vat_address='دبي' where id={sid}")
print('vat cols',q("select column_name from information_schema.columns where table_name='stores' and column_name like 'vat%'").replace('\n',','))
mk=lambda a: rpc('create_invoice',{'p_items':[{'name':'بيع','price':a,'qty':1}],'p_channel':'المحل','p_pay':'full','p_paid':a},mt)
v1=mk(105); v2=mk(210); ok('2: فاتورتين',not er(v1) and not er(v2),(v1,v2)); id1=q(f"select id from invoices where store_id={sid} order by id limit 1"); x=rpc('void_invoice',{'p_id':int(id1),'p_reason':'غلط بالمبلغ','p_mode':'refund'},mt); s=summ()
ok('2: المبيعات 210 والضريبة 10',not er(x) and num(s['sales'])-num(s['credit'])==210 and round(num(s['vat'])-num(s['credit_vat']),2)==10 and s['inv_n']==1,(x,s))
clean(); q(f"set session_replication_role=replica; update stores set vat_status='none' where id={sid}")
for k in range(2):
    i=place([{'id':A,'qty':1}],'pickup',ct); go(i); deliver(i,100)
r=ret(i); rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); s=summ(); ok('3: غير مسجل: 200 ناقص 100',num(s['sales'])-num(s['credit'])==100,s)
x=rpc('create_invoice',{'p_items':[{'name':'بيع','price':50,'qty':1}],'p_channel':'المحل','p_pay':'full','p_paid':50},mt); iid=q(f"select max(id) from invoices where store_id={sid}"); rpc('void_invoice',{'p_id':int(iid),'p_reason':'غلط بالمبلغ','p_mode':'refund'},mt); s=summ(); ok('3: الملغاة غير الضريبية ما تأثر',num(s['sales'])-num(s['credit'])==100,s)
# ==== 4 مبلغ السايق
q(f"delete from shipments; set session_replication_role=replica; update stores set delivery_fees='{{\"دبي\":30,\"الشارقة\":30}}' where id={sid}")
send=lambda o,col=130,pr=15: rpc('ship_send',{'p_order':o,'p_partner':int(p1),'p_collect':col,'p_price':pr,'p_note':None},mt)
def shipped(col=130):
    i=place([{'id':A,'qty':1}]); go(i); s=send(i,col); assert not er(s),s; act(s,'accept'); x=act(s,'picked'); assert not er(x),x; return i,s
i,s=shipped(); x=act(s,'delivered',{'amount':99999}); ok('4: 99999 يرفض','over_collect' in er(x),x); x=act(s,'delivered',{'amount':13}); ok('4: تسليم بمبلغ غلط أقل',not er(x),x)
fx=lambda s,a,t='السايق كتب غلط',k=pt: rpc('ship_fix',{'p_id':s,'p_amount':a,'p_reason':t},k)
x=rpc('partner_settle',{'p_store':int(sid),'p_net':-2,'p_method':'كاش','p_note':None},pt); ok('4: تسوية',not er(x),x); ok('4: وقت التسوية مقفول','ship_settled' in er(fx(s,130)),fx(s,130))
st=q("select max(id) from partner_settles"); x=rpc('settle_reply',{'p_id':int(st),'p_ok':False,'p_note':'المبلغ 130'},mt); ok('4: المتجر اعترض',not er(x),x)
ok('4: حدود التصحيح','over_collect' in er(fx(s,99999)) and 'reason_required' in er(fx(s,130,'')) and 'bad_amount' in er(fx(s,-1)) and er(fx(s,130,k=mt))!='' and er(fx(s,130,k=xt))!='' and er(fx(s,130,k=None))!='')
x=fx(s,130); ok('4: تصحيح 130',not er(x) and num(S(i,'collected'))==130 and len(json.loads(S(i,'fixes')))==1,x); ok('4: السند تبدّل والقديم ملغي',num(q(f"select sum(amount) from fin_entries where order_id='{i}' and kind='receipt' and status='ok'"))==130 and q(f"select count(*) from fin_entries where order_id='{i}' and kind='receipt' and status='void'")=='1')
ok('4: تنبيه المتجر',q("select count(*) from notify_queue where title like '%صححت مبلغ%'")!='0'); M=rpc('partner_money',{},pt); ok('4: الحساب 115',num(M['stores'][0]['net'])==115,M['stores']); 
# ==== 5 المتجر يقفل
def late(s): q(f"update shipments set picked_at=now()-interval '13 hours' where id='{s}'")
i,s=shipped(); ok('5: إلغاء والطلب مع السايق يرفض','with_courier' in er(oact(i,'cancel','ظرف')),oact(i,'cancel','ظرف')); late(s); x=rpc('deliver_order',{'p_order':i,'p_paid':130,'p_method':'كاش'},mt); ok('5: بعد 12 ساعة: تحصيل 130 وأجرة 15',not er(x) and S(i,"status||collected||'/'||charge")=='delivered130.00/15.00',(x,S(i,"status||collected||'/'||charge")))
ok('5: السندات عند الشركة',q(f"select string_agg(kind||amount||method,',' order by kind) from fin_entries where order_id='{i}' and status='ok'")=='payment15.00مع شركة التوصيل,receipt130.00مع شركة التوصيل',q(f"select string_agg(kind||amount||method,',' order by kind) from fin_entries where order_id='{i}'"))
i,s=shipped(); late(s); ok('5: مبلغ فوق الباقي يرفض','over_collect' in er(rpc('deliver_order',{'p_order':i,'p_paid':5000,'p_method':'كاش'},mt))); act(s,'failed',{'text':'ما يرد'}); x=oact(i,'no_show','ما استلم'); ok('5: ما تسلّم: رسوم الرجوع 10',not er(x) and S(i,"status||collected||'/'||charge")=='returned0.00/10.00',(x,S(i,"status||collected||'/'||charge")))
i,s=shipped(); act(s,'failed',{'text':'ما يرد'}); x=rpc('deliver_order',{'p_order':i,'p_paid':130,'p_method':'كاش'},mt); ok('5: فشل وسلمه المتجر',S(i,"collected||'/'||charge")=='130.00/15.00',(x,S(i,"collected||'/'||charge")))
# ==== 6 السعر يتغير بعد الإرسال
i=place([{'id':A,'qty':1}],'delivery',ct); go(i,'confirm'); s=send(i); act(s,'accept'); x=oact(i,'propose','زيادة',300); ok('6: الاقتراح والطلب عند الشركة',not er(x),x); ok('6: الشركة ما تستلم وهو ينتظر','proposal_wait' in er(act(s,'picked')),act(s,'picked')); ok('6: الشركة تشوف إنه ينتظر',[h for h in rpc('partner_ships',{'p_tab':'live'},pt) if h['id']==s][0]['pending'] is True)
x=rpc('respond_proposal',{'p_token':O(i,'token'),'p_accept':True},ct); ok('6: السايق يحصّل 330',not er(x) and num(S(i,'collect'))==330,(x,S(i,'collect'))); ok('6: تنبيه الشركة',q("select count(*) from notify_queue where title like 'تغيّر المبلغ%'")!='0'); ok('6: الاستلام يرجع',not er(act(s,'picked')),S(i,'status')); ok('6: التسليم 330',not er(act(s,'delivered',{'amount':330})))
i=place([{'id':A,'qty':1}],'delivery',ct); go(i,'confirm'); s=send(i,0); oact(i,'propose','زيادة',300); rpc('respond_proposal',{'p_token':O(i,'token'),'p_accept':True},ct); ok('6: كان مدفوع وزاد 200',num(S(i,'collect'))==200,S(i,'collect')); 
i=place([{'id':A,'qty':1}],'delivery',ct); go(i,'confirm'); s=send(i); oact(i,'propose','زيادة',300); rpc('respond_proposal',{'p_token':O(i,'token'),'p_accept':False},ct); ok('6: رفض العميل: يبقى 130',num(S(i,'collect'))==130)
# ==== 7 و20 التوريد
q("update partners set takes=true where kind='supplier'"); spt,spu=user(f'sup{n}@t.ae'); q(f"insert into partner_accounts(partner_id,user_id) values({ps},'{spu}')"); it=q(f"insert into supply_items(partner_id,name,price,unit,min_qty,is_active) values({ps},'علب',2,'حبة',50,true) returning id")
ask=lambda qty: rpc('quote_ask',{'p_partner':int(ps),'p_lines':[{'item':int(it),'id':int(it),'qty':qty}],'p_note':None},mt)
x=ask(10); ok('20: أقل من الحد يرفض','min_qty' in er(x),x); x=ask(50); ok('20: الحد نفسه يمشي',not er(x),x)
qid=q('select max(id) from quotes'); qa=lambda a,t,txt=None: rpc('quote_act',{'p_id':int(qid),'p_action':a,'p':{'text':txt}},t)
q(f"update quotes set status='sent',total=100 where id={qid}"); ok('7: بدون سبب يرفض','reason_required' in er(qa('cancel',mt))); x=qa('cancel',mt,'ما وصل'); ok('7: المتجر يلغي في الطريق',not er(x) and q(f'select status from quotes where id={qid}')=='cancelled',x)
q(f"update quotes set status='sent' where id={qid}"); x=qa('cancel',spt,'رجع لنا'); ok('7: المورد يلغي',not er(x) and q(f'select status from quotes where id={qid}')=='cancelled',x)
# ==== 8 التاريخ
ok('8: ما بقى current_date',q("select coalesce(string_agg(proname,','),'') from pg_proc where pronamespace='public'::regnamespace and prosrc ilike '%current_date%'")=='',q("select string_agg(proname,',') from pg_proc where pronamespace='public'::regnamespace and prosrc ilike '%current_date%'")); ok('8: التاريخ الافتراضي','dubai_today' in q("select column_default from information_schema.columns where table_name='fin_entries' and column_name='entry_date'"))
# ==== 9 و10
q(f"set session_replication_role=replica; update stores set whatsapp=null,phone=null,instagram=null,tiktok=null,snapchat=null,website=null,public_email=null where id={sid}"); x=place([{'id':A,'qty':1}]); ok('9: بدون واتساب يرفض','store_no_wa' in er(x),x); sl=q(f"select slug from stores where id={sid}"); d=rpc('store_page',{'p_slug':sl})['s']; ok('9: يطلع ما يستقبل',d['mode']=='closed' and d['no_wa'] is True and q(f"select mode from stores where id={sid}")=='open')
p=page(); p.goto(BASE+'store/'+sl if False else BASE+'store?s='+sl); p.wait_for_timeout(1800); shot(p,'nowa'); print('store txt','ما يستقبل طلبات للحين' in T(p)); p.close()

for c,v,lbl in (('instagram','glowtan.ae','على الانستا'),('phone','0501112233','بالهاتف'),('snapchat','glow','على السناب'),('tiktok','glow','على التيك توك'),('website','glow.ae','من موقعه'),('public_email','a@glow.ae','بالإيميل')):
    q(f"set session_replication_role=replica; update stores set {c}='{v}' where id={sid}"); x=place([{'id':A,'qty':1}],'pickup'); d=rpc('store_page',{'p_slug':sl})['s']; ok('قناة تكفي: '+c,not er(x) and d['mode']=='open' and 'no_wa' not in d,x)
    p=page(); p.goto(BASE+'store?s='+sl); p.wait_for_timeout(1300); z=p.query_selector('[data-contact]'); ok('زر المتجر: '+c,z and lbl in z.inner_text(),z and z.inner_text()); print('   ',z and z.get_attribute('href'))
    if c=='instagram':
        shot(p,'insta'); p.goto(BASE+'track?t='+O(x,'token')); p.wait_for_timeout(1500); ok('التتبع: الانستا','كلّم المتجر على الانستا' in T(p)); y=p.query_selector('[data-cm]'); ok('الرسالة تنسخ',y and O(x,'number') in y.get_attribute('data-cm')); shot(p,'insta_t')
    p.close(); q(f"set session_replication_role=replica; update stores set {c}=null where id={sid}")
q(f"set session_replication_role=replica; update stores set instagram='glowtan.ae' where id={sid}")
g=login('merchant@test.ae'); g.goto(BASE+'dashboard'); g.wait_for_timeout(1800); ok('ما يطلع تحذير','ما فيه طريقة تواصل' not in T(g)); g.goto(BASE+'dashboard/store'); g.wait_for_timeout(1500); shot(g,'contact'); g.fill('#si',''); g.click('#sf .btn-p.btn-block'); g.wait_for_timeout(700); ok('ما يحفظ بدون ولا وحدة','طريقة تواصل وحدة' in g.inner_text('#serr'),g.inner_text('#serr')); g.fill('#si','https://instagram.com/glowtan.ae?x=1'); g.click('#sf .btn-p.btn-block'); g.wait_for_timeout(1300); ok('يحفظ بالانستا بس',q(f"select coalesce(whatsapp,'')||instagram from stores where id={sid}")=='glowtan.ae',g.inner_text('#serr')); g.close()
import urllib.request as UR
def patch(b):
    try: UR.urlopen(UR.Request(BASE+f'rest/v1/stores?id=eq.{sid}',data=json.dumps(b).encode(),method='PATCH',headers={'apikey':anon(),'Authorization':'Bearer '+mt,'Content-Type':'application/json'})); return ''
    except Exception as e: return e.read().decode() or 'x'
z=patch({'instagram':None}); ok('السيرفر يحمي آخر قناة','contact_required' in z,(z,q(f"select row(whatsapp,phone,instagram,tiktok,snapchat,website,public_email) from stores where id={sid}")))
# السلة لمتجر ما استلمه صاحبه وعنده انستا بس
us=q("select s.id from stores s where owner_id is null and status='active' and exists(select 1 from products p where p.store_id=s.id and p.is_available and price is not null and jsonb_array_length(option_groups)=0 and coalesce(stock,9)>0) limit 1"); q(f"set session_replication_role=replica; update stores set whatsapp=null,phone=null,instagram='shop.ae' where id={us}"); up=q(f"select id from products where store_id={us} and is_available and price is not null and jsonb_array_length(option_groups)=0 and coalesce(stock,9)>0 limit 1")
p=page(); p.goto(BASE+'product/'+up); p.wait_for_timeout(1500); p.click('[data-buy] >> visible=true'); p.wait_for_timeout(700); p.goto(BASE+'cart'); p.wait_for_timeout(1800); ok('السلة: على الانستا','أرسل الطلب على الانستا' in T(p)); p.fill('#cname','سارة'); p.fill('#cwa','0501234567'); p.check(f'input[name=f{us}][value=pickup]'); p.wait_for_timeout(300); p.check(f'[data-agree="{us}"]'); p.click(f'[data-send="{us}"]'); p.wait_for_timeout(900); ok('ينسخ ويفتح الانستا','الصقها في رسالة' in T(p) and 'ig.me/m/shop.ae' in p.inner_html('.sheet')); shot(p,'insta_c',False); p.close()
# التسجيل بالانستا
nt,nu=user(f'ig{n}@t.ae'); p=login(f'ig{n}@t.ae'); p.goto(BASE+'signup'); p.wait_for_timeout(1500); p.fill('#n','متجر انستا'); p.select_option('#c',index=1); p.select_option('#e','دبي'); p.select_option('#ch','i'); p.fill('#ig','@glow.shop'); shot(p,'signup'); p.click('#f .btn-p'); p.wait_for_timeout(3000); ok('التسجيل بالانستا',q(f"select coalesce(whatsapp,'-')||instagram from stores where owner_id='{nu}'")=='-glow.shop',q(f"select coalesce(whatsapp,'-')||coalesce(instagram,'x') from stores where owner_id='{nu}'")); p.close()
q(f"set session_replication_role=replica; update stores set whatsapp='971501234567',pickup=false,delivers=true,delivery_fees=null,fee_amount=null where id={sid}"); x=place([{'id':A,'qty':1}],'pickup'); ok('10: الاستلام مقفل يرفض','no_pickup' in er(x),x); x=place([{'id':A,'qty':1}]); ok('10: التوصيل يمشي',not er(x),x)
q(f"set session_replication_role=replica; update stores set free_over=null,pickup=true,delivery_fees='{{\"دبي\":25}}' where id={sid}")
# ==== 11 و12 و13
q(f"set session_replication_role=replica; update products set price=150 where id='{A}'"); i=place([{'id':A,'qty':1}],'delivery',ct); ml=[o for o in rpc('my_orders',{},ct) if o['number']==O(i,'number')][0]; ok('11: 150 + 25',num(ml['subtotal'])+num(ml['fee'])==175,ml)
ok('12: الإشعار مع التوصيل',"175 درهم مع التوصيل" in q("select body from notify_queue where aud='store' order by id desc limit 1"),q("select title||'|'||body from notify_queue order by id desc limit 3"))
i=place([{'id':U,'qty':1}],'pickup'); b1=q("select body from notify_queue where aud='store' order by id desc limit 1"); ok('12: بدون سعر','السعر حسب الاتفاق' in b1 and '0.00' not in b1,b1)
# ==== 15 المخزون والحد
q(f"set session_replication_role=replica; update products set price=100 where id='{A}'"); K=prod('محدود',50,3); q(f"set session_replication_role=replica; update stores set day_cap=null where id={sid}")
sk=lambda: q(f"select stock from products where id='{K}'"); a1=place([{'id':K,'qty':3}],'pickup'); a2=place([{'id':K,'qty':2}],'pickup'); ok('15: الطلب ما ينقص الكمية',sk()=='3' and O(a1,'stock_held')=='f',sk()); x=place([{'id':K,'qty':4}],'pickup'); ok('15: أكثر من المتوفر يرفض','out_of_stock' in er(x),x)
x=place([{'id':K,'qty':2},{'id':K,'qty':2}],'pickup'); ok('15: نفس المنتج مرتين','out_of_stock' in er(x),x)
go(a2,'confirm'); ok('15: التأكيد يحجز',sk()=='1' and O(a2,'stock_held')=='t',sk()); x=oact(a1,'confirm'); ok('15: ما تكفي',"stock_short" in er(x) and O(a1,'status')=='new',x); oact(a2,'cancel','ظرف'); ok('15: الإلغاء يرجعها',sk()=='3',sk()); oact(a1,'decline','ما أقدر'); ok('15: الاعتذار ما يزيد',sk()=='3',sk())
old=place([{'id':K,'qty':1}],'pickup'); q(f"set session_replication_role=replica; update orders set stock_held=true where id='{old}'; update products set stock=2 where id='{K}'"); go(old,'confirm'); ok('15: طلب قديم محجوز ما ينقص مرتين',sk()=='2',sk()); oact(old,'cancel','ظرف'); ok('15: ويرجع',sk()=='3',sk())
e1=place([{'id':K,'qty':1}],'pickup',ct); x=rpc('customer_edit_order',{'p_token':O(e1,'token'),'p_qty':[3]},ct); ok('15: تعديل العميل',not er(x) and sk()=='3',x); x=rpc('customer_edit_order',{'p_token':O(e1,'token'),'p_qty':[4]},ct); ok('15: تعديل فوق المتوفر','out_of_stock' in er(x),x); rpc('customer_cancel',{'p_token':O(e1,'token')},ct); ok('15: إلغاء العميل ما يزيد',sk()=='3',sk())
q(f"set session_replication_role=replica; delete from shipments; delete from fin_entries where store_id={sid}; delete from returns where store_id={sid}; delete from invoices where store_id={sid}; delete from order_events; delete from orders where store_id={sid}" if q("select to_regclass('public.order_events')") else f"set session_replication_role=replica; delete from shipments; delete from fin_entries where store_id={sid}; delete from returns where store_id={sid}; delete from invoices where store_id={sid}; delete from orders where store_id={sid}")
q(f"set session_replication_role=replica; update stores set day_cap=2 where id={sid}"); L=[place([{'id':A,'qty':1}],'pickup') for _ in range(3)]; ok('15: وهمية ما تعبي الحد',not any(er(x) for x in L if not isinstance(x,str)) and all(isinstance(x,str) for x in L),L); go(L[0],'confirm'); go(L[1],'confirm'); x=place([{'id':A,'qty':1}],'pickup'); ok('15: المؤكدة تعبي الحد','day_full' in er(x),x); ok('15: تنبيه الحد',q("select count(*) from notify_queue where tag like 'cap-%'")=='1',q("select count(*) from notify_queue where tag like 'cap-%'"))
q(f"set session_replication_role=replica; update stores set day_cap=null where id={sid}")
# ==== 19
H=rpc('acc_stores',{},aat)[0]; ok('19: ما ينطلب شهر قبل الربط',H['ask'] is False and rpc('acc_month',{'p_store':int(sid),'p_month':pm_},aat)['ask'] is False and rpc('acc_month',{'p_store':int(sid),'p_month':m},aat)['ask'] is True,H.get('ask')); ok('19: العداد',rpc('partner_home',{},aat)['counts'].get('todo',0)==0 if 'counts' in rpc('partner_home',{},aat) else True)
q(f"update acc_links set started_at=now()-interval '3 months'"); ok('19: مرتبط من قبل ينطلب',rpc('acc_stores',{},aat)[0]['ask'] is True)
# ==== الشاشات
q(f"set session_replication_role=replica; update stores set return_ok=true where id={sid}")
i=place([{'id':A,'qty':1}],'delivery',ct); oact(i,'propose','زيادة',300)
p=page(); p.goto(BASE+'track?t='+O(i,'token')); p.wait_for_timeout(1800); t=T(p); ok('13: ينتظر ردك','ينتظر ردك أنت' in t and 'ينتظر تأكيد المتجر' not in t); ok('14: المنتجات والتوصيل والإجمالي','المنتجات بعد التعديل' in t and 'الإجمالي الجديد' in t and '325' in t,t[:400]); shot(p,'track'); p.close()
g=login('merchant@test.ae'); g.goto(BASE+'dashboard/partners'); g.wait_for_timeout(2000); g.goto(BASE+'dashboard/partners?t=programs'); g.wait_for_timeout(2000); z=g.evaluate("()=>{const p=document.querySelector('.pt-tabs'),b=p?.querySelector('.on');if(!b)return null;const r=b.getBoundingClientRect(),q=p.getBoundingClientRect();return [b.innerText,r.left>=q.left-1&&r.right<=q.right+1,!!p.querySelector('.pt-n.q')]}"); ok('17 و18: التبويب ظاهر',z and z[1] and z[2],z); shot(g,'tabs',False)
g.goto(BASE+'dashboard/look'); g.wait_for_timeout(1800); ok('21: أسماء الألوان',g.evaluate("()=>[...document.querySelectorAll('[name=cl]')].every(x=>x.getAttribute('aria-label'))&&document.querySelectorAll('[name=cl]').length==8"))
j=place([{'id':A,'qty':1}],'delivery',ct); g.goto(BASE+'dashboard/orders'); g.wait_for_timeout(2200); g.click(f'[data-act="propose"][data-o="{j}"]'); g.wait_for_timeout(500); ok('14: المتجر: بدون التوصيل','بدون التوصيل' in T(g) and 'ينضاف فوقه' in T(g)); g.fill('#pt','300'); g.wait_for_timeout(200); ok('14: يطلع 325','325' in g.inner_text('#pth'),g.inner_text('#pth')); shot(g,'prop',False)
i,s=shipped(125) if False else (None,None)
i=place([{'id':A,'qty':1}]); go(i); s=send(i,125); act(s,'accept'); act(s,'picked'); late(s); g.goto(BASE+'dashboard/orders'); g.wait_for_timeout(2000); [x.click() for x in g.query_selector_all('[data-ot="out"]')][:0]; g.close()
q(f"update shipments set status='picked' where id='{s}'"); act(s,'delivered',{'amount':20})
w=login(f'co{n}@t.ae'); w.goto(BASE+'partner#ship'); w.wait_for_timeout(2000); w.click('[data-t="done"]'); w.wait_for_timeout(1200); w.click('[data-a="fix"]'); w.wait_for_timeout(400); w.fill('#fxa','999'); w.fill('#fxr','غلط'); w.click('#fxf .btn-p'); w.wait_for_timeout(900); ok('4: الشاشة ترفض 999','أكبر من الباقي' in w.inner_text('#fxe'),w.inner_text('#fxe')); shot(w,'fix',False); w.fill('#fxa','125'); w.click('#fxf .btn-p'); w.wait_for_timeout(1800); ok('4: الشاشة تصحح','تصحح المبلغ من' in T(w) and num(S(i,'collected'))==125,S(i,'collected')); shot(w,'fixed'); w.goto(BASE+'partner#money'); w.wait_for_timeout(1800); w.click('summary'); w.wait_for_timeout(300); ok('4: الحساب فيه صحّح',w.query_selector('[data-fx]') is not None); shot(w,'money'); w.close()
f=q("select count(*) from invoices"); print('JS',E); print('=== FAIL',bad)
