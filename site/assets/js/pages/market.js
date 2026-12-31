import { $, $$, esc, ic, chrome, loadCats, skel, skelCards, prio, pageData, prodCard, storeCard, bindAdds, CAT_ICONS, EMIRATES, qs, toast, sheet, setTitle, fav, myRole, CONFIGURED, countAr } from '../core.js?v=63';
import { SEO, SEO_EN } from '../seo.js?v=63';

const TITLES = (document.documentElement.lang === 'en' ? SEO_EN : SEO).market;
const EN_URL = qs('lang') === 'en';   // رابط النسخة الإنجليزية يبقى مثل ما هو، عشان Google
const F = { fav: 'المفضلة', today: 'جاهز اليوم', preorder: 'طلب مسبق', offers: 'العروض', licensed: 'مرخص فقط', pickup: 'استلام من الفرع' };
const st = {
  view: qs('v') === 'stores' ? 'stores' : 'products', q: qs('q') || '', cat: qs('cat') || '',
  em: (qs('em') || '').split(',').filter(e => EMIRATES.includes(e)),
  f: (qs('f') || '').split(',').filter(k => F[k]), sort: qs('sort') || 'top', page: 0, done: false, loading: false
};
chrome({ active: st.f.length === 1 && st.f[0] === 'offers' ? 'offers' : 'market', tab: 'market', ad: true });
const PER = 24;
const STORE_HIDE = ['preorder', 'offers'];
const toggleF = (arr, k) => arr.includes(k) ? arr.filter(x => x !== k) : [...arr.filter(x => !(k === 'today' && x === 'preorder') && !(k === 'preorder' && x === 'today')), k];
const app = $('#app');
let CATS = [], ITEMS = [];

app.innerHTML = `<div class="wrap mk" style="padding-top:16px">
<div class="row between wrapx mk-top" style="gap:10px;margin-bottom:12px">
  <h1 class="h2" id="title">السوق</h1>
  <div class="tabs" role="tablist" aria-label="اعرض" style="min-width:220px"><button role="tab" data-v="products">المنتجات</button><button role="tab" data-v="stores">المتاجر</button></div>
</div>
<nav class="catrow" id="cats" aria-label="الأقسام" style="margin-bottom:12px">${skel(6, 80)}</nav>
<div class="md-up row wrapx" style="gap:8px;margin-bottom:10px">
  <label class="sr" for="em">الإمارة</label><select class="select" id="em" style="width:auto;min-height:40px;font-size:13.5px;padding-block:4px"><option value="">كل الإمارات</option>${EMIRATES.map(e => `<option>${e}</option>`).join('')}</select>
  <label class="sr" for="so">الترتيب</label><select class="select" id="so" style="width:auto;min-height:40px;font-size:13.5px;padding-block:4px"></select>
  <div class="scroll-x grow" id="fl" style="min-width:0">${Object.entries(F).map(([k, l]) => `<button class="chip" data-f="${k}">${k === 'fav' ? ic('heart', 14) + ' ' : ''}${l}</button>`).join('')}</div>
</div>
<div class="sm-only mk-bar">
  <button class="mk-btn" id="fbtn" type="button">${ic('filter', 18)}<span>الفلاتر</span><b class="mk-n" id="fn"></b></button>
  <button class="mk-btn" id="sbtn" type="button">${ic('chart', 18)}<span id="sl">الأنسب</span></button>
</div>
<div class="sm-only mk-sub"><div class="mk-pills" id="pills"></div><span class="tiny muted" id="count2"></span></div>

${st.q ? `<div class="row small" style="gap:8px;margin-bottom:8px" id="qh"><span id="qt">نتائج البحث عن: <b>${esc(st.q)}</b></span> <a href="/market" class="small">مسح</a></div>` : ''}
<p class="small muted" id="count" style="margin:0 0 10px" aria-live="polite"></p>
<div class="g sm-2 md-3 lg-5" id="grid">${skelCards(8)}</div>
<div style="text-align:center;padding:18px 0"><button class="btn btn-l" id="more" hidden>اعرض أكثر</button></div>
</div>`;

