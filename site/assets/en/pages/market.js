import { tr } from '../lang.js?v=63';
import { $, $$, esc, ic, chrome, loadCats, skel, skelCards, prio, pageData, prodCard, storeCard, bindAdds, CAT_ICONS, EMIRATES, qs, toast, sheet, setTitle, fav, myRole, CONFIGURED, countAr } from '../core.js?v=63';
import { SEO, SEO_EN } from '../../js/seo.js?v=63';

const TITLES = (document.documentElement.lang === 'en' ? SEO_EN : SEO).market;
const EN_URL = qs('lang') === 'en';   // رابط النسخة الإنجليزية يبقى مثل ما هو، عشان Google
const F = { fav: "Favourites", today: "Ready today", preorder: "Pre-order", offers: "Offers", licensed: "Licensed only", pickup: "Pickup" };
const st = {
  view: qs('v') === 'stores' ? 'stores' : 'products', q: qs('q') || '', cat: qs('cat') || '',
  em: (qs('em') || '').split(',').map(e => tr(e)).filter(e => EMIRATES.includes(e)),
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
  <h1 class="h2" id="title">Market</h1>
  <div class="tabs" role="tablist" aria-label="Show" style="min-width:220px"><button role="tab" data-v="products">Products</button><button role="tab" data-v="stores">Stores</button></div>
</div>
<nav class="catrow" id="cats" aria-label="Categories" style="margin-bottom:12px">${skel(6, 80)}</nav>
<div class="md-up row wrapx" style="gap:8px;margin-bottom:10px">
  <label class="sr" for="em">Emirate</label><select class="select" id="em" style="width:auto;min-height:40px;font-size:13.5px;padding-block:4px"><option value="">All emirates</option>${EMIRATES.map(e => `<option>${e}</option>`).join('')}</select>
  <label class="sr" for="so">Sort</label><select class="select" id="so" style="width:auto;min-height:40px;font-size:13.5px;padding-block:4px"></select>
  <div class="scroll-x grow" id="fl" style="min-width:0">${Object.entries(F).map(([k, l]) => `<button class="chip" data-f="${k}">${k === 'fav' ? ic('heart', 14) + ' ' : ''}${l}</button>`).join('')}</div>
</div>
<div class="sm-only mk-bar">
  <button class="mk-btn" id="fbtn" type="button">${ic('filter', 18)}<span>Filters</span><b class="mk-n" id="fn"></b></button>
  <button class="mk-btn" id="sbtn" type="button">${ic('chart', 18)}<span id="sl">Best match</span></button>
</div>
<div class="sm-only mk-sub"><div class="mk-pills" id="pills"></div><span class="tiny muted" id="count2"></span></div>

${st.q ? `<div class="row small" style="gap:8px;margin-bottom:8px" id="qh"><span id="qt">Search results for: <b>${esc(st.q)}</b></span> <a href="/market" class="small">Clear</a></div>` : ''}
<p class="small muted" id="count" style="margin:0 0 10px" aria-live="polite"></p>
<div class="g sm-2 md-3 lg-5" id="grid">${skelCards(8)}</div>
<div style="text-align:center;padding:18px 0"><button class="btn btn-l" id="more" hidden>Show more</button></div>
</div>`;

const sorts = () => st.view === 'stores' ? [['top', "Best match"], ['new', "Newest"]] : [['top', "Best match"], ['new', "Newest"], ['price_asc', "Price: low to high"], ['price_desc', "Price: high to low"]];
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
  const t = st.f.length === 1 && st.f[0] === 'offers' ? "Offers" : cn || "Market";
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
      $('#grid').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>You have no ${st.view === 'stores' ? "stores" : "products"} in your favourites</b> Press the heart ${ic('heart', 14)} on any ${st.view === 'stores' ? "Store" : "product"} to save it here.</div>`;
      $('#count').textContent = $('#count2').textContent = ''; return;
    }
  }
  const fl = st.f.filter(k => k !== 'fav' && !(st.view === 'stores' && STORE_HIDE.includes(k)));
  const args = { p_q: st.q || null, p_cat: st.cat || null, p_emirate: st.em.join(',') || null, p_filter: fl.join(',') || null, p_sort: st.sort, p_limit: PER, p_offset: st.page * PER, p_ids: ids };
  const stores = st.view === 'stores', key = st.view + JSON.stringify(args);

  let last = null;
  if (first && !ids) try { const c = JSON.parse(localStorage.getItem('sq_mk_en') || 'null'); if (c && c.k === key && Date.now() - c.at < 864e5) last = c.d; } catch { }
  if (last) show(last, true);
  let list;
  try { [list] = await Promise.all([pageData(stores ? 'browse_stores' : 'browse_products', args), stores && loadCats()]); }
  catch { if (run === RUN) { st.loading = false; toast("We couldn’t load the market. Try again", true); if (!last) $('#more').hidden = false; } return; }
  if (run !== RUN) return;
  st.loading = false; list = list || [];
  if (first && !ids && list.length) try { localStorage.setItem('sq_mk_en', JSON.stringify({ k: key, at: Date.now(), d: list })); } catch { }
  if (!last || JSON.stringify(last) !== JSON.stringify(list)) { if (last) ITEMS = []; show(list, first); }
  st.page++; st.done = list.length < PER;
  $('#more').hidden = st.done; count();
}
function count() {
  const w = st.view === 'stores' ? "Store" : "product";
  $('#count').textContent = $('#count2').textContent = ITEMS.length ? (st.done ? countAr(ITEMS.length, w) : `More than ${countAr(ITEMS.length, w)}`) : '';
}

