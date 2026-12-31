"""62: ظهور الموقع في Google: العنوان، والرابط الأساسي واللغتين، واسم الموقع، وبيانات المنتج"""
import json
from harness import B,BASE
b=B(); F=[]; S='https://souqalmasharie.onrender.com'
def ok(n,c,x=''): print(('ok  ' if c else 'FAIL'),n,'' if c else x); c or F.append(n)
def see(u,w=2300):
    p=b.page(); p.goto(BASE+u); p.wait_for_timeout(w)
    return p,p.evaluate("""()=>({t:document.title,d:document.querySelector('meta[name=description]').content,c:[...document.querySelectorAll('link[rel=canonical]')].map(x=>x.href),h:[...document.querySelectorAll('link[hreflang]')].map(x=>x.hreflang+' '+x.href),j:[...document.querySelectorAll('script[type="application/ld+json"]')].map(x=>x.textContent),u:location.pathname+location.search})""")
alts=lambda a,e:['ar '+S+a,'en '+S+e,'x-default '+S+a]
p,r=see('store/dukhon-hajar'); ok('المتجر',r['t'].startswith('دخون هاجر | ') and ' في ' in r['t'] and r['c']==[S+'/store/dukhon-hajar'] and r['h']==alts('/store/dukhon-hajar','/store/dukhon-hajar?lang=en'),r)
p,r=see('store/dukhon-hajar/?lang=en'); ok('المتجر إنجليزي',' | ' in r['t'] and ' in ' in r['t'] and r['t'].endswith('Souq Almasharie') and r['c']==[S+'/store/dukhon-hajar?lang=en'],r)
p,r=see('store/new-store-zz'); ok('رابط ما له ملف يفتح الصفحة','المتجر غير متاح' in r['t'],r)
p,r=see('market?cat=food&q=&em=&to=1'); ok('السوق قسم',r['t'].startswith('أكل بيتي') and r['d'].startswith('أكل من مشاريع') and r['c']==[S+'/market?cat=food'] and r['h']==alts('/market?cat=food','/market?cat=food&lang=en'),r)
p,r=see('market?v=stores&lang=en'); ok('السوق إنجليزي يبقى رابطه','lang=en' in r['u'] and r['t']=='Home business stores in the UAE · Souq Almasharie' and r['c']==[S+'/market?v=stores&lang=en'],r)
p.evaluate("()=>document.querySelector('[data-lang]').click()"); p.wait_for_timeout(2500); ok('زر العربي يرجع عربي',p.evaluate("()=>document.documentElement.lang")=='ar' and 'lang' not in p.url,p.url)
p,r=see('market?q=سوشي'); ok('البحث ما ياخذ العنوان الجديد',r['c']==[S+'/market'] and r['t'].startswith('السوق'),r)
p,r=see(''); ok('الرئيسية',len(r['c'])==1 and r['c'][0]==S+'/' and json.loads(r['j'][0])['name']=='سوق المشاريع' and len(r['h'])==3,r)
p,r=see('post/home-business-licenses-uae'); ok('المقال',r['t']=='رخصة منزلية في الإمارات: الأنواع والرسوم · سوق المشاريع' and r['c']==[S+'/post/home-business-licenses-uae'],r)
p,r=see('blog'); ok('المدونة',r['t'].startswith('مدونة المشاريع') and 'التجار' not in r['d'],r)
p,r=see('cart'); ok('السلة بدون رابط أساسي',r['c']==[],r)
m=b.page(); m.goto(BASE+'market'); m.wait_for_timeout(2300)
ids=m.evaluate("()=>[...new Set([...document.querySelectorAll('a[href*=\"/product/\"]')].map(a=>a.getAttribute('href').split('/').pop()))]"); seen={0:0,1:0}
for i in ids[:24]:
    p,r=see('product/'+i,1100); price=p.evaluate("async i=>{const {sb}=await import('/assets/js/core.js?v=63');const {data}=await sb.rpc('product_page',{p_id:i});return data.p.price}",i)
    if price is None: seen[0]+=1; c=r['j']==[]
    else: seen[1]+=1; o=json.loads(r['j'][0])['offers'] if r['j'] else {}; c=o.get('price')==float(price) and o['url']==S+'/product/'+i and o['priceCurrency']=='AED' and 'aggregateRating' not in r['j'][0]
    if not c or r['c']!=[S+'/product/'+i]: ok('منتج '+i,False,r); break
ok(f'المنتجات: {seen[1]} بسعر و{seen[0]} بدون',seen[1]>0,seen)
print('=== FAIL',len(F),F); raise SystemExit(bool(F))
