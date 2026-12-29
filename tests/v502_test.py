"""50.2: ثغرات التلاعب، على مستوى القاعدة عبر نفس الطريق اللي يستعمله الموقع."""
import json,subprocess,urllib.request,random
from harness import B, BASE, anon
def q(s):
    r=subprocess.run(['psql','souq3','-qAtc',s],capture_output=True,text=True)
    if r.returncode: print('SQLERR',s[:120],r.stderr[:300])
    return r.stdout.strip()
bad=0
def ok(n,c,x=''):
    global bad; bad+=not c; print('PASS' if c else 'FAIL',n,x if not c else '',flush=True)
def http(path,body,tok=None,ip=None):
    h={'apikey':anon(),'Authorization':'Bearer '+(tok or anon()),'Content-Type':'application/json'}
    if ip: h['x-forwarded-for']=ip
    try: r=urllib.request.urlopen(urllib.request.Request(BASE+path,json.dumps(body).encode(),h)); d=r.read(); return json.loads(d) if d else None
    except urllib.error.HTTPError as e:
        d=json.loads(e.read() or b'{}'); return {'err':d.get('message') or d.get('msg') or str(d)}
rpc=lambda f,b=None,tok=None,ip=None: http('rest/v1/rpc/'+f,b or {},tok,ip)
er=lambda r: r.get('err','') if isinstance(r,dict) else ''
def user(em):
    r=http('auth/v1/signup',{'email':em,'password':'password123'}); t=r.get('access_token') or r.get('session',{}).get('access_token')
    if not t: t=http('auth/v1/token?grant_type=password',{'email':em,'password':'password123'})['access_token']
    return t,q(f"select id from auth.users where email='{em}'")
n=random.randint(1000,9999)
mt,mu=user(f'm{n}@t.ae'); m2t,m2u=user(f'n{n}@t.ae'); ct,cu=user(f'c{n}@t.ae'); c2t,c2u=user(f'd{n}@t.ae')
A=rpc('create_my_store',{'p_name':f'متجر أ {n}','p_category':'food','p_emirate':'دبي','p_whatsapp':'0501112233'},mt)
if er(A): print(A); print(q("select pg_get_function_arguments(oid) from pg_proc where proname='create_my_store'")); raise SystemExit
Bs=rpc('create_my_store',{'p_name':f'متجر ب {n}','p_category':'food','p_emirate':'دبي','p_whatsapp':'0501112234'},m2t)
a,b=A['id'],Bs['id']
q(f"update stores set status='active', trial_ends_at=now()+interval '5 days', pickup=true where id in({a},{b})")
def prod(s,price): return q(f"set session_replication_role=replica; insert into products(store_id,name,price,is_available) values({s},'منتج {random.randint(1,99999)}',{price},true) returning id")
p1,p2,p0=prod(a,100),prod(b,50),prod(a,'null')
def order(s,p,ph,tok=None,qty=1,ip=None,**k): return rpc('place_order',{'p_store':s,'p_items':[{'id':p,'qty':qty}],'p_phone':ph,'p_name':'سارة علي','p_fulfillment':'pickup',**k},tok,ip)
O=lambda r,c: q(f"select {c} from orders where number='{r['number']}'")
act=lambda r,x,arg=None,tok=mt: rpc('order_action',{'p_order':O(r,'id'),'p_action':x,**(arg or {})},tok)
print(q("select pg_get_function_arguments(oid) from pg_proc where proname='order_action'"))
prop=lambda r,t,tok=mt: act(r,'propose',{'p_total':t,'p_text':'السعر تغير'},tok)
# 1) المفتاح
r=order(a,p1,'0501000001'); ok('الطلب يرجع رمزين مختلفين', r.get('key') and r['key']!=r['token'],r)
ok('المتجر ما يشوف المفتاح', 'err' in (http('rest/v1/rpc/none',{},mt) or {}) and q(f"select has_table_privilege('authenticated','order_keys','select')")=='f')
x=prop(r,900); ok('اقتراح', not er(x),x)
for f,ar in [('respond_proposal',{'p_accept':True}),('customer_cancel',{'p_reason':'x'}),('customer_edit_order',{'p_qty':[2]}),('request_return',{'p_qty':[1],'p_reason':'x'})]:
    for w,t in (('زائر',None),('المتجر',mt)):
        y=rpc(f,{'p_token':r['token'],**ar},t); ok(f'{f} برابط المشاهدة ({w})', 'view_only' in er(y) or (f=='request_return' and 'login_required' in er(y)),y)