function empty() {
  const flt = st.cat || st.em.length || st.f.length, other = st.view === 'stores' ? "Products" : "Stores";
  $('#grid').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>${st.q ? `We couldn’t find “${esc(st.q)}”${flt ? " with these filters" : ''}` : flt ? "No results" : "The market is just starting, and the first stores are coming soon."}</b>${st.q ? "Try a shorter word or another name for the product, or choose a category:" : flt ? "Remove the filters or choose another category:" : ''}
${st.q || flt ? `<div class="row wrapx" style="gap:8px;justify-content:center;margin-top:12px">${flt ? "<button class=\"btn btn-p btn-sm\" id=\"eF\" type=\"button\">Remove filters</button>" : ''}<button class="btn btn-l btn-sm" id="eV" type="button">Search in ${other}</button><a class="btn btn-l btn-sm" href="/market">The whole market</a></div>
<div class="row wrapx" style="gap:6px;justify-content:center;margin-top:12px">${CATS.filter(c => c.slug !== st.cat).slice(0, 8).map(c => `<a class="chip" href="/market?cat=${esc(c.slug)}">${esc(c.name)}</a>`).join('')}</div>` : ''}</div>`;
  if ($('#eF')) $('#eF').onclick = () => { st.cat = ''; st.em = []; st.f = []; reset(); };
  if ($('#eV')) $('#eV').onclick = () => $(`[data-v="${st.view === 'stores' ? 'products' : 'stores'}"]`).click();
}
function show(list, first) {
  ITEMS = ITEMS.concat(list);
  if (first && st.q) $('#qt').innerHTML = list[0]?.near ? `We couldn’t find “<b>${esc(st.q)}</b>” exactly. These are the closest results:` : `Search results for: <b>${esc(st.q)}</b>`;
  const html = list.map((x, i) => st.view === 'stores' ? storeCard(x) : prodCard(x, { eager: first ? prio(i) : 0 })).join('');
  if (first) $('#grid').innerHTML = '';
  $('#grid').insertAdjacentHTML('beforeend', html);
  if (first && !list.length) empty();
  if (st.view === 'products') bindAdds($('#grid'), ITEMS);
}

$$('[data-v]').forEach(b => b.onclick = () => { if (st.view === b.dataset.v) return; st.view = b.dataset.v; st.sort = sorts()[0][0]; if (st.view === 'stores') st.f = st.f.filter(k => !STORE_HIDE.includes(k)); reset(); });
$('#em').onchange = e => { st.em = e.target.value ? [e.target.value] : []; reset(); };
$('#so').onchange = e => { st.sort = e.target.value; reset(); };

const FI = { fav: 'heart', today: 'bolt', preorder: 'clock', offers: 'gift', licensed: 'shield', pickup: 'store' };
const FD = { fav: "The ones you saved with the heart", today: "You can order them now", preorder: "Need to be booked a day or more ahead", offers: "On discount", licensed: "Stores whose licence we checked", pickup: "You collect from the store yourself" };
$('#fbtn').onclick = () => {
  let em = [...st.em], f = [...st.f];
  const opts = Object.entries(F).filter(([k]) => !(st.view === 'stores' && STORE_HIDE.includes(k)));
  const sh = sheet("Filters", `<div class="col" style="gap:18px">
<section><h3 class="mk-h">Emirate <span class="tiny muted" style="font-weight:400">(you can choose more than one)</span></h3><div class="mk-grid multi">${['', ...EMIRATES].map(e => `<button type="button" class="mk-opt" data-e="${e}"><i></i><span>${e || "All emirates"}</span></button>`).join('')}</div>
<p class="tiny muted" style="margin:8px 0 0">We show stores in the emirate and stores that deliver to it.</p></section>
<section><h3 class="mk-h">Show only <span class="tiny muted" style="font-weight:400">(choose what you want)</span></h3><div class="mk-list multi">${opts.map(([k, l]) => `<button type="button" class="mk-row" data-o="${k}"><span class="mk-ic">${ic(FI[k], 18)}</span><span class="grow col" style="gap:1px;text-align:left"><b>${l}</b><span class="tiny muted">${FD[k]}</span></span><i></i></button>`).join('')}</div></section>
<div class="mk-foot"><button class="btn btn-l" id="fclr" type="button">Clear all</button><button class="btn btn-p grow" id="fok" type="button">Show results</button></div></div>`);
  const paint = () => {
    $$('[data-e]', sh.body).forEach(b => b.classList.toggle('on', b.dataset.e ? em.includes(b.dataset.e) : !em.length));
    $$('[data-o]', sh.body).forEach(b => b.classList.toggle('on', f.includes(b.dataset.o)));
    const n = em.length + f.length; $('#fok', sh.body).textContent = n ? `Show results (${countAr(n, 'فلتر')})` : "Show results";
  };
  $$('[data-e]', sh.body).forEach(b => b.onclick = () => { const e = b.dataset.e; em = !e ? [] : em.includes(e) ? em.filter(x => x !== e) : [...em, e]; paint(); });
  $$('[data-o]', sh.body).forEach(b => b.onclick = () => { f = toggleF(f, b.dataset.o); paint(); });
  $('#fclr', sh.body).onclick = () => { em = []; f = []; paint(); };
  $('#fok', sh.body).onclick = () => { st.em = em; st.f = f; sh.close(); reset(); };
  paint();
};
$('#sbtn').onclick = () => {
  const sh = sheet("Sort", `<div class="mk-list">${sorts().map(([k, l]) => `<button type="button" class="mk-row${k === st.sort ? ' on' : ''}" data-s="${k}"><span class="grow" style="text-align:left"><b>${l}</b></span><i></i></button>`).join('')}</div>`);
  $$('[data-s]', sh.body).forEach(b => b.onclick = () => { st.sort = b.dataset.s; sh.close(); reset(); });
};
$$('[data-f]').forEach(b => b.onclick = () => { st.f = toggleF(st.f, b.dataset.f); reset(); });
$('#more').onclick = () => load();
new IntersectionObserver(es => es.forEach(e => e.isIntersecting && !st.done && ITEMS.length && load()), { rootMargin: '400px' }).observe($('#more').parentElement);

(async () => {
  syncUi(); load(true); // المنتجات والأقسام مع بعض، مو وحدة ورا الثانية
  CATS = await loadCats();
  $('#cats').innerHTML = `<a class="cat" href="#" data-cat=""><i>${ic('grid', 24)}</i>All</a>` + CATS.map(c => `<a class="cat" href="#" data-cat="${c.slug}"><i>${ic(CAT_ICONS[c.slug] || 'grid', 24)}</i>${esc(c.name)}</a>`).join('');
  $$('#cats .cat').forEach(a => a.onclick = e => { e.preventDefault(); st.cat = a.dataset.cat; reset(); });
  syncUi(); if (st.done && !ITEMS.length && !st.f.includes('fav')) empty();
  const on = $('#cats .cat.on'); on && on.scrollIntoView({ block: 'nearest', inline: 'center' });
})();
