src=open('v54_test.py').read(); exec(src.split("# ==== 1 الإرجاع")[0].replace("/tmp/v54","/tmp/v55"))
q(f"set session_replication_role=replica; update stores set free_over=null,delivery_fees='{{\"دبي\":30}}',instagram=null where id={sid}")
send=lambda o,col=130,pr=15: rpc('ship_send',{'p_order':o,'p_partner':int(p1),'p_collect':col,'p_price':pr,'p_note':None},mt)
# 1 الحد
q(f"set session_replication_role=replica; delete from orders where store_id={sid} and created_at>now()-interval '2 days'; update stores set day_cap=2 where id={sid}")
L=[place([{'id':A,'qty':1}],'pickup') for _ in range(6)]; ok('1: ست أرقام جديدة توصل',all(isinstance(x,str) for x in L),L)
R_=[oact(i,'confirm') for i in L[:3]]; ok('1: أول اثنين يتأكدون والثالث يسأل',not er(R_[0]) and not er(R_[1]) and 'over_cap:2' in er(R_[2]) and O(L[2],'status')=='new',[er(x) for x in R_])
x=oact(L[2],'confirm_over'); ok('1: وافق صراحة',not er(x) and O(L[2],'status')=='confirmed',x)
x=rpc('order_action',{'p_order':L[3],'p_action':'confirm_over','p_due':None,'p_text':None,'p_total':None},mt); ok('1: الموعد لازم باقي','due_required' in er(x),x)
g=login('merchant@test.ae'); g.goto(BASE+'dashboard/orders'); g.wait_for_timeout(2200); g.click(f'[data-act="confirm"][data-o="{L[3]}"]'); g.wait_for_timeout(1200); ok('1: الشاشة تسأل','فوق حدك اليومي' in T(g) and O(L[3],'status')=='new'); shot(g,'cap',False)
g.locator('.ovl').last.get_by_text('نعم، أكده').click(); g.wait_for_timeout(1500); ok('1: وبعد الموافقة يتأكد',O(L[3],'status')=='confirmed')
g.goto(BASE+'dashboard/orders'); g.wait_for_timeout(2000); g.click(f'[data-act="confirm"][data-o="{L[4]}"]'); g.wait_for_timeout(1200); g.locator('.ovl').last.locator('button').filter(has_text='نعم').count(); g.keyboard.press('Escape'); g.wait_for_timeout(700); ok('1: لغى السؤال: يبقى جديد',O(L[4],'status')=='new' and not g.locator(f'[data-act="confirm"][data-o="{L[4]}"]').is_disabled()); g.close()
q(f"set session_replication_role=replica; update stores set day_cap=null where id={sid}"); ok('1: بدون حد ما يسأل',not er(oact(L[5],'confirm')))
# 2 تصحيح السايق بعد الإرجاع: عربون 50 و80 للسايق، ورجع 100
i=place([{'id':A,'qty':1}],'delivery',ct); go(i); inv=None
num1=q(f"select number from orders where id='{i}'"); x=rpc('add_voucher',{'p_kind':'receipt','p_amount':50,'p_party':'سارة','p_category':'عربون','p_method':'كاش','p_note':'','p_order':num1},mt)
if er(x): print('voucher',x); q(f"insert into fin_entries(store_id,kind,number,amount,party,category,method,order_id) values({sid},'receipt',fin_next({sid},'receipt'),50,'سارة','عربون','كاش','{i}')")
s=send(i,80); act(s,'accept'); act(s,'picked'); x=act(s,'delivered',{'amount':80}); assert not er(x),x
r=ret(i); rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); x=rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); ok('2: رجع 100',num(rv(r,'amount'))==100,rv(r,'amount'))
fx=lambda a: rpc('ship_fix',{'p_id':s,'p_amount':a,'p_reason':'غلط بالرقم'},pt); ok('2: 80 إلى 0 ينرفض','refunded_more' in er(fx(0)) and num(S(i,'collected'))==80,fx(0)); ok('2: 49 ينرفض و50 يمشي','refunded_more' in er(fx(49)) and not er(fx(50)) and num(S(i,'collected'))==50)
# 3 السلة ونص القسم
cat0=q(f"select category from stores where id={sid}")
for c,w in (('care','منتج عناية'),('perfume','عطور'),('food','أكل'),('spices','عطارة')):
    q(f"set session_replication_role=replica; update products set category='{c}' where id='{A}'"); p=page(); p.goto(BASE+'product/'+A); p.wait_for_timeout(1300); p.click('[data-buy] >> visible=true'); p.wait_for_timeout(500); p.goto(BASE+'cart'); p.wait_for_timeout(1500); ok('3: '+c,f'في سلتك {w}. راجع' in T(p),[l for l in T(p).split('\n') if 'في سلتك' in l]); p.close()
