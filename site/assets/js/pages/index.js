import { sb, $, esc, ic, chrome, loadCats, skel, n, prodCard, storeCard, bindAdds, CAT_ICONS, CONFIGURED } from '../core.js?v=24';

// روابط النسخة الأولى (#/family/11 وغيرها) تتحول للصفحات الجديدة، عشان الـ QR والروابط القديمة تشتغل
{
  const OLD_STORES = { 1: 'motcha', 2: 'cards-play-qs', 6: 'dukhon-hajar', 8: 'glow-tan', 11: 'sushi-crave' };
  const p = decodeURIComponent(location.hash.replace(/^#\/?/, '')).split('/').filter(Boolean);
  let to = null;
  if ((p[0] === 'family' || p[0] === 'product') && p[1]) to = OLD_STORES[+p[1]] ? 'store.html?s=' + OLD_STORES[+p[1]] : 'market.html?v=stores';
  else if (p[0] === 'projects') to = 'market.html?v=stores' + (p[2] && p[2] !== 'all' ? '&em=' + encodeURIComponent(p[2]) : '');
  else if (p[0] === 'offers') to = 'market.html?f=offers';
  else if (p[0] === 'favorites') to = 'favorites.html';
  if (to) location.replace(to);
}

chrome({ tab: 'home', ad: true });
const app = $('#app');
app.innerHTML = `
<section class="wrap" style="padding-top:16px" aria-label="الأقسام"><div class="catrow" id="cats">${skel(6, 80)}</div></section>

<section class="wrap" style="padding-top:14px" id="offerWrap" hidden><a class="card row" id="offer" style="padding:14px;gap:12px;background:var(--gd);color:#fff;border:0;text-decoration:none"></a></section>

<section class="sec" style="padding-top:18px"><div class="wrap col" style="gap:12px">
  <div class="row between"><h2 class="h2">وصل جديد</h2><a href="market.html?sort=new" class="small" style="font-weight:800;color:#8A6510;text-decoration:none">شوف الكل</a></div>
  <div class="g sm-2 md-3 lg-5" id="newest">${skel(4, 260)}</div>
</div></section>

<section style="padding-bottom:8px"><div class="wrap col" style="gap:12px">
  <div class="row between"><h2 class="h2">متاجر من السوق</h2><a href="market.html?v=stores" class="small" style="font-weight:800;color:#8A6510;text-decoration:none">كل المتاجر</a></div>
  <div class="g sm-2 md-3 lg-5" id="stores">${skel(4, 200)}</div>
</div></section>

<section class="sec" id="todayWrap" hidden><div class="wrap col" style="gap:12px">
  <div class="row between"><h2 class="h2">جاهز اليوم</h2><a href="market.html?f=today" class="small" style="font-weight:800;color:#8A6510;text-decoration:none">شوف الكل</a></div>
  <div class="g sm-2 md-3 lg-5" id="today"></div>
</div></section>

<section class="sec" style="background:#fff;border-block:1px solid var(--line)"><div class="wrap col" style="gap:16px">
  <h2 class="h2">كيف تطلب؟</h2>
  <div class="g sm-2 lg-4" style="gap:12px">
    ${[['grid', 'تختار من السوق', 'منتجات من مشاريع منزلية في كل الإمارات.'], ['cart', 'ترسل الطلب', 'تختار التوصيل أو الاستلام، وبدون حساب إذا تبي.'], ['check', 'التاجر يأكد ويحدد الموعد', 'لأن أغلب المشاريع تحضّر بالطلب.'], ['truck', 'تتابع لين يوصلك', 'كل خطوة تتحدث في رابط طلبك.']]
      .map(([i, t, d], k) => `<div class="card pad row" style="align-items:flex-start;gap:12px"><span class="ring" style="width:44px;height:44px;background:var(--licb);position:relative">${ic(i, 20)}<b style="position:absolute;top:-6px;left:-6px;width:20px;height:20px;border-radius:10px;background:var(--g);color:#fff;font-size:11px;display:flex;align-items:center;justify-content:center">${k + 1}</b></span><div><strong class="h3">${t}</strong><p class="small muted" style="margin:4px 0 0">${d}</p></div></div>`).join('')}
  </div>
  <div class="g md-3" style="gap:10px">
    <div class="row small" style="gap:8px;color:var(--ok)">${ic('shield', 18)}<span>شارة "مرخص" تعني إننا راجعنا رخصة المشروع بأنفسنا</span></div>
    <div class="row small" style="gap:8px;color:var(--ok)">${ic('lock', 18)}<span>السعر ينقفل وقت ما ترسل طلبك، وأي تعديل يحتاج موافقتك</span></div>
    <div class="row small" style="gap:8px;color:var(--ok)">${ic('flag', 18)}<span>إذا صار شي، تفتح مشكلة على الطلب ونتابعها معك</span></div>
  </div>
</div></section>

<section class="sec"><div class="wrap">
  <div class="card" style="background:var(--g);color:#fff;border:0;padding:20px;display:flex;flex-wrap:wrap;gap:14px;align-items:center;justify-content:space-between">
    <div class="col" style="gap:6px"><strong style="font-size:19px">عندك مشروع من البيت؟</strong>
    <span style="color:#CFE0D6;font-size:14px">متجرك جاهز خلال دقائق، والطلبات توصلك مرتبة. <span style="color:var(--gold2);font-weight:800">مجاني بالكامل، بدون عمولة.</span></span></div>
    <a class="btn btn-g" href="merchants.html">افتح متجرك</a>
  </div>
</div></section>`;

if (CONFIGURED) load();
async function load() {
  loadCats().then(cats => {
    $('#cats').innerHTML = `<a class="cat on" href="market.html"><i>${ic('grid', 24)}</i>الكل</a>` + cats.map(c => `<a class="cat" href="market.html?cat=${c.slug}"><i>${ic(CAT_ICONS[c.slug] || 'grid', 24)}</i>${esc(c.name)}</a>`).join('');
  });
  const [nw, st, off, td] = await Promise.all([
    sb.rpc('browse_products', { p_sort: 'new', p_limit: 10 }),
    sb.rpc('browse_stores', { p_sort: 'top', p_limit: 10 }),
    sb.rpc('browse_products', { p_filter: 'offers', p_limit: 1 }),
    sb.rpc('browse_products', { p_filter: 'today', p_sort: 'top', p_limit: 5 })
  ]);
  const products = nw.data || [];
  $('#newest').innerHTML = products.length ? products.map(p => prodCard(p)).join('') : '<div class="card empty" style="grid-column:1/-1"><b>السوق في بدايته</b>المنتجات الأولى قريب.</div>';
  bindAdds($('#newest'), products);
  const stores = st.data || [];
  $('#stores').innerHTML = stores.map(s => storeCard(s)).join('');
  const t = (td.data || []).filter(p => !products.slice(0, 4).some(x => x.id === p.id));
  if (t.length) {
    // ما نخلي أعمدة فاضية: آخر خانة دايماً "شوف الكل"، وعدد الأعمدة على قد المنتجات
    const show = t.slice(0, 5), tot = show.length + 1, el = $('#today');
    el.className = `g sm-2 md-${tot % 3 === 0 ? 3 : 2} lg-${tot}`;
    el.innerHTML = show.map(p => prodCard(p)).join('') + `<a class="card col" href="market.html?f=today" style="align-items:center;justify-content:center;gap:10px;text-align:center;padding:18px;background:#FBF3DF;border-color:#F1DEB0;color:#8A6510;text-decoration:none;min-height:180px"><span style="width:52px;height:52px;border-radius:50%;background:#fff;display:flex;align-items:center;justify-content:center">${ic('clock', 24)}</span><b>شوف كل الجاهز اليوم</b><span class="small">${ic('back', 14)}</span></a>`;
    $('#todayWrap').hidden = false; bindAdds(el, show);
  }
  const o = (off.data || [])[0];
  if (o) {
    $('#offerWrap').hidden = false;
    $('#offer').href = 'market.html?f=offers';
    $('#offer').innerHTML = `<span style="width:48px;height:48px;border-radius:14px;background:var(--gold);color:var(--g);display:flex;align-items:center;justify-content:center;flex:none">${ic('gift', 24)}</span><span class="grow col" style="gap:2px"><span class="tiny" style="color:var(--gold2);font-weight:800">عروض من السوق</span><strong style="font-size:15px">${esc(o.name)} من ${esc(o.store.name)}</strong></span>${ic('fwd', 18, 'style="color:var(--gold2)"')}`;
  }
}
