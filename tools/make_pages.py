"""يولّد ملفات HTML الخفيفة لكل صفحة. كل صفحة تحمل CSS وملف JS خاص فيها."""
import os, html
SITE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../site'))
PAGES = [
    ('index', 'سوق المشاريع | منتجات المشاريع المنزلية في الإمارات', 'حلويات وأكل بيت وعطور وهدايا من مشاريع منزلية في الإمارات. اطلب من صاحب المشروع مباشرة وتابع طلبك خطوة بخطوة.', True),
    ('market', 'تسوق من المشاريع المنزلية في الإمارات · سوق المشاريع', 'تصفح منتجات المشاريع المنزلية حسب القسم والإمارة: أكل بيت، بخور وعطور، مشروبات، وعناية. واطلب من المتجر مباشرة.', True),
    ('store', 'متجر · سوق المشاريع', 'صفحة متجر في سوق المشاريع.', True),
    ('product', 'منتج · سوق المشاريع', 'منتج من مشروع منزلي في الإمارات.', True),
    ('track', 'متابعة الطلب · سوق المشاريع', 'تابع طلبك خطوة بخطوة.', False),
    ('orders', 'طلباتي · سوق المشاريع', 'طلباتك في سوق المشاريع.', False),
    ('account', 'حسابي · سوق المشاريع', 'حسابك في سوق المشاريع.', False),
    ('cart', 'السلة · سوق المشاريع', 'سلة الطلبات.', False),
    ('favorites', 'المفضلة · سوق المشاريع', 'منتجاتك ومتاجرك المفضلة.', False),
    ('more', 'المزيد · سوق المشاريع', 'روابط سوق المشاريع.', False),
    ('merchants', 'افتح متجر لمشروعك المنزلي مجاناً · سوق المشاريع', 'افتح متجر لمشروعك المنزلي خلال دقائق: صفحة باسمك، طلبات مرتبة برحلة واضحة، إحصائيات، و QR. بدون عمولة.', True),
    ('blog', 'مدونة المشاريع المنزلية في الإمارات · سوق المشاريع', 'أدلة المشاريع المنزلية في الإمارات، أخبار السوق، ونقاشات مفتوحة مع المتاجر والعملاء.', True),
    ('post', 'المدونة · سوق المشاريع', 'مقالات ونقاشات سوق المشاريع.', True),
    ('signup', 'افتح متجرك · سوق المشاريع', 'سجل مشروعك المنزلي في سوق المشاريع.', False),
    ('login', 'الدخول · سوق المشاريع', 'دخول العملاء والمتاجر.', False),
    ('confirmed', 'تم تأكيد بريدك · سوق المشاريع', 'تأكيد البريد الإلكتروني.', False),
    ('dashboard', 'لوحة المتجر · سوق المشاريع', 'لوحة المتجر.', False),
    ('partner', 'لوحة الشريك · سوق المشاريع', 'لوحة الشريك: التوصيل والتوريد والمحاسبة والدعم.', False),
    ('driver', 'توصيل طلب · سوق المشاريع', 'تفاصيل التوصيل للسايق.', False),
    ('partners', 'الشركاء · سوق المشاريع', 'انضم كشريك لسوق المشاريع: شركات توصيل ومناديب وموردين ومحاسبين وجهات داعمة للمشاريع المنزلية في الإمارات.', True),
    ('admin', 'الإدارة · سوق المشاريع', 'لوحة الإدارة.', False),
    ('guide', 'الدليل · سوق المشاريع', 'كيف تطلب من سوق المشاريع، ودليل تراخيص المشاريع المنزلية في الإمارات.', True),
    ('terms', 'الشروط · سوق المشاريع', 'شروط استخدام سوق المشاريع.', True),
    ('privacy', 'الخصوصية · سوق المشاريع', 'سياسة الخصوصية في سوق المشاريع.', True),
    ('invoice', 'فاتورة · سوق المشاريع', 'فاتورة طلب من سوق المشاريع.', False),
    ('404', 'الصفحة غير موجودة · سوق المشاريع', 'الصفحة غير موجودة.', False),
]
EN = {
    'index': ('Souq Almasharie | Products from home businesses in the UAE', 'Sweets, homemade food, perfume and gifts from home businesses in the UAE. Order directly from the owner and follow your order step by step.'),
    'market': ('Shop from home businesses in the UAE · Souq Almasharie', 'Browse products from home businesses by category and emirate: homemade food, incense and perfume, drinks, and beauty. Order directly from the store.'),
    'store': ('Store · Souq Almasharie', 'A store on Souq Almasharie.'), 'product': ('Product · Souq Almasharie', 'A product from a home business in the UAE.'),
    'track': ('Track order · Souq Almasharie', 'Follow your order step by step.'), 'orders': ('My orders · Souq Almasharie', 'Your orders on Souq Almasharie.'),
    'account': ('My account · Souq Almasharie', 'Your account on Souq Almasharie.'), 'cart': ('Cart · Souq Almasharie', 'Your cart.'),
    'favorites': ('Favourites · Souq Almasharie', 'Your favourite products and stores.'), 'more': ('More · Souq Almasharie', 'Souq Almasharie links.'),
    'merchants': ('Free online store for home businesses · Souq Almasharie', 'Open a store for your home business in minutes: a page in your name, organised orders with clear steps, statistics and a QR code. No commission.'),
    'blog': ('Home business blog for the UAE · Souq Almasharie', 'Guides for home businesses in the UAE, market news, and open discussions with store owners and customers.'),
    'post': ('Blog · Souq Almasharie', 'Articles and discussions on Souq Almasharie.'), 'signup': ('Open your store · Souq Almasharie', 'Register your home business on Souq Almasharie.'),
    'login': ('Log in · Souq Almasharie', 'Login for customers and store owners.'), 'confirmed': ('Email confirmed · Souq Almasharie', 'Email confirmation.'),
    'dashboard': ('Store dashboard · Souq Almasharie', 'Store dashboard.'), 'partner': ('Partner dashboard · Souq Almasharie', 'Partner dashboard: delivery, supply, accounting and support.'),
    'driver': ('Order delivery · Souq Almasharie', 'Delivery details for the driver.'),
    'partners': ('Partner with home businesses in the UAE · Souq Almasharie', 'Join Souq Almasharie as a partner: courier companies, couriers, suppliers, accountants and organisations that support home businesses in the UAE.'),
    'admin': ('Admin · Souq Almasharie', 'Admin dashboard.'), 'guide': ('How to order and home business guide · Souq Almasharie', 'How to order from Souq Almasharie, and a guide to home business licences in the UAE.'),
    'terms': ('Terms of use · Souq Almasharie', 'How orders, delivery, payment, invoices and issues work on Souq Almasharie, and what each store is responsible for.'), 'privacy': ('Privacy policy · Souq Almasharie', 'What information Souq Almasharie collects, why we use it, and who can see it.'),
    'invoice': ('Invoice · Souq Almasharie', 'An order invoice from Souq Almasharie.'), '404': ('Page not found · Souq Almasharie', 'Page not found.'),
}
# لغة الزائر: من الرابط (?lang=en) أو من آخر اختيار له. رأس الصفحة يحمل ملفات لغته بس
LANGJS = '''<script>{let l='ar';const q=new URLSearchParams(location.search).get('lang');if(q=='en'||q=='ar')l=q;try{if(q==l)localStorage.setItem('sq_lang',l);else l=localStorage.getItem('sq_lang')=='en'?'en':'ar'}catch{}const E=l=='en',V='__V__',W=s=>document.write(s),D=document;if(E){const h=D.documentElement;h.lang='en';h.dir='ltr';D.title=__TITLE__;for(const m of D.querySelectorAll('meta[name=description]'))m.content=__DESC__}__CANON__for(const f of E?['latin-400','latin-800']:['arabic-400','arabic-800'])W('<link rel="preload" href="/assets/fonts/almarai-'+f+'.woff2" as="font" type="font/woff2" crossorigin>');for(const f of __DEPS__)W('<link rel="modulepreload" href="'+(/^js/.test(f)&&E&&!/config|seo/.test(f)?f.replace('js','/assets/en'):'/assets/'+f)+V+'">');if(E)for(const f of['lang','db'])W('<link rel="modulepreload" href="/assets/en/'+f+'.js'+V+'">');W('<link rel="manifest" href="/manifest'+(E?'-en':'')+'.json"><script type="module" src="/assets/'+(E?'en':'js')+'/pages/__PAGE__.js'+V+'"><\\/script>')}</script>'''
T = '''<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<base href="/">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{title}</title>
{bing}<meta name="description" content="{desc}">
<meta name="theme-color" content="#0F3D2E">
{robots}<meta property="og:type" content="website">
<meta property="og:site_name" content="سوق المشاريع">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:locale" content="ar_AE">
<link rel="icon" href="/assets/img/icon-192.png" type="image/png">
<link rel="apple-touch-icon" href="/assets/img/icon-192.png">
<meta property="og:image" content="https://souqalmasharie.onrender.com/assets/img/icon-512.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-title" content="سوق المشاريع">
<link rel="preconnect" href="https://xyepcwptfihnztgghimx.supabase.co" crossorigin>
{early}{langjs}
<link rel="stylesheet" href="/assets/css/app.css?v=63">
<script type="speculationrules">{{"prefetch":[{{"where":{{"href_matches":"/*"}},"eagerness":"moderate"}}]}}</script>
</head>
<body>
<a href="#app" class="sr" data-en="Skip to content">تخطَّ إلى المحتوى</a>
{h1}<main id="app" tabindex="-1"></main>
<noscript><div class="wrap" style="padding:24px">الموقع يحتاج تفعيل JavaScript في المتصفح.<br>This site needs JavaScript turned on in your browser.</div></noscript>
</body>
</html>
'''
# الرابط الأساسي حسب lang في الرابط، مب حسب اللغة المحفوظة في الجهاز. ما ينكتب ثابت لأن نفس الملف يخدم اللغتين
# في السوق يبقى cat وv=stores بس. والمتجر والمنتج والمقال بدون اسم في الرابط ما لهم رابط أساسي
CANON = '''{const Y=location.pathname.replace(/(\\/index)?(\\.html)?\\/*$/,'')||'/',P=new URLSearchParams(location.search),G=[];if(Y=='/market'){if(P.get('cat'))G.push('cat='+encodeURIComponent(P.get('cat')));if(P.get('v')=='stores')G.push('v=stores')}const U=e=>{const g=e?[...G,'lang=en']:G;return'"https://souqalmasharie.onrender.com'+Y+(g.length?'?'+g.join('&amp;'):'')+'">'};if(!/^\\/(store|product|post)$/.test(Y)){W('<link rel="canonical" href='+U(q=='en'));__ALT__}}'''
ALTS = '''for(const[h,e]of[['ar',0],['en',1],['x-default',0]])W('<link rel="alternate" hreflang="'+h+'" href='+U(e))'''
# اسم الموقع في نتيجة البحث
SITENAME = '<script type="application/ld+json">{"@context":"https://schema.org","@type":"WebSite","name":"سوق المشاريع","alternateName":["Souq Almasharie","souqalmasharie"],"url":"https://souqalmasharie.onrender.com/"}</script>\n'
import re
def deps(f, seen):
    """كل ملفات البرمجة اللي تحتاجها الصفحة، عشان المتصفح ينزلها مع بعض بدل وحدة ورا الثانية"""
    d = open(f, encoding='utf-8').read() if 'vendor' not in f else ''
    for x in re.findall(r"^import .*?from '([^']+)'", d, re.M):
        p = os.path.normpath(os.path.join(os.path.dirname(f), x.split('?')[0])); q = '?' + x.split('?')[1] if '?' in x else ''
        if (p, q) not in seen: seen.append((p, q)); deps(p, seen)
    return seen
