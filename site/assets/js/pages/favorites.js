import { sb, $, $$, ic, chrome, fav, myRole, prodCard, storeCard, bindAdds, loadCats, withRating, STORE_PUBLIC, skel, CONFIGURED } from '../core.js?v=21';

chrome({ tab: 'acct', search: false });
const app = $('#app');
let tab = location.hash === '#stores' ? 'store' : 'product';
app.innerHTML = `<div class="wrap col" style="padding-top:18px;gap:12px"><h1 class="h2">المفضلة</h1>
<div class="tabs" role="tablist" style="max-width:420px"><button role="tab" data-t="product">المنتجات</button><button role="tab" data-t="store">المتاجر</button></div>
<div class="g sm-2 md-3 lg-4" id="g"></div><div id="hint"></div></div>`;

async function draw() {
  $$('[data-t]').forEach(b => { b.setAttribute('aria-selected', b.dataset.t === tab); b.textContent = (b.dataset.t === 'product' ? 'المنتجات' : 'المتاجر') + ` (${fav.all(b.dataset.t).length})`; });
  const ids = fav.all(tab);
  const empty = `<div class="card empty" style="grid-column:1/-1"><span style="display:inline-flex;color:#B23B3B;margin-bottom:8px">${ic('heart', 40)}</span><b>ما عندك ${tab === 'product' ? 'منتجات' : 'متاجر'} مفضلة</b>اضغط القلب على أي ${tab === 'product' ? 'منتج' : 'متجر'} عشان ترجع له بسرعة.<div style="margin-top:16px"><a class="btn btn-p" href="market.html">تصفح السوق</a></div></div>`;
  if (!ids.length || !CONFIGURED) { $('#g').innerHTML = empty; return; }
  $('#g').innerHTML = skel(Math.min(ids.length, 4));
  if (tab === 'product') {
    const { data: ps } = await sb.from('products').select('id,name,price,old_price,images,prep_days,stock,is_available,option_values,store_id').in('id', ids.slice(0, 60));
    const sids = [...new Set((ps || []).map(p => p.store_id))];
    const { data: ss } = sids.length ? await sb.from('stores').select('id,slug,name,emirate,mode,level,license_status').in('id', sids) : { data: [] };
    const list = ids.map(i => (ps || []).find(p => p.id === i)).filter(Boolean).map(p => ({ ...p, img: p.images?.[0], available: p.is_available, store: (ss || []).find(s => s.id === p.store_id) })).filter(p => p.store);
    $('#g').innerHTML = list.length ? list.map(p => prodCard(p)).join('') : empty;
    bindAdds($('#g'), list);
    $$('[data-fav]', $('#g')).forEach(b => b.addEventListener('click', () => setTimeout(draw, 50)));
  } else {
    await loadCats();
    const { data } = await sb.from('stores').select(STORE_PUBLIC).in('id', ids.map(Number).filter(Boolean));
    const list = ids.map(i => (data || []).find(s => String(s.id) === i)).filter(Boolean);
    $('#g').innerHTML = list.length ? list.map(s => storeCard(withRating(s))).join('') : empty;
  }
}
$$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; history.replaceState(null, '', tab === 'store' ? '#stores' : '#'); draw(); });
const r = CONFIGURED ? await myRole().catch(() => null) : null;
if (r) await fav.sync(r.uid);
else $('#hint').innerHTML = `<div class="note n-info small">${ic('user', 15)} المفضلة محفوظة على هذا الجهاز. <a href="login.html?next=favorites.html"><b>سجل دخول</b></a> عشان تكون معك في أي جهاز.</div>`;
draw();