ok('ما تغير السعر',O(r,'subtotal')=='100.00' and O(r,'proposal_status')=='pending')
t=rpc('track_order',{'p_token':r['token']}); ok('المشاهدة تشتغل', t['can_act'] is False and t['number']==r['number'] and 'key' not in t)
t=rpc('track_order',{'p_token':r['key']}); ok('بالمفتاح يتصرف', t['can_act'] is True and t['token']==r['token'])
y=rpc('respond_proposal',{'p_token':r['key'],'p_accept':True}); ok('العميل يوافق', not er(y) and O(r,'subtotal')=='900.00',y)
y=rpc('customer_edit_order',{'p_token':r['key'],'p_qty':[2]}); ok('التعديل بعد السعر المتفق', 'agreed_price' in er(y),y)
f=rpc('find_order',{'p_number':r['number'],'p_phone':'0501000001'}); ok('البحث يرجع رابط المشاهدة', r['token'] in json.dumps(f) and r['key'] not in json.dumps(f),f)
# إعادة نفس الطلب
r=order(a,p1,'0501000002',ip='1.1.1.1'); z=order(a,p1,'0501000002',mt,ip='2.2.2.2'); w=order(a,p1,'0501000002',ip='1.1.1.1')
ok('غيره يعيد نفس الطلب: بدون مفتاح', z['number']==r['number'] and not z.get('key'),z); ok('صاحب الجهاز ياخذ مفتاحه', w.get('key')==r['key'],w)
# واتساب
prop(r,120); y=act(r,'accept_wa'); ok('وافق على الواتساب', not er(y) and O(r,"proposal->>'by'")=='store' and O(r,'subtotal')=='120.00',y)
y=act(r,'accept_wa'); ok('مرة وحدة','no_proposal' in er(y),y)
# بحساب
r=order(a,p1,'0501000003',ct); y=rpc('customer_cancel',{'p_token':r['token'],'p_reason':'غيرت رايي'},ct); ok('صاحب الحساب يلغي من أي جهاز', not er(y) and O(r,'status')=='cancelled',y)
# 2) السعر المتفق عليه لمنتج بدون سعر + الفاتورة
r=order(a,p0,'0501000004',qty=2); prop(r,150); rpc('respond_proposal',{'p_token':r['key'],'p_accept':True}); ok('المنتج أخذ السعر', O(r,"items->0->>'price'") in('75','75.00','75.0'),O(r,'items'))
for s in ('confirm','preparing','ready','delivered'): y=act(r,s,{'p_due':'2027-01-05T10:00:00Z'})
ok('انتهى', O(r,'status')=='delivered',(y,O(r,'status')))
iv=q(f"select status||'|'||subtotal||'|'||(select sum((i->>'price')::numeric*(i->>'qty')::int) from jsonb_array_elements(items) i) from invoices where order_id='{O(r,'id')}'"); ok('الفاتورة 150 ومجموعها صح', 'error' not in iv and '150.00' in iv and iv.split('|')[2] in('150.00','150'),iv)
r2=order(a,p1,'0501000005'); prop(r2,85); rpc('respond_proposal',{'p_token':r2['key'],'p_accept':True})
for s in ('confirm','preparing','ready','delivered'): act(r2,s,{'p_due':'2027-01-05T10:00:00Z'})
iv=q(f"select status||'|'||subtotal||'|'||items::text from invoices where order_id='{O(r2,'id')}'"); ok('فاتورة فيها فرق السعر','85.00' in iv and 'فرق السعر' in iv and '-15' in iv,iv)
# تعديل ثاني بدون سعر بعد سعر متفق عليه: السعر المتفق يبقى
r4=order(a,p1,'0501000006'); prop(r4,70); rpc('respond_proposal',{'p_token':r4['key'],'p_accept':True}); rpc('order_action',{'p_order':O(r4,'id'),'p_action':'propose','p_text':'بتأخر يوم'},mt); rpc('respond_proposal',{'p_token':r4['key'],'p_accept':True})
y=rpc('customer_edit_order',{'p_token':r4['key'],'p_qty':[2]}); ok('السعر المتفق يبقى بعد تعديل ثاني','agreed_price' in er(y),y)
for s in ('confirm','preparing','ready','delivered'): act(r4,s,{'p_due':'2027-01-05T10:00:00Z'})
iv=q(f"select status||'|'||subtotal||'|'||items::text from invoices where order_id='{O(r4,'id')}'"); ok('وفاتورته 70','70.00' in iv and '-30' in iv,iv)
r5=order(a,p1,'0501000007'); y=rpc('customer_edit_order',{'p_token':r5['key'],'p_qty':[3]}); ok('التعديل العادي يشتغل', not er(y) and O(r5,'subtotal')=='300.00',y)
# 3) التقييم
rv=lambda r,t,k='key': rpc('submit_review',{'p_token':r[k],'p_rating':5,'p_comment':'ممتاز'},t)
ok('تقييم بدون حساب','login_required' in er(rv(r,None))); y=rv(r,mt); ok('المتجر يقيّم نفسه','own_store' in er(y),y)
y=rv(r,ct); ok('بحساب', not er(y) and O(r,'customer_user')==cu,y); y=rv(r2,ct); ok('مرة باليوم لنفس المتجر','review_limit' in er(y),y); y=rv(r2,c2t); ok('غيره يقدر', not er(y),y)
# 4) ما استلم
ph='971501000009'
def ns(s,num): return q(f"insert into orders(store_id,number,customer_name,customer_whatsapp,items,subtotal,status,fulfillment) values({s},'SQ-9{n}{num}','x','{ph}','[]',0,'no_show','pickup')")
for i in range(3): ns(a,i)
y=order(a,p1,'0501000009'); ok('3 عند متجر: توقف عنده','too_many_noshows' in er(y),y); y=order(b,p2,'0501000009'); ok('ويطلب من غيره', not er(y),y)
ns(b,5); y=order(b,p2,'0501000009',qty=2); ok('من متجرين: توقف من الكل','too_many_noshows' in er(y),y)
y=rpc('admin_clear_noshows',{'p_phone':ph},mt); ok('المتجر ما يمسح','not_allowed' in er(y),y)
q(f"insert into admin_users(user_id,perms) values('{c2u}',array['support'])"); y=rpc('admin_clear_noshows',{'p_phone':ph},c2t); ok('الإدارة تمسح',not er(y),y); y=order(b,p2,'0501000009',qty=3); ok('ورجع يطلب',not er(y),y)
q(f"delete from admin_users where user_id='{c2u}'")
# 5) الحدود والرابط
for i in range(3): order(a,p1,'0501000010',qty=i+1)
y=order(a,p1,'0501000010',qty=7); ok('3 طلبات تنتظر','too_many_open' in er(y),y)
for i in range(31): y=order(b,p2,f'05020{i:05d}',ip='9.9.9.9')
ok('30 طلب بالساعة من نفس الجهاز','too_many_orders' in er(y),y)
for l,g in [('https://evil.com/x',0),('javascript:alert(1)',0),('http://maps.google.com/x',0),('https://www.google.com.evil.com/maps',0),('https://www.google.com/maps?q=25.2,55.2',1),('https://maps.app.goo.gl/abc',1),('',1)]:
    y=order(b,p2,f'0503{random.randint(100000,999999)}',p_location=l); ok('رابط '+(l or 'فاضي'),('bad_location' in er(y))==(not g),y)