const sorts = () => st.view === 'stores' ? [['top', 'الأنسب'], ['new', 'الأحدث']] : [['top', 'الأنسب'], ['new', 'الأحدث'], ['price_asc', 'السعر: الأقل'], ['price_desc', 'السعر: الأعلى']];
function syncUi() {
  $$('[data-v]').forEach(b => b.setAttribute('aria-selected', b.dataset.v === st.view));
  $('#so').innerHTML = sorts().map(([k, l]) => `<option value="${k}" ${k === st.sort ? 'selected' : ''}>${l}</option>`).join('');
  if (!sorts().some(x => x[0] === st.sort)) st.sort = sorts()[0][0];
  $('#em').value = st.em.length === 1 ? st.em[0] : '';
  $('#sl').textContent = (sorts().find(x => x[0] === st.sort) || sorts()[0])[1];
  const act = [...st.em.map(e => ['em', e, e]), ...st.f.map(k => ['f', k, F[k]])];
  $('#fn').textContent = act.length || '';
  $('#fbtn').classList.toggle('on', act.length > 0);
  $('#pills').innerHTML = act.map(([k, v, l]) => `<button class="chip on" data-rm="${k}" data-val="${esc(v)}">${esc(l)} ${ic('x', 14)}</button>`).join('');
  $$('#pills [data-rm]').forEach(b => b.onclick = () => { st[b.dataset.rm] = st[b.dataset.rm].filter(x => x !== b.dataset.val); reset(); });
  $$('[data-f]').forEach(b => { b.classList.toggle('on', st.f.includes(b.dataset.f)); b.hidden = st.view === 'stores' && STORE_HIDE.includes(b.dataset.f); });
  $$('#cats .cat').forEach(a => a.classList.toggle('on', a.dataset.cat === st.cat));
  const cn = CATS.find(c => c.slug === st.cat)?.name;
  const t = st.f.length === 1 && st.f[0] === 'offers' ? 'العروض' : cn || 'السوق';
  $('#title').textContent = t;
  const seo = !st.q && !st.em.length && !st.f.length && !(st.cat && st.view === 'stores') ? TITLES[st.view === 'stores' ? 'stores' : st.cat || 'all'] : null;
  setTitle(seo ? seo[0] : t);
  const md = document.querySelector('meta[name=description]'); if (md) md.content = (seo || TITLES.all)[1];
  const p = new URLSearchParams();
  if (st.view === 'stores') p.set('v', 'stores'); if (st.q) p.set('q', st.q); if (st.cat) p.set('cat', st.cat); if (st.em.length) p.set('em', st.em.join(',')); if (st.f.length) p.set('f', st.f.join(','));
  if (st.sort !== sorts()[0][0]) p.set('sort', st.sort);
  if (EN_URL) p.set('lang', 'en');
  history.replaceState(null, '', '/market' + (p.toString() ? '?' + p : ''));
}
function reset() { st.page = 0; st.done = false; ITEMS = []; syncUi(); load(true); }