q(f"set session_replication_role=replica; update products set category='gifts' where id='{A}'"); p=page(); p.goto(BASE+'product/'+A); p.wait_for_timeout(1300); p.click('[data-buy] >> visible=true'); p.wait_for_timeout(500); p.goto(BASE+'cart'); p.wait_for_timeout(1500); ok('3: هدايا بدون تنبيه','في سلتك' not in T(p)); p.close()
# 4 شاشة الإرجاع بالسعر المتفق عليه: 45 اتفقوا على 90
Z=prod('منتج 45',45); i=place([{'id':Z,'qty':1}],'pickup',ct); agree(i,90); go(i); deliver(i,90); d=rpc('track_order',{'p_token':O(i,'token')},ct); ok('4: السعر المتفق عليه في البيانات',[num(u) for u in d['units']]==[90],d.get('units'))
j=place([{'id':Z,'qty':1}],'pickup',ct); ok('4: قبل التسليم ما يطلع',rpc('track_order',{'p_token':O(j,'token')},ct)['units'] is None)
c=login(f'cust{n}@t.ae'); c.goto(BASE+'track?t='+O(i,'token')); c.wait_for_timeout(1800); c.click('#retBtn'); c.wait_for_timeout(1500); z=c.inner_text('.sheet'); ok('4: الشاشة 90','90' in z and '45' not in z.replace('منتج 45',''),z[:200]); shot(c,'ret',False); c.close()
# 5 الإدارة تلغي فاتورة رجع مبلغها
cash=lambda: num(q(f"select coalesce(sum(case when kind='receipt' then amount else -amount end),0) from fin_entries where store_id={sid} and status='ok' and order_id='{i}'"))
r=ret(i); rpc('return_action',{'p_id':int(r),'p_action':'accept'},mt); rpc('return_action',{'p_id':int(r),'p_action':'refunded','p_note':'كاش'},mt); ok('5: قبل: صفر',cash()==0,cash())
iv=int(q(f"select id from invoices where order_id='{i}'")); q(f"set session_replication_role=replica; update invoices set status='error',error_reason='غلط' where id={iv}"); x=rpc('resolve_fin_error',{'p_type':'invoice','p_id':iv,'p_action':'void','p_note':'فاتورة غلط'},at); ok('5: بعد الإلغاء الصندوق صفر مب ناقص',not er(x) and cash()==0 and q(f"select string_agg(kind||status,',' order by kind) from fin_entries where order_id='{i}'")=='paymentvoid,receiptvoid',(x,cash()))
i=place([{'id':A,'qty':1}],'delivery',ct); go(i); s=send(i,130); act(s,'accept'); act(s,'picked'); act(s,'delivered',{'amount':130}); iv=int(q(f"select id from invoices where order_id='{i}'")); q(f"set session_replication_role=replica; update invoices set status='error' where id={iv}"); rpc('resolve_fin_error',{'p_type':'invoice','p_id':iv,'p_action':'void','p_note':'غلط'},at); ok('5: أجرة التوصيل ما تنلغي',q(f"select status from fin_entries where order_id='{i}' and category='توصيل'")=='ok')
print('JS',E); print('=== FAIL',bad)