# 6) انتهاء المهلة
r=order(a,p1,'0501000011'); r3=order(a,p1,'0501000012'); d0=q(f'select orders_declined from stores where id={a}')
prop(r,130); q(f"update orders set created_at=now()-interval '30 hours', opens_at=null where number in('{r['number']}','{r3['number']}')")
q('select expire_orders()'); ok('عنده تعديل جديد: ما ينتهي', O(r,'status')=='new' and O(r3,'status')=='expired',O(r,'status')+O(r3,'status'))
ok('اللي ما رد عليه المتجر ينحسب', int(q(f'select orders_declined from stores where id={a}'))==int(d0)+1)
q(f"update orders set proposal=jsonb_set(proposal,'{{at}}',to_jsonb(now()-interval '25 hours')) where number='{r['number']}'"); q('select expire_orders()')
ok('العميل ما رد: ينتهي بدون ما ينحسب على المتجر', O(r,'status')=='expired' and 'رد العميل' in O(r,'decline_reason') and int(q(f'select orders_declined from stores where id={a}'))==int(d0)+1,O(r,'decline_reason'))
# 7) المهلة
q(f"update trial_used set ends_at=now()-interval '1 day' where user_id='{m2u}'"); q(f"update stores set status='deleted',owner_id=null where id={b}")
y=rpc('create_my_store',{'p_name':f'متجر ج {n}','p_category':'food','p_emirate':'دبي','p_whatsapp':'0501112235'},m2t); ok('ما يعيد التجربة', y.get('status')=='expired' and 'رخص' in (y.get('status_reason') or ''),y)
# 8) رمز الاستلام
for i in range(10): y=rpc('claim_store',{'p_code':'WRONG%03d'%i},ct)
ok('غلط يرجع فاضي', not er(y) and not (y or {}).get('id'),y); y=rpc('claim_store',{'p_code':'WRONGX'},ct); ok('بعد 10 يوقف','too_many_tries' in er(y),y)
ok('الطلبات كلها لها مفتاح', q('select count(*) from orders o left join order_keys k on k.order_id=o.id where k.key is null')=='0')
ok('ما يتكرر الرمز بين الجدولين', q('select count(*) from orders o join order_keys k on k.key=o.token')=='0')
for s in q("select p.proname from pg_proc p join pg_namespace n on n.oid=pronamespace where nspname='public' and proname in('order_id_of','order_can_act','order_ref','noshows','req_ip','map_link_ok','agreed_items','agreed_lines','trg_order_key') and has_function_privilege('anon',p.oid,'execute')").split(): ok('مفتوحة للزوار '+s,False)
print('=== FAIL',bad)
