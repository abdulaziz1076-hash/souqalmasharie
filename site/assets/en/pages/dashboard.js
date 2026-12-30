import { arNew, readPend, tr } from '../lang.js?v=61';
import { myRole, sb, $, $$, esc, ic, qs, money, n, ago, dateAr, whenAr, dayAr, toast, sheet, confirmBox, share, copy, busy, errMsg, waLink, waShare, normPhone, localPhone, thumb, initial, loadCats, brand, logout as doLogout, EMIRATES, MODES, ORDER_STATUS, OPEN_STATUSES, FULFILL, LEVELS, ALLERGENS, FOOD_CATS, CASE_KINDS, kindOf, EX, exFor, optGroups, missingInfo, storeUrl, trackUrl, levelBadge, stars, SUPPORT_WHATSAPP, setTitle, CONFIGURED, countAr, viewRouter, pushCard, ding, REGIONS, ABU, regionName, emirateOf, DAYS_AR, FIN_CATS, FIN_METHODS, RET_STATUS, returnText, deliveryGroups, deliveryHtml, regionsText, slotText, PAY, payNames, SOON, partnersOpen, parseNum, localDay, feeText, priceHtml, pricedGroup, refsSheet, CH, openStore, DL, langBtn } from '../core.js?v=61';
import { uploadImage, removeImage, compress } from '../image.js?v=61';
import { pickMap, gmaps } from '../map.js?v=61';
import { supportList, newTicket } from '../support.js?v=61';
import { autoText, autoWord, autoFail, loadAuto } from '../auto.js?v=61';

const app = $('#app');
let U, S, LOC, CATS = [], COUNTS = {};

const NAV = [['home', "Home", 'home'], ['orders', "Orders", 'orders'], ['products', "Products", 'box'], ['finance', "Finance", 'wallet'], ['reviews', "Reviews and issues", 'star'], ['partners', "Partners", 'hand'], ['setup', "Store settings", 'settings'], ['support', "Support", 'help']];
const SETUP = [['store', "Store details and licence", 'store', "Logo, description, contact details and your licence"], ['delivery', "Pickup and delivery", 'truck', "Areas, prices and days"], ['policies', "Payment and policies", 'edit', "Payment methods, cancellation, returns and minimum order"], ['status', "Status and working hours", 'clock', "When you take orders"],
  ['look', "Invoice design", 'image', "Printer size, your colour and your message"], ['staff', "Staff", 'users', "Add a staff member and choose their permissions"], ['share', "Share and QR", 'qr', "Your link and a QR image to print"]];
const NEED = { orders: ['orders'], products: ['products'], finance: ['finance', 'sell'], reviews: ['reviews'], support: ['reviews'], store: ['store'], delivery: ['store'], ops: ['store'], policies: ['store'], status: ['store'], look: ['store'], license: ['owner'], staff: ['owner'] };
let PERMS = null; // null = المالك أو الدعم
const has = p => !PERMS || PERMS.includes(p);
const allow = v => !NEED[v] || NEED[v].some(has);
const navOf = v => SETUP.some(x => x[0] === v) || v === 'license' || v === 'ops' ? 'setup' : v;
const BOTTOM = ['home', 'orders', 'products', 'finance'];

const extra = async () => { const m = await import('./dash-extra.js?v=61'); m.init({ get S() { return S; }, get sup() { return SUPPORT; }, supBlock, has, errSheet, voucherSheet, saveStore, refresh: () => { if (CUR() === 'finance') vFinance(); else if (CUR() === 'home') vHome(); }, reload: loadStore }); return m; };

const partnersMod = async () => { const m = await import('./dash-partners.js?v=61'); m.init({ get S() { return S; }, get SUPPORT() { return SUPPORT; }, has, owner: () => !PERMS && !SUPPORT, CUR: () => CUR(), H, count: ptCounts }); return m; };
let PTC = {};
async function ptCounts() {
  if (SUPPORT) return; const { data: d } = await sb.rpc('store_partners'); PTC = d || {}; COUNTS.partners = PTC.offers || 0; $$('[data-badge=partners]').forEach(e => e.textContent = COUNTS.partners || '');
  const el = $('#ptAl'); if (!el) return; const c = (h, i, t, s) => `<a class="lvlcard" href="${h}" style="margin-bottom:14px">${ic(i, 22)}<span class="grow"><b>${t}</b><span class="small" style="display:block">${s}</span></span>${ic('fwd', 18)}</a>`;
  el.innerHTML = (PTC.offers ? c('#partners', 'wallet', `You received ${countAr(PTC.offers, 'عرض')} from suppliers`, "View it and accept before it expires") : '') + (PTC.accnotes ? c('#finance', 'chart', `Your accountant wrote you ${countAr(PTC.accnotes, 'ملاحظة')}`, "Reply or correct the transaction") : '') + (PTC.programs && has('store') ? c('#partners', 'gift', `${countAr(PTC.programs, 'برنامج')} open to your store`, "Training, discounts and support from the market’s partners") : '');
}
const isPaid = () => true; // الباقات مؤجلة: كل الميزات مجانية
const logout = () => doLogout();

let CUR = () => 'home', SUPPORT = false;
async function boot() {
  if (!CONFIGURED) { app.innerHTML = "<div class=\"wrap sec\"><div class=\"note n-warn\">The site isn’t connected to a database yet.</div></div>"; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (!session) { location.replace('/login?next=' + encodeURIComponent(location.pathname)); return; }
  U = session.user;
  try { await loadStore(); } catch (e) { return bootFail(e); }
  if (!S) {

    let pending = null; try { pending = JSON.parse(readPend(localStorage.getItem('sq_pending_store') || 'null')); } catch { }

    if (pending && (pending.email || '').toLowerCase() !== (U.email || '').toLowerCase()) pending = null;
    pending = pending || U.user_metadata?.pending_store || null;
    if (pending?.claim) { location.replace('/signup?auto=1&claim=' + encodeURIComponent(pending.claim)); return; }
    if (pending?.name) {
      const { error } = await openStore(pending);
      if (!error || /has_store/.test(error.message)) { localStorage.removeItem('sq_pending_store'); sessionStorage.removeItem('sq_role'); sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {}); await loadStore(); history.replaceState(null, '', '/dashboard?welcome=1'); }
      else toast(errMsg(error), true);
    }
  }
  if (S && !SUPPORT && !PERMS && U.user_metadata?.pending_store) sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {});
  if (!S) { location.replace('/account'); return; }
  CATS = await loadCats();
  frame();
  CUR = viewRouter('dashboard', VIEWS, route);
  route();
  refreshBadges(); setInterval(() => { if (!document.hidden) refreshBadges(); }, 20000); document.addEventListener('visibilitychange', () => { if (!document.hidden) refreshBadges(); });
}
function bootFail(e) {
  app.innerHTML = `<div class="wrap sec"><div class="card empty"><b>We couldn’t open your dashboard</b>${esc(errMsg(e))}<div style="margin-top:14px"><button class="btn btn-p" id="again">Try again</button></div></div></div>`;
  $('#again').onclick = () => location.reload();
}
async function loadStore() {
  const sid = qs('store');
  const { data, error } = sid ? await sb.from('stores').select('*').eq('id', sid).maybeSingle() : await sb.from('stores').select('*').eq('owner_id', U.id).neq('status', 'deleted').maybeSingle();
  if (error) throw error;
  S = data; PERMS = null;
  if (!sid && !S) { // موظف في متجر: يشوف اللي اختاره له المالك بس
    const r = await myRole(true);
    if (r?.staff && r.store) { PERMS = r.staff; const { data: d } = await sb.from('stores').select('*').eq('id', r.store.id).maybeSingle(); S = d; }
  }
  SUPPORT = !!(sid && S && S.owner_id !== U.id);
  document.body.classList.toggle('sup', SUPPORT); // وضع الدعم: المالية قراءة بس، الفواتير والسندات يسويها التاجر
  if (S) { const { data: l } = await sb.from('store_locations').select('*').eq('store_id', S.id).maybeSingle(); LOC = l; }
}
async function refreshBadges() {
  const [{ count: o }, { count: t }, { count: c }] = await Promise.all([
    sb.from('orders').select('id', { count: 'exact', head: true }).eq('store_id', S.id).eq('status', 'new'),
    sb.from('tickets').select('id', { count: 'exact', head: true }).eq('store_id', S.id).eq('status', 'answered'),
    sb.from('order_cases').select('id', { count: 'exact', head: true }).eq('store_id', S.id).in('status', ['open', 'escalated'])
  ]);
  const prev = COUNTS.orders;
  COUNTS = { orders: o || 0, support: t || 0, reviews: c || 0, partners: PTC.offers || 0 };
  $$('[data-badge]').forEach(e => e.textContent = COUNTS[e.dataset.badge] || '');
  if (prev != null && COUNTS.orders > prev) { ding(); toast("You have a new order"); if (CUR() === 'orders') vOrders(); }
  document.title = (COUNTS.orders ? `(${COUNTS.orders}) ` : '') + "Dashboard: " + S.name + " · Souq Almasharie";
}

function frame() {
  setTitle("Dashboard: " + S.name);
  if (SUPPORT) {
    const ok = S.support_until && new Date(S.support_until) > new Date();
    document.body.insertAdjacentHTML('afterbegin', `<div style="position:sticky;top:0;z-index:60;background:${ok ? '#0F3D2E' : '#8A1F1F'};color:#fff;padding:8px 14px;font-size:13px;text-align:center">${ok ? `Support mode: you’re editing the store “${esc(S.name)}” with its owner’s permission until ${new Date(S.support_until).toLocaleString(DL, { hour: 'numeric', minute: '2-digit', day: 'numeric', month: 'short' })}. Every change is recorded in your name.` : `You don’t have permission to edit the store “${esc(S.name)}”. You can only view it. Ask the owner to allow support from their dashboard.`} <a href="/admin/stores" style="color:#fff;text-decoration:underline">Back to admin</a></div>`);
  }
  document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">
${brand("Store dashboard")}
<span class="grow row" style="gap:8px;min-width:0;justify-content:flex-end"><b class="clamp1 md-up" id="hName" style="font-size:15px"></b><a class="hst" id="hSt" href="#status"><span id="hLogo"></span><i></i></a></span>
<a class="acct" href="${storeUrl(S.slug)}" target="_blank" rel="noopener" id="viewStore" aria-label="See your store the way customers see it">${ic('eye', 16)}<span class="md-up" style="display:inline">My store</span></a>
</div></div></header>`);
  hdr();
  const badge = k => ['orders', 'support', 'reviews', 'partners'].includes(k) ? `<span class="dot" data-badge="${k}"></span>` : '';
  app.innerHTML = `<div class="wrap dash">
<nav class="dnav" aria-label="Dashboard sections">${NAV.filter(x => allow(x[0])).map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 19)}<span>${l}</span>${badge(k)}</a>`).join('')}
<div class="hr" style="margin:8px 0"></div>${langBtn('')}<a href="/account">${ic('user', 19)}<span>My customer account</span></a><button id="lo1">${ic('logout', 19)}<span>Log out</span></button></nav>
<div><nav class="scroll-x dash-tabs" style="display:none;margin-bottom:14px" aria-label="Dashboard sections">${NAV.filter(x => allow(x[0])).map(([k, l]) => `<a class="chip" href="#${k}" data-nav="${k}">${l}${badge(k).replace('class="dot"', 'class="cnt" style="position:static"')}</a>`).join('')}</nav>
<section id="view" aria-live="polite"></section></div></div>
<nav class="botnav" aria-label="Navigation">${[['home', "Home", 'home'], ['orders', "Orders", 'orders'], ['products', "Products", 'box'], ['finance', "Finance", 'wallet']].filter(x => allow(x[0])).map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 22)}${k === 'orders' ? '<span class="cnt" data-badge="orders"></span>' : ''}${l}</a>`).join('')}<button id="moreBtn" data-nav="more">${ic('more', 22)}<span class="cnt" data-badge="reviews"></span> More</button></nav>`;
  document.body.classList.add('has-bn');
  $('#lo1').onclick = logout;
  $('#moreBtn').onclick = () => {
    const s = sheet("More", `${[NAV.filter(x => !BOTTOM.includes(x[0]) && allow(x[0]))].map(L => `<div class="menu-list">${L.map(([k, l, i]) => `<a href="#${k}">${ic(i)}<span class="grow">${l}</span>${COUNTS[k] ? `<span class="badge b-warn">${COUNTS[k]}</span>` : ''}</a>`).join('')}</div>`).join('')}<div class="menu-list" style="margin-top:12px">
      <a href="${storeUrl(S.slug)}" target="_blank" rel="noopener">${ic('eye')}<span class="grow">View my store</span></a>
      <a href="${waLink(SUPPORT_WHATSAPP, "Hello, I’m from the store " + S.name + " on Souq Almasharie")}" target="_blank" rel="noopener">${ic('wa')}<span class="grow">Message the Souq team on WhatsApp</span></a>
      ${langBtn('')}<a href="/account">${ic('user')}<span class="grow">My customer account</span></a>
      <button id="lo2">${ic('logout')}<span class="grow">Log out</span></button></div>`);
    $$('a[href^="#"]', s.body).forEach(a => a.addEventListener('click', () => s.close()));
    $('#lo2', s.body).onclick = logout;
  };
}
function hdr() {
  $('#hName').textContent = S.name;
  $('#hLogo').innerHTML = S.logo_url ? `<img src="${esc(S.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : initial(S.name);
  $('#viewStore').href = storeUrl(S.slug);

  const off = S.status !== 'active' || S.mode === 'closed', l = S.status !== 'active' ? "Your store is hidden from customers" : off ? "Paused" : MODES[S.mode][0], a = $('#hSt');
  a.dataset.m = off ? 'closed' : S.mode; a.title = l; a.setAttribute('aria-label', `Store status: ${l}. Press to change it`);
  if (!allow('status')) a.removeAttribute('href');
}