// رقم الطلب: لو الزائر غيّر الفلتر والقديم للحين يحمل، ناخذ الجديد ونترك القديم
let RUN = 0;
async function load(first = false) {
  if (!CONFIGURED || st.done || (st.loading && !first)) return;
  const run = ++RUN;
  st.loading = true; $('#more').hidden = true;
  if (first) { $('#grid').innerHTML = skelCards(8); $('#count').textContent = $('#count2').textContent = ''; }
  let ids = null;
  if (st.f.includes('fav')) {
    const r = await myRole().catch(() => null); if (r) await fav.sync(r.uid);
    if (run !== RUN) return;
    ids = fav.all(st.view === 'stores' ? 'store' : 'product');
    if (!ids.length) {
      st.loading = false; st.done = true; ITEMS = [];
      $('#grid').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>ما عندك ${st.view === 'stores' ? 'متاجر' : 'منتجات'} في المفضلة</b>اضغط على القلب ${ic('heart', 14)} في أي ${st.view === 'stores' ? 'متجر' : 'منتج'} عشان تحفظه هني.</div>`;
      $('#count').textContent = $('#count2').textContent = ''; return;
    }
  }
  const fl = st.f.filter(k => k !== 'fav' && !(st.view === 'stores' && STORE_HIDE.includes(k)));
  const args = { p_q: st.q || null, p_cat: st.cat || null, p_emirate: st.em.join(',') || null, p_filter: fl.join(',') || null, p_sort: st.sort, p_limit: PER, p_offset: st.page * PER, p_ids: ids };
  const stores = st.view === 'stores', key = st.view + JSON.stringify(args);
  // نفس الصفحة شافها قبل شوي؟ تطلع فوراً، وبعدها تتحدث إذا تغير شي
  let last = null;
  if (first && !ids) try { const c = JSON.parse(localStorage.getItem('sq_mk') || 'null'); if (c && c.k === key && Date.now() - c.at < 864e5) last = c.d; } catch { }
  if (last) show(last, true);
  let list;
  try { [list] = await Promise.all([pageData(stores ? 'browse_stores' : 'browse_products', args), stores && loadCats()]); }
  catch { if (run === RUN) { st.loading = false; toast('ما قدرنا نحمل السوق، جرب مرة ثانية', true); if (!last) $('#more').hidden = false; } return; }
  if (run !== RUN) return;
  st.loading = false; list = list || [];
  if (first && !ids && list.length) try { localStorage.setItem('sq_mk', JSON.stringify({ k: key, at: Date.now(), d: list })); } catch { }
  if (!last || JSON.stringify(last) !== JSON.stringify(list)) { if (last) ITEMS = []; show(list, first); }
  st.page++; st.done = list.length < PER;
  $('#more').hidden = st.done; count();
}
function count() {
  const w = st.view === 'stores' ? 'متجر' : 'منتج';
  $('#count').textContent = $('#count2').textContent = ITEMS.length ? (st.done ? countAr(ITEMS.length, w) : `أكثر من ${countAr(ITEMS.length, w)}`) : '';
}
// ما فيه نتائج: نقول ليش، ونعطيه طريق ثاني بدل صفحة فاضية
function empty() {
  const flt = st.cat || st.em.length || st.f.length, other = st.view === 'stores' ? 'المنتجات' : 'المتاجر';
  $('#grid').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>${st.q ? `ما لقينا "${esc(st.q)}"${flt ? ' مع هذي الفلاتر' : ''}` : flt ? 'ما لقينا نتائج' : 'السوق في بدايته، المتاجر الأولى قريب.'}</b>${st.q ? 'جرّب كلمة أقصر أو اسم ثاني للمنتج، أو اختر قسم:' : flt ? 'شيل الفلاتر أو اختر قسم ثاني:' : ''}
${st.q || flt ? `<div class="row wrapx" style="gap:8px;justify-content:center;margin-top:12px">${flt ? '<button class="btn btn-p btn-sm" id="eF" type="button">شيل الفلاتر</button>' : ''}<button class="btn btn-l btn-sm" id="eV" type="button">دوّر في ${other}</button><a class="btn btn-l btn-sm" href="/market">كل السوق</a></div>
<div class="row wrapx" style="gap:6px;justify-content:center;margin-top:12px">${CATS.filter(c => c.slug !== st.cat).slice(0, 8).map(c => `<a class="chip" href="/market?cat=${esc(c.slug)}">${esc(c.name)}</a>`).join('')}</div>` : ''}</div>`;
  if ($('#eF')) $('#eF').onclick = () => { st.cat = ''; st.em = []; st.f = []; reset(); };
  if ($('#eV')) $('#eV').onclick = () => $(`[data-v="${st.view === 'stores' ? 'products' : 'stores'}"]`).click();
}
function show(list, first) {
  ITEMS = ITEMS.concat(list);
  if (first && st.q) $('#qt').innerHTML = list[0]?.near ? `ما لقينا "<b>${esc(st.q)}</b>" بالضبط، وهذي أقرب نتائج:` : `نتائج البحث عن: <b>${esc(st.q)}</b>`;
  const html = list.map((x, i) => st.view === 'stores' ? storeCard(x) : prodCard(x, { eager: first ? prio(i) : 0 })).join('');
  if (first) $('#grid').innerHTML = '';
  $('#grid').insertAdjacentHTML('beforeend', html);
  if (first && !list.length) empty();
  if (st.view === 'products') bindAdds($('#grid'), ITEMS);
}

$$('[data-v]').forEach(b => b.onclick = () => { if (st.view === b.dataset.v) return; st.view = b.dataset.v; st.sort = sorts()[0][0]; if (st.view === 'stores') st.f = st.f.filter(k => !STORE_HIDE.includes(k)); reset(); });
$('#em').onchange = e => { st.em = e.target.value ? [e.target.value] : []; reset(); };
$('#so').onchange = e => { st.sort = e.target.value; reset(); };
// فلاتر الجوال: نافذة من تحت، تختار وبعدين "اعرض النتائج"
const FI = { fav: 'heart', today: 'bolt', preorder: 'clock', offers: 'gift', licensed: 'shield', pickup: 'store' };
const FD = { fav: 'اللي حفظتها بالقلب', today: 'تقدر تطلبها الحين', preorder: 'تحتاج حجز قبل بيوم أو أكثر', offers: 'عليها خصم', licensed: 'متاجر راجعنا رخصتها', pickup: 'تستلم من المتجر بنفسك' };
$('#fbtn').onclick = () => {
  let em = [...st.em], f = [...st.f];
  const opts = Object.entries(F).filter(([k]) => !(st.view === 'stores' && STORE_HIDE.includes(k)));
  const sh = sheet('الفلاتر', `<div class="col" style="gap:18px">
<section><h3 class="mk-h">الإمارة <span class="tiny muted" style="font-weight:400">(تقدر تختار أكثر من وحدة)</span></h3><div class="mk-grid multi">${['', ...EMIRATES].map(e => `<button type="button" class="mk-opt" data-e="${e}"><i></i><span>${e || 'كل الإمارات'}</span></button>`).join('')}</div>
<p class="tiny muted" style="margin:8px 0 0">نعرض المتاجر اللي في الإمارة، واللي توصل لها.</p></section>
<section><h3 class="mk-h">اعرض بس <span class="tiny muted" style="font-weight:400">(اختر اللي تبي)</span></h3><div class="mk-list multi">${opts.map(([k, l]) => `<button type="button" class="mk-row" data-o="${k}"><span class="mk-ic">${ic(FI[k], 18)}</span><span class="grow col" style="gap:1px;text-align:right"><b>${l}</b><span class="tiny muted">${FD[k]}</span></span><i></i></button>`).join('')}</div></section>
<div class="mk-foot"><button class="btn btn-l" id="fclr" type="button">مسح الكل</button><button class="btn btn-p grow" id="fok" type="button">اعرض النتائج</button></div></div>`);
  const paint = () => {
    $$('[data-e]', sh.body).forEach(b => b.classList.toggle('on', b.dataset.e ? em.includes(b.dataset.e) : !em.length));
    $$('[data-o]', sh.body).forEach(b => b.classList.toggle('on', f.includes(b.dataset.o)));
    const n = em.length + f.length; $('#fok', sh.body).textContent = n ? `اعرض النتائج (${countAr(n, 'فلتر')})` : 'اعرض النتائج';
  };
  $$('[data-e]', sh.body).forEach(b => b.onclick = () => { const e = b.dataset.e; em = !e ? [] : em.includes(e) ? em.filter(x => x !== e) : [...em, e]; paint(); });
  $$('[data-o]', sh.body).forEach(b => b.onclick = () => { f = toggleF(f, b.dataset.o); paint(); });
  $('#fclr', sh.body).onclick = () => { em = []; f = []; paint(); };
  $('#fok', sh.body).onclick = () => { st.em = em; st.f = f; sh.close(); reset(); };
  paint();
};
$('#sbtn').onclick = () => {
  const sh = sheet('الترتيب', `<div class="mk-list">${sorts().map(([k, l]) => `<button type="button" class="mk-row${k === st.sort ? ' on' : ''}" data-s="${k}"><span class="grow" style="text-align:right"><b>${l}</b></span><i></i></button>`).join('')}</div>`);
  $$('[data-s]', sh.body).forEach(b => b.onclick = () => { st.sort = b.dataset.s; sh.close(); reset(); });
};
$$('[data-f]').forEach(b => b.onclick = () => { st.f = toggleF(st.f, b.dataset.f); reset(); });
$('#more').onclick = () => load();
new IntersectionObserver(es => es.forEach(e => e.isIntersecting && !st.done && ITEMS.length && load()), { rootMargin: '400px' }).observe($('#more').parentElement);

(async () => {
  syncUi(); load(true); // المنتجات والأقسام مع بعض، مو وحدة ورا الثانية
  CATS = await loadCats();
  $('#cats').innerHTML = `<a class="cat" href="#" data-cat=""><i>${ic('grid', 24)}</i>الكل</a>` + CATS.map(c => `<a class="cat" href="#" data-cat="${c.slug}"><i>${ic(CAT_ICONS[c.slug] || 'grid', 24)}</i>${esc(c.name)}</a>`).join('');
  $$('#cats .cat').forEach(a => a.onclick = e => { e.preventDefault(); st.cat = a.dataset.cat; reset(); });
  syncUi(); if (st.done && !ITEMS.length && !st.f.includes('fav')) empty();
  const on = $('#cats .cat.on'); on && on.scrollIntoView({ block: 'nearest', inline: 'center' });
})();