def langjs(page):
    import json
    r = [p[len(SITE + '/assets/'):] for p, q in deps(f'{SITE}/assets/js/pages/{page}.js', [])]
    js = lambda s: json.dumps(s, ensure_ascii=False).replace('<', '\\u003c')
    index = next(x[3] for x in PAGES if x[0] == page)
    s = LANGJS.replace('__CANON__', CANON.replace('__ALT__', ALTS if page in ('store', 'product', 'post', 'market') else '') if index else '').replace('__V__', '?v=63').replace('__TITLE__', js(EN[page][0])).replace('__DESC__', js(EN[page][1])).replace('__DEPS__', json.dumps(r, separators=(',', ':'))).replace('__PAGE__', page)
    # نفس الصفحة باللغتين، عشان قوقل يعرفهم
    alt = '' if page in ('store', 'product', 'post', 'market') or not next(x[3] for x in PAGES if x[0] == page) else ''.join(f'<link rel="alternate" hreflang="{l}" href="https://souqalmasharie.onrender.com/{"" if page == "index" else page}{q}">\n' for l, q in (('ar', ''), ('en', '?lang=en'), ('x-default', '')))
    return alt + s
# بيانات الصفحة تنطلب من رأس الـHTML، قبل ما ينزل ملف البرمجة، وأول الصور تبدأ أول ما توصل البيانات
CFG = open(f'{SITE}/assets/js/config.js', encoding='utf-8').read()
cfg = lambda k: re.search(k + r"\s*=\s*'([^']+)'", CFG).group(1)
EARLY = {
    'index': "go('home_feed',{},d=>im(d.newest))",
    'market': "const s=new URLSearchParams(location.search),v=s.get('v')=='stores',a={},f=s.get('f')||'';if(!/fav/.test(f)){for(const[k,x]of[['p_q','q'],['p_cat','cat'],['p_emirate','em'],['p_filter','f']])if(s.get(x))a[k]=s.get(x);a.p_sort=s.get('sort')||'top';a.p_limit=24;a.p_offset=0;go(v?'browse_stores':'browse_products',a,d=>v||im(d))}",
    'store': "const m=location.pathname.match(/^\\/store\\/([^/]+)/);if(m)go('store_page',{p_slug:decodeURIComponent(m[1])},d=>{const c=d.s.cover_url;if(c){const i=new Image;i.fetchPriority='high';i.sizes='100vw';i.srcset=th(c)+' 480w, '+c+' 1200w'}im((d.products||[]).slice(0,2))})",
    'product': "const m=location.pathname.match(/^\\/product\\/([0-9a-f-]{36})/i);if(m)go('product_page',{p_id:m[1]},d=>{const u=(d.p.images||[])[0];if(u)pic(u)})",
}
def early(page):
    if page not in EARLY: return ''
    return ("<script>{const U='" + cfg('SUPABASE_URL') + "/rest/v1/rpc/',K='" + cfg('SUPABASE_ANON_KEY') + "',P=window.__pre={},"
      "th=u=>/^assets\\/legacy\\/.*-sq\\.webp$/.test(u)?u:u.replace(/(\\.\\w+)(\\?.*)?$/,'_t$1'),"
      "pic=u=>{const i=new Image;i.fetchPriority='high';i.src=u},"
      "im=l=>(l||[]).slice(0,4).forEach(x=>x.img&&pic(th(x.img))),"
      "go=(f,a,cb)=>{const q=new URLSearchParams(a),k=f+'?'+q;q.set('apikey',K);P[k]=fetch(U+f+'?'+q,{priority:'high'}).then(r=>r.ok?r.json():null).then(d=>{try{d&&cb(d)}catch{}return d}).catch(()=>null)};"
      + EARLY[page] + "}</script>\n")
for page, title, desc, index in PAGES:
    robots = '' if index else '<meta name="robots" content="noindex">\n'
    open(os.path.join(SITE, page + '.html'), 'w', encoding='utf-8').write(
        T.format(bing='<meta name="msvalidate.01" content="48919335F1F17E196F45879AD8892813" />\n' if page == 'index' else '',   # تحقق Bing، أضافه صاحب الموقع
        h1=f'<h1 class="sr" data-en="{html.escape(EN[page][0])}">{html.escape(title)}</h1>\n' if page == 'index' else '', title=html.escape(title), desc=html.escape(desc), robots=robots, page=page, langjs=(SITENAME if page == 'index' else '') + langjs(page), early=early(page)))
print('ok', len(PAGES))