let DIRTY = false, LAST = '';
document.addEventListener('input', e => { if (e.target.closest?.('#view #sf,#view #of,#view #lf')) DIRTY = true; });
document.addEventListener('click', e => { if (e.target.closest?.('#view #zones button,#view #zones label')) DIRTY = true; });
addEventListener('beforeunload', e => { if (DIRTY) { e.preventDefault(); e.returnValue = ''; } });
const urlOf = v => `/dashboard${v === 'home' ? '' : '/' + v}${qs('store') ? '?store=' + encodeURIComponent(qs('store')) : ''}`;
function route() {
  if (DIRTY && LAST) {
    const to = CUR(); if (to === LAST) return;
    history.replaceState(null, '', urlOf(LAST));
    confirmBox("You have unsaved changes on this page. Leave and lose them?", "Leave without saving", true).then(ok => { if (ok) { DIRTY = false; window.VIEW_NAV(to); } });
    return;
  }
  DIRTY = false; LAST = CUR();
  $$('.ovl').forEach(o => o.remove()); document.body.style.overflow = '';
  const v = CUR(), nv = navOf(v);
  $$('[data-nav]').forEach(a => { const on = a.dataset.nav === nv || (a.dataset.nav === 'more' && !BOTTOM.includes(nv)); a.classList.toggle('on', on); on ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'); });
  $('#view').innerHTML = '<div class="sk" style="height:180px"></div>';
  scrollTo(0, 0);
  if (!allow(v)) { $('#view').innerHTML = `<div class="card empty"><b>You don’t have access to this page</b> The store owner grants permissions. Contact them if you need access.</div>`; return; }
  VIEWS[v]().then(() => { if (v === 'home' && !SUPPORT) pushCard($('#pushBox')); }).catch(e => { console.error(e); $('#view').innerHTML = `<div class="card empty"><b>Something went wrong</b>${esc(errMsg(e))}</div>`; });
}
const H = (t, sub = '', act = '') => `<div class="row between wrapx" style="margin-bottom:14px;gap:10px"><div><h1 class="h2">${t}</h1>${sub ? `<p class="small muted" style="margin:2px 0 0">${sub}</p>` : ''}</div>${act}</div>`;
const LEVEL_NEXT = { new: ["Trusted", "10 completed orders, with 9 out of 10 orders confirmed within two hours"], trusted: ["Star", "50 completed orders, a rating of 4.8 or higher, and under 5% declined"], star: null };

async function dayBox() {
  const b = $('#dayBox'); if (!b) return; const { data: d } = await sb.rpc('my_day', { p_store: S.id }); if (!d) return;
  b.hidden = false; const full = d.n >= d.cap; if (full) b.className = 'note n-warn small row';
  b.innerHTML = `${ic('clock', 16)}<span class="grow">${full ? `<b>Today’s limit is reached (${d.cap})</b>. You won’t get new orders today, and it resets by itself tomorrow.` : `Today’s orders: <b>${d.n} from ${d.cap}</b>`}</span>${ic('fwd', 16)}`;
}
async function vHome() {
  const days = isPaid() ? Number(sessionStorage.getItem('sq_days') || 7) : 7;
  const [{ data: st }, { count: pc }, { count: pr }] = await Promise.all([
    sb.rpc('store_stats', { p_store: S.id, p_days: days }),
    sb.from('products').select('id', { count: 'exact', head: true }).eq('store_id', S.id),
    sb.from('products').select('id', { count: 'exact', head: true }).eq('store_id', S.id).eq('is_available', true).not('price', 'is', null).neq('images', '{}')
  ]);
  if (CUR() !== 'home') return;
  const w = qs('welcome');
  const delivSet = S.delivers || S.pickup;
  const checks = [
    [!!S.logo_url, "Add your store’s logo", '#store'], [(pc || 0) >= 3, "Add at least 3 products", '#products'],
    [(pr || 0) >= 1, "At least one product with a photo and a price", '#products'],
    [delivSet && (!S.delivers || !!S.delivery_plan), "Set pickup, delivery and their times", '#delivery'], [(S.pay_methods || []).length > 0, "Set your payment methods", '#policies'], [!!S.policy_cancel, "Write your cancellation policy", '#policies'],
    [!!LOC, "Set your pickup location", '#delivery'], [['approved', 'pending'].includes(S.license_status), "Upload your licence", '#license']
  ];
  const done = checks.filter(c => c[0]).length;
  const front = [!S.logo_url && "Logo", !pr && "a product with a photo and a price", !delivSet && "pickup or delivery"].filter(Boolean);
  const trialLeft = S.approved_at ? 0 : Math.ceil((new Date(S.trial_ends_at) - Date.now()) / 864e5);
  const licLeft = S.license_expires ? Math.ceil((new Date(S.license_expires) - Date.now()) / 864e5) : null;
  const pct = (a, b) => b ? Math.round((a - b) / b * 100) : null;
  const tr = pct(st.views, st.views_prev);
  const max = Math.max(1, ...st.series.map(x => x.views));
  const nx = LEVEL_NEXT[S.level];
  $('#view').innerHTML = `
<div id="pushBox" hidden style="margin-bottom:14px"></div>
${S.day_cap ? '<a class="note n-info small row" id="dayBox" href="#status" hidden style="margin-bottom:14px;gap:10px;text-decoration:none;width:100%"></a>' : ''}
${!CH.some(c => S[c]) ? `<a class="note n-bad row" href="#store" style="margin-bottom:14px;gap:10px;text-decoration:none">${ic('wa', 20)}<span class="grow"><b>Your store isn’t taking orders: there’s no contact channel</b><br>Add WhatsApp, Instagram or any other account, and orders open again right away.</span>${ic('fwd', 16)}</a>` : ''}
${front.length && S.status === 'active' ? `<div class="note n-warn" style="margin-bottom:14px"><b>Your store doesn’t appear on the home page yet.</b> Missing: ${front.join(", ")}. Your link and the market work as usual, and your store appears by itself once you complete this.</div>` : ''}
${w ? `<div class="note n-ok" style="margin-bottom:14px">${w === 'claim' ? `Congratulations! You took over the store <b>${esc(qs('n') || S.name)}</b>. Check its details and products, and complete your delivery settings.` : "Congratulations! Your store is ready. Complete the steps below so it looks its best to customers."}</div>` : ''}
${S.status === 'expired' ? `<div class="note n-bad" style="margin-bottom:14px">Your store is hidden from the market because the trial ended without an approved licence. <a href="#license"><b>Upload your licence</b></a> It appears again after approval.</div>`
      : S.status === 'suspended' ? `<div class="note n-bad" style="margin-bottom:14px">Your store was suspended by the Souq team${S.status_reason ? ': ' + esc(S.status_reason) : ''}. <a href="#support"><b>Contact support</b></a></div>`
      : S.status === 'disabled' ? `<div class="note n-warn" style="margin-bottom:14px">Your store is hidden at your request. You can bring it back from <a href="#status">Status and working hours</a>.</div>`
      : !S.approved_at ? `<div class="note ${trialLeft <= 2 ? 'n-warn' : 'n-gold'}" style="margin-bottom:14px">${ic('clock', 16)} Your store is in its trial period. Time left: <b>${countAr(Math.max(0, trialLeft), 'يوم')}</b>. ${S.license_status === 'pending' ? "Your licence is under review, and your store stays visible until we reply." : "<a href=\"#license\"><b>Upload your licence</b></a> to keep your store visible."}</div>` : ''}
${licLeft != null && licLeft <= 30 ? `<div class="note ${licLeft < 0 ? 'n-bad' : 'n-warn'}" style="margin-bottom:14px">${ic('shield', 16)} ${licLeft < 0 ? "Your licence expired and the “Licensed” badge was removed." : `Your licence expires in ${countAr(licLeft, 'يوم')}.`} <a href="#license"><b>Upload the new licence</b></a></div>` : ''}
${st.orders_new && has('orders') ? `<a class="lvlcard" href="#orders" style="margin-bottom:14px;background:var(--g);border-color:var(--g);color:#fff">${ic('orders', 22)}<span class="grow"><b>${countAr(st.orders_new, 'طلب')} waiting for your confirmation</b><span class="small" style="display:block;color:#CFE0D6">An order is cancelled if you don’t reply within 24 hours</span></span>${ic('fwd', 18)}</a>` : ''}
${st.cases_open && has('reviews') ? `<a class="lvlcard" href="#reviews" style="margin-bottom:14px;background:var(--badb);border-color:#F0C4C4;color:var(--bad)">${ic('flag', 22)}<span class="grow"><b>You have ${countAr(st.cases_open, 'مشكلة')} on orders waiting for your reply</b><span class="small" style="display:block">You have 48 hours to reply before the customer can pass it to the Souq team</span></span>${ic('fwd', 18)}</a>` : ''}
<a class="lvlcard" href="#reviews" style="margin-bottom:14px" ${has('reviews') ? '' : 'hidden'}>${ic('trophy', 22)}<span class="grow"><b>Your level: ${LEVELS[S.level][0]} · ${countAr(S.points, 'نقطة')}</b><span class="small" style="display:block">${nx ? `To reach “${nx[0]}”: ${nx[1]}` : "Top level. Your store appears first in the market."}</span></span>${ic('fwd', 18)}</a>
<div class="g sm-2 md-4" style="gap:10px;margin-bottom:18px">
  ${has('sell') || has('finance') ? `<button class="btn btn-p" id="niH">${ic(SUPPORT ? 'lock' : 'plus', 18)} Invoice without order</button>` : ''}
  ${has('products') ? `<a class="btn btn-l" href="#products" data-new>${ic('plus', 18)} New product</a>` : ''}
  <button class="btn btn-l" id="shareS">${ic('share', 18)} Share your store</button>
  ${has('orders') || has('store') ? `<button class="btn btn-l" id="modeBtn">${ic('clock', 18)} ${S.mode === 'closed' ? "Open orders" : "Pause orders"}</button>` : ''}
</div>
<div id="ptAl"></div>
${H("At a glance", '', isPaid() ? `<div class="seg" style="min-width:210px">${[7, 30, 90].map(d => `<button data-days="${d}" class="${d === days ? 'on' : ''}">${countAr(d, 'يوم')}</button>`).join('')}</div>` : '')}
<div class="g sm-2 lg-4" style="gap:12px;margin-bottom:14px">
  <a class="card kpi" href="#orders" style="text-decoration:none"><span>Orders in progress</span><b class="num">${n(st.orders_open)}</b><span class="tiny muted">${countAr(st.orders, 'طلب')} in the last ${days} days</span></a>
  <div class="card kpi"><span>Delivered</span><b class="num">${n(st.delivered)}</b><span class="tiny muted">${st.revenue ? money(st.revenue) + " Sales, without delivery" : "latest " + days + " days"}</span></div>
  <div class="card kpi"><span>Visits</span><b class="num">${n(st.views)}</b>${tr != null ? `<span class="trend ${tr >= 0 ? 'up' : 'dn'}">${tr >= 0 ? '▲' : '▼'} ${Math.abs(tr)}% vs the previous period</span>` : `<span class="tiny muted">${countAr(st.visitors, 'زائر')} (unique)</span>`}</div>
  <div class="card kpi"><span>Rating</span><b class="num">${S.rating_count ? (S.rating_sum / S.rating_count).toFixed(1) : '—'}</b><span class="tiny muted">${S.rating_count ? n(S.rating_count) + " review(s)" : "From completed orders"}</span></div>
</div>
<div class="g lg-2" style="gap:14px">
  <div class="card pad"><div class="row between"><b class="h3">Daily visits</b><span class="tiny muted">Last ${countAr(Math.min(days, 14), 'يوم')}</span></div>
    <div class="bars" role="img" aria-label="Daily visits chart">${st.series.slice(-14).map(x => `<div title="${x.day}: ${x.views}"><span class="num" style="font-size:11px">${x.views || ''}</span><i style="height:${Math.round(x.views / max * 100)}%"></i><span>${new Date(x.day).getDate()}</span></div>`).join('')}</div></div>
  <div class="card pad col" style="gap:10px" ${PERMS ? 'hidden' : ''}><div class="row between"><b class="h3">Store readiness</b><span class="small" style="font-weight:800;color:var(--g)">${done}/${checks.length}</span></div>
    <div class="bar"><span style="width:${done / checks.length * 100}%"></span></div>
    <div class="col" style="gap:2px">${checks.map(([ok, t, h]) => `<a href="${h}" class="row" style="gap:10px;padding:8px 0;text-decoration:none;color:${ok ? 'var(--mute)' : 'var(--ink)'};font-size:14px"><span style="width:22px;height:22px;border-radius:50%;flex:none;display:flex;align-items:center;justify-content:center;${ok ? 'background:var(--okb);color:var(--ok)' : 'border:2px solid var(--line2)'}">${ok ? ic('check', 14) : ''}</span><span class="grow" style="${ok ? 'text-decoration:line-through' : 'font-weight:700'}">${t}</span>${ok ? '' : ic('fwd', 16)}</a>`).join('')}</div></div>
</div>
${st.top_products.length ? `<div class="card pad" style="margin-top:14px"><b class="h3">Most viewed products</b>${isPaid() ? `<div class="col" style="gap:8px;margin-top:10px">${st.top_products.map(p => `<div class="row" style="gap:10px"><span class="grow clamp1">${esc(p.name)}</span><span class="num small muted">${n(p.views)}</span></div>`).join('')}</div>` : `<div class="note n-gold small" style="margin-top:10px">${ic('lock', 14)} are available in the Pro plan. <a href="#plan">See plans</a></div>`}</div>` : ''}`;
  $$('[data-days]').forEach(b => b.onclick = () => { sessionStorage.setItem('sq_days', b.dataset.days); vHome(); });
  ptCounts();
  $('#shareS').onclick = () => share(S.name, storeUrl(S.slug), S.tagline || '');
  const nh = $('#niH'); if (nh) nh.onclick = async () => (await extra()).newInvoice();
  const nw = $('[data-new]'); if (nw) nw.onclick = () => sessionStorage.setItem('sq_newp', '1');
  dayBox();
  const mb = $('#modeBtn'); if (mb) mb.onclick = async () => {
    const mode = S.mode === 'closed' ? 'open' : 'closed';
    const { data, error } = await sb.from('stores').update({ mode }).eq('id', S.id).select().single();
    if (error) return toast(errMsg(error), true);
    S = data; hdr(); toast(mode === 'open' ? "Your store is taking orders" : "Orders are paused"); vHome();
  };
  if (w) history.replaceState(null, '', location.pathname);
}

let ordTab = 'new', ordDay = '', COURIERS = null, SHIPCO = null, SHIPS = {}, SX = null;
const ORD_TABS = [['new', "New", ['new']], ['active', "In progress", ['confirmed', 'preparing', 'ready', 'out']], ['done', "Closed", ['delivered', 'cancelled', 'declined', 'no_show', 'expired']]];
async function vOrders() {
  const tabDef = ORD_TABS.find(t => t[0] === ordTab);
  const [{ data, error }, cnt] = await Promise.all([
    sb.from('orders').select('*').eq('store_id', S.id).in('status', tabDef[2]).order(ordTab === 'done' ? 'updated_at' : 'created_at', { ascending: ordTab !== 'done' }).limit(80),
    Promise.all(ORD_TABS.slice(0, 2).map(t => sb.from('orders').select('id', { count: 'exact', head: true }).eq('store_id', S.id).in('status', t[2]).then(r => r.count || 0)))
  ]);
  if (error) throw error;
  window.__orders = data;

  if (!SHIPCO) { const { data: c } = await sb.from('partners').select('id,name,whatsapp,takes').in('kind', ['delivery', 'courier']); SHIPCO = c || []; if (SHIPCO.length) SX = await extra(); }
  SHIPS = {}; if (SHIPCO.length && data.length) { const { data: hs } = await sb.from('shipments').select('*').in('order_id', data.map(o => o.id)).order('sent_at'); (hs || []).forEach(h => SHIPS[h.order_id] = h); }

  const days = {}; if (ordTab !== 'done') data.forEach(o => { if (o.delivery_date) days[o.delivery_date] = (days[o.delivery_date] || 0) + 1; });
  if (!days[ordDay]) ordDay = '';
  const list = ordDay ? data.filter(o => o.delivery_date === ordDay).sort((a, b) => REGIONS.indexOf(a.customer_emirate) - REGIONS.indexOf(b.customer_emirate)) : data;
  const byR = {}; if (ordDay) list.forEach(o => { byR[o.customer_emirate] = (byR[o.customer_emirate] || 0) + 1; });
  $('#view').innerHTML = `${H("Orders", "Confirm the order and set its time. The customer sees every step on their order link", '<button class="btn btn-l btn-sm" id="xls">' + ic('download', 16) + " Export to Excel</button><button class=\"btn btn-l btn-sm\" id=\"blk\">" + ic('ban', 16) + " Blocked numbers</button>")}
<div class="tabs" role="tablist" style="max-width:420px;margin-bottom:14px">${ORD_TABS.map(([k, l], i) => `<button role="tab" data-t="${k}" aria-selected="${k === ordTab}">${l}${cnt[i] ? ` (${cnt[i]})` : ''}</button>`).join('')}</div>
${Object.keys(days).length ? `<div class="scroll-x" style="margin-bottom:12px"><button class="chip ${ordDay ? '' : 'on'}" data-dd="">All dates</button>${Object.keys(days).sort().map(d => `<button class="chip ${d === ordDay ? 'on' : ''}" data-dd="${d}">${ic('truck', 14)} ${dayAr(d)} (${days[d]})</button>`).join('')}</div>` : ''}
${ordDay ? `<div class="note n-info small" style="margin-bottom:12px">${Object.entries(byR).map(([k, c]) => `<b>${esc(regionName(k))}</b>: ${countAr(c, 'طلب')}`).join(' · ')}</div>` : ''}
<div class="col" style="gap:12px">${list.length ? list.map(orderCard).join('') : `<div class="card empty"><b>${ordTab === 'new' ? "No new orders" : ordTab === 'active' ? "No orders in progress" : "No finished orders yet"}</b>${ordTab === 'new' ? "As soon as an order arrives, it appears here and the icon shows a badge." : ''}<div style="margin-top:12px"><a class="btn btn-l" href="#share">Share your store</a></div></div>`}</div>`;
  $$('[data-t]').forEach(b => b.onclick = () => { ordTab = b.dataset.t; vOrders(); });
  if (ordTab === 'new' && data.some(o => !o.seen_at)) sb.rpc('orders_seen', { p_store: S.id }).then(() => {});
  $$('[data-dd]').forEach(b => b.onclick = () => { ordDay = b.dataset.dd; vOrders(); });
  $('#blk').onclick = blocksSheet;
  $('#xls').onclick = exportOrders;
  $$('[data-act]').forEach(b => b.onclick = () => orderAction(window.__orders.find(o => o.id === b.dataset.o), b.dataset.act, b));
  $$('[data-shx]').forEach(b => b.onclick = async () => { if (!await confirmBox("Cancel the delivery request? The order itself stays, and you can choose another company.", "Cancel it", true)) return; const { error } = await sb.rpc('ship_cancel', { p_id: b.dataset.shx }); toast(error ? errMsg(error) : "Delivery request cancelled", !!error); vOrders(); });
}
function custLine(o) {
  return `<div class="row wrapx" style="gap:6px;align-items:center"><b>${esc(o.customer_name || "Customer")}</b>${o.customer_level !== 'new' ? levelBadge(o.customer_level) : "<span class=\"badge b-new\">New customer</span>"}${o.customer_noshows ? `<span class="badge b-bad">${countAr(o.customer_noshows, 'طلب')} not collected</span>` : ''}<a class="small" href="${waLink(o.customer_whatsapp)}" target="_blank" rel="noopener" dir="ltr">${esc(localPhone(o.customer_whatsapp))}</a></div>`;
}
function orderCard(o) {
  const [lbl, cls] = ORDER_STATUS[o.status];
  const total = Number(o.subtotal) + Number(o.delivery_fee || 0);
  const steps = o.fulfillment === 'pickup' ? ['new', 'confirmed', 'preparing', 'ready', 'delivered'] : ['new', 'confirmed', 'preparing', 'ready', 'out', 'delivered'];
  const at = Math.max(0, steps.indexOf(o.status));
  const pend = o.proposal_status === 'pending';
  const B = (act, label, kind = 'btn-l', extra = '') => `<button class="btn ${kind}" data-act="${act}" data-o="${o.id}" ${extra}>${label}</button>`;
  let acts = '';
  const rej = o.proposal_status === 'rejected' && OPEN_STATUSES.includes(o.status) ? `<div class="note n-warn small">${ic('alert', 14)} The customer didn’t agree to the change you suggested${o.proposal?.note ? ` ("${esc(o.proposal.note)}")` : ''}. The order stays as it was: ${o.status === 'new' ? "Confirm it as it is, or decline it." : "Complete it as it is, or cancel it in agreement with the customer."}</div>` : '';
  if (pend) acts = `<div class="note n-gold small">${ic('clock', 14)} You suggested a change and we’re waiting for the customer to agree. Send them the order link so they can reply.</div>${B('notify', ic('wa', 16) + " Remind the customer", 'btn-wa btn-block')}${B('accept_wa', "Customer agreed on WhatsApp", 'btn-l btn-block')}`;
  else if (o.status === 'new') acts = `<div class="field"><label class="label" for="due${o.id}">Delivery or pickup time <span style="color:var(--bad)">*</span></label><input class="input" type="datetime-local" id="due${o.id}" value="${defaultDue(o)}" min="${toLocal(new Date())}"></div>
${B('confirm', ic('check', 18) + " Confirm order", 'btn-p btn-block')}<div class="g sm-2" style="gap:8px">${B('propose', "Suggest a change")}${B('decline', "Decline order", 'btn-bad')}</div>
<span class="tiny muted row" style="gap:4px">${ic('clock', 13)} Cancelled automatically 24 hours ${o.opens_at && new Date(o.opens_at) > new Date(o.created_at) ? "from when your store opens" : "from when it arrived"} (${whenAr(new Date(Math.max(new Date(o.created_at), o.opens_at ? new Date(o.opens_at) : 0) + 864e5))})</span>`;
  else if (o.status === 'confirmed') acts = `<div class="g sm-2" style="gap:8px">${B('preparing', "I started preparing", 'btn-p')}${B('ready', "It’s ready", 'btn-g')}</div><div class="g sm-2" style="gap:8px">${B('propose', "Suggest a change")}${B('cancel', "Cancel by agreement", 'btn-bad')}</div>`;
  else if (o.status === 'preparing') acts = `${B('ready', o.fulfillment === 'pickup' ? "Ready for pickup" : "It’s ready", 'btn-g btn-block')}<div class="g sm-2" style="gap:8px">${B('propose', "Suggest a change")}${B('cancel', "Cancel by agreement", 'btn-bad')}</div>`;
  else if (o.status === 'ready') acts = o.fulfillment === 'pickup' ? `${B('delivered', ic('check', 18) + " Customer collected it", 'btn-p btn-block')}<div class="g sm-2" style="gap:8px">${B('notify', ic('wa', 16) + " Send location", 'btn-wa')}${B('no_show', "Not collected", 'btn-bad')}</div>`
    : `<div class="g sm-2" style="gap:8px">${B('out', o.delivery_info?.m === 'co' ? "I gave it to the courier company" : "Out for delivery", 'btn-p')}${B('courier', ic('wa', 16) + " Send to courier", 'btn-l')}</div><div class="g sm-2" style="gap:8px">${B('delivered', "Delivered")}${B('no_show', "Not collected", 'btn-bad')}</div>`;
  else if (o.status === 'out') acts = `${B('delivered', ic('check', 18) + " Delivered", 'btn-p btn-block')}${B('no_show', "Customer didn’t collect", 'btn-bad btn-block')}`;
  const h = SHIPS[o.id], live = h && ['sent', 'accepted', 'picked', 'failed'].includes(h.status), opn = OPEN_STATUSES.includes(o.status);
  if (h?.status === 'accepted' && o.status === 'ready') acts = B('out', ic('check', 18) + " I gave it to the courier company", 'btn-p btn-block');
  if (live && ['picked', 'failed'].includes(h.status)) acts = `<div class="note n-info small">${h.status === 'picked' ? "The order is with the company, and it closes by itself when the driver delivers it." : "The company will try again or return it to you."}</div>${h.status === 'failed' || Date.now() - new Date(h.picked_at) > 432e5 ? `<div class="g sm-2" style="gap:8px">${B('delivered', "Delivered")}${B('no_show', "Not collected", 'btn-bad')}</div>` : ''}`;
  if (h?.status === 'sent' && o.status === 'ready') acts = `<div class="g sm-2" style="gap:8px">${B('out', "I’ll deliver it myself")}${B('no_show', "Not collected", 'btn-bad')}</div>`;
  const shipB = !live && !pend && o.fulfillment === 'delivery' && ['confirmed', 'preparing', 'ready', 'out'].includes(o.status) && SHIPCO?.some(c => c.takes) ? B('shipto', ic('truck', 18) + (h ? " Send it to a courier company again" : " Send to a courier company"), 'btn-l btn-block') : '';
  return `<article class="card ocard">
<div class="oh"><b class="num" style="font-size:16px">${esc(o.number)}</b><span class="badge ${cls}">${lbl}</span>${o.edited_at && o.status === 'new' ? "<span class=\"badge b-warn\">Customer changed the order</span>" : ''}${pend ? "<span class=\"badge b-gold\">Change waiting for customer</span>" : o.proposal_status === 'rejected' && OPEN_STATUSES.includes(o.status) ? "<span class=\"badge b-warn\">Change rejected</span>" : ''}<span class="grow"></span><span class="small muted">${ago(o.created_at)}</span></div>
<div class="ob">
${OPEN_STATUSES.includes(o.status) && o.status !== 'new' ? `<div class="progress6" aria-label="Order stage">${steps.map((s, i) => `<i class="${i <= at ? 'on' : ''}"></i>`).join('')}</div>` : ''}
${custLine(o)}
<div class="col" style="gap:2px">${o.items.map(i => `<div class="kv"><span>${esc(i.name)}&nbsp;×&nbsp;${i.qty}${i.opt ? ` <span class="badge b-new">${esc(i.opt)}</span>` : ''}</span><span class="num">${i.price != null ? money(i.price * i.qty) : "Price on request"}</span></div>`).join('')}
${o.fulfillment === 'delivery' ? `<div class="kv"><span>Delivery</span><span class="num">${feeText(o.delivery_fee)}</span></div>` : ''}
<div class="kv tot"><span>Total</span><span class="num">${money(total)}</span></div>${o.proposal_status === 'accepted' ? "<span class=\"tiny muted\">After the change the customer agreed to" + (o.proposal?.by === 'store' ? " On WhatsApp (you recorded it)" : '') + '</span>' : ''}</div>
<div class="row wrapx" style="gap:6px"><span class="badge b-new">${ic(o.fulfillment === 'pickup' ? 'store' : 'truck', 12)} ${FULFILL[o.fulfillment]}</span>${o.fulfillment !== 'pickup' && (o.customer_area || o.customer_emirate) ? `<span class="badge b-new">${ic('pin', 12)} ${esc([o.customer_emirate && regionName(o.customer_emirate), o.customer_area].filter(Boolean).join(", "))}</span>` : ''}${o.delivery_date ? `<span class="badge b-gold">${ic('truck', 12)} ${o.status === 'new' ? "Chose" : "Delivery"}: ${dayAr(o.delivery_date)}${slotText(o.delivery_info) ? ' · ' + slotText(o.delivery_info) : ''}</span>` : ''}${o.delivery_info?.m === 'co' ? `<span class="badge b-gold">${ic('truck', 12)} ${esc(tr(o.delivery_info.co) || "Courier company")}</span>` : ''}${o.tracking_no ? `<span class="badge b-ok">Shipment: <span dir="ltr">${esc(o.tracking_no)}</span></span>` : ''}${o.opens_at && new Date(o.opens_at) > new Date(o.created_at) && o.status === 'new' ? `<span class="badge b-warn">${ic('clock', 12)} Ordered while the store was closed</span>` : ''}${o.preferred_time ? `<span class="badge b-gold">${ic('clock', 12)} Prefers: ${esc(o.preferred_time)}</span>` : ''}${o.earliest_date ? `<span class="badge b-gold">Earliest: ${dayAr(o.earliest_date)}</span>` : ''}${o.due_at ? `<span class="badge b-ok">${ic('clock', 12)} Time: ${whenAr(o.due_at)}</span>` : ''}</div>
${o.items.some(i => (i.allergens || []).length) ? `<div class="row wrapx" style="gap:6px"><span class="small">Allergens:</span>${[...new Set(o.items.flatMap(i => i.allergens || []))].map(a => `<span class="alg">${ALLERGENS[a] || esc(a)}</span>`).join('')}</div>` : ''}
${o.customer_note ? `<div class="note n-info small" style="white-space:pre-line">${ic('edit', 13)} ${esc(o.customer_note)}</div>` : ''}
${(o.refs || []).length ? `<button class="btn btn-l btn-block" data-act="refs" data-o="${o.id}">${ic('image', 18)} Customer photos (${o.refs.length})</button>` : ''}
${o.decline_reason && !OPEN_STATUSES.includes(o.status) ? `<div class="note n-bad small">${esc(o.decline_reason)}</div>` : ''}
${h && SX && (opn || ['delivered', 'returned'].includes(h.status)) ? SX.shipStrip(h, SHIPCO.find(c => c.id === h.partner_id)) : ''}
${rej}${acts}${shipB}
<div class="row wrapx" style="gap:12px">${/^https:\/\//.test(o.customer_location || '') ? `<a class="small" href="${esc(o.customer_location)}" target="_blank" rel="noopener">${ic('pin', 14)} Customer location</a>` : ''}<button class="link small" data-act="notify" data-o="${o.id}">${ic('wa', 14)} Contact customer</button><button class="link small" data-act="link" data-o="${o.id}">${ic('link', 14)} Order link</button>${o.status === 'out' && o.fulfillment !== 'pickup' && !live ? `<button class="link small" data-act="ship" data-o="${o.id}">${ic('truck', 14)} ${o.tracking_no ? "Edit tracking number" : "Add tracking number"}</button>` : ''}<button class="link small" data-act="block" data-o="${o.id}" style="color:var(--mute)">${ic('ban', 14)} Block number</button></div>
</div></article>`;
}
const toLocal = d => new Date(d.getTime() - d.getTimezoneOffset() * 60000).toISOString().slice(0, 16);
function defaultDue(o) {
  let d;
  if (o.delivery_date) return `${o.delivery_date}T${o.delivery_info?.t || '20:00'}`;
  if (o.delivery_info?.m === 'co') { d = new Date(Math.max(Date.now(), o.earliest_date ? new Date(o.earliest_date).getTime() : 0) + (+o.delivery_info.b || 1) * 864e5); d.setHours(20, 0, 0, 0); return toLocal(d); }
  if (o.earliest_date) d = new Date(o.earliest_date + 'T17:00');
  else {
    d = new Date(Date.now() + 2 * 3600e3); d.setMinutes(0, 0, 0); d.setHours(d.getHours() + 1);
    if (d.getHours() >= 22 || d.getHours() < 9) { if (d.getHours() >= 22) d.setDate(d.getDate() + 1); d.setHours(12, 0, 0, 0); }
  }
  return toLocal(d);
}
function custMsg(o, kind) {
  const link = trackUrl(o.token);
  const m = {
    confirm: `Hello ${o.customer_name || ''}, we confirmed your order ${o.number} from ${S.name} ✅\nTime: ${o.due_at ? whenAr(o.due_at) : ''}${payNames(S).length ? `\nPayment: ${payNames(S).join(" or ")}${S.pay_note ? ` (${S.pay_note})` : ''}` : ''}\nTrack your order here:\n${link}`,
    decline: `Hello ${o.customer_name || ''}, we’re sorry, we can’t take your order ${o.number} from ${S.name}.\nReason: ${o.decline_reason || ''}\n${link}`,
    propose: `Hello ${o.customer_name || ''}, about your order ${o.number} from ${S.name}: we suggested a change and need your approval here:\n${link}`,
    ready: o.fulfillment === 'pickup' ? `Your order ${o.number} is ready for pickup from ${S.name} ✅\n${LOC ? "Location: " + gmaps(LOC.lat, LOC.lng) + (LOC.note ? `\n${LOC.note}` : '') + '\n' : ''}${link}` : `Your order ${o.number} is ready ✅ and we’re getting it out for delivery.\n${link}`,
    out: `Your order ${o.number} is on its way 🚗${o.tracking_no ? `\nTracking number${o.delivery_info?.co ? ` (${o.delivery_info.co})` : ''}: ${o.tracking_no}` : ''}\n${link}`,
    delivered: `Thank you for your order from ${S.name}! We hope you liked it 🌿\nIf you can, leave a review here:\n${link}`
  };
  return m[kind] || `Hello ${o.customer_name || ''}, about your order ${o.number} from ${S.name}.\n${link}`;
}
function afterAction(o, kind) {
  const s = sheet("Done", `<div class="col" style="gap:12px;text-align:center"><span style="margin:auto;width:56px;height:56px;border-radius:50%;background:var(--okb);color:var(--ok);display:flex;align-items:center;justify-content:center">${ic('check', 28)}</span>
<p class="lead" style="margin:0">The customer sees the update on their order link. Do you also want to send them a WhatsApp message?</p>
<a class="btn btn-wa btn-block" href="${waLink(o.customer_whatsapp, custMsg(o, kind))}" target="_blank" rel="noopener">${ic('wa')} Tell the customer</a><button class="btn btn-l" data-close>No, thanks</button></div>`);
  $('a', s.body).addEventListener('click', () => setTimeout(() => s.close(), 500));
}
async function run(o, action, args = {}) {
  const { data, error } = await sb.rpc('order_action', { p_order: o.id, p_action: action, p_due: args.due || null, p_text: args.text || null, p_total: args.total ?? null });

  if (action === 'confirm' && /over_cap/.test(error?.message || '')) return await confirmBox(`This order is above your daily limit (${countAr(+(error.message.match(/over_cap:(\d+)/)?.[1] || S.day_cap || 0), 'طلب')}). Do you want to confirm it?`, "Yes, confirm it") ? run(o, 'confirm_over', args) : null;
  if (error) {
    toast(errMsg(error), true);

    if (/bad_transition|proposal_pending|order_not_found/.test(error.message)) { $$('.ovl').forEach(x => x.remove()); document.body.style.overflow = ''; refreshBadges(); vOrders(); }
    return null;
  }
  refreshBadges(); return data;
}
async function orderAction(o, act, btn) {
  if (!o) return;
  if (act === 'link') return copy(trackUrl(o.token), "Order link copied");
  if (act === 'notify') return open(waLink(o.customer_whatsapp, custMsg(o, o.proposal_status === 'pending' ? 'propose' : o.status === 'ready' ? 'ready' : '')), '_blank', 'noopener');
  if (act === 'courier') return courierSheet(o);
  if (act === 'shipto') { busy(btn, true); await SX.shipTo(o, () => vOrders(), () => courierSheet(o)); return busy(btn, false); }
  const sh = SHIPS[o.id];
  if (act === 'out' && sh?.status === 'accepted') { if (!await confirmBox("Did you give the order to the courier company? The customer gets a notification that it’s on the way.", "Yes")) return; busy(btn, true); const r = await run(o, 'out'); busy(btn, false); if (r) { toast("Recorded"); vOrders(); } return; }
  if (sh?.status === 'sent' && ['out', 'delivered', 'no_show'].includes(act) && !await confirmBox("The delivery request is with the company and they haven’t replied yet. If you continue yourself, it’s cancelled on their side.", "Continue")) return;
  if (act === 'ship' || (act === 'out' && o.delivery_info?.m === 'co')) return shipSheet(o, act === 'out');
  if (act === 'block') {
    if (!await confirmBox(`Block the number ${localPhone(o.customer_whatsapp)} from ordering from your store? You can unblock it later.`, "Block", true)) return;
    const { error } = await sb.rpc('block_order_phone', { p_order: o.id, p_block: true });
    return toast(error ? errMsg(error) : "Number blocked", !!error);
  }
  if (act === 'refs') return refsSheet(o.refs);
  if (act === 'accept_wa') {
    if (!await confirmBox("Did the customer agree to the change in a WhatsApp message? The order will say that you recorded it, and the customer gets a notification. Keep their message.", "Yes, they agreed")) return;
    busy(btn, true); const r = await run(o, 'accept_wa'); busy(btn, false);
    if (r) { toast("Approval recorded"); vOrders(); }
    return;
  }
  if (act === 'confirm') {
    const v = $('#due' + o.id).value;
    if (!v) return toast("Set the delivery or pickup time", true);
    busy(btn, true); const r = await run(o, 'confirm', { due: new Date(v).toISOString() }); busy(btn, false);
    if (r) { vOrders(); afterAction(r, 'confirm'); }
    return;
  }
  if (['decline', 'cancel', 'no_show'].includes(act)) {
    const t = { decline: ["Decline the order", ["Out of stock", "I can’t make it in time", "I don’t deliver to your area", "The store is closed at the moment"]], cancel: ["Cancelled in agreement with the customer", ["The customer asked to cancel", "An emergency", "Couldn’t be delivered"]], no_show: ["Customer didn’t collect", ["Didn’t answer calls", "Refused to receive it", "Wrong address"]] }[act];

    const tracked = act === 'no_show' ? ((await sb.from('products').select('id').in('id', [...new Set(o.items.map(i => i.id).filter(Boolean))]).not('stock', 'is', null)).data || []).map(x => x.id) : [];
    const back = o.items.filter(i => tracked.includes(i.id));
    const s = sheet(t[0], `<form class="col" id="rf"><div class="field"><label class="label" for="rr">Reason (the customer sees it)</label><input class="input" id="rr" list="rl" maxlength="300" required><datalist id="rl">${t[1].map(x => `<option value="${x}">`).join('')}</datalist></div>
${act === 'decline' ? "<span class=\"hint\" style=\"margin-top:-6px\">Declining affects your store’s level, so try to confirm only what you can fulfil from the start.</span>" : act === 'no_show' ? "<span class=\"hint\" style=\"margin-top:-6px\">This is recorded on the customer’s number. After 3 times with you, they can’t order from you. If it happens with several stores, they’re paused across the whole market.</span>" : ''}
${back.length ? `<fieldset style="border:0;margin:0;padding:0" class="col"><legend class="label" style="margin-bottom:6px">Do the goods go back to stock?</legend><span class="small muted" style="margin-top:-4px">${back.map(i => `${esc(i.name)} × ${i.qty}`).join(", ")}</span>
<div class="g sm-2" style="gap:8px"><label class="choice"><input type="radio" name="rst" value="1"><span>Yes, back to stock<br><span class="tiny muted">In good condition and can be sold again</span></span></label><label class="choice"><input type="radio" name="rst" value="0"><span>No, not back to stock<br><span class="tiny muted">Spoiled or can’t be sold</span></span></label></div></fieldset>` : ''}<div class="err" id="rfe" role="alert"></div>
<button class="btn btn-bad">${act === 'no_show' ? "Record as not collected" : "Confirm"}</button></form>`);
    $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const txt = $('#rr', s.body).value.trim(); if (!txt) return $('#rfe', s.body).textContent = "Enter the reason"; const rs = $('[name=rst]:checked', s.body)?.value; if (back.length && rs == null) return $('#rfe', s.body).textContent = "Choose: do the goods go back to stock or not?"; const b = e.submitter; busy(b, true); const r = await run(o, act === 'no_show' && rs === '1' ? 'no_show_restock' : act, { text: txt }); busy(b, false); if (r) { s.close(); vOrders(); if (act !== 'no_show') afterAction(r, 'decline'); else toast(rs === '1' ? "Recorded, and the quantity went back to stock" : "Recorded as not collected"); } };
    return;
  }
  if (act === 'propose') {
    const s = sheet("Suggest a change to the order", `<form class="col" id="pf"><p class="small muted" style="margin:0">For example: a lower quantity, a different kind, or a price change. The customer has to agree. If they refuse, the order stays as it was and you decide.</p>
<div class="field"><label class="label" for="pn">What’s the change?</label><textarea class="textarea" id="pn" maxlength="300" required placeholder="${esc(exFor(S.category).prop)}"></textarea></div>
<div class="field"><label class="label" for="pt">New products total, without delivery (optional)</label><input class="input" id="pt" inputmode="decimal" placeholder="${o.subtotal}"><span class="hint" id="pth"></span></div>
<button class="btn btn-p">Send to customer</button></form>`);
    const pth = () => { const v = parseNum($('#pt', s.body).value), fee = Number(o.delivery_fee || 0); $('#pth', s.body).innerHTML = !(v >= 0) || v == null ? `Leave it empty if the price didn’t change.${fee ? ` Delivery of ${money(fee)} is added by itself.` : ''}` : fee ? `With ${money(fee)} delivery, the customer pays <b class="num">${money(v + fee)}</b>` : `The customer pays <b class="num">${money(v)}</b>${o.fulfillment === 'delivery' && o.delivery_fee == null ? ", and arranges the delivery" : ''}`; };
    $('#pt', s.body).oninput = pth; pth();
    $('#pf', s.body).onsubmit = async e => { e.preventDefault(); const txt = $('#pn', s.body).value.trim(); const tv = parseNum($('#pt', s.body).value); if (!txt) return; if (tv != null && !(tv >= 0)) return toast("The total must be a number", true); const b = e.submitter; busy(b, true); const r = await run(o, 'propose', { text: txt, total: tv }); busy(b, false); if (r) { s.close(); vOrders(); afterAction(r, 'propose'); } };
    return;
  }
  if (act === 'delivered') {
    const total = Number(o.subtotal || 0) + Number(o.delivery_fee || 0), wh = ['picked', 'failed'].includes(SHIPS[o.id]?.status) ? SHIPS[o.id] : null;
    const { data: prev } = await sb.rpc('order_paid', { p_order: o.id });
    const rest = Math.max(0, Math.round((total - Number(prev || 0)) * 100) / 100);
    const s = sheet("Delivered: " + o.number, `<form class="col" style="gap:12px" id="dlf"><div class="note n-info small">Total <b class="num">${money(total)}</b>${Number(prev) ? ` · paid before (deposit) <b class="num">${money(prev)}</b>` : ''} · balance due <b class="num">${money(rest)}</b></div>
<div class="field"><span class="label">Did the customer pay now?</span><div class="g sm-3" style="gap:8px"><button type="button" class="btn btn-l btn-sm" data-pay="${rest}">Paid the full balance</button><button type="button" class="btn btn-l btn-sm" data-pay="part">Paid part</button><button type="button" class="btn btn-l btn-sm" data-pay="0">Will pay later</button></div></div>
<div class="field"><label class="label" for="dlA">Amount you received now (AED)</label><input class="input" id="dlA" inputmode="decimal" value="${rest}"></div>
${wh ? `<div class="note n-info small">Enter what the driver collected. The amount stays with the courier company and goes into your account with them, minus their fee of ${money(wh.price)}.</div><input type="hidden" id="dlM" value="Cash">` : `<div class="field"><label class="label" for="dlM">Method</label><select class="input" id="dlM">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div>`}
${o.fulfillment === 'delivery' && !wh ? `<div class="field"><span class="label">Who delivered the order?</span><div class="g sm-2" style="gap:8px"><label class="choice"><input type="radio" name="dlW" value="me" ${o.delivery_info?.m === 'co' ? '' : 'checked'}><span>I did<br><span class="tiny muted">The delivery${Number(o.delivery_fee) ? ` (${money(o.delivery_fee)})` : ''} is yours</span></span></label><label class="choice"><input type="radio" name="dlW" value="c" ${o.delivery_info?.m === 'co' ? 'checked' : ''}><span>A courier or a courier company<br><span class="tiny muted">You paid them for delivery</span></span></label></div></div>
<div class="col" id="dlC" style="gap:10px" ${o.delivery_info?.m === 'co' ? '' : 'hidden'}><div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="dlCA">Paid to the courier (AED)</label><input class="input" id="dlCA" inputmode="decimal" value="${Number(o.delivery_fee) || ''}"></div><div class="field"><label class="label" for="dlCM">You paid them</label><select class="input" id="dlCM">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div></div><div class="field"><label class="label" for="dlCN">Courier or company name (optional)</label><input class="input" id="dlCN" maxlength="80" value="${esc(o.delivery_info?.m === 'co' ? o.delivery_info.co || '' : '')}"></div><span class="tiny muted">A “Delivery” payment voucher is recorded for the amount.</span></div>` : ''}
<p class="tiny muted" style="margin:0">${wh ? "The invoice and the collection are recorded, and the company is notified." : "A receipt voucher is recorded for the amount, and the invoice is issued."} If anything remains, it appears in “Finance” under money customers owe you.</p>
<div class="err" id="dlE"></div><button class="btn btn-p btn-block">Confirm delivery</button></form>`);
    $$('[name="dlW"]', s.body).forEach(r => r.onchange = () => { $('#dlC', s.body).hidden = r.value !== 'c' || !r.checked; });
    $$('[data-pay]', s.body).forEach(b => b.onclick = () => { const v = b.dataset.pay; $('#dlA', s.body).value = v === 'part' ? '' : v; if (v === 'part') $('#dlA', s.body).focus(); });
    $('#dlf', s.body).onsubmit = async e => {
      e.preventDefault();
      const amt = parseNum($('#dlA', s.body).value) ?? 0;
      if (isNaN(amt) || amt < 0) return $('#dlE', s.body).textContent = "Enter a valid amount";
      if (amt > rest + 0.01 && !await confirmBox(`The amount is more than the balance due (${money(rest)}). Are you sure?`, "Yes")) return;
      const b = e.submitter;
      const viaC = $('[name="dlW"]:checked', s.body)?.value === 'c';
      const cAmt = viaC ? parseNum($('#dlCA', s.body).value) ?? 0 : 0;
      if (viaC && (isNaN(cAmt) || cAmt <= 0)) return $('#dlE', s.body).textContent = "Enter how much you paid the courier";
      busy(b, true);
      const { data, error } = await sb.rpc('deliver_order', { p_order: o.id, p_paid: amt, p_method: $('#dlM', s.body).value, p_courier_amount: viaC ? cAmt : null, p_courier_name: viaC ? $('#dlCN', s.body).value.trim() : null, p_courier_method: viaC ? $('#dlCM', s.body).value : null });
      busy(b, false);
      if (error) return $('#dlE', s.body).textContent = errMsg(error);
      s.close(); refreshBadges(); vOrders(); afterAction(data, 'delivered');
    };
    return;
  }
  busy(btn, true); const r = await run(o, act); busy(btn, false);
  if (r) { vOrders(); if (['ready', 'out', 'delivered'].includes(act)) afterAction(r, act); else toast("Order status updated"); }
}

function shipSheet(o, thenOut) {
  const s = sheet(thenOut ? "I gave it to the courier company" : "Tracking number", `<form class="col" id="shf" style="gap:12px"><div class="field"><label class="label" for="shc">Courier company</label><input class="input" id="shc" maxlength="60" value="${esc(o.delivery_info?.co || '')}" placeholder="E.g. Aramex"></div>
<div class="field"><label class="label" for="sht">Tracking number (optional)</label><input class="input" id="sht" maxlength="60" dir="ltr" style="text-align:left" value="${esc(o.tracking_no || '')}"><span class="hint">The customer sees it on their order page and gets a notification.</span></div><div class="err" id="she"></div><button class="btn btn-p">${thenOut ? "Confirm handover to the company" : "Save"}</button></form>`);
  $('#shf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('set_shipping', { p_order: o.id, p_company: $('#shc', s.body).value.trim() || null, p_tracking: $('#sht', s.body).value.trim() || null });
    if (error) { busy(b, false); return $('#she', s.body).textContent = errMsg(error); }
    const res = thenOut ? await run(o, 'out') : true; busy(b, false);
    if (!res) return;
    s.close(); vOrders(); if (thenOut) afterAction(res, 'out'); else toast("Tracking number saved");
  };
}
async function courierSheet(o) {
  if (!COURIERS) { const { data } = await sb.from('partners').select('*').in('kind', ['delivery', 'courier']).eq('is_active', true); COURIERS = data || []; }
  const list = COURIERS.filter(p => !p.emirates?.length || p.emirates.includes(S.emirate));
  const msg = `Hello, a delivery request from ${S.name} (Souq Almasharie)\nOrder number: ${o.number}\nPickup: ${LOC ? gmaps(LOC.lat, LOC.lng) + (LOC.note ? ` (${LOC.note})` : '') : [S.area, S.emirate].filter(Boolean).join(", ")}\nDrop-off: ${[o.customer_area, o.customer_location].filter(Boolean).join(' · ') || "we’ll send it to you"}${o.due_at ? `\nTime: ${whenAr(o.due_at)}` : ''}\nNumber of items: ${o.items.reduce((a, i) => a + i.qty, 0)}`;
  sheet("Send delivery details", `<div class="col" style="gap:12px">
${LOC ? '' : `<div class="note n-warn small">You haven’t set your location yet. <a href="#delivery">Set it in Pickup and delivery</a> so the courier gets it.</div>`}
<div class="field"><label class="label" for="cm">Message</label><textarea class="textarea" id="cm" style="min-height:140px">${esc(msg)}</textarea><span class="hint">The customer’s number isn’t added automatically. Add it if the courier needs it.</span></div>
<a class="btn btn-wa" id="anyC" href="#" target="_blank" rel="noopener">${ic('wa', 18)} Choose from WhatsApp</a>
${list.length ? `<b class="h3" style="font-size:15px">From the partner directory (${esc(S.emirate)})</b><div class="col" style="gap:8px">${list.map(p => `<div class="card row" style="padding:10px;gap:10px"><span class="grow col" style="gap:2px"><b class="small">${esc(p.name)}</b><span class="tiny muted">${p.kind === 'courier' ? "Independent courier" : "Courier company"}${p.services ? ' · ' + esc(p.services) : ''}</span></span>${p.whatsapp ? `<a class="btn btn-wa btn-sm" data-cw="${esc(p.whatsapp)}" href="#" target="_blank" rel="noopener">${ic('wa', 16)}</a>` : ''}</div>`).join('')}</div>` : COURIERS.length ? "<p class=\"small muted\" style=\"margin:0\">No courier partners in your emirate yet.</p>" : `<p class="small muted row wrapx" style="margin:0;gap:6px">${SOON} Courier companies and couriers you can send the order to from here with one tap.</p>`}
</div>`);
  const m = () => $('#cm').value;
  $('#anyC').onclick = e => { e.currentTarget.href = waShare(m()); };
  $$('[data-cw]').forEach(a => a.onclick = () => { a.href = waLink(a.dataset.cw, m()); });
}
async function blocksSheet() {
  const { data } = await sb.from('store_blocks').select('*').eq('store_id', S.id).order('created_at', { ascending: false });
  const s = sheet("Blocked numbers", `<div class="col" style="gap:8px">${data?.length ? data.map(b => `<div class="card row" style="padding:10px;gap:10px"><span class="grow num" dir="ltr" style="text-align:left">${esc(localPhone(b.phone))}</span><span class="tiny muted">${ago(b.created_at)}</span><button class="btn btn-l btn-sm" data-ub="${esc(b.phone)}">Unblock</button></div>`).join('') : "<p class=\"small muted\" style=\"margin:0\">You haven’t blocked any numbers. You can block one with the “Block number” button under any order.</p>"}</div>`);
  $$('[data-ub]', s.body).forEach(b => b.onclick = async () => { const { error } = await sb.from('store_blocks').delete().match({ store_id: S.id, phone: b.dataset.ub }); if (error) return toast(errMsg(error), true); b.closest('.card').remove(); toast("Unblocked"); });
}

let PRODS = [];
async function vProducts() {
  const { data, error } = await sb.from('products').select('*').eq('store_id', S.id).order('sort').order('created_at'); if (error) throw error;
  PRODS = data;
  const limit = null;
  const food = FOOD_CATS.includes(S.category);
  const noIng = PRODS.filter(p => p.is_available && missingInfo(p, p.category || S.category).length).length;
  $('#view').innerHTML = `${H("Products", limit ? `${PRODS.length} of ${limit} in the Free plan` : `${countAr(PRODS.length, 'منتج')}`, `<div class="row wrapx" style="gap:8px"><button class="btn btn-l" id="xlP">${ic('download', 18, 'style="transform:rotate(180deg)"')} Upload from Excel</button><button class="btn btn-p" id="addP" ${limit && PRODS.length >= limit ? 'disabled' : ''}>${ic('plus', 18)} New product</button></div>`)}
${(() => { const dr = PRODS.filter(p => !p.is_available && !(p.images || []).length && !p.blocked_reason); return dr.length ? `<div class="note n-gold small row between wrapx" style="margin-bottom:12px;gap:8px"><span>${ic('image', 15)} You have ${countAr(dr.length, 'منتج')} saved as draft without a photo. Add a photo to each product and turn on “Available to order” so customers can see it.</span><button class="btn btn-p btn-sm" id="drImg" data-id="${dr[0].id}">Add photos</button></div>` : ''; })()}
${noIng ? `<div class="note n-warn small" style="margin-bottom:12px">${ic('alert', 14)} ${countAr(noIng, 'منتج')} with missing details (${esc(exFor(S.category).ingL)}, photo, description or price). Complete them so customers can choose and order with confidence.</div>` : ''}
<div class="col" style="gap:10px" id="plist">${PRODS.length ? PRODS.map((p, i) => `<div class="card row wrapx" style="padding:10px;gap:10px 12px">
  <span style="width:64px;height:64px;border-radius:10px;overflow:hidden;background:var(--sand);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:#7A6A44">${p.images[0] ? `<img src="${esc(thumb(p.images[0]))}" alt="" loading="lazy" style="width:100%;height:100%;object-fit:cover" onerror="this.onerror=null;this.src='${esc(p.images[0])}'">` : initial(p.name)}</span>
  <div class="col" style="gap:3px;min-width:0;flex:1 1 0"><b class="clamp2">${esc(p.name)}</b><span class="small"><span class="price" style="font-size:13.5px">${p.price != null ? priceHtml(p) : "Price on request"}</span>${p.old_price ? ` <span class="oldp">${money(p.old_price)}</span>` : ''}${p.section ? ` · <span class="muted">${esc(p.section)}</span>` : ''}</span>
  <span class="row wrapx" style="gap:4px">${p.stock != null ? `<span class="badge ${p.stock > 3 ? 'b-new' : p.stock ? 'b-warn' : 'b-bad'}">${p.stock ? "In stock: " + p.stock : "Out of stock"}</span>` : ''}<button class="link tiny" data-st="${p.id}">${p.stock != null ? "Stock movement" : "Set quantity"}</button>${p.prep_days ? `<span class="badge b-gold">Pre-order ${countAr(p.prep_days, 'يوم')}</span>` : ''}${optGroups(p).length ? `<span class="badge b-new">${optGroups(p).map(g => esc(g.n)).join(' + ')}</span>` : ''}</span>
  <label class="switch small" style="font-weight:700"><input type="checkbox" data-av="${p.id}" ${p.is_available ? 'checked' : ''} ${p.blocked_reason ? 'disabled' : ''}><span class="tr"></span><span>${p.is_available ? "Available" : "Not available"}</span></label></div>
  <div class="col" style="gap:4px"><button class="ibtn" data-ed="${p.id}" aria-label="Edit ${esc(p.name)}">${ic('edit', 18)}</button>
  <div class="row" style="gap:4px"><button class="ibtn" style="width:36px;height:36px" data-mv="${i}" data-d="-1" ${i ? '' : 'disabled'} aria-label="Move up">${ic('back', 16, 'style="transform:rotate(-90deg)"')}</button><button class="ibtn" style="width:36px;height:36px" data-mv="${i}" data-d="1" ${i < PRODS.length - 1 ? '' : 'disabled'} aria-label="Move down">${ic('back', 16, 'style="transform:rotate(90deg)"')}</button></div></div>
  ${p.blocked_reason ? `<div class="pmiss bad"><span class="grow">Hidden by the Souq team: ${esc(p.blocked_reason)}</span></div>` : ''}${p.is_available && missingInfo(p, p.category || S.category).length ? `<div class="pmiss"><span class="grow"><b>Missing:</b> ${esc(missingInfo(p, p.category || S.category).join(", "))}</span><button class="link small" data-ed="${p.id}">Complete</button></div>` : ''}
</div>`).join('') : `<div class="card empty"><b>You haven’t added any products yet</b> Add your first product with its photo and price, and it appears in your store right away.</div>`}</div>`;
  const ab = $('#addP'); if (ab) ab.onclick = () => editProduct(null);
  $('#xlP').onclick = importSheet;
  const di = $('#drImg'); if (di) di.onclick = () => editProduct(PRODS.find(p => p.id === di.dataset.id));
  $$('[data-ed]').forEach(b => b.onclick = () => editProduct(PRODS.find(p => p.id === b.dataset.ed)));
  $$('[data-st]').forEach(b => b.onclick = async () => (await extra()).stockSheet(PRODS.find(p => p.id === b.dataset.st), vProducts));
  $$('[data-av]').forEach(c => c.onchange = async () => {
    const p = PRODS.find(x => x.id === c.dataset.av), miss = c.checked ? missingInfo(p, p.category || S.category) : [];
    if (miss.length) { c.checked = false; toast("Complete the product details first. Missing: " + miss.join(", "), true); return editProduct(p, true); }
    const { error } = await sb.from('products').update({ is_available: c.checked }).eq('id', c.dataset.av);
    if (error) { c.checked = !c.checked; return toast(errMsg(error), true); }
    p.is_available = c.checked; c.parentElement.lastElementChild.textContent = c.checked ? "Available" : "Not available";
  });
  $$('[data-mv]').forEach(b => b.onclick = async () => {
    const i = +b.dataset.mv, j = i + +b.dataset.d; const a = PRODS[i], c = PRODS[j];
    PRODS[i] = c; PRODS[j] = a;
    await Promise.all(PRODS.map((p, k) => p.sort !== k ? sb.from('products').update({ sort: k }).eq('id', p.id) : null).filter(Boolean));
    vProducts();
  });
  if (sessionStorage.getItem('sq_newp')) { sessionStorage.removeItem('sq_newp'); ab && !ab.disabled && editProduct(null); }
}

async function loadXLSX() {
  if (window.XLSX) return window.XLSX;
  await new Promise((res, rej) => { const sc = document.createElement('script'); sc.src = 'https://cdn.jsdelivr.net/npm/xlsx@0.18.5/dist/xlsx.full.min.js'; sc.onload = res; sc.onerror = () => rej(new Error("We couldn’t load the Excel reader. Check your internet and try again")); document.head.appendChild(sc); });
  return window.XLSX;
}
const XH = { name: ['Name', "Name"], price: ['Price (AED)', 'Price', "Price (AED)", "Price"], old: ['Price before discount', "Price before discount"], desc: ['Description', "Description"], sec: ['Section', "Section"], ing: ['Ingredients or materials', 'Ingredients', 'Materials', "Ingredients or materials"], alg: ['Allergens', "Allergens"], stock: ['Quantity in stock', 'Quantity', "Quantity in stock"], prep: ['Preparation days', "Preparation days"], o1: ['Option 1', "Option 1"], v1: ['Option 1 choices', "Option 1 choices"], o2: ['Option 2', "Option 2"], v2: ['Option 2 choices', "Option 2 choices"] };
const XEX = ["Chocolate cake", "Royal oud oil"];
function parseRows(aoa) {
  const norm = v => String(v ?? '').replace(/\*/g, '').replace(/\s+/g, ' ').trim();
  const hi = aoa.findIndex(r => (r || []).some(c => XH.name.includes(norm(c))));
  if (hi < 0) throw new Error("We couldn’t find the “Name” column. Use the template from this page");
  const hdr = aoa[hi].map(norm), col = {};
  for (const k in XH) col[k] = hdr.findIndex(h => XH[k].includes(h));
  if (col.price < 0) throw new Error("We couldn’t find the “Price” column");
  const num = parseNum;
  const list = v => [...new Set(String(v ?? '').split(/[,،\n]/).map(x => x.trim()).filter(Boolean))];
  const AL = { ...Object.fromEntries(Object.entries(ALLERGENS).map(([k, v]) => [v, k])), ...Object.fromEntries(Object.entries(ALLERGENS).map(([k, v]) => [v.toLowerCase(), k])), nut: 'nuts', cashew: 'nuts', almond: 'nuts', pistachio: 'nuts', walnut: 'nuts', hazelnut: 'nuts', peanut: 'nuts', cheese: 'milk', butter: 'milk', dairy: 'milk', flour: 'wheat', gluten: 'wheat', eggs: 'egg', fish: 'seafood', shrimp: 'seafood', crab: 'seafood', 'مكسرات': 'nuts', 'حليب': 'milk', 'قمح': 'wheat', 'بيض': 'egg', 'سمسم': 'sesame', 'صويا': 'soy', 'كاجو': 'nuts', 'لوز': 'nuts', 'فستق': 'nuts', 'جوز': 'nuts', 'بندق': 'nuts', 'فول سوداني': 'nuts', 'لبن': 'milk', 'جبن': 'milk', 'زبدة': 'milk', 'طحين': 'wheat', 'جلوتين': 'wheat', 'سمك': 'seafood', 'روبيان': 'seafood', 'جمبري': 'seafood', 'سلطعون': 'seafood' };
  const have = new Set(PRODS.map(p => p.name.trim().toLowerCase())), seen = new Set();
  const kd = kindOf(S.category), out = [];
  aoa.slice(hi + 1).forEach((r, i) => {
    const g = k => col[k] >= 0 ? r[col[k]] : '';
    const name = norm(g('name')); if (!name && !String(g('price') ?? '').trim()) return;
    const e = [], w = [];
    const row = { name, price: num(g('price')), old_price: num(g('old')), description: norm(g('desc')) || null, section: norm(g('sec')) || null, ingredients: norm(g('ing')) || null, stock: num(g('stock')), prep_days: num(g('prep')) ?? 0 };
    const algs = list(g('alg')); row.allergens = algs.map(a => AL[a] || AL[a.toLowerCase()]).filter(Boolean); if (algs.length > row.allergens.length) w.push("Unknown allergens: " + algs.filter(a => !AL[a] && !AL[a.toLowerCase()]).join(", "));
    row.option_groups = [[g('o1'), g('v1')], [g('o2'), g('v2')]].map(([n, v]) => {
      const L = list(v), P2 = L.map(x => x.match(/^(.+?)\s*=\s*(.+)$/)); if (!P2.some(Boolean)) return { n: norm(n), v: L };
      return { n: norm(n), v: L.map((x, k) => P2[k] ? P2[k][1].trim() : x), p: Object.fromEntries(L.map((x, k) => P2[k] ? [P2[k][1].trim(), num(P2[k][2])] : [x, null])) };
    }).filter(x => x.n || x.v.length);
    const pgs = row.option_groups.filter(x => x.p);
    if (pgs.length > 1) e.push("Only one option can set the price"); else if (pgs.length) { const a = Object.values(pgs[0].p); if (a.some(x => !(x >= 0.01 && x <= 999999))) e.push("Enter a price for each choice, like: Small = 50, Large = 80"); else { row.price = Math.min(...a); row.old_price = null; } }
    if (!name) e.push("The name is missing"); else if (name.length > 80) e.push(`The name is too long (${name.length} characters, the limit is 80)`);
    if ((row.section || '').length > 40) e.push("The section is too long (limit 40 characters)"); if ((row.description || '').length > 600) e.push(`The description is too long (${row.description.length} characters, the limit is 600)`); if ((row.ingredients || '').length > 600) e.push(`${exFor(S.category).ingL} is too long (limit 600 characters)`);
    if (row.option_groups.some(x => x.v.length > 12)) e.push("An option can have up to 12 choices"); if (row.option_groups.some(x => x.n.length > 30)) e.push("The option name is too long (limit 30 characters)");
    if (row.price == null) e.push("The price is missing"); else if (!(row.price >= 0.01)) e.push("The price must be a number above zero"); else if (row.price > 999999) e.push("The price is too high. Check it");
    if (row.old_price != null && (isNaN(row.old_price) || row.old_price <= (row.price || 0))) { row.old_price = null; }
    if (row.stock != null && (!Number.isInteger(row.stock) || row.stock < 0 || row.stock > 1e6)) e.push("The quantity must be a valid number");
    if (!Number.isInteger(row.prep_days) || row.prep_days < 0 || row.prep_days > 30) e.push("Preparation days from 0 to 30");
    if (row.option_groups.some(x => !x.n)) e.push("Enter the option name (such as Size)"); if (row.option_groups.some(x => !x.v.length)) e.push("Enter the option’s choices, separated by commas");
    const key = name.toLowerCase();
    let st = e.length ? 'err' : 'ok';
    if (st === 'ok' && XEX.includes(name)) { st = 'skip'; w.push("Example row from the template"); }
    else if (st === 'ok' && have.has(key)) { st = 'skip'; w.push("Already in your store"); }
    else if (st === 'ok' && seen.has(key)) { st = 'skip'; w.push("Repeated in the file"); }
    if (st === 'ok') { seen.add(key); if ((row.description || '').length < 20) w.push("The description is short"); if (kd !== 'other' && !row.ingredients) w.push(exFor(S.category).ingL + " missing"); }
    out.push({ n: hi + i + 2, row, st, e, w });
  });
  return out;
}
function importSheet() {
  const s = sheet("Upload products from Excel", `<div class="col" style="gap:12px">
<ol class="small" style="margin:0;padding-inline-start:20px;line-height:2">
<li>Download the template and write each product on its own row (required: name and price).</li>
<li>If the price depends on the size, write the choices like this: <b>Small = 50, Large = 80</b>.</li>
<li>Upload the file here, and you’ll see the products before they’re added.</li>
<li>Products are added as a <b>Draft</b>. Then add a photo to each product and turn on “Available to order”.</li></ol>
<a class="btn btn-l" href="/assets/templates/products-en.xlsx" download="souq-almasharie-products-template.xlsx">${ic('download', 18)} Download template</a>
<label class="btn btn-p" style="cursor:pointer">${ic('download', 18, 'style="transform:rotate(180deg)"')} Upload file<input type="file" id="xf" accept=".xlsx,.xls,.csv" hidden></label>
<div class="err" id="xe" role="alert"></div><div id="xp"></div></div>`, { wide: true });
  $('#xf', s.body).onchange = async ev => {
    const f = ev.target.files[0]; if (!f) return; $('#xe', s.body).textContent = ''; $('#xp', s.body).innerHTML = '<div class="sk" style="height:120px"></div>';
    let R;
    try {
      if (f.size > 5e6) throw new Error("The file is too large. The limit is 5 MB");
      const X = await loadXLSX(); const wb = X.read(await f.arrayBuffer(), { type: 'array' });
      const ws = (wb.Sheets['Products'] || wb.Sheets["Products"]) || wb.Sheets[wb.SheetNames[0]];
      R = parseRows(X.utils.sheet_to_json(ws, { header: 1, defval: '', raw: true }));
      if (!R.length) throw new Error("The file is empty. Write your products under the headings");
      if (R.length > 200) throw new Error("The limit is 200 products per file. Split it into more than one file");
    } catch (er) { $('#xp', s.body).innerHTML = ''; $('#xe', s.body).textContent = er.message || errMsg(er); ev.target.value = ''; return; }
    const ok = R.filter(r => r.st === 'ok'), bad = R.filter(r => r.st === 'err'), sk = R.filter(r => r.st === 'skip');
    const B = { ok: ["will be added", 'b-ok'], err: ["Has a mistake", 'b-bad'], skip: ["won’t be added", 'b-new'] };
    $('#xp', s.body).innerHTML = `<div class="note ${bad.length ? 'n-warn' : 'n-gold'} small"><b>Ready to add: ${countAr(ok.length, 'منتج')}</b>${bad.length ? ` · with mistakes: ${bad.length} (fix them in the file and upload it again)` : ''}${sk.length ? ` · won’t be added: ${sk.length}` : ''}</div>
<div style="max-height:46vh;overflow:auto;margin-top:10px;border:1px solid var(--line);border-radius:12px"><table class="small" style="width:100%;border-collapse:collapse">
<thead><tr style="position:sticky;top:0;background:var(--sand)"><th style="padding:8px;text-align:start">Row</th><th style="text-align:start">Product</th><th style="text-align:start">Price</th><th style="text-align:start">Status</th></tr></thead><tbody>
${R.map(r => `<tr style="border-top:1px solid var(--line)"><td class="num" style="padding:8px">${r.n}</td><td><b>${esc(r.row.name || '—')}</b>${r.row.option_groups.length ? `<div class="tiny muted">${r.row.option_groups.map(g => esc(g.n) + ': ' + g.v.map(v => esc(v) + (g.p ? ` (${esc(g.p[v] ?? "?")})` : '')).join(", ")).join(' · ')}</div>` : ''}${[...r.e, ...r.w].length ? `<div class="tiny" style="color:${r.e.length ? 'var(--bad)' : '#8A6510'}">${[...r.e, ...r.w].map(esc).join(", ")}</div>` : ''}</td><td class="num">${r.row.price != null && !isNaN(r.row.price) ? money(r.row.price) : '—'}</td><td><span class="badge ${B[r.st][1]}">${B[r.st][0]}</span></td></tr>`).join('')}
</tbody></table></div>
${ok.length ? `<button class="btn btn-p btn-block" id="xgo" style="margin-top:12px">Add ${countAr(ok.length, 'منتج')} as draft</button>` : ''}`;
    const go = $('#xgo', s.body); if (go) go.onclick = async () => {
      busy(go, true, "Adding products…");
      const rows = ok.map((r, k) => ({ ...r.row, store_id: S.id, images: [], is_available: false, option_name: null, option_values: [], category: null, sort: PRODS.length + k }));
      let done = 0; const fails = [];
      for (let i = 0; i < rows.length && !fails.stop; i += 50) {
        const part = rows.slice(i, i + 50), { error } = await sb.from('products').insert(part);
        if (!error) { done += part.length; continue; }

        for (let k = 0; k < part.length; k++) {
          const { error: e1 } = await sb.from('products').insert(part[k]);
          if (e1) { fails.push([ok[i + k].n, part[k].name, errMsg(e1)]); if (/Failed to fetch|plan_limit/.test(e1.message)) { fails.stop = true; break; } } else done++;
        }
      }
      if (fails.length) { busy(go, false); go.remove(); $('#xp', s.body).insertAdjacentHTML('afterbegin', `<div class="note n-bad small" id="xfail" style="margin-bottom:10px"><b>${countAr(done, 'منتج')} added, ${fails.length} not added:</b>${fails.map(x => `<br>Row ${x[0]} (${esc(x[1])}): ${esc(x[2])}`).join('')}${fails.stop ? "<br>We stopped here, and the rest weren’t added." : ''}<br>Fix them in the file and upload it again. Products already added won’t repeat.</div>`); $('#xfail', s.body).scrollIntoView({ block: 'center' }); return vProducts(); }
      s.close(); toast(`${countAr(rows.length, 'منتج')} added as draft. Now add photos and turn them on`); vProducts();
    };
  };
}


const EN_COL = { name: 'name_en', tagline: 'tagline_en', description: 'description_en' };   // قبل تحديث 59 كانت أعمدة بروحها
const enOn = k => (EN_COL[k] ? 'name_en' : 'en') in S;

let AE = null; loadAuto().then(d => AE = d);
const autoOf = (o, k) => {
  if (!AE || !o?.id) return ''; const e = o === S ? AE.s[S.id] : AE.p[o.id], i = k.indexOf(':');
  return !e ? '' : i > 0 ? autoWord(e, k.slice(0, i), k.slice(i + 1)) : k === 'loc_note' ? autoText(e, 'note', LOC?.note) : autoText(e, k, o[k]);
};
const autoNo = (o, k) => {
  if (!AE || !o?.id) return false; const e = o === S ? AE.s[S.id] : AE.p[o.id], i = k.indexOf(':');
  return i > 0 ? autoFail(e, k.slice(0, i), '', k.slice(i + 1)) : k === 'loc_note' ? autoFail(e, 'note', LOC?.note) : autoFail(e, k, o[k]);
};
document.addEventListener('click', e => { const b = e.target.closest?.('[data-euse]'), x = b && document.getElementById(b.dataset.euse); if (!x) return; e.preventDefault(); x.value = x.placeholder; x.dispatchEvent(new Event('input', { bubbles: true })); b.remove(); x.focus(); });
const enTag = (o, k) => (o?.en_auto || []).includes(k) ? " <span class=\"badge b-gold\" data-eauto>Automatic translation</span>" : '';
const enF = (o, k, label, max, { id = 'en_' + k, val = EN_COL[k] ? o?.[EN_COL[k]] : o?.en?.[k], area = false, ph = '' } = {}) => {
  if (!enOn(k)) return '';
  const au = val ? '' : autoOf(o, k), pl = au || ph, at = `id="${id}" data-ek="${esc(k)}" dir="ltr" lang="en" maxlength="${max}"${pl ? ` placeholder="${esc(pl)}"` : ''}`;
  return `<div class="field" style="margin:0"><label class="label" for="${id}">${label}${au ? " <span class=\"badge b-gold\" data-eauto>Automatic translation</span>" : !val && autoNo(o, k) ? " <span class=\"badge b-warn\" data-eno>We couldn’t translate this. Please write it yourself</span>" : enTag(o, k)}</label>${au ? `<button type="button" class="link small" data-euse="${id}" style="align-self:flex-start;min-height:28px">Edit the translation</button>` : ''}${area ? `<textarea class="textarea" ${at} style="min-height:70px">${esc(val || '')}</textarea>` : `<input class="input" ${at} value="${esc(val || '')}">`}</div>`;
};
const enBox = inner => inner.trim() ? `<details class="card pad enb"><summary class="small" style="cursor:pointer;min-height:32px;display:list-item;align-content:center"><b>Text in English</b> <span class="muted">(optional)</span></summary><div class="col" style="gap:10px;margin-top:10px"><span class="hint">Shown to people using the site in English. We translate empty boxes automatically, and anything you write is used instead.</span>${inner}</div></details>` : '';

const enMap = (el, o, g, words, map, title, max = 60) => {
  if (!el || !enOn(g)) return;
  const W = [...new Set(words)].filter(w => /[\u0621-\u064A]/.test(w)), sig = JSON.stringify(W); if (el.dataset.sig === sig) return;
  el.dataset.sig = sig; el.innerHTML = W.length ? `<b class="small">${title}</b><div class="g sm-2" style="gap:10px">${W.map((w, i) => enF(o, `${g}:${w}`, esc(w), max, { id: `en_${g}${i}`, val: map[w] })).join('')}</div>` : '';
  $$('[data-ek]', el).forEach(x => x.oninput = () => map[x.dataset.ek.slice(g.length + 1)] = x.value);
};

function readEn(root, o) {
  const F = $$('[data-ek]', root), row = {}; if (!F.length && !$('[data-eg]', root)) return row;
  const en = { ...(o?.en || {}) }; let auto = [...(o?.en_auto || [])];
  $$('[data-eg]', root).forEach(e => { const g = e.dataset.eg, K = new Set($$('[data-ek]', e).map(x => x.dataset.ek)); en[g] = {}; auto = auto.filter(k => !k.startsWith(g + ':') || K.has(k)); });
  F.forEach(x => {
    const k = x.dataset.ek, v = x.value.trim(), i = k.indexOf(':'), g = i > 0 ? k.slice(0, i) : null, w = k.slice(i + 1);
    const was = k === 'loc_note' ? LOC?.note_en : EN_COL[k] ? o?.[EN_COL[k]] : g ? o?.en?.[g]?.[w] : o?.en?.[k];
    if (v !== (was || '')) auto = auto.filter(z => z !== k);
    if (k === 'loc_note') return;   // مع الموقع في جدوله، لأنه يمكن يكون مخفي عن الزوار
    if (EN_COL[k]) row[EN_COL[k]] = v || null; else if (g) { if (v) en[g][w] = v; } else if (v) en[k] = v; else delete en[k];
  });
  for (const g of ['opts', 'co']) if (en[g] && !Object.keys(en[g]).length) delete en[g];
  return enOn('en') ? { ...row, en, en_auto: auto } : row;
}

async function staleEn(root, o, row) {
  if (!o) return true;
  const t = x => String(x ?? '').replace(/\r/g, '').trim(), loc = k => k === 'loc_note';
  const L = $$('[data-ek]', root).filter(x => {
    const k = x.dataset.ek; if (k.includes(':')) return false;
    const was = t(loc(k) ? LOC?.note_en : EN_COL[k] ? o[EN_COL[k]] : o.en?.[k]); if (!was || t(x.value) !== was) return false;
    const a = t(loc(k) ? $('#ln').value : row[k]); if (a === t(loc(k) ? LOC?.note : o[k])) return false;
    if (!a) x.value = ''; return !!a;   // العربي انمسح: الإنجليزي ينمسح معه
  });
  if (L.length) {
    const c = await new Promise(res => {
      const s = sheet("The English text is out of date", `<div class="col" style="gap:12px" id="stEn"><p style="margin:0;line-height:1.8">You changed the Arabic, but the English is still the old text in: <b>${L.map(x => esc($(`label[for="${x.id}"]`, root).firstChild.textContent.trim())).join(", ")}</b></p>${L.some(x => x.dataset.ek === 'ingredients') ? "<div class=\"note n-warn small\">People using the site in English will see the old ingredients, which is risky for anyone with an allergy.</div>" : ''}
<button type="button" class="btn btn-p btn-block" data-st="new">Remove the old text and translate it for me</button><button type="button" class="btn btn-l btn-block" data-st="edit">I’ll edit it myself</button><button type="button" class="btn btn-l btn-block" data-st="keep">The English is still right, keep it</button></div>`, { onClose: () => res('edit') });
      $$('[data-st]', s.body).forEach(b => b.onclick = () => { res(b.dataset.st); s.close(); });
    });
    if (c === 'edit') { const d = L[0].closest('details'); if (d) d.open = true; L[0].scrollIntoView({ block: 'center' }); L[0].focus(); return false; }
    if (c === 'new') L.forEach(x => x.value = '');
  }
  Object.assign(row, readEn(root, o)); return true;
}
function editProduct(p, turnOn = false) {
  const isNew = !p;
  let pcat = p?.category || S.category;
  const kd = () => kindOf(pcat), ex = () => EX[kd()];
  const food = FOOD_CATS.includes(S.category);
  let stock0 = p?.stock;
  let groups = optGroups(p).map(g => ({ n: g.n, v: g.v.join(", "), on: !!g.p, p: { ...(g.p || {}) } }));
  const vals = g => [...new Set(g.v.split(/[,،\n]/).map(x => x.trim()).filter(Boolean))].slice(0, 12);
  let imgs = p ? [...p.images] : [];
  const added = [];
  const sections = [...new Set(PRODS.map(x => x.section).filter(Boolean))];
  const s = sheet(isNew ? "New product" : "Edit product", `<form id="pf" class="col" novalidate>
  <div class="field"><span class="label">Photos <span class="muted small">(up to 6, the first is the main one)</span></span><div class="thumbs" id="th"></div>
    <input type="file" id="pfile" accept="image/*" multiple hidden><span class="hint" id="upst">Compressed automatically: clear on mobile and computer, and light.</span></div>
  <div class="field"><label class="label" for="pn">Product name <span style="color:var(--bad)">*</span></label><input class="input" id="pn" maxlength="80" required value="${esc(p?.name || '')}"></div>
  <div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="pp">Price (AED) <span style="color:var(--bad)">*</span></label><input class="input" id="pp" inputmode="decimal" value="${p?.price ?? ''}" placeholder="E.g. 45"><span class="hint" id="ppH" hidden>The lowest price among the product’s choices. Customers see “from”.</span></div>
  <div class="field"><label class="label" for="po">Price before discount</label><input class="input" id="po" inputmode="decimal" value="${p?.old_price ?? ''}" placeholder="Optional"></div></div>
  <div class="field"><label class="label" for="ps">Section</label><input class="input" id="ps" list="secl" maxlength="40" value="${esc(p?.section || '')}" placeholder="${esc(ex().sec)}"><datalist id="secl">${sections.map(x => `<option value="${esc(x)}">`).join('')}</datalist></div>
  <div class="field"><label class="label" for="pcat">Appears in the market under</label><select class="select" id="pcat"><option value="">Same category as the store (${esc(CATS.find(c => c.slug === S.category)?.name || '')})</option>${CATS.filter(c => c.slug !== S.category).map(c => `<option value="${c.slug}" ${p?.category === c.slug ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select><span class="hint">E.g. a cake in a restaurant: choose “Sweets” so it appears to customers looking for sweets.</span></div>
  <div class="field"><label class="label" for="pd">Description <span style="color:var(--bad)">*</span></label><textarea class="textarea" id="pd" maxlength="600" placeholder="${esc(ex().desc)}">${esc(p?.description || '')}</textarea></div>
  <div class="card pad col" id="ingBox" style="gap:10px;background:#FFFBF2;border-color:#F1DEB0"></div>
  <div class="card pad col" style="gap:10px"><div><b class="h3" style="font-size:15px">Product options <span class="small muted" style="font-weight:400">(optional)</span></b><p class="tiny muted" style="margin:4px 0 0">Each option has its own choices, and the customer picks one from each. For example: <b>Size</b> (small, medium, large) and <b>Flavour</b> (spicy, mild).</p></div>
    <div class="col" id="ogs" style="gap:10px"></div>
    <button type="button" class="btn btn-l btn-sm" id="ogAdd" style="align-self:flex-start">${ic('plus', 16)} <span id="ogAddT"></span></button></div>
  ${enBox(enF(p, 'name', "Product name", 80, { id: 'pnE', ph: 'Chocolate cake' }) + enF(p, 'description', "Description", 600, { id: 'pdE', area: true }) + enF(p, 'section', "Section", 60) + enF(p, 'ingredients', "Ingredients or materials", 900, { area: true }) + (enOn('opts') ? '<div class="col" style="gap:8px" id="enOg" data-eg="opts"></div>' : ''))}
  <div class="g sm-2" style="gap:10px">
    <div class="field"><label class="label" for="ppd">Needs preparation time</label><select class="select" id="ppd">${[0, 1, 2, 3, 5, 7, 14].map(d => `<option value="${d}" ${(p?.prep_days || 0) === d ? 'selected' : ''}>${d ? `${d} ${d === 1 ? "day" : "days"} ahead` : "No, available the same day"}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="pst">Quantity in stock</label><input class="input" id="pst" inputmode="numeric" value="${p?.stock ?? ''}" placeholder="Empty = no limit"><span class="hint">Goes down automatically with every order, and goes back up if it’s cancelled.</span></div></div>
  ${p?.blocked_reason ? `<div class="note n-bad small">${ic('alert', 14)} The Souq team hid this product: ${esc(p.blocked_reason)}. Edit it, then contact support to bring it back.</div>` : ''}<label class="switch"><input type="checkbox" id="pa" ${p?.blocked_reason ? 'disabled' : ''} ${!p?.blocked_reason && (!p || p.is_available || turnOn) ? 'checked' : ''}><span class="tr"></span><span>Available to order</span></label>
  <div class="err" id="perr" role="alert"></div>
  <div class="row" style="gap:8px"><button class="btn btn-p grow" id="psave">${isNew ? "Add product" : "Save changes"}</button>${isNew ? '' : `<button type="button" class="btn btn-bad" id="pdel" aria-label="Delete product">${ic('trash', 18)}</button>`}</div>
</form>`, { onClose: () => { closed = true; if (!saved) added.forEach(removeImage); } });
  let saved = false, uploading = 0, closed = false;
  if (turnOn) $('#perr', s.body).textContent = "Missing: " + missingInfo(p, pcat).join(", ") + ". Complete them and save, and customers will see the product.";
  const drawT = () => {
    $('#th', s.body).innerHTML = imgs.map((u, i) => `<div class="t"><img src="${esc(thumb(u))}" alt="" onerror="this.onerror=null;this.src='${esc(u)}'">${i ? `<button type="button" data-main="${i}" title="Make it the main photo" style="right:auto;left:3px;font-size:11px">★</button>` : "<span class=\"badge b-feat\" style=\"position:absolute;bottom:3px;right:3px;font-size:11px;padding:1px 6px\">Main</span>"}<button type="button" data-rm="${i}" aria-label="Delete photo">×</button></div>`).join('')
      + (imgs.length < 6 ? `<button type="button" class="t add" id="addImg">${ic('image', 22)}<span>${uploading ? "Uploading…" : "Add photo"}</span></button>` : '');
    const a = $('#addImg', s.body); if (a) a.onclick = () => $('#pfile', s.body).click();
    $$('[data-rm]', s.body).forEach(b => b.onclick = () => { imgs.splice(+b.dataset.rm, 1); drawT(); });
    $$('[data-main]', s.body).forEach(b => b.onclick = () => { const [x] = imgs.splice(+b.dataset.main, 1); imgs.unshift(x); drawT(); });
  };
  drawT();
  let ingV = p?.ingredients || '', algV = [...(p?.allergens || [])];
  const drawIng = () => {
    const k = kd(), e = ex(), need = k !== 'other', alg = k === 'food' || k === 'care';
    $('#ingBox', s.body).innerHTML = `<b class="h3" style="font-size:15px">${ic('alert', 16)} ${e.ingL}${alg ? " and allergens" : ''} ${need ? "<span class=\"badge b-warn\">required</span>" : "<span class=\"small muted\">(optional)</span>"}</b>
    <div class="field"><label class="label" for="pi">${e.ingL}</label><textarea class="textarea" id="pi" maxlength="600" style="min-height:70px" placeholder="${esc(e.ing || "Write any details that help the customer")}">${esc(ingV)}</textarea></div>
    ${alg ? `<div class="field"><span class="label">Contains</span><div class="row wrapx" style="gap:8px">${Object.entries(ALLERGENS).map(([k, l]) => `<label class="chip" style="cursor:pointer"><input type="checkbox" value="${k}" data-alg ${algV.includes(k) ? 'checked' : ''} style="accent-color:var(--g)"> ${l}</label>`).join('')}</div></div>` : ''}`;
    $('#pi', s.body).oninput = e2 => ingV = e2.target.value;
    $$('[data-alg]', s.body).forEach(c => c.onchange = () => algV = $$('[data-alg]:checked', s.body).map(x => x.value));
  };
  const OE = { ...(p?.en?.opts || {}) }, drawEn = () => enMap($('#enOg', s.body), p, 'opts', groups.flatMap(g => [g.n.trim(), ...vals(g)]), OE, "Product options");

  const minP = () => { const g = groups.find(x => x.on); if (!g) return null; const a = vals(g).map(v => parseNum(g.p[v] ?? '')).filter(x => x >= 0.01); return a.length ? Math.min(...a) : null; };
  const syncP = () => {
    const on = groups.some(x => x.on), pp = $('#pp', s.body), po = $('#po', s.body); if (!pp) return;
    if (on) pp.value = minP() ?? ''; pp.readOnly = on; po.disabled = on; pp.style.background = on ? 'var(--cream)' : ''; if (on) po.value = '';
    $('#ppH', s.body).hidden = !on;
  };
  const drawPr = () => {
    const onI = groups.findIndex(x => x.on);
    groups.forEach((g, i) => {
      const b = $(`[data-ogp="${i}"]`, s.body); if (!b) return; const V2 = vals(g);
      if (!V2.length || (onI > -1 && onI !== i)) { b.innerHTML = ''; return; }
      b.innerHTML = `<label class="switch small"><input type="checkbox" data-ogon="${i}" ${g.on ? 'checked' : ''}><span class="tr"></span><span>The price depends on the choice</span></label>
${g.on ? `<div class="g sm-2" style="gap:8px">${V2.map((v, k) => `<div class="field" style="margin:0"><label class="label" for="ogp${i}_${k}">Price of “${esc(v)}” (AED)</label><input class="input" id="ogp${i}_${k}" data-ogpv="${esc(v)}" inputmode="decimal" value="${esc(g.p[v] ?? '')}" placeholder="E.g. ${45 + k * 20}"></div>`).join('')}</div>` : ''}`;
      $('[data-ogon]', b).onchange = e => { g.on = e.target.checked; if (g.on) { const v0 = $('#pp', s.body).value; vals(g).forEach(v => g.p[v] ??= v0); } drawPr(); };
      $$('[data-ogpv]', b).forEach(x => x.oninput = () => { g.p[x.dataset.ogpv] = x.value; syncP(); });
    });
    syncP(); drawEn();
  };
  const drawOg = () => {
    const e = ex();
    $('#ogs', s.body).innerHTML = groups.map((g, i) => `<div class="card col" style="padding:10px;gap:8px;background:var(--cream)">
<div class="row" style="gap:8px;align-items:flex-end"><div class="field grow" style="margin:0"><label class="label" for="ogn${i}">Option ${i + 1} name</label><input class="input" id="ogn${i}" data-ogn="${i}" maxlength="30" value="${esc(g.n)}" placeholder="E.g. ${esc((e.g[i] || e.g[0])[0])}"></div>
<button type="button" class="ibtn" data-ogx="${i}" aria-label="Remove option ${i + 1}">${ic('trash', 18)}</button></div>
<div class="field" style="margin:0"><label class="label" for="ogv${i}">Choices <span class="tiny muted" style="font-weight:400">(separate them with commas)</span></label><input class="input" id="ogv${i}" data-ogv="${i}" value="${esc(g.v)}" placeholder="E.g. ${esc((e.g[i] || e.g[0])[1])}"></div><div data-ogp="${i}" class="col" style="gap:8px"></div></div>`).join('');
    drawPr();
    $('#ogAdd', s.body).hidden = groups.length >= 4;
    $('#ogAddT', s.body).textContent = groups.length ? `Add another option (such as ${(e.g[1] || e.g[0])[0]})` : `Add an option (such as ${e.g[0][0]})`;
    $$('[data-ogn]', s.body).forEach(x => x.oninput = () => { groups[+x.dataset.ogn].n = x.value; drawEn(); });
    $$('[data-ogv]', s.body).forEach(x => x.oninput = () => { groups[+x.dataset.ogv].v = x.value; drawPr(); });
    $$('[data-ogx]', s.body).forEach(x => x.onclick = () => { groups.splice(+x.dataset.ogx, 1); drawOg(); });
  };
  $('#ogAdd', s.body).onclick = () => { groups.push({ n: '', v: '', on: false, p: {} }); drawOg(); $(`#ogn${groups.length - 1}`, s.body)?.focus(); };
  $('#pcat', s.body).onchange = e2 => { pcat = e2.target.value || S.category; drawIng(); drawOg(); $('#pd', s.body).placeholder = ex().desc; $('#ps', s.body).placeholder = ex().sec; };
  drawIng(); drawOg();
  $('#pfile', s.body).onchange = async e => {
    const all = [...e.target.files], files = all.slice(0, 6 - imgs.length); e.target.value = '';
    if (all.length > files.length) toast(`The limit is 6 photos per product, so we took the first ${files.length}`, true);
    for (const f of files) {
      if (closed) return;
      uploading++; drawT(); $('#upst', s.body).textContent = "Compressing and uploading the photo…";
      try { const u = await uploadImage(S.id, f); if (closed) return removeImage(u); imgs.push(u); added.push(u); }
      catch (er) { if (closed) return; toast(errMsg(er), true); }
      uploading--; drawT();
    }
    $('#upst', s.body).textContent = "Compressed automatically: clear on mobile and computer, and light.";
  };
  const num = parseNum;
  $('#pf', s.body).onsubmit = async ev => {
    ev.preventDefault();
    if (uploading) return toast("Wait until the photos finish", true);
    const og = groups.map(g => ({ n: g.n.trim(), v: vals(g), ...(g.on ? { p: Object.fromEntries(vals(g).map(v => [v, num(g.p[v] ?? '')])) } : {}) })).filter(g => g.n || g.v.length);
    const pg = og.find(g => g.p), badP = pg && pg.v.find(v => !(pg.p[v] >= 0.01 && pg.p[v] <= 999999));
    const row = {
      name: $('#pn', s.body).value.trim(), price: pg && !badP ? Math.min(...Object.values(pg.p)) : num($('#pp', s.body).value), old_price: num($('#po', s.body).value), section: $('#ps', s.body).value.trim() || null,
      description: $('#pd', s.body).value.trim() || null, is_available: $('#pa', s.body).checked, images: imgs,
      ingredients: ingV.trim() || null, allergens: (kd() === 'food' || kd() === 'care') ? algV : [],
      option_groups: og, option_name: null, option_values: [],
      ...readEn(s.body, p),
      prep_days: +$('#ppd', s.body).value, stock: num($('#pst', s.body).value), category: $('#pcat', s.body).value || null
    };
    const miss = row.is_available ? missingInfo(row, pcat) : [];
    const er = !row.name ? "Enter the product name" : (row.price != null && !(row.price >= 0.01)) ? "The price must be a number above zero, such as 45 or 1200"
      : row.price > 999999 ? "The price is too high. Check it"
      : (row.old_price != null && (isNaN(row.old_price) || row.old_price < 0)) ? "The price before discount must be a number"
      : (row.stock != null && (!Number.isInteger(row.stock) || row.stock < 0 || row.stock > 1e6)) ? "The quantity must be a valid number"
      : og.some(g => !g.n) ? "Enter a name for each option (such as Size)" : og.some(g => !g.v.length) ? `Enter the choices for “${og.find(g => !g.v.length).n}”, separated by commas`
      : badP ? `Enter the price of “${badP}”, a number above zero`
      : miss.length ? `To show the product to customers, add: ${miss.join(", ")}. Or untick “Available to order” and finish it later.` : '';
    if (er) { $('#perr', s.body).textContent = er; $('#perr', s.body).scrollIntoView({ block: 'center' }); return; }
    if (row.old_price != null && (row.price == null || row.old_price <= row.price)) row.old_price = null;
    const b = ev.submitter; if (!await staleEn(s.body, p, row)) return; busy(b, true);

    if (!isNew) {
      if (row.stock === (stock0 ?? null)) delete row.stock;
      else {
        const { data: now, error } = await sb.from('products').select('stock').eq('id', p.id).maybeSingle();
        if (error || !now) { busy(b, false); return $('#perr', s.body).textContent = error ? errMsg(error) : "The product was deleted"; }
        if ((now.stock ?? null) !== (stock0 ?? null)) { busy(b, false); const was = stock0 ?? "no limit", cur = now.stock ?? "no limit"; stock0 = now.stock; $('#pst', s.body).focus(); return $('#perr', s.body).textContent = `The quantity changed while you were editing: it was ${was} and is now ${cur} (some may have sold). Check the quantity and save again.`; }
      }
    }
    const res = isNew ? await sb.from('products').insert({ ...row, store_id: S.id, sort: PRODS.length }) : await sb.from('products').update(row).eq('id', p.id);
    busy(b, false);
    if (res.error) return $('#perr', s.body).textContent = errMsg(res.error);
    saved = true;
    if (p) p.images.filter(u => !imgs.includes(u)).forEach(removeImage);
    s.close(); toast(isNew ? "Product added" : "Changes saved"); vProducts();
  };
  const d = $('#pdel', s.body); if (d) d.onclick = async () => {
    if (!await confirmBox(`Delete “${p.name}”? You can’t bring it back.`, "Delete", true)) return;
    const { error } = await sb.from('products').delete().eq('id', p.id);
    if (error) return toast(errMsg(error), true);
    saved = true; p.images.forEach(removeImage); added.forEach(removeImage); s.close(); toast("Product deleted"); vProducts();
  };
}

async function vStore() {
  const f = (id, label, val, attrs = '', hint = '') => `<div class="field"><label class="label" for="${id}">${label}</label><input class="input" id="${id}" value="${esc(val || '')}" ${attrs}>${hint ? `<span class="hint">${hint}</span>` : ''}</div>`;
  $('#view').innerHTML = `${H("Store details", "This is what customers see on your page")}${storeTabs('store')}
<form id="sf" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:12px"><b class="h3">Photos</b>
  <div class="row" style="gap:14px;align-items:flex-end">
    <div class="col" style="gap:6px;align-items:center"><span id="lgPrev" style="width:84px;height:84px;border-radius:50%;background:var(--g);color:var(--gold);overflow:hidden;display:flex;align-items:center;justify-content:center;font-size:30px;font-weight:800"></span><button type="button" class="btn btn-l btn-sm" id="lgBtn">Logo</button></div>
    <div class="grow col" style="gap:6px"><div id="cvPrev" style="aspect-ratio:16/7;border-radius:12px;background:var(--sand);overflow:hidden;display:flex;align-items:center;justify-content:center;color:var(--mute)" class="small"></div><button type="button" class="btn btn-l btn-sm" id="cvBtn" style="align-self:flex-start">Cover photo</button></div>
  </div><input type="file" id="lgF" accept="image/*" hidden><input type="file" id="cvF" accept="image/*" hidden>
  <span class="hint">The logo is cropped to a square, and the cover appears wide at the top of your page. Photos are compressed automatically.</span></div>
<div class="card pad col" style="gap:12px"><b class="h3">Information</b>
  ${f('sn', "Business name", S.name, 'maxlength="60" required')}
  <div class="field"><label class="label" for="sl">Your store link</label><div class="row" style="gap:0;direction:ltr"><span class="small muted" style="padding:0 10px;white-space:nowrap;border:1px solid var(--line2);border-right:0;border-radius:12px 0 0 12px;min-height:48px;display:flex;align-items:center;background:var(--cream)">store/</span><input class="input" id="sl" value="${esc(S.slug)}" style="border-radius:0 12px 12px 0;text-align:left" maxlength="40" pattern="[a-z0-9-]+"></div><span class="hint">Only lowercase English letters, numbers and hyphens (-). E.g. um-salem. If you change it, the old link and any printed QR keep working.</span></div>
  ${f('st', "Short description (shown under the name)", S.tagline, 'maxlength="120"')}
  <div class="field"><label class="label" for="sa">About the store</label><textarea class="textarea" id="sa" maxlength="1500">${esc(S.about || '')}</textarea></div>
  <div class="g sm-2" style="gap:10px">
    <div class="field"><label class="label" for="sc">Category</label><select class="select" id="sc">${CATS.map(c => `<option value="${c.slug}" ${c.slug === S.category ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="se">Emirate</label><select class="select" id="se">${EMIRATES.map(e => `<option ${e === S.emirate ? 'selected' : ''}>${e}</option>`).join('')}</select></div></div>
  <div class="g sm-2" style="gap:10px">${f('sar', "Area", S.area, "maxlength=\"60\" placeholder=\"E.g. Al Khawaneej\"")}
    </div>
  ${enBox(enF(S, 'name', "Business name", 60, { id: 'snE' }) + enF(S, 'tagline', "Short description (shown under the name)", 120, { id: 'stE' }) + enF(S, 'about', "About the store", 2000, { area: true }) + enF(S, 'area', "Area", 80))}
</div>
<div class="card pad col" style="gap:12px"><b class="h3">Social</b><p class="small muted" style="margin:-6px 0 0;line-height:1.8">One is enough to take orders. Orders arrive in your dashboard, and these let customers contact you.</p>
  <div class="g sm-1 md-2" style="gap:10px">
  ${f('sw', "Order WhatsApp (the best way)", localPhone(S.whatsapp), 'inputmode="tel" dir="ltr" style="text-align:left" placeholder="05xxxxxxxx"')}
  ${f('sp', "Phone number (optional)", S.phone, 'inputmode="tel" dir="ltr" style="text-align:left"')}
  ${f('si', "Instagram", S.instagram, 'dir="ltr" style="text-align:left" placeholder="username"')}
  ${f('stt', "TikTok", S.tiktok, 'dir="ltr" style="text-align:left" placeholder="username"')}
  ${f('ssc', "Snapchat", S.snapchat, 'dir="ltr" style="text-align:left" placeholder="username"')}
  ${f('sweb', "Website", S.website, 'dir="ltr" style="text-align:left" placeholder="example.com"')}
  ${f('sem', "Public email (optional)", S.public_email, 'type="email" dir="ltr" style="text-align:left"', "Shown on your store page only if you fill it in.")}
  </div></div>
<div class="err" id="serr" role="alert"></div>
<div class="savebar"><button class="btn btn-p btn-block">Save changes</button></div>
</form>`;
  const prev = () => {
    $('#lgPrev').innerHTML = S.logo_url ? `<img src="${esc(S.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : initial(S.name);
    $('#cvPrev').innerHTML = S.cover_url ? `<img src="${esc(S.cover_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : "No cover";
  };
  prev();
  const up = (btn, inp, key, opts) => {
    $(btn).onclick = () => $(inp).click();
    $(inp).onchange = async e => {
      const file = e.target.files[0]; e.target.value = ''; if (!file) return;
      busy($(btn), true, "Uploading…");
      try {
        const url = await uploadImage(S.id, file, opts);
        const old = S[key];
        const { error } = await sb.from('stores').update({ [key]: url }).eq('id', S.id); if (error) throw error;
        S[key] = url; if (old) removeImage(old); prev(); hdr(); toast("Photo saved");
      } catch (er) { toast(errMsg(er), true); }
      busy($(btn), false);
    };
  };
  up('#lgBtn', '#lgF', 'logo_url', { folder: 'brand', max: 320, thumb: 0, square: true });
  up('#cvBtn', '#cvF', 'cover_url', { folder: 'brand', max: 1600, thumb: 640 });
  $('#sf').onsubmit = async ev => {
    ev.preventDefault();
    const v = id => $(id).value.trim();
    const wa = normPhone(v('#sw')), isUAE = wa.startsWith('971');

    const user = id => v(id).replace(/^(https?:\/\/)?(www\.|m\.|vm\.)?(instagram|tiktok|snapchat)\.com\/(add\/)?/i, '').replace(/[?#].*$/, '').replace(/\/.*$/, '').replace(/^@/, '').trim() || null;
    const web = v('#sweb'), mail = v('#sem');
    const row = { name: v('#sn'), slug: v('#sl').toLowerCase(), tagline: v('#st') || null, about: v('#sa') || null, category: v('#sc'), emirate: v('#se'), area: v('#sar') || null,
      whatsapp: wa || null, phone: v('#sp') || null, instagram: user('#si'),
      tiktok: user('#stt'), snapchat: user('#ssc'), website: web || null, public_email: mail || null, ...readEn($('#sf'), S) };
    const er = row.name.length < 2 ? "Enter the business name" : !/^[a-z0-9][a-z0-9-]{2,39}$/.test(row.slug) ? "The link must be 3 characters or more: lowercase English letters, numbers and hyphens only" : !CH.some(c => row[c]) ? "Add at least one contact channel: WhatsApp, Instagram or another" : wa && (isUAE ? !/^9715\d{8}$/.test(wa) : !/^[1-9]\d{10,14}$/.test(wa)) ? "The WhatsApp number isn’t valid. UAE numbers look like 0501234567, and others need the country code, like 00966…"
      : web && !/^(https?:\/\/)?([a-z0-9\u0600-\u06ff-]+\.)+[a-z\u0600-\u06ff]{2,}(:\d+)?([\/?#]\S*)?$/i.test(web) ? "The website isn’t valid. It should look like example.com" : mail && !/^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/.test(mail) ? "The public email isn’t valid" : '';
    if (er) return $('#serr').textContent = er;
    const b = ev.submitter; if (!await staleEn($('#sf'), S, row)) return; busy(b, true); $('#serr').textContent = '';
    const { data, error } = await sb.from('stores').update(row).eq('id', S.id).select().single();
    busy(b, false);
    if (error) return $('#serr').textContent = errMsg(error);
    DIRTY = false; S = data; hdr(); sessionStorage.removeItem('sq_role'); toast("Store details saved");
    $('#si').value = S.instagram || ''; $('#stt').value = S.tiktok || ''; $('#ssc').value = S.snapchat || ''; $('#sw').value = localPhone(S.whatsapp);
  };
}

const numIn = parseNum;
async function saveStore(btn, row, done = "Saved") {
  busy(btn, true); $('#oerr').textContent = '';
  const { data, error } = await sb.from('stores').update(row).eq('id', S.id).select().single();
  busy(btn, false);
  if (error) { $('#oerr').textContent = errMsg(error); return false; }
  DIRTY = false; S = data; hdr(); if (done) toast(done); return true;
}
const newZone = regions => ({ regions, fee: '', free: false, m: 'self', d: [0, 1, 2, 3, 4, 5, 6], f: '16:00', t: '20:00', co: '', a: 1, b: 2 });
async function vDelivery() {

  let Z = deliveryGroups(S).map(g => ({ ...newZone(g.regions), fee: g.fee || '', free: !g.fee, ...(!g.plan ? {} : g.plan.m === 'co' ? { m: 'co', co: g.plan.co || '', a: g.plan.a || 1, b: g.plan.b || g.plan.a || 1 } : { d: g.plan.d || [], f: g.plan.f || '', t: g.plan.t || '' }) }));
  if (!Z.length) Z = [{ ...newZone((S.delivery_emirates || []).filter(x => REGIONS.includes(x))), fee: S.fee_amount > 0 ? S.fee_amount : '', free: S.fee_amount === 0 }];
  $('#view').innerHTML = `${H("Pickup and delivery", "In the cart, the customer chooses pickup, or delivery with the price and day you set here")}
<form id="of" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:10px">
  <label class="switch"><input type="checkbox" id="pk" ${S.pickup ? 'checked' : ''}><span class="tr"></span><b class="h3">Pickup</b></label>
  <div class="field" id="pkBox" ${S.pickup ? '' : 'hidden'}><label class="label" for="pkn">Pickup times (optional)</label><input class="input" id="pkn" maxlength="160" value="${esc(S.pickup_note || '')}" placeholder="E.g. every day from 4 pm to 10 pm"></div>
</div>
<div class="card pad col" style="gap:12px">
  <label class="switch"><input type="checkbox" id="dv" ${S.delivers ? 'checked' : ''}><span class="tr"></span><b class="h3">Delivery</b></label>
  <div class="col" id="dvBox" style="gap:12px" ${S.delivers ? '' : 'hidden'}>
    <p class="small muted" style="margin:0;line-height:1.8">Don’t want to set a price? Leave the areas empty, and delivery is <b>Paid by customer</b>: they agree a price with you or send their own driver. Otherwise choose the areas with their price and days. Put areas with the same price in one entry, and if the price or day is different, add another entry.</p>
    <div class="col" id="zones" style="gap:12px"></div>
    <button type="button" class="btn btn-l" id="addZ">${ic('plus', 16)} Add an entry for areas with another price or day</button>
    <div class="g sm-2" style="gap:10px" id="leadBox"><div class="field"><label class="label" for="ld">How far ahead of the delivery day must customers order?</label><select class="select" id="ld">${[['0', "They can order for the same day"], ['1', "day"], ['2', "2 days"], ['3', "3 days"]].map(([v, l]) => `<option value="${v}" ${+v === (S.delivery_lead || 0) ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="lc">Latest hour to accept the order (optional)</label><input class="input" type="time" id="lc" value="${esc(S.delivery_cut || '')}"></div></div>
    <div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="fo">Free delivery on orders over (AED)</label><input class="input" id="fo" inputmode="decimal" value="${S.free_over ?? ''}" placeholder="Empty = none"></div>
    <div class="field"><label class="label" for="dn">Delivery note (optional)</label><input class="input" id="dn" maxlength="160" value="${esc(S.delivery_note || '')}" placeholder="E.g. we call half an hour before we arrive"></div></div>
  </div>
</div>
<div class="card pad col" style="gap:8px"><b class="h3">${ic('eye', 16)} This is what the customer sees</b><div id="dlvPrev" class="small muted"></div></div>
<div class="card pad col" style="gap:12px"><div class="row between"><b class="h3">Pickup location</b>${LOC ? "<span class=\"badge b-ok\">Set</span>" : "<span class=\"badge b-warn\">Not set</span>"}</div>
  <p class="small muted" style="margin:0">Only customers who chose pickup receive it, after you confirm their order. Tap the map or use your current location.</p>
  <div class="mapbox" id="pmap" style="height:280px"></div>
  <div class="row wrapx" style="gap:8px"><button type="button" class="btn btn-l btn-sm" id="myLoc">${ic('locate', 16)} Use my current location</button><span class="small muted num" id="coords" dir="ltr"></span></div>
  <div class="field"><label class="label" for="ln">Describe the place</label><input class="input" id="ln" maxlength="160" value="${esc(LOC?.note || '')}" placeholder="E.g. Villa 12, the brown gate beside the mosque"></div>
  <label class="switch"><input type="checkbox" id="lp" ${LOC?.is_public ? 'checked' : ''}><span class="tr"></span><span>Show the location to everyone on my store page</span></label>
  <span class="hint" style="margin-top:-6px">If you work from home, it’s better to keep it hidden.</span>
</div>
${enBox(enF(S, 'pickup_note', "Pickup times", 240) + enF(S, 'delivery_note', "Delivery note", 240) + ('en' in S ? enF(S, 'loc_note', "Describe the place", 240, { id: 'lnE', val: LOC?.note_en }) + '<div class="col" style="gap:8px" id="enCo" data-eg="co"></div>' : ''))}
<div class="err" id="oerr" role="alert"></div>
<div class="savebar"><button class="btn btn-p btn-block">Save</button></div>
</form>`;
  const CE = { ...(S.en?.co || {}) };
  const read = () => {
    const fees = {}, plan = {};
    Z.forEach(z => z.regions.forEach(rg => {
      fees[rg] = z.free ? 0 : numIn(z.fee) ?? 0;
      plan[rg] = z.m === 'co' ? { m: 'co', co: z.co.trim(), a: +z.a, b: Math.max(+z.a, +z.b) } : { m: 'self', d: [...z.d].sort(), ...(z.f && z.t ? { f: z.f, t: z.t } : {}) };
    }));
    const delivers = $('#dv').checked, some = delivers && Object.keys(fees).length > 0;
    return { pickup: $('#pk').checked, pickup_note: $('#pkn').value.trim() || null, courier_ok: false, delivers, delivery_fees: some ? fees : null, delivery_plan: some ? plan : null, fee_amount: null, delivery_fee: null,
      delivery_emirates: delivers ? [...new Set(Object.keys(fees).map(emirateOf))] : [], free_over: delivers ? numIn($('#fo').value) : null, delivery_note: delivers ? $('#dn').value.trim() || null : null,
      delivery_lead: +$('#ld').value, delivery_cut: $('#lc').value || null };
  };
  const prev = () => {
    const d = read(); enMap($('#enCo'), S, 'co', Z.filter(z => z.m === 'co').map(z => z.co.trim()), CE, "Courier companies"); $('#leadBox').hidden = !Z.some(z => z.m === 'self');
    $('#dlvPrev').innerHTML = d.delivers || d.pickup ? deliveryHtml(d).html : "Turn on pickup or choose a delivery area";
  };
  const draw = () => {

    const fe = document.activeElement?.closest?.('#zones') ? document.activeElement : null, fk = fe && ['rg', 'all', 'fr', 'm', 'day'].filter(k => fe.dataset[k] != null).map(k => `[data-${k}="${fe.dataset[k]}"]`).join('') + (fe.dataset.z != null ? `[data-z="${fe.dataset.z}"]` : '');
    $('#zones').innerHTML = Z.map((z, i) => {
      const taken = new Set(Z.flatMap((o, k) => k === i ? [] : o.regions));
      const pick = rg => `<label ${taken.has(rg) ? "title=\"Already in another entry\"" : ''}><input type="checkbox" data-z="${i}" data-rg="${rg}" ${z.regions.includes(rg) ? 'checked' : ''} ${taken.has(rg) ? 'disabled' : ''}>${regionName(rg)}</label>`;
      return `<div class="zone" data-zone="${i}"><div class="row between" style="gap:8px"><b>${z.regions.length ? esc(regionsText(z.regions)) : "New entry"}</b>${Z.length > 1 ? `<button type="button" class="ibtn" data-del="${i}" aria-label="Remove entry">${ic('trash', 17)}</button>` : ''}</div>
<div class="col" style="gap:8px"><div class="row between"><span class="label" style="margin:0">Areas</span><button type="button" class="link small" data-all="${i}">${z.regions.length + taken.size >= REGIONS.length ? "Remove all" : taken.size ? "Select the rest" : "All emirates"}</button></div>
<div class="col" style="gap:6px"><span class="tiny muted">Abu Dhabi emirate</span><div class="picks">${ABU.map(pick).join('')}</div><span class="tiny muted">Other emirates</span><div class="picks">${REGIONS.filter(x => !ABU.includes(x)).map(pick).join('')}</div></div></div>
<div class="field"><label class="label" for="zf${i}">Delivery price (AED)</label><div class="row" style="gap:12px"><input class="input" id="zf${i}" data-k="fee" data-z="${i}" inputmode="decimal" style="max-width:130px" value="${z.free ? '' : esc(z.fee)}" placeholder="E.g. 30" ${z.free ? 'disabled' : ''}><label class="check small"><input type="checkbox" data-fr="${i}" ${z.free ? 'checked' : ''}><span>Free</span></label></div></div>
<div class="field"><span class="label">How is it delivered?</span><div class="picks"><label><input type="radio" name="zm${i}" data-m="self" data-z="${i}" ${z.m === 'self' ? 'checked' : ''}>I deliver it myself</label><label><input type="radio" name="zm${i}" data-m="co" data-z="${i}" ${z.m === 'co' ? 'checked' : ''}>Courier company</label></div></div>
${z.m === 'self' ? `<div class="field"><span class="label">Delivery days (the customer picks one)</span><div class="picks">${[6, 0, 1, 2, 3, 4, 5].map(d => `<label><input type="checkbox" data-day="${d}" data-z="${i}" ${z.d.includes(d) ? 'checked' : ''}>${DAYS_AR[d]}</label>`).join('')}</div></div>
<div class="field"><span class="label">Delivery time (optional)</span><div class="row" style="gap:8px;align-items:center"><input class="input grow" type="time" data-k="f" data-z="${i}" value="${z.f}" aria-label="from" style="min-width:0"><span class="small muted">to</span><input class="input grow" type="time" data-k="t" data-z="${i}" value="${z.t}" aria-label="to" style="min-width:0"></div></div>`
      : `<div class="field"><label class="label" for="zc${i}">Courier company name</label><input class="input" id="zc${i}" data-k="co" data-z="${i}" maxlength="40" value="${esc(z.co)}" placeholder="E.g. Aramex"></div>
<div class="field"><span class="label">Delivery time (working days)</span><div class="row" style="gap:8px;align-items:center"><span class="small muted">from</span><input class="input" data-k="a" data-z="${i}" type="number" min="1" max="30" value="${z.a}" aria-label="From day" style="max-width:90px"><span class="small muted">to</span><input class="input" data-k="b" data-z="${i}" type="number" min="1" max="30" value="${z.b}" aria-label="To day" style="max-width:90px"></div></div>
<span class="hint">The customer doesn’t choose a day, they see how long it takes. You enter the tracking number when you hand the order to the company.</span>`}</div>`;
    }).join('');
    $('#addZ').hidden = new Set(Z.flatMap(z => z.regions)).size >= REGIONS.length;
    $$('[data-rg]').forEach(c => c.onchange = () => { const z = Z[c.dataset.z]; z.regions = c.checked ? [...z.regions, c.dataset.rg] : z.regions.filter(x => x !== c.dataset.rg); draw(); });
    $$('[data-all]').forEach(b => b.onclick = () => { const i = +b.dataset.all, taken = Z.flatMap((o, k) => k === i ? [] : o.regions); Z[i].regions = Z[i].regions.length + taken.length >= REGIONS.length ? [] : REGIONS.filter(x => !taken.includes(x)); draw(); });
    $$('[data-del]').forEach(b => b.onclick = () => { Z.splice(+b.dataset.del, 1); draw(); });
    $$('[data-fr]').forEach(c => c.onchange = () => { Z[c.dataset.fr].free = c.checked; draw(); });
    $$('[data-m]').forEach(c => c.onchange = () => { Z[c.dataset.z].m = c.dataset.m; draw(); });
    $$('[data-day]').forEach(c => c.onchange = () => { const z = Z[c.dataset.z], d = +c.dataset.day; z.d = c.checked ? [...z.d, d] : z.d.filter(x => x !== d); prev(); });
    $$('[data-k]').forEach(c => c.oninput = () => { Z[c.dataset.z][c.dataset.k] = c.value; prev(); });
    prev(); if (fk) $('#zones ' + fk)?.focus({ preventScroll: true });
  };
  draw();
  $('#addZ').onclick = () => { Z.push(newZone([])); draw(); $(`[data-zone="${Z.length - 1}"]`).scrollIntoView({ behavior: 'smooth', block: 'center' }); };
  $('#dv').onchange = e => { $('#dvBox').hidden = !e.target.checked; prev(); };
  $('#pk').onchange = e => { $('#pkBox').hidden = !e.target.checked; prev(); };
  ['#pkn', '#fo', '#dn', '#ld', '#lc'].forEach(k => $(k).addEventListener('input', prev));
  let lat = LOC?.lat ?? null, lng = LOC?.lng ?? null, picker;
  const showC = () => { const c = $('#coords'); if (c) c.textContent = lat != null ? `${(+lat).toFixed(5)}, ${(+lng).toFixed(5)}` : ''; };
  showC();
  pickMap($('#pmap'), lat, lng, (a, b) => { lat = a; lng = b; showC(); }).then(p => picker = p).catch(() => { const m = $('#pmap'); if (m) m.innerHTML = "<div class=\"empty small\">The map couldn’t load</div>"; });
  $('#myLoc').onclick = () => {
    if (!navigator.geolocation) return toast("Your device doesn’t support location", true);
    const b = $('#myLoc'); busy(b, true, "Finding…");
    navigator.geolocation.getCurrentPosition(p => { busy(b, false); picker && picker.set(p.coords.latitude, p.coords.longitude, true); }, () => { busy(b, false); toast("We couldn’t find your location. Allow it in the browser", true); }, { enableHighAccuracy: true, timeout: 15000 });
  };
  $('#of').onsubmit = async ev => {
    ev.preventDefault();
    const fail = (m, el) => { $('#oerr').textContent = m; if (el) el.scrollIntoView({ block: 'center' }); toast(m, true); };
    if (!$('#pk').checked && !$('#dv').checked) return fail("Turn on pickup or delivery, at least one of them");
    if ($('#dv').checked) {
      if (Z.some(z => z.regions.length)) Z = Z.filter(z => z.regions.length);
      draw();
      if (Z.some(z => z.regions.length)) for (const [i, z] of Z.entries()) {
        const el = $(`[data-zone="${i}"]`), v = numIn(z.fee), nm = regionsText(z.regions);
        if (!z.free && (v == null || isNaN(v) || v <= 0)) return fail(`Enter the delivery price for ${nm}, or tick “Free”`, el);
        if (z.m === 'self' && !z.d.length) return fail(`Choose at least one delivery day for ${nm}`, el);
        if (z.m === 'self' && (!!z.f !== !!z.t || (z.f && z.f >= z.t))) return fail(`Delivery time for ${nm}: the start must be before the end`, el);
        if (z.m === 'co' && !z.co.trim()) return fail(`Enter the courier company name for ${nm}`, el);
        if (z.m === 'co' && !(+z.a >= 1 && +z.b >= +z.a && +z.b <= 30)) return fail(`The delivery time for ${nm} isn’t valid`, el);
      }
    }
    const row = { ...read(), ...readEn($('#of'), S) };
    if (row.delivers && !row.delivery_fees && !await confirmBox("You didn’t choose any areas, so customers will arrange delivery: they agree a price with you or send their own driver. Save it like this?", "Save")) return;
    if (row.free_over != null && (isNaN(row.free_over) || row.free_over < 0)) return fail("The free delivery amount must be a number", $('#fo'));
    const sb1 = ev.submitter; if (!await staleEn($('#of'), S, row)) return; const le = $('#lnE')?.value.trim() || null;
    if (!await saveStore(sb1, row, '')) return;
    if (lat != null) {
      const { data, error } = await sb.from('store_locations').upsert({ store_id: S.id, lat, lng, note: $('#ln').value.trim() || null, ...($('#lnE') ? { note_en: le } : {}), is_public: $('#lp').checked, updated_at: new Date().toISOString() }).select().single();
      if (error) return fail(errMsg(error)); LOC = data;
    }
    toast("Saved"); vDelivery();
  };
}

const POLICY_T = {
  cancel: ["You can cancel before we confirm the order. After confirmation we can’t cancel because we start preparing.", "You can cancel up to one day before the delivery time. Special orders (events, custom designs) can’t be cancelled after confirmation.", "Cancel by agreement with us at any time before preparation starts."],
  ret: ["If the product arrives damaged or different from its description, contact us within 48 hours with a photo and we’ll make it up to you or refund you.", "Food can’t be returned after you receive it, but if there’s a quality problem, contact us within a day and we’ll solve it.", "If there’s a problem with the product, contact us within 48 hours of receiving it with a photo, and we’ll replace it or refund you."]
};
async function vPolicies() {
  $('#view').innerHTML = `${H("Payment and policies", "Customers see these on the store and product pages, and agree to them before sending an order")}
<form id="of" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:12px"><b class="h3">Your payment methods</b><span class="small muted" style="line-height:1.8;margin-top:-6px">This tells customers how to pay before they order. Payment is between you and them, and never goes through the site.</span>
  <div class="g sm-2" style="gap:8px" role="group" aria-label="Payment methods">${Object.entries(PAY).map(([k, [l, i, d]]) => `<label class="choice"><input type="checkbox" name="pay" value="${k}" ${(S.pay_methods || []).includes(k) ? 'checked' : ''}><span class="col grow" style="gap:2px"><b class="row" style="gap:6px;font-size:14px">${ic(i, 17, 'style="color:var(--g)"')} ${l}</b><span class="tiny muted">${d}</span></span></label>`).join('')}</div>
  <div class="field"><label class="label" for="pyn">Note about payment (optional)</label><input class="input" id="pyn" maxlength="120" value="${esc(S.pay_note || '')}" placeholder="E.g. transfer before we start preparing"><span class="hint">Don’t write your account number or IBAN here, because everyone can see this page. Send it to the customer on WhatsApp.</span></div>
</div>
<div class="card pad col" style="gap:12px"><b class="h3">Order</b>
  <div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="mo">Minimum order (AED)</label><input class="input" id="mo" inputmode="decimal" value="${S.min_order ?? ''}" placeholder="Empty = no minimum"></div>
  <div class="field"><label class="label" for="pt">Usual preparation time</label><input class="input" id="pt" maxlength="40" value="${esc(S.prep_time || '')}" placeholder="E.g. one day"></div></div>
  <div class="field"><label class="label" for="dp">Deposit (optional)</label><input class="input" id="dp" maxlength="200" value="${esc(S.deposit_note || '')}" placeholder="E.g. for orders over 300 AED we ask for a 30% deposit by transfer"></div>
</div>
<div class="card pad col" style="gap:12px"><b class="h3">Cancellation</b>
  <div class="field"><label class="label" for="pc">Cancellation policy</label><select class="select" id="pcT" aria-label="Cancellation policy templates" style="margin-bottom:6px"><option value="">Choose a ready template or write your own</option>${POLICY_T.cancel.map((t, i) => `<option value="${i}">${esc(t.slice(0, 60))}…</option>`).join('')}</select><textarea class="textarea" id="pc" maxlength="400" style="min-height:70px">${esc(S.policy_cancel || '')}</textarea></div>
</div>
<div class="card pad col" style="gap:12px"><b class="h3">Returns</b>
  <label class="switch"><input type="checkbox" id="rtOn" ${S.return_ok ? 'checked' : ''}><span class="tr"></span><span>I accept returns even if the product is in good condition</span></label>
  <span class="hint" style="margin-top:-6px">For food and care products, it’s better to keep this off.</span>
  <div class="col" id="rtBox" style="gap:10px" ${S.return_ok ? '' : 'hidden'}><div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="rtD">They can return it within</label><select class="input" id="rtD">${[1, 2, 3, 7, 14].map(d => `<option value="${d}" ${d === S.return_days ? 'selected' : ''}>${countAr(d, 'يوم')} of receiving it</option>`).join('')}</select></div>
  <div class="field"><label class="label" for="rtR">I refund the amount within (from accepting the return)</label><select class="input" id="rtR">${[1, 2, 3, 7].map(d => `<option value="${d}" ${d === S.refund_days ? 'selected' : ''}>${countAr(d, 'يوم')}</option>`).join('')}</select></div></div>
  <div class="field"><label class="label" for="rtT">Return conditions (optional)</label><input class="input" id="rtT" maxlength="200" value="${esc(S.return_terms || '')}" placeholder="E.g. the product in its original condition and packaging"></div></div>
  <div class="field"><label class="label" for="pr">What if it arrives damaged, incomplete or different from the description?</label><select class="select" id="prT" aria-label="Templates for products that arrive damaged" style="margin-bottom:6px"><option value="">Choose a ready template or write your own</option>${POLICY_T.ret.map((t, i) => `<option value="${i}">${esc(t.slice(0, 60))}…</option>`).join('')}</select><textarea class="textarea" id="pr" maxlength="400" style="min-height:70px" placeholder="If you leave it empty, we write: they open an issue from their order page within 48 hours of receiving it">${esc(S.policy_return || '')}</textarea></div>
  <div class="note n-info small col" style="gap:4px" id="polPrev"></div>
</div>
${enBox(enF(S, 'pay_note', "Note about payment", 180) + enF(S, 'prep_time', "Usual preparation time", 60) + enF(S, 'deposit_note', "Deposit", 300) + enF(S, 'policy_cancel', "Cancellation policy", 600, { area: true }) + enF(S, 'return_terms', "Return conditions", 300) + enF(S, 'policy_return', "If it arrives damaged or incomplete", 600, { area: true }))}
<div class="err" id="oerr" role="alert"></div>
<div class="savebar"><button class="btn btn-p btn-block">Save</button></div>
</form>`;
  const ret = () => ({ return_ok: $('#rtOn').checked, return_days: +$('#rtD').value, refund_days: +$('#rtR').value, return_terms: $('#rtT').value.trim() || null, policy_return: arNew($('#pr').value.trim(), S.policy_return) || null });
  const prev = () => { $('#polPrev').innerHTML = `<b>This is what customers see under Returns:</b><span>${esc(returnText(ret()))}</span>`; };
  $('#pcT').onchange = e => { if (e.target.value !== '') $('#pc').value = POLICY_T.cancel[+e.target.value]; };
  $('#prT').onchange = e => { if (e.target.value !== '') $('#pr').value = POLICY_T.ret[+e.target.value]; prev(); };
  $('#rtOn').onchange = e => { $('#rtBox').hidden = !e.target.checked; prev(); };
  ['#rtD', '#rtR', '#rtT', '#pr'].forEach(k => $(k).addEventListener('input', prev));
  prev();
  $('#of').onsubmit = async ev => {
    ev.preventDefault();
    const mo = numIn($('#mo').value);
    if (mo != null && (isNaN(mo) || mo < 0)) return $('#oerr').textContent = "The minimum order must be a number";
    const note = $('#pyn').value.trim();
    if (/\d{8,}/.test(`${note}|${$('#en_pay_note')?.value || ''}`.replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[\s-]/g, ''))) { $('#pyn').focus(); return $('#oerr').textContent = "Remove the account number from the payment note, because everyone can see the page. Send it to the customer on WhatsApp."; }
    const b = ev.submitter, row = { ...ret(), ...readEn($('#of'), S), pay_methods: $$('[name=pay]:checked').map(x => x.value), pay_note: note || null, min_order: mo, prep_time: $('#pt').value.trim() || null, deposit_note: $('#dp').value.trim() || null, policy_cancel: arNew($('#pc').value.trim(), S.policy_cancel) || null };
    if (await staleEn($('#of'), S, row)) await saveStore(b, row);
  };
}

const REF_CATS = ['sweets', 'gifts', 'crafts', 'fashion', 'art', 'digital'];   // نفس store_refs في القاعدة
async function vStatus() {
  const HRS = S.hours;
  $('#view').innerHTML = `${H("Status and working hours", "When you take orders, and what customers see")}
<form id="of" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:12px"><b class="h3">Store status now</b>
  <div class="g sm-3" style="gap:8px" role="radiogroup" aria-label="Store status">${Object.entries(MODES).map(([k, [l, c]]) => `<label class="choice" style="flex-direction:column;align-items:center;text-align:center;gap:6px"><input type="radio" name="mode" value="${k}" ${k === S.mode ? 'checked' : ''}><span class="badge ${c}">${l.split(' (')[0]}</span><span class="tiny muted">${{ open: "Everything as usual", busy: "Taking orders with delays", closed: "Not taking orders" }[k]}</span></label>`).join('')}</div>
  <div class="field" id="cuW" ${S.mode === 'closed' ? '' : 'hidden'}><label class="label" for="cu">Opens again on (optional)</label><input class="input" type="date" id="cu" min="${localDay(1)}" value="${S.closed_until || ''}"><span class="hint">It opens by itself at the start of this day. Empty = stays closed until you open it.</span></div>
  <div class="field"><label class="label" for="nt">Message to customers (optional)</label><input class="input" id="nt" maxlength="140" value="${esc(S.notice || '')}" placeholder="E.g. Eid orders close on the 5th"></div>
  ${enBox(enF(S, 'notice', "Message to customers", 200))}
</div>
<div class="card pad col" style="gap:10px"><b class="h3">Working hours</b>
  <label class="switch"><input type="checkbox" id="hrOn" ${HRS ? 'checked' : ''}><span class="tr"></span><span>I have set working hours</span></label>
  <span class="hint">If you turn this off, your store always shows as open. Orders that come in while you’re closed still reach you, customers see when you open, and the 24-hour limit starts from opening time.</span>
  <div class="col" id="hrBox" style="gap:6px" ${HRS ? '' : 'hidden'}>${DAYS_AR.map((d, i) => { const r = (HRS || {})[i]; const on = HRS ? !!r : true; return `<div class="col" style="gap:6px;padding:6px 0;border-bottom:1px solid #F0EBE2"><label class="chip" style="cursor:pointer;justify-content:flex-start;align-self:flex-start"><input type="checkbox" data-hd="${i}" ${on ? 'checked' : ''} style="accent-color:var(--g)"> ${d}</label><div class="row" style="gap:6px;align-items:center"><input class="input grow" type="time" data-hs="${i}" value="${r ? r[0] : '16:00'}" style="min-width:0" aria-label="${d} from" ${on ? '' : 'disabled'}><span class="small muted">to</span><input class="input grow" type="time" data-he="${i}" value="${r ? r[1] : '23:00'}" style="min-width:0" aria-label="${d} to" ${on ? '' : 'disabled'}></div></div>`; }).join('')}<span class="hint">If you close after midnight, enter the closing time as it is (for example 4 pm to 2 am).</span></div>
</div>
<div class="card pad col" style="gap:12px" ${'day_cap' in S ? '' : 'hidden'}><b class="h3">Taking orders</b>
  <label class="switch"><input type="checkbox" id="dcOn" ${S.day_cap ? 'checked' : ''}><span class="tr"></span><span>Daily order limit</span></label>
  <div class="field" id="dcW" ${S.day_cap ? '' : 'hidden'} style="margin:0"><label class="label" for="dc">How many orders can you handle in a day?</label><input class="input" id="dc" inputmode="numeric" value="${S.day_cap || ''}" placeholder="E.g. 10" style="max-width:160px"><span class="hint" id="dcN">When you reach the limit, we stop new orders for the rest of the day and they open again by themselves tomorrow. An order with a delivery day counts towards that day. Cancelled and declined orders don’t count.</span></div>
  <label class="switch"><input type="checkbox" id="rfOn" ${(S.ref_ok ?? REF_CATS.includes(S.category)) ? 'checked' : ''}><span class="tr"></span><span>Customers can attach a photo to their order</span></label>
  <span class="hint">Useful for cakes, designs and gifts. You’ll find it in the order, and it’s deleted 60 days after the order ends.</span></div>
<div class="card pad col" style="gap:10px"><b class="h3">Store visibility</b>
  <label class="switch"><input type="checkbox" id="vis" ${S.status === 'disabled' ? '' : 'checked'} ${['active', 'disabled'].includes(S.status) ? '' : 'disabled'}><span class="tr"></span><span>My store is visible in the market</span></label>
  <span class="hint">You can hide your store for a while without deleting anything.</span></div>
<div class="err" id="oerr" role="alert"></div>
<div class="savebar"><button class="btn btn-p btn-block">Save</button></div>
</form>`;
  $$('[name=mode]').forEach(x => x.onchange = () => { $('#cuW').hidden = $('[name=mode]:checked').value !== 'closed'; });
  $('#dcOn').onchange = e => { $('#dcW').hidden = !e.target.checked; if (e.target.checked) $('#dc').focus(); };
  if (S.day_cap) sb.rpc('my_day', { p_store: S.id }).then(({ data: d }) => { if (d && $('#dcN')) $('#dcN').insertAdjacentHTML('beforebegin', `<span class="small"><b>Today’s orders: ${d.n} of ${d.cap}</b></span>`); });
  $('#hrOn').onchange = e => $('#hrBox').hidden = !e.target.checked;
  $$('[data-hd]').forEach(c => c.onchange = () => $$(`[data-hs="${c.dataset.hd}"],[data-he="${c.dataset.hd}"]`).forEach(x => x.disabled = !c.checked));
  $('#of').onsubmit = async ev => {
    ev.preventDefault();
    const mode = $('[name=mode]:checked').value;
    if (mode === 'closed' && $('#cu').value && $('#cu').value <= localDay()) return $('#oerr').textContent = "The opening date must be tomorrow or later";
    let hours = null;
    if ($('#hrOn').checked) { hours = {}; $$('[data-hd]:checked').forEach(c => { const i = c.dataset.hd, a = $(`[data-hs="${i}"]`).value, b = $(`[data-he="${i}"]`).value; if (a && b && a !== b) hours[i] = [a, b]; }); if (!Object.keys(hours).length) return $('#oerr').textContent = "Choose at least one day in the working hours, or turn working hours off"; }
    const row = { mode, closed_until: mode === 'closed' ? ($('#cu').value || null) : null, notice: $('#nt').value.trim() || null, hours, ...readEn($('#of'), S) };
    if ('day_cap' in S) {
      const c = parseNum($('#dc').value); if ($('#dcOn').checked && !(Number.isInteger(c) && c >= 1 && c <= 500)) { $('#dc').focus(); return $('#oerr').textContent = "Enter the daily order limit, a number from 1 to 500"; }
      row.day_cap = $('#dcOn').checked ? c : null; if ($('#rfOn').checked !== (S.ref_ok ?? REF_CATS.includes(S.category))) row.ref_ok = $('#rfOn').checked;
    }
    const vis = $('#vis'); if (!vis.disabled) row.status = vis.checked ? 'active' : 'disabled';
    const b = ev.submitter; if (await staleEn($('#of'), S, row)) await saveStore(b, row);
  };
}

let finTab = 'sum', finMonth = 0, entKind = '';
const monthRange = k => { const d = new Date(); d.setDate(1); d.setMonth(d.getMonth() - k); const a = new Date(d), b = new Date(d); b.setMonth(b.getMonth() + 1); const f = x => `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`; return [f(a), f(b), a.toLocaleDateString(DL, { month: 'long', year: 'numeric' })]; };
const sumOf = (rows, f = () => true) => rows.filter(f).reduce((a, r) => a + Number(r.amount || 0), 0);
async function vFinance() {
  const X = await extra(), nb = `<button class="btn btn-p" id="niF">${ic(SUPPORT ? 'lock' : 'plus', 18)} Invoice without order</button>`;
  if (!has('finance')) { // بايع: يصدر ويشوف فواتيره بس
    $('#view').innerHTML = `${H("Selling and invoices", "Invoices you issued", nb)}<div id="finBody"><div class="sk" style="height:160px"></div></div>`;
    $('#niF').onclick = () => X.newInvoice(); return X.finInv($('#finBody'));
  }
  const T = [['sum', "Summary"], ['inv', "Invoices"], ['ent', "Vouchers"], ['ret', "Returns"]];
  const [{ data: errsI }, { data: errsE }, { count: rq }] = await Promise.all([
    sb.from('invoices').select('id,number,error_reason,error_amount,total').eq('store_id', S.id).eq('status', 'error'),
    sb.from('fin_entries').select('id,kind,number,amount,error_reason').eq('store_id', S.id).eq('status', 'error'),
    sb.from('returns').select('id', { count: 'exact', head: true }).eq('store_id', S.id).eq('status', 'requested'),
    sb.from('fin_counts').select('id').eq('store_id', S.id).eq('status', 'error')
  ]).then(([a, b, c, d]) => { window.__cntErr = (d.data || []).length; return [a, b, c]; });
  if (CUR() !== 'finance') return;
  const pend = (errsI || []).length + (errsE || []).length + (window.__cntErr || 0), pendAmt = (errsI || []).reduce((a, r) => a + Number(r.error_amount ?? r.total ?? 0), 0) + sumOf(errsE || []);
  $('#view').innerHTML = `${H("Finance", "Your invoices, vouchers and returns in one place", nb)}
${SUPPORT ? `<div class="note n-info small" style="margin-bottom:14px">${ic('eye', 14)} Support mode: you can only view finance. The owner handles invoices, vouchers and cash counts from their own account.</div>` : ''}${pend ? `<div class="note n-warn" style="margin-bottom:14px"><b>${ic('alert', 16)} You have ${countAr(pend, 'معاملة')} waiting for the Souq team</b><br>Amount involved: <b class="num">${money(pendAmt)}</b>. The Souq team reviews it and replies to you here.<div style="margin-top:8px"><button class="btn btn-l btn-sm" id="needAcc">${ic('help', 16)} I need an accountant now</button></div></div>` : ''}
<div class="tabs" role="tablist" style="max-width:520px;margin-bottom:14px">${T.map(([k, l]) => `<button role="tab" data-ft="${k}" aria-selected="${k === finTab}">${l}${k === 'ret' && rq ? ` (${rq})` : ''}</button>`).join('')}</div>
<div id="finBody"><div class="sk" style="height:160px"></div></div>`;
  $$('[data-ft]').forEach(b => b.onclick = () => { finTab = b.dataset.ft; vFinance(); });
  const na = $('#needAcc'); if (na) na.onclick = async () => { busy(na, true); const { error } = await sb.rpc('open_ticket', { p_subject: "Transaction review", p_body: `I have ${pend} ${+(pend) === 1 ? 'transaction' : 'transactions'} with a mistake, for AED ${pendAmt}, and I need help`, p_kind: 'store' }); busy(na, false); toast(error ? errMsg(error) : "Your request reached the Souq team, and we’ll contact you", !!error); };
  $('#niF').onclick = () => X.newInvoice();
  ({ sum: finSum, inv: () => X.finInv($('#finBody')), ent: finEnt, ret: finRet })[finTab]();
}
async function finSum() {
  const [a, b, label] = monthRange(finMonth);
  const [{ data: E }, { data: I }] = await Promise.all([
    sb.from('fin_entries').select('kind,amount,category,status').eq('store_id', S.id).gte('entry_date', a).lt('entry_date', b),
    sb.from('invoices').select('total,status').eq('store_id', S.id).gte('issued_at', a + 'T00:00:00+04:00').lt('issued_at', b + 'T00:00:00+04:00')
  ]);
  const ok = (E || []).filter(e => e.status === 'ok');
  const inc = sumOf(ok, e => e.kind === 'receipt'), exp = sumOf(ok, e => e.kind === 'payment'), ret = sumOf(ok, e => e.kind === 'payment' && e.category === "Refunds");
  const cats = FIN_CATS.payment.map(c => [c, sumOf(ok, e => e.kind === 'payment' && e.category === c)]).filter(x => x[1] > 0);
  const mx = Math.max(1, ...cats.map(x => x[1]));
  const k = (l, v, sub, cls = '') => `<div class="card kpi"><span>${l}</span><b class="num ${cls}">${money(v)}</b>${sub ? `<span class="tiny muted">${sub}</span>` : ''}</div>`;
  $('#finBody').innerHTML = `<div class="row wrapx between" style="gap:8px;margin-bottom:12px"><b class="h3">Summary for ${label}</b><div class="tabs" role="tablist" aria-label="Month" style="max-width:260px">${[0, 1].map(m => `<button role="tab" data-fm="${m}" aria-selected="${m === finMonth}">${m ? "Last month" : "This month"}</button>`).join('')}</div></div>
<div id="accB"></div><div class="g sm-2 lg-4" style="gap:12px;margin-bottom:14px">${k("Income", inc, "Receipt vouchers")}${k("Expenses", exp, "Payment vouchers")}${k("Net money", inc - exp, inc - exp < 0 ? "You spent more than you earned" : "Money in minus money out", inc - exp < 0 ? 'err' : '')}${k("Returns", ret, '')}</div>
${inc - exp < 0 && exp ? `<div class="note n-warn small" style="margin-bottom:14px">${ic('alert', 14)} Expenses for ${label} are higher than income. Check the payment vouchers, and mark anything wrong as “Has a mistake”.</div>` : ''}
<div class="card pad col" style="gap:10px"><b class="h3">Where the expenses went</b>${cats.length ? cats.map(([c, v]) => `<div class="col" style="gap:4px"><div class="row between small"><span>${esc(c)}</span><b class="num">${money(v)}</b></div><div class="bar"><span style="width:${Math.round(v / mx * 100)}%"></span></div></div>`).join('') : "<span class=\"small muted\">No expenses recorded for this period. Record them under “Vouchers” to know your real profit.</span>"}</div>
<div id="shipM"></div><div id="recvBox" style="margin-top:14px"></div><div id="chBox" style="margin-top:14px"></div><div id="cntBox" style="margin-top:14px"></div><div id="vatBox" style="margin-top:14px"></div>
<p class="tiny muted" style="margin-top:10px">“Net money” is money in minus money out. It isn’t an exact accounting profit, because it doesn’t count the value of your stock. ${countAr((I || []).length, 'فاتورة')} in this period. An invoice doesn’t count as income until you receive its amount.</p>`;
  $$('[data-fm]').forEach(b => b.onclick = () => { finMonth = +b.dataset.fm; finSum(); });
  if (!SUPPORT) partnersMod().then(m => m.accBox($('#accB')));
  extra().then(m => { m.shipMoney($('#shipM')); m.recvBox($('#recvBox')); m.channelBox($('#chBox'), a, b, label); }); finCount(); finVat(a, b, label);
}

const VAT_ST = { none: ["Not active", 'b-new'], pending: ["Waiting for review", 'b-warn'], ok: ["Active", 'b-ok'], rejected: ["Needs changes", 'b-bad'] };
async function finVat(a, b, label) {
  const el = $('#vatBox'); if (!el) return;
  const st = S.vat_status || 'none';
  let sum = '';
  if (st === 'ok' || S.vat_since) {
    const [{ data: I }, { data: C }] = await Promise.all([
      sb.from('invoices').select('vat_amount,total').eq('store_id', S.id).neq('tax_mode', 'none').gte('issued_at', a + 'T00:00:00+04:00').lt('issued_at', b + 'T00:00:00+04:00'),
      sb.from('credit_notes').select('vat_amount,amount').eq('store_id', S.id).gte('issued_at', a + 'T00:00:00+04:00').lt('issued_at', b + 'T00:00:00+04:00')
    ]);
    const vi = (I || []).reduce((x, r) => x + Number(r.vat_amount), 0), vc = (C || []).reduce((x, r) => x + Number(r.vat_amount), 0);
    const si = (I || []).reduce((x, r) => x + Number(r.total), 0), sc = (C || []).reduce((x, r) => x + Number(r.amount), 0);
    sum = `<div class="g sm-3" style="gap:10px"><div class="card kpi"><span>Sales on tax invoices</span><b class="num">${money(si - sc)}</b><span class="tiny muted">Including VAT</span></div><div class="card kpi"><span>VAT on sales</span><b class="num">${money(vi)}</b><span class="tiny muted">${countAr((I || []).length, 'فاتورة')} (void ones are reversed by a credit note)</span></div><div class="card kpi"><span>Net VAT, ${label}</span><b class="num">${money(vi - vc)}</b><span class="tiny muted">${vc ? `After credit notes of ${money(vc)}` : "For the VAT return"}</span></div></div>`;
  }
  el.innerHTML = `<div class="card pad col" style="gap:10px"><div class="row between wrapx" style="gap:6px"><b class="h3">Tax invoice</b><span class="badge ${VAT_ST[st][1]}">${VAT_ST[st][0]}</span></div>
${st === 'none' ? `<p class="small muted" style="margin:0;line-height:1.8">If your store is <b>registered for VAT</b>, turn this on so your invoices are issued as “Simplified tax invoice” with your TRN and 5% VAT. If you’re not registered (most home businesses aren’t), leave it as it is, and your “Non-tax invoice” is correct.</p>` : ''}
${st === 'pending' ? `<p class="small muted" style="margin:0;line-height:1.8">Your number <b class="num">${esc(S.vat_trn)}</b> is with the Souq team, who are checking it against your licence. Until it’s approved, your invoices are issued without VAT.</p>` : ''}
${st === 'rejected' ? `<p class="small" style="margin:0;line-height:1.8">${ic('alert', 14)} Souq team: ${esc(S.vat_note || "Check the details")}</p>` : ''}
${st === 'ok' ? `<p class="small muted" style="margin:0;line-height:1.8">Tax number <b class="num">${esc(S.vat_trn)}</b> · ${esc(S.vat_name || '')}. Every invoice from ${dateAr(S.vat_since)} is issued as a simplified tax invoice, with VAT calculated from the VAT-inclusive price. You’re responsible for filing the return and paying the VAT.</p>` : ''}
${sum}
<div class="row wrapx" style="gap:8px">${st !== 'ok' ? `<button class="btn ${st === 'none' ? 'btn-l' : 'btn-p'} btn-sm" id="vatEdit">${st === 'none' ? "My store is VAT-registered" : "Edit details"}</button>` : ''}${st !== 'none' ? `<button class="btn btn-ghost btn-sm" id="vatOff">${st === 'ok' ? "Turn off tax invoices" : "Cancel request"}</button>` : ''}</div></div>`;
  const ed = $('#vatEdit'); if (ed) ed.onclick = vatSheet;
  const off = $('#vatOff'); if (off) off.onclick = async () => {
    if (!await confirmBox(st === 'ok' ? "Turn off tax invoices? New invoices will be issued without VAT, and old ones stay as they are. Only do this if your VAT registration was cancelled." : "Cancel the activation request?", "Confirm")) return;
    const { error } = await sb.rpc('request_vat', { p_trn: '' });
    if (error) return toast(errMsg(error), true);
    await loadStore(); toast("Done"); vFinance();
  };
}
function vatSheet() {
  const s = sheet("Turn on tax invoices", `<form class="col" style="gap:12px" id="vtf" novalidate>
<div class="note n-gold small" style="line-height:1.8">Only turn this on if your store is really registered with the Federal Tax Authority. The Souq team checks the number against your licence before activating it, and the licence must be approved.</div>
<div class="field"><label class="label" for="vt">Tax registration number (TRN)</label><input class="input" id="vt" inputmode="numeric" maxlength="20" placeholder="15 digits starting with 100" value="${esc(S.vat_trn || '')}" style="direction:ltr;text-align:left"></div>
<div class="field"><label class="label" for="vn">Name registered on the tax certificate</label><input class="input" id="vn" maxlength="120" value="${esc(S.vat_name || S.name || '')}"></div>
<div class="field"><label class="label" for="vd">Address on the tax certificate</label><input class="input" id="vd" maxlength="200" placeholder="E.g. Abu Dhabi, Khalifa City, Street 12" value="${esc(S.vat_address || '')}"><span class="hint">Shown on the tax invoice.</span></div>
<label class="row small" style="gap:8px;align-items:flex-start"><input type="checkbox" id="vk" style="margin-top:4px"><span>I confirm the details are correct and that I’m responsible for filing the VAT return and paying the VAT. The platform only shows what I enter.</span></label>
<div class="err" id="ve"></div><button class="btn btn-p btn-block">Send to the Souq team</button></form>`);
  $('#vtf', s.body).onsubmit = async e => {
    e.preventDefault();
    const n = v => String(v).replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/\D/g, '');
    const trn = n($('#vt', s.body).value);
    if (!/^100\d{12}$/.test(trn)) return $('#ve', s.body).textContent = "The TRN must be 15 digits and start with 100";
    if ($('#vn', s.body).value.trim().length < 3) return $('#ve', s.body).textContent = "Enter the registered name";
    if ($('#vd', s.body).value.trim().length < 5) return $('#ve', s.body).textContent = "Enter the title";
    if (!$('#vk', s.body).checked) return $('#ve', s.body).textContent = "You need to agree to the declaration";
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('request_vat', { p_trn: trn, p_name: $('#vn', s.body).value.trim(), p_address: $('#vd', s.body).value.trim() });
    busy(b, false);
    if (error) return $('#ve', s.body).textContent = errMsg(error);
    s.close(); await loadStore(); toast("It reached the Souq team, and we’ll tell you as soon as it’s approved"); vFinance();
  };
}

async function finCount() {
  const { data } = await sb.from('fin_counts').select('*').eq('store_id', S.id).order('counted_at', { ascending: false }).limit(1);
  const el = $('#cntBox'); if (!el) return;
  const last = (data || [])[0], thisMonth = last && new Date(last.counted_at).getMonth() === new Date().getMonth() && new Date(last.counted_at).getFullYear() === new Date().getFullYear();
  el.innerHTML = `<form class="card pad col" style="gap:10px;${thisMonth ? '' : 'border:2px solid var(--gold)'}" id="cntF"><b class="h3">Cash box count</b>
<p class="small muted" style="margin:0;line-height:1.8">${!last ? "First time: enter how much of the store’s money you have now, and we’ll treat it as your opening balance." : `Once a month, count the store’s money and enter it here, and the system compares it with the records. Last count ${ago(last.counted_at)}${last.status === 'error' ? " , there was a difference, and it went to the Souq team" : ''}.`}</p>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="cC">Cash you have (AED)</label><input class="input" id="cC" inputmode="decimal" required></div><div class="field"><label class="label" for="cB">Store’s money in your account (AED)</label><input class="input" id="cB" inputmode="decimal" required></div></div>
<div class="err" id="cE"></div><button class="btn btn-p">${last ? "Compare" : "Save opening balance"}</button></form>`;
  $('#cntF').onsubmit = async e => {
    e.preventDefault();
    const c = parseNum($('#cC').value), bk = parseNum($('#cB').value);
    if (c == null || bk == null || isNaN(c) || isNaN(bk)) return $('#cE').textContent = "Enter both amounts (enter 0 if there’s none)";
    const b = e.submitter; busy(b, true);
    const { data: r, error } = await sb.rpc('submit_count', { p_cash: c, p_bank: bk });
    busy(b, false);
    if (error) return $('#cE').textContent = errMsg(error);
    if (r.opening) toast("Your opening balance was saved");
    else if (r.ok) toast("All good, the cash box matches ✓");
    else await confirmBox(`There’s a difference: cash should be ${money(r.expected_cash)} and the account ${money(r.expected_bank)}. It went to the Souq team to review with you. It’s usually a voucher that wasn’t recorded, so check your vouchers.`, "Got it");
    vFinance();
  };
}
const errSheet = (type, row, label) => {
  if (supBlock()) return;
  const s = sheet("There’s a mistake in " + label, `<form class="col" style="gap:12px" id="ef"><p class="small muted" style="margin:0;line-height:1.8">The transaction is locked and goes to the Souq team, and you can’t edit it yourself. Keep the amount ready until the Souq team contacts you.</p>
<div class="field"><label class="label" for="er">What’s the mistake?</label><select class="input" id="er">${["The amount is wrong", "The quantity is wrong", "The customer didn’t pay or paid less", "The customer returned something", "Recorded twice", "Something else"].map(x => `<option>${x}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="ed">Details</label><input class="input" id="ed" maxlength="150" placeholder="E.g. the correct amount is 100, not 120"></div>
${type === 'invoice' ? `<div class="field"><label class="label" for="ea">Amount involved (AED)</label><input class="input" id="ea" inputmode="decimal" value="${row.total}"></div>` : ''}
<div class="err" id="ee"></div><button class="btn btn-p btn-block">Send it to the Souq team</button></form>`);
  $('#ef', s.body).onsubmit = async e => {
    e.preventDefault();
    const reason = $('#er', s.body).value + ($('#ed', s.body).value.trim() ? ': ' + $('#ed', s.body).value.trim() : '');
    const amt = type === 'invoice' ? parseNum($('#ea', s.body).value) || null : null;
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('flag_fin_error', { p_type: type, p_id: row.id, p_reason: reason, p_amount: amt });
    busy(b, false);
    if (error) return $('#ee', s.body).textContent = errMsg(error);
    s.close(); toast("Sent to the Souq team"); vFinance();
  };
};
const ST = { issued: ["Issued", 'b-ok'], ok: ["Correct", 'b-ok'], error: ["With the Souq team", 'b-warn'], void: ["Void", 'b-bad'] };
const KIND = { receipt: ["Receipt voucher", "Money in"], payment: ["Payment voucher", "Money out"] };
async function finEnt() {
  let q = sb.from('fin_entries').select('*').eq('store_id', S.id).order('entry_date', { ascending: false }).order('id', { ascending: false }).limit(150);
  if (entKind) q = q.eq('kind', entKind);
  const { data } = await q;
  window.__ent = data || [];
  $('#finBody').innerHTML = `<div class="note n-ok small" style="margin-bottom:12px;line-height:1.9"><b>Sold something? The invoice is enough.</b> Once you receive its amount, the receipt voucher is created by itself and the stock goes down. A manual receipt voucher is only for money without an invoice, such as capital, a loan, or a deposit for a site order.</div>
<div class="g sm-2" style="gap:10px;margin-bottom:12px"><button class="btn btn-o" data-nv="receipt">${ic('plus', 16)} Receipt voucher<br class="xs-br">(money without an invoice)</button><button class="btn btn-o" data-nv="payment">${ic('minus', 16)} Payment voucher<br class="xs-br">(money out)</button></div>
<div class="row between wrapx" style="gap:8px;margin-bottom:10px"><div class="tabs" role="tablist" aria-label="Type" style="max-width:320px">${[['', "All"], ['receipt', "Receipt"], ['payment', "Payment"]].map(([k, l]) => `<button role="tab" data-ek="${k}" aria-selected="${k === entKind}">${l}</button>`).join('')}</div><button class="btn btn-l btn-sm" id="entCsv">${ic('download', 15)} Export to Excel</button></div>
<div class="col" style="gap:8px">${(data || []).length ? data.map(e => `<article class="card pad col" style="gap:4px"><div class="row between wrapx" style="gap:6px"><b>${KIND[e.kind][0]} <span class="num">${e.number}</span></b><span class="row" style="gap:6px"><span class="badge ${ST[e.status][1]}">${ST[e.status][0]}</span><b class="num" style="color:${e.kind === 'receipt' ? 'var(--ok)' : 'var(--bad)'}">${e.kind === 'receipt' ? '+' : '−'}${money(e.amount)}</b></span></div>
<span class="small muted">${dateAr(e.entry_date)} · ${esc(e.category || '')}${e.party ? ' · ' + esc(e.party) : ''}${e.method ? ' · ' + esc(e.method) : ''}${e.auto ? " · automatic" : ''}</span>${e.note ? `<span class="small">${esc(e.note)}</span>` : ''}
${e.status === 'error' ? `<span class="small" style="color:#8A6510">${ic('alert', 13)} ${esc(e.error_reason || '')}</span>` : ''}${e.resolution ? `<span class="tiny muted">Souq team: ${esc(e.resolution)}</span>` : ''}
<div class="row wrapx" style="gap:8px"><button class="btn btn-ghost btn-sm" data-pv="${e.id}">${ic('download', 14)} Print</button>${e.status === 'ok' ? `<button class="btn btn-ghost btn-sm" data-ee="${e.id}">Has a mistake</button>` : ''}</div></article>`).join('')
    : `<div class="card empty"><b>No vouchers yet</b> Record all money coming in or going out, so you know your real profit at the end of the month.</div>`}</div>`;
  $$('[data-ek]').forEach(b => b.onclick = () => { entKind = b.dataset.ek; finEnt(); });
  $$('[data-nv]').forEach(b => b.onclick = () => voucherSheet(b.dataset.nv));
  $$('[data-ee]').forEach(b => b.onclick = () => errSheet('entry', window.__ent.find(x => x.id == b.dataset.ee), "Voucher"));
  $$('[data-pv]').forEach(b => b.onclick = () => printVoucher(window.__ent.find(x => x.id == b.dataset.pv)));
  $('#entCsv').onclick = () => {
    const rows = [["Type", "Number", "Date", "Amount", "Category", "Party", "Method", "Note", "Status"]].concat(window.__ent.map(e => [KIND[e.kind][0], e.number, e.entry_date, e.amount, e.category, e.party, e.method, e.note, ST[e.status][0]]));
    const csv = '\ufeff' + rows.map(r => r.map(x => `"${String(x ?? '').replace(/"/g, '""')}"`).join(',')).join('\n');
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' })); a.download = `vouchers-${S.slug}.csv`; a.click();
  };
}
const supBlock = () => SUPPORT && (toast("You’re in support mode. The owner handles invoices and vouchers from their own account", true), true);
function voucherSheet(kind, pre = {}) {
  if (supBlock()) return;
  const today = localDay(), d7 = new Date(Date.now() - 7 * 864e5), openFrom = new Date(Date.UTC(d7.getFullYear(), d7.getMonth(), 1)).toISOString().slice(0, 10);
  const s = sheet(KIND[kind][0] + ': ' + (kind === 'receipt' && !pre.cat ? "Money without an invoice" : KIND[kind][1]), `<form class="col" style="gap:12px" id="vf" novalidate>
${kind === 'receipt' && !pre.cat ? `<div class="note n-gold small col" style="gap:8px;line-height:1.9"><span><b>Is the amount from a sale?</b> Don’t create a voucher. Create an invoice, and it records the receipt and reduces the stock. If you do both, the amount is counted twice.</span><button type="button" class="btn btn-l btn-sm" id="v2inv" style="align-self:flex-start">Create an invoice</button></div>` : ''}
<div class="field"><label class="label" for="va">Amount (AED)</label><input class="input" id="va" inputmode="decimal" required placeholder="E.g. 150" value="${pre.amount || ''}"></div>
<div class="field"><label class="label" for="vc">Category</label><select class="input" id="vc">${FIN_CATS[kind].filter(c => kind === 'receipt' ? (!/^(Order sale|Sale outside)/.test(c) || c === pre.cat) : c !== "Refunds").map(c => `<option ${c === pre.cat ? 'selected' : ''}>${c}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="vo">Order number (${kind === 'receipt' ? "For deposits or part payments" : "If the expense is for an order, such as delivery"})</label><input class="input" id="vo" maxlength="20" placeholder="E.g. SQ-1004" value="${esc(pre.order || '')}" style="direction:ltr;text-align:left"><span class="hint">If the money is for an order, enter its number so it isn’t counted twice.</span></div>
<div class="field"><label class="label" for="vp">${kind === 'receipt' ? "From whom?" : "To whom?"} (optional)</label><input class="input" id="vp" maxlength="80" placeholder="${kind === 'receipt' ? "Customer name" : "Supplier or shop name"}"></div>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="vm">Method</label><select class="input" id="vm">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div><div class="field"><label class="label" for="vd">Date</label><input class="input" type="date" id="vd" value="${today}" max="${today}" min="${openFrom}"></div></div>
<div class="field"><label class="label" for="vn">Note (optional)</label><input class="input" id="vn" maxlength="200" placeholder="${kind === 'receipt' ? "E.g. I put my own money into the store" : "E.g. 50 packaging boxes"}"></div>
<div class="err" id="ve"></div><button class="btn btn-p btn-block">Save voucher</button>
<p class="tiny muted" style="margin:0">You can’t edit it after saving. If it has a mistake, mark it as “Has a mistake” and it goes to the Souq team. A month closes one week after it ends.</p></form>`);
  const vi = $('#v2inv', s.body); if (vi) vi.onclick = async () => { s.close(); (await extra()).newInvoice(); };
  $('#vf', s.body).onsubmit = async e => {
    e.preventDefault();
    const amt = parseNum($('#va', s.body).value);
    if (!(amt > 0)) return $('#ve', s.body).textContent = "Enter a valid amount";
    const party = $('#vp', s.body).value.trim(), date = $('#vd', s.body).value;

    if (amt >= 5000 && !await confirmBox(`${money(amt)} is a large amount. Are you sure it’s correct?`, "Yes, it’s correct")) return;
    const { data: dup } = await sb.from('fin_entries').select('number,auto,note,party').eq('store_id', S.id).eq('kind', kind).eq('status', 'ok').eq('amount', amt).eq('entry_date', date).limit(5);
    const au = (dup || []).find(x => x.auto), same = (dup || []).find(x => (x.party || '') === party);
    if (au && !await confirmBox(`This amount was already recorded automatically: ${KIND[kind][0]} ${au.number} (${au.note || "automatic"}). If it’s the same one, don’t record it again.`, "It’s a different amount, save", true)) return;
    if (!au && same && !await confirmBox("There’s a voucher with the same amount on the same day. Are you sure it isn’t a duplicate?", "Not a duplicate, save")) return;
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('add_voucher', { p_kind: kind, p_amount: amt, p_date: date, p_party: party, p_category: $('#vc', s.body).value, p_method: $('#vm', s.body).value, p_note: $('#vn', s.body).value.trim(), p_order_number: $('#vo', s.body).value.trim() || null });
    busy(b, false);
    if (error) return $('#ve', s.body).textContent = errMsg(error);
    s.close(); toast("Voucher saved"); if (!pre.order) finTab = 'ent'; vFinance();
  };
}
function printVoucher(e) {
  const w = window.open('', '_blank'); if (!w) return toast("Allow pop-ups so you can print", true);
  w.document.write(`<!doctype html><html dir="ltr" lang="en"><head><meta charset="utf-8"><title>${KIND[e.kind][0]} ${e.number}</title><style>body{font-family:system-ui,Tahoma,sans-serif;padding:32px;color:#222}h1{font-size:22px;margin:0 0 4px}.box{border:2px solid #0F3D2E;border-radius:12px;padding:20px;max-width:560px}.r{display:flex;justify-content:space-between;border-bottom:1px dashed #ccc;padding:8px 0}.amt{font-size:26px;font-weight:800;color:#0F3D2E}small{color:#777}</style></head><body><div class="box"><h1>${KIND[e.kind][0]} no. ${e.number}</h1><small>${esc(S.name)} · Souq Almasharie</small>
<div class="r"><span>Date</span><b>${esc(e.entry_date)}</b></div><div class="r"><span>Amount</span><span class="amt">AED ${Number(e.amount).toFixed(2)}</span></div>
<div class="r"><span>${e.kind === 'receipt' ? "Received from" : "Paid to"}</span><b>${esc(e.party || '—')}</b></div><div class="r"><span>Category</span><b>${esc(e.category || '')}</b></div><div class="r"><span>Method</span><b>${esc(e.method || '')}</b></div>${e.note ? `<div class="r"><span>Description</span><b>${esc(e.note)}</b></div>` : ''}${e.status !== 'ok' ? `<p style="color:#9C2B22;font-weight:800">${ST[e.status][0]}</p>` : ''}
<p style="margin-top:28px"><small>Signature: ....................</small></p></div><script>print()<\/script></body></html>`);
  w.document.close();
}
async function finRet() {
  const { data } = await sb.from('returns').select('*').eq('store_id', S.id).order('created_at', { ascending: false }).limit(80);
  const ids = (data || []).map(r => r.order_id);
  const { data: os } = ids.length ? await sb.from('orders').select('id,number,customer_name,customer_whatsapp').in('id', ids) : { data: [] };
  const om = Object.fromEntries((os || []).map(o => [o.id, o]));
  window.__ret = data || [];
  $('#finBody').innerHTML = `<div class="note n-info small" style="margin-bottom:12px">${S.return_ok ? `Your policy: you accept returns within ${countAr(S.return_days, 'يوم')} and refund the amount within ${countAr(S.refund_days, 'يوم')}. Change it from <a href="#policies">Policies</a>.` : `Your store doesn’t accept returns. Customers can only open an “issue” if the product has a fault. Change it from <a href="#policies">Policies</a>.`}</div>
<div class="col" style="gap:10px">${(data || []).length ? data.map(r => { const o = om[r.order_id] || {}; const st = RET_STATUS[r.status]; return `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${esc(o.number || '')} · ${esc(o.customer_name || "Customer")}</b><span class="badge ${st[1]}">${st[0]}</span></div>
<div class="small">${r.items.map(i => `${esc(i.name)}${i.opt ? ' (' + esc(i.opt) + ')' : ''} × ${i.qty}`).join(", ")} · <b class="num">${money(r.amount)}</b></div>
${r.value != null && r.value - r.amount > 0.009 && !['rejected', 'closed'].includes(r.status) ? `<span class="tiny muted">The products are worth ${money(r.value)}, but only ${money(r.amount)} goes back to the customer, because they didn’t pay the order in full.</span>` : ''}
<span class="small muted">Reason: ${esc(r.reason || '')}</span>${r.reject_reason ? `<span class="small muted">Reason for rejection: ${esc(r.reject_reason)}</span>` : ''}${r.admin_note ? `<span class="small muted">Souq team: ${esc(r.admin_note)}</span>` : ''}
<div class="row wrapx" style="gap:8px">${r.status === 'requested' ? `<button class="btn btn-p btn-sm" data-ra="accept" data-r="${r.id}">Accept return</button><button class="btn btn-l btn-sm" data-ra="reject" data-r="${r.id}">Reject</button>` : ''}${r.status === 'accepted' ? `<button class="btn btn-l btn-sm" data-ra="received" data-r="${r.id}">I received the product</button>` : ''}${['accepted', 'received'].includes(r.status) ? `<button class="btn btn-p btn-sm" data-ra="refunded" data-r="${r.id}">I refunded the amount</button>` : ''}${o.customer_whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(o.customer_whatsapp, "About the return request on " + (o.number || ''))}" target="_blank" rel="noopener">${ic('wa', 15)} Customer</a>` : ''}</div></article>`; }).join('')
    : `<div class="card empty"><b>No returns</b>${S.return_ok ? "If a customer asks for a return, it appears here and you get a notification." : ''}</div>`}</div>`;
  $$('[data-ra]').forEach(b => b.onclick = async () => {
    const r = window.__ret.find(x => x.id == b.dataset.r), act = b.dataset.ra;
    let note = null;
    if (act === 'reject') { note = prompt("Reason for rejection? (the customer will see it)"); if (!note || note.trim().length < 3) return; }
    if (act === 'refunded' && !Number(r.amount)) { if (!await confirmBox("The customer didn’t pay anything to refund. Close the return without a voucher?", "Close it")) return; } else if (act === 'refunded') { if (!await confirmBox(`Did you refund ${money(r.amount)} to the customer? A payment voucher is recorded by itself.`, "Yes, I refunded it")) return; note = await new Promise(res => { const s = sheet("How did you refund the amount?", `<div class="col" style="gap:8px">${["Cash", "Bank transfer", "Card"].map(m => `<button class="btn btn-l" data-m="${m}">${m}</button>`).join('')}</div>`, { onClose: () => res(null) }); $$('[data-m]', s.body).forEach(x => x.onclick = () => { res(x.dataset.m); s.close(); }); }); if (!note) return; }
    if (act === 'accept' && !await confirmBox("Accept the return? The customer returns the product, and you refund them.", "Accept")) return;
    busy(b, true);
    const { error } = await sb.rpc('return_action', { p_id: r.id, p_action: act, p_note: note });
    busy(b, false);
    if (error) return toast(errMsg(error), true);
    toast("Done"); finRet();
  });
}

async function vPartners() { const m = await partnersMod(); await m.partnersView(); ptCounts(); }

async function vReviews() {
  const [{ data: revs }, { data: cases }] = await Promise.all([
    sb.from('reviews').select('*').eq('store_id', S.id).order('created_at', { ascending: false }).limit(100),
    sb.from('order_cases').select('*').eq('store_id', S.id).order('created_at', { ascending: false }).limit(100)
  ]);
  const oids = (cases || []).map(c => c.order_id);
  const { data: ords } = oids.length ? await sb.from('orders').select('id,number,customer_name,customer_whatsapp,token').in('id', oids) : { data: [] };
  const om = Object.fromEntries((ords || []).map(o => [o.id, o]));
  const nx = LEVEL_NEXT[S.level];
  const rate = S.confirms_total ? Math.round(S.confirms_fast / S.confirms_total * 100) : null;
  const decl = S.orders_done + S.orders_declined ? Math.round(S.orders_declined / (S.orders_done + S.orders_declined) * 100) : 0;
  const CS = { open: ["Waiting for your reply", 'b-bad'], replied: ["You replied", 'b-new'], escalated: ["With the Souq team", 'b-bad'], resolved: ["Solved", 'b-ok'], closed: ["Closed", 'b-ok'] };
  $('#view').innerHTML = `${H("Reviews and issues", "How customers see you, and what you need to raise your level")}
<div class="card pad col" style="gap:12px;margin-bottom:14px"><div class="row between"><b class="h3">Your level: ${LEVELS[S.level][0]}</b><span class="badge ${LEVELS[S.level][1]}">${countAr(S.points, 'نقطة')}</span></div>
<div class="g sm-2 md-4" style="gap:10px">
  <div class="kpi" style="background:var(--cream);border-radius:12px"><span>Completed orders</span><b class="num">${n(S.orders_done)}</b></div>
  <div class="kpi" style="background:var(--cream);border-radius:12px"><span>Confirmed within two hours</span><b class="num">${rate == null ? '—' : rate + '%'}</b></div>
  <div class="kpi" style="background:var(--cream);border-radius:12px"><span>Rating</span><b class="num">${S.rating_count ? (S.rating_sum / S.rating_count).toFixed(1) : '—'}</b></div>
  <div class="kpi" style="background:var(--cream);border-radius:12px"><span>Declined</span><b class="num">${decl}%</b></div></div>
${nx ? `<div class="note n-gold small">${ic('trophy', 14)} To reach “${nx[0]}”: ${nx[1]}.</div>` : "<div class=\"note n-ok small\">Top level. Your store appears first in the market with a Star badge.</div>"}
<span class="tiny muted">Points: 10 for every completed order, plus 5 if you confirm it within an hour. An order cancelled because you didn’t reply within 24 hours counts as declined.</span></div>

<h2 class="h3" style="margin-bottom:10px">Order issues</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${cases?.length ? cases.map(c => {
    const o = om[c.order_id] || {};
    return `<article class="card ocard"><div class="oh"><b>${esc(o.number || '')}</b><span class="badge ${CS[c.status][1]}">${CS[c.status][0]}</span><span class="grow"></span><span class="small muted">${ago(c.created_at)}</span></div>
<div class="ob"><b class="small">${CASE_KINDS[c.kind]} · ${esc(o.customer_name || "Customer")}</b><p class="small" style="margin:0;white-space:pre-line">${esc(c.details)}</p>
${c.merchant_reply ? `<div class="note n-info small"><b>Your reply:</b> ${esc(c.merchant_reply)}</div>` : ''}${c.admin_note ? `<div class="note n-gold small"><b>Souq team:</b> ${esc(c.admin_note)}</div>` : ''}${c.outcome ? `<div class="note n-ok small"><b>Outcome:</b> ${esc(c.outcome)}</div>` : ''}
${['open', 'replied', 'escalated'].includes(c.status) ? `<form class="col" data-cf="${c.id}" style="gap:8px"><label class="sr" for="cr${c.id}">Your reply</label><textarea class="textarea" id="cr${c.id}" maxlength="1000" style="min-height:70px" placeholder="Apologise and explain the solution: compensation, replacement or refund">${esc(c.merchant_reply || '')}</textarea><div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm">${c.merchant_reply ? "Update reply" : "Send reply"}</button>${o.customer_whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(o.customer_whatsapp, `Hello ${o.customer_name || ''}, about the issue on your order ${o.number}:\n${trackUrl(o.token)}`)}" target="_blank" rel="noopener">${ic('wa', 16)} Contact customer</a>` : ''}</div></form>` : ''}
${c.status === 'open' ? `<span class="tiny muted">${ic('clock', 12)} If you don’t reply within 48 hours, the customer can pass it to the Souq team.</span>` : ''}</div></article>`;
  }).join('') : "<div class=\"card empty\"><b>No issues on your orders</b> If a customer opens an issue, it arrives here and you can reply.</div>"}</div>

<h2 class="h3" style="margin-bottom:10px">Reviews</h2>
<div class="card pad">${revs?.length ? revs.map(r => `<div class="review"><div class="row between"><b class="small">${esc(r.author || "Customer")} ${r.hidden ? "<span class=\"badge b-bad\">Hidden by the Souq team</span>" : ''}</b><span class="row" style="gap:6px">${stars(r.rating, 13)}<span class="tiny muted">${ago(r.created_at)}</span></span></div>${r.comment ? `<p class="small" style="margin:0;line-height:1.8">${esc(r.comment)}</p>` : ''}
${r.reply ? `<div class="rp"><b class="tiny" style="color:var(--g)">Your reply:</b> ${esc(r.reply)}</div>` : `<form class="row" data-rf="${r.id}" style="gap:6px"><label class="sr" for="rr${r.id}">Your reply</label><input class="input" id="rr${r.id}" maxlength="500" placeholder="Public reply to the review" style="min-height:40px"><button class="btn btn-l btn-sm">Reply</button></form>`}</div>`).join('') : "<p class=\"small muted\" style=\"margin:0\">No reviews yet. Customers can review after you mark the order as “Delivered”.</p>"}</div>`;
  $$('[data-cf]').forEach(f => f.onsubmit = async e => { e.preventDefault(); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('reply_case', { p_case: +f.dataset.cf, p_reply: $('textarea', f).value }); busy(b, false); if (error) return toast(errMsg(error), true); toast("Your reply was sent"); refreshBadges(); vReviews(); });
  $$('[data-rf]').forEach(f => f.onsubmit = async e => { e.preventDefault(); const v = $('input', f).value.trim(); if (!v) return; const { error } = await sb.rpc('reply_review', { p_review: +f.dataset.rf, p_reply: v }); if (error) return toast(errMsg(error), true); toast("Your reply was saved"); vReviews(); });
}

const storeTabs = k => `<div class="tabs" role="tablist" style="max-width:320px;margin-bottom:14px"><button type="button" role="tab" aria-selected="${k === 'store'}" onclick="location.hash='store'">Details</button><button type="button" role="tab" aria-selected="${k === 'license'}" onclick="location.hash='license'">Licence</button></div>`;
async function vLicense() {
  const { data: reqs } = await sb.from('license_requests').select('*').eq('store_id', S.id).order('created_at', { ascending: false });
  const st = { none: ["No licence uploaded", 'b-warn'], pending: ["Under review", 'b-new'], approved: ["Approved", 'b-ok'], rejected: ["Rejected", 'b-bad'], expired: ["Closed", 'b-bad'] }[S.license_status];
  const wait = (reqs || []).find(r => r.status === 'pending'), last = (reqs || [])[0], renew = S.license_status === 'approved';
  const left = S.license_expires ? Math.ceil((new Date(S.license_expires) - Date.now()) / 864e5) : null;
  $('#view').innerHTML = `${H("Licence", "An approved licence gives your store the “Licensed” badge and keeps it visible permanently")}${storeTabs('license')}
<div class="card pad col" style="gap:12px">
  <div class="row between"><b class="h3">Licence status</b><span class="badge ${st[1]}">${st[0]}</span></div>
  ${S.license_expires ? `<span class="small ${left != null && left <= 30 ? 'err' : 'muted'}">${ic('clock', 14)} Expires ${dateAr(S.license_expires)}${left != null && left >= 0 ? ` (${countAr(left, 'يوم')} remaining)` : ''}</span>` : ''}
  ${S.license_status === 'rejected' && S.license_note ? `<div class="note n-bad small">Reason for rejection: ${esc(S.license_note)}</div>` : ''}
  ${S.license_status === 'approved' ? `<div class="note n-ok small">${ic('shield', 15)} Your store is verified. Customers can see the “Licensed” badge.</div>` : ''}
  ${renew && !wait && last?.status === 'rejected' ? `<div class="note n-bad small">The new licence was rejected${last.note ? ': ' + esc(last.note) : ''}. Your current licence is still valid, so upload the new one again.</div>` : ''}
  ${wait ? `<div class="note n-info small">${renew ? "We received the new licence and will review it within one working day. The “Licensed” badge stays until then." : "We received your licence and will review it within one working day. Your store stays visible, and the update will appear here."}</div>` : ''}
  ${wait ? "<details id=\"lrep\"><summary class=\"small\" style=\"cursor:pointer;font-weight:700;padding:6px 0\">Uploaded the wrong file? Replace it</summary>" : ''}${`<div class="field" style="margin-top:8px"><label class="label" for="lx">Licence expiry date</label><input class="input" type="date" id="lx" min="${localDay()}" value="${wait?.expires || ''}"><span class="hint">We remind you a month before, and the badge is removed automatically if it expires.</span></div>
    <div class="field"><span class="label">${S.license_status === 'approved' ? "Update licence (on renewal)" : "Upload a photo or PDF of the licence"}</span>
    <label class="card col" for="lf" style="border-style:dashed;padding:22px;align-items:center;text-align:center;cursor:pointer;gap:6px">${ic('shield', 28, 'style="color:var(--g)"')}<b>Choose file</b><span class="small muted">A clear photo or PDF, up to 5 MB</span></label>
    <input type="file" id="lf" accept="image/*,application/pdf" class="sr"></div><div id="lst" class="small"></div>`}${wait ? '</details>' : ''}
  ${FOOD_CATS.includes(S.category) ? "<div class=\"note n-gold small\">For home food: besides the licence, you usually need food safety approval from the municipality. If you have it, upload it with the licence in the same file.</div>" : ''}
  <p class="tiny muted" style="margin:0">${ic('lock', 12)} The licence is kept in a private place that only you and the Souq team can see.</p>
</div>
${reqs?.length ? `<div class="card pad" style="margin-top:14px"><b class="h3">Log</b><div class="col" style="gap:8px;margin-top:10px">${reqs.map(r => `<div class="row between small"><span>${dateAr(r.created_at)}${r.note ? ' · ' + esc(r.note) : ''}</span><span class="badge ${{ pending: 'b-new', approved: 'b-ok', rejected: 'b-bad' }[r.status]}">${{ pending: "Under review", approved: "Approved", rejected: "Rejected" }[r.status]}</span></div>`).join('')}</div></div>` : ''}
<div class="card pad col" style="gap:6px;margin-top:14px"><b class="h3">Don’t have a licence?</b><p class="small muted" style="margin:0">Most emirates have home business licences with simple procedures. <a href="/guide?to=license">See the licence guide</a>.</p></div>`;
  const lf = $('#lf'); if (!lf) return;
  lf.onchange = async e => {
    const file = e.target.files[0]; e.target.value = ''; if (!file) return;
    const exp = $('#lx').value || null;
    if (!exp) { toast("Set the licence expiry date first", true); $('#lx').focus(); return; }
    if (file.size > 5 * 1024 * 1024 && file.type === 'application/pdf') return toast("The file is larger than 5 MB", true);
    $('#lst').innerHTML = "<span class=\"muted\">Uploading the licence…</span>";
    try {
      let blob = file, ext = 'pdf', type = file.type;
      if (file.type.startsWith('image/')) { const c = await compress(file, { max: 2000, thumb: 0, limit: 4.5e6 }); blob = c.full; ext = c.ext; type = c.full.type; }
      else if (file.type !== 'application/pdf') throw new Error("The file must be an image or a PDF");
      const path = `${S.id}/${Date.now()}.${ext}`;
      const { error } = await sb.storage.from('licenses').upload(path, blob, { contentType: type });
      if (error) throw error;
      const r = await sb.rpc('submit_license', { p_path: path, p_expires: exp }); if (r.error) throw r.error;
      if (!renew) { S.license_status = 'pending'; S.license_expires = exp; } toast(wait ? "File replaced" : "We received your licence"); vLicense();
    } catch (er) { $('#lst').innerHTML = `<span class="err">${esc(errMsg(er))}</span>`; }
  };
}

async function vShare() {
  const url = storeUrl(S.slug);
  $('#view').innerHTML = `${H("Share and QR", "The more you share your link, the more orders you get")}
<div class="g lg-2" style="gap:14px">
<div class="card pad col" style="gap:12px"><b class="h3">Your store link</b>
  <div class="row card" style="padding:6px 6px 6px 12px;gap:8px;background:var(--cream)"><span class="grow clamp1 small" dir="ltr" style="text-align:left">${esc(url)}</span><button class="btn btn-p btn-sm" id="cp">${ic('copy', 16)} Copy</button></div>
  <div class="g sm-2" style="gap:8px"><button class="btn btn-wa" id="shW">${ic('wa', 18)} WhatsApp</button><button class="btn btn-l" id="shN">${ic('share', 18)} Share</button></div>
  <div class="note n-info small">${ic('insta', 15)} Put the link in your Instagram and TikTok bio, and in your WhatsApp Business greeting message.</div>
  <div class="field"><label class="label" for="msg">Ready message for your status or groups</label><textarea class="textarea" id="msg" style="min-height:110px">${esc(`Our store is now on Souq Almasharie 🛍️\n${S.name}${S.tagline ? ' - ' + S.tagline : ''}\nBrowse the products and order directly:\n${url}`)}</textarea><button class="btn btn-l btn-sm" id="cpm" style="margin-top:8px;align-self:flex-start">${ic('copy', 16)} Copy message</button></div>
</div>
<div class="card pad col" style="gap:12px;align-items:center;text-align:center"><b class="h3">QR to print</b>
  <canvas id="qrc" width="600" height="760" style="width:240px;height:auto;border-radius:14px;box-shadow:var(--sh)"></canvas>
  <span class="small muted">Your store’s logo is in the middle of the code. Put it on boxes, cards and at the till.</span>
  <button class="btn btn-p" id="dl">${ic('download', 18)} Download QR image</button></div>
</div>`;
  const msg = `Browse the ${S.name} store on Souq Almasharie:\n${url}`;
  $('#cp').onclick = () => copy(url, "Link copied");
  $('#cpm').onclick = async () => { try { await navigator.clipboard.writeText($('#msg').value); toast("Message copied"); } catch { } };
  $('#shW').onclick = () => open('https://wa.me/?text=' + encodeURIComponent(msg), '_blank', 'noopener');
  $('#shN').onclick = () => share(S.name, url, S.tagline || '');
  await loadQR();
  await drawQR($('#qrc'), url);
  $('#dl').onclick = () => { try { const a = document.createElement('a'); a.download = `qr-${S.slug}.png`; a.href = $('#qrc').toDataURL('image/png'); a.click(); } catch { toast("We couldn’t download the image. Take a screenshot of the code", true); } };
}
function loadQR() {
  if (window.qrcode) return Promise.resolve();
  return new Promise((res, rej) => { const s = document.createElement('script'); s.src = '/assets/vendor/qrcode.js'; s.onload = res; s.onerror = rej; document.head.appendChild(s); });
}
async function drawQR(cv, url) {
  const q = window.qrcode(0, 'H'); q.addData(url); q.make();
  const x = cv.getContext('2d'), W = cv.width, m = q.getModuleCount();
  x.fillStyle = '#0F3D2E'; x.fillRect(0, 0, W, cv.height);
  x.fillStyle = '#fff'; roundRect(x, 40, 40, W - 80, W - 80, 28); x.fill();
  const size = W - 200, cell = size / m, o = 100;
  const c0 = Math.floor(m * 0.4), c1 = Math.ceil(m * 0.6);
  const finder = (r, c) => (r < 7 && c < 7) || (r < 7 && c >= m - 7) || (r >= m - 7 && c < 7);
  x.fillStyle = '#0F3D2E';
  for (let r = 0; r < m; r++) for (let c = 0; c < m; c++) {
    if (!q.isDark(r, c) || finder(r, c) || (r >= c0 && r < c1 && c >= c0 && c < c1)) continue;
    x.fillRect(o + c * cell, o + r * cell, cell + 0.5, cell + 0.5);
  }
  [[0, 0], [0, m - 7], [m - 7, 0]].forEach(([r, c]) => {
    const X = o + c * cell, Y = o + r * cell;
    x.fillStyle = '#0F3D2E'; roundRect(x, X, Y, cell * 7, cell * 7, cell * 0.9); x.fill();
    x.fillStyle = '#fff'; roundRect(x, X + cell, Y + cell, cell * 5, cell * 5, cell * 0.5); x.fill();
    x.fillStyle = '#0F3D2E'; roundRect(x, X + cell * 2, Y + cell * 2, cell * 3, cell * 3, cell * 0.5); x.fill();
  });

  const L = (c1 - c0) * cell, LX = o + c0 * cell, LY = o + c0 * cell;
  x.fillStyle = '#fff'; roundRect(x, LX - cell * 0.4, LY - cell * 0.4, L + cell * 0.8, L + cell * 0.8, L * 0.24); x.fill();
  const load = src => new Promise((res, rej) => { const im = new Image(); im.crossOrigin = 'anonymous'; im.onload = () => res(im); im.onerror = rej; im.src = src; });
  let logo = null, own = false;
  if (S.logo_url) { try { logo = await load(S.logo_url); own = true; } catch { } }
  if (!logo) { try { logo = await load('assets/img/logo.webp'); } catch { } }
  if (logo) {
    x.save(); roundRect(x, LX, LY, L, L, L * 0.2); x.clip();
    if (own) { const s = Math.max(L / logo.width, L / logo.height); x.drawImage(logo, LX + (L - logo.width * s) / 2, LY + (L - logo.height * s) / 2, logo.width * s, logo.height * s); }
    else { const s = Math.min(L * 0.9 / logo.width, L * 0.9 / logo.height); x.drawImage(logo, LX + (L - logo.width * s) / 2, LY + (L - logo.height * s) / 2, logo.width * s, logo.height * s); }
    x.restore();
  }
  x.textAlign = 'center'; x.direction = 'ltr';
  x.fillStyle = '#fff'; x.font = '800 40px Almarai, Tahoma, sans-serif'; x.fillText(S.name.slice(0, 26), W / 2, W + 50);
  x.fillStyle = '#F2D57A'; x.font = '700 26px Almarai, Tahoma, sans-serif'; x.fillText("Scan and order · Souq Almasharie", W / 2, W + 100);
}
function roundRect(x, a, b, w, h, r) { x.beginPath(); x.moveTo(a + r, b); x.arcTo(a + w, b, a + w, b + h, r); x.arcTo(a + w, b + h, a, b + h, r); x.arcTo(a, b + h, a, b, r); x.arcTo(a, b, a + w, b, r); x.closePath(); }

async function exportOrders() {
  const b = $('#xls'); busy(b, true);
  const { data, error } = await sb.from('orders').select('number,created_at,status,customer_name,customer_whatsapp,customer_area,customer_emirate,delivery_date,tracking_no,fulfillment,items,subtotal,delivery_fee,customer_note,decline_reason').eq('store_id', S.id).order('created_at', { ascending: false }).limit(5000);
  busy(b, false); if (error) return toast(errMsg(error), true);
  if (!data.length) return toast("You have no orders to export", true);
  const F = FULFILL;
  const q = v => `"${String(v ?? '').replace(/"/g, '""').replace(/\r?\n/g, ' ')}"`;
  const rows = [["Order number", "Date", "Status", "Customer", "Mobile", "Area", "Pickup", "Delivery day", "Tracking number", "Products", "Total", "Delivery", "Total", "Customer note", "Reason for voiding"]]
    .concat(data.map(o => [o.number, new Date(o.created_at).toLocaleString('en-GB'), ORDER_STATUS[o.status]?.[0] || o.status, o.customer_name, o.customer_whatsapp, [o.customer_emirate, o.customer_area].filter(Boolean).join(", "), F[o.fulfillment] || o.fulfillment, o.delivery_date, o.tracking_no,
      (o.items || []).map(i => `${i.name}${i.opt ? ' (' + i.opt + ')' : ''} × ${i.qty}`).join(' | '), o.subtotal, o.delivery_fee ?? '', Number(o.subtotal || 0) + Number(o.delivery_fee || 0), o.customer_note, o.decline_reason]));
  const csv = '\ufeff' + rows.map(r => r.map(q).join(',')).join('\r\n');
  const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  a.download = `orders-${S.slug}-${localDay()}.csv`; document.body.appendChild(a); a.click(); a.remove();
  toast(`Exported ${countAr(data.length, 'طلب')}`);
}

async function vSupport() {
  $('#view').innerHTML = `${H("Support", "We reply to you here, usually within one working day", '<button class="btn btn-p" id="nt">' + ic('plus', 18) + " New ticket</button>")}<div id="tl">${'<div class="card" style="height:70px"></div>'}</div>`;
  const sa = () => { const ok = S.support_until && new Date(S.support_until) > new Date();
    return `<div class="card pad col" style="gap:8px;margin-bottom:14px"><b>${ic('lock', 16)} Support access to your store</b><p class="small muted" style="margin:0">If you want support to change something in your store or products, allow them for a while. Every change they make is recorded in their name, and the permission ends by itself.</p>
${ok ? `<div class="note n-ok small">Support can edit your store until ${new Date(S.support_until).toLocaleString(DL, { hour: 'numeric', minute: '2-digit', day: 'numeric', month: 'short' })}</div><button class="btn btn-l btn-sm" id="sa0" style="align-self:flex-start">Cancel permission now</button>`
     : `<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-sa="24">Allow for 24 hours</button><button class="btn btn-l btn-sm" data-sa="72">Allow for 3 days</button></div>`}</div>`; };
  const bindSa = () => {
    $$('[data-sa]').forEach(b => b.onclick = async () => { const { data, error } = await sb.rpc('grant_support', { p_hours: +b.dataset.sa }); if (error) return toast(errMsg(error), true); S.support_until = data; $('#sab').innerHTML = sa(); bindSa(); toast("You allowed support"); });
    const z = $('#sa0'); if (z) z.onclick = async () => { const { error } = await sb.rpc('grant_support', { p_hours: 0 }); if (error) return toast(errMsg(error), true); S.support_until = null; $('#sab').innerHTML = sa(); bindSa(); toast("Permission cancelled"); };
  };
  if (!SUPPORT) { $('#tl').insertAdjacentHTML('beforebegin', `<div id="sab">${sa()}</div>`); bindSa(); }
  const { data: { user } } = await sb.auth.getUser();
  const go = () => supportList($('#tl'), { uid: user.id, storeId: S.id, onChange: refreshBadges });
  $('#nt').onclick = () => newTicket({ kind: 'store', onDone: go });
  go();
}

async function vSetup() { (await extra()).setupView(H, SETUP.filter(x => allow(x[0])), await partnersOpen() ? '' : SOON); }
async function vStaff() { await (await extra()).staffView('store', H, S.name); }
async function vLook() { await (await extra()).lookView(H); }
const VIEWS = { setup: vSetup, staff: vStaff, look: vLook, finance: vFinance, partners: vPartners, home: vHome, orders: vOrders, products: vProducts, store: vStore, delivery: vDelivery, ops: vDelivery, policies: vPolicies, status: vStatus, reviews: vReviews, share: vShare, license: vLicense, support: vSupport };
boot();
