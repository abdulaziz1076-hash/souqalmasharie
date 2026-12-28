// لوحة شركة التوصيل: الطلبات، الأسعار، الحساب مع المتاجر، والموظفين
import { sb, $, $$, esc, ic, money, n, ago, dateAr, dayAr, whenAr, toast, sheet, confirmBox, busy, errMsg, waLink, waShare, normPhone, localPhone, copy, siteUrl, brand, logout as doLogout, myRole, setTitle, CONFIGURED, countAr, pushCard, ding, REGIONS, regionName, EMIRATES, slotText, parseNum, SHIP_ST, SUPPORT_WHATSAPP } from '../core.js?v=48';
import { gmaps } from '../map.js?v=48';

const app = $('#app');
let P, OWN = false, PERMS = null, C = { new: 0 }, tab = 'new';
const has = p => OWN || (PERMS || []).includes(p);
const NAV = [['ship', 'التوصيل', 'truck', 'ship'], ['rates', 'الأسعار', 'wallet', 'rates'], ['money', 'الحساب', 'chart', 'money'], ['staff', 'الموظفين', 'users', 'owner'], ['info', 'بيانات الشركة', 'settings', 'owner']];
const allow = k => { const x = NAV.find(v => v[0] === k); return !!x && (x[3] === 'owner' ? OWN : has(x[3])); };
const VIEWS = { ship: vShip, rates: vRates, money: vMoney, staff: vStaff, info: vInfo };
const CUR = () => { const k = decodeURIComponent(location.hash.slice(1)); return allow(k) ? k : (NAV.find(x => allow(x[0])) || ['ship'])[0]; };
const H = (t, s = '', r = '') => `<div class="row between wrapx" style="gap:10px;margin-bottom:14px"><div><h1 class="h2">${t}</h1>${s ? `<p class="small muted" style="margin:2px 0 0">${s}</p>` : ''}</div>${r}</div>`;
const fail = (m, retry = true) => { app.innerHTML = `<div class="wrap sec"><div class="card empty"><h1 class="h3">${m}</h1><div style="margin-top:14px">${retry ? '<button class="btn btn-p" id="again">جرّب مرة ثانية</button>' : '<a class="btn btn-p" href="/account">حسابي</a>'}</div></div></div>`; const b = $('#again'); if (b) b.onclick = () => location.reload(); };

async function boot() {
  setTitle('لوحة الشريك');
  if (!CONFIGURED) return;
  const { data: { session } } = await sb.auth.getSession();
  if (!session) return location.replace('/login?next=' + encodeURIComponent('/partner'));
  const { data, error } = await sb.rpc('partner_home');
  if (error) return fail(esc(errMsg(error)));
  if (!data) { const r = await myRole(true).catch(() => null); return r?.store || r?.admin ? fail('هذا الحساب ما عنده لوحة شريك', false) : location.replace('/account'); }
  use(data);
  setTitle('لوحة ' + P.name);
  document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('لوحة الشريك')}<span class="grow row" style="justify-content:flex-end;min-width:0"><b class="clamp1" style="font-size:15px">${esc(P.name)}</b></span></div></div></header>`);
  const L = NAV.filter(x => allow(x[0])), dot = k => k === 'ship' ? '<span class="dot" data-badge></span>' : '';
  app.innerHTML = `<div class="wrap dash"><nav class="dnav" aria-label="أقسام اللوحة">${L.map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 19)}<span>${l}</span>${dot(k)}</a>`).join('')}<div class="hr" style="margin:8px 0"></div><a href="${help()}" target="_blank" rel="noopener">${ic('wa', 19)}<span>كلم الإدارة</span></a><a href="/account">${ic('user', 19)}<span>حسابي</span></a><button id="lo1">${ic('logout', 19)}<span>خروج</span></button></nav>
<div><section id="view" aria-live="polite"></section></div></div>
<nav class="botnav" aria-label="التنقل">${L.slice(0, 3).map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 22)}${k === 'ship' ? '<span class="cnt" data-badge></span>' : ''}${l}</a>`).join('')}<button id="more">${ic('more', 22)}المزيد</button></nav>`;
  document.body.classList.add('has-bn');
  $('#lo1').onclick = () => doLogout();
  $('#more').onclick = () => { const s = sheet('المزيد', `<div class="menu-list">${L.slice(3).map(([k, l, i]) => `<a href="#${k}">${ic(i)}<span class="grow">${l}</span></a>`).join('')}<a href="${help()}" target="_blank" rel="noopener">${ic('wa')}<span class="grow">كلم الإدارة على واتساب</span></a><a href="/account">${ic('user')}<span class="grow">حسابي</span></a><button id="lo2">${ic('logout')}<span class="grow">خروج</span></button></div>`); $$('a[href^="#"]', s.body).forEach(a => a.addEventListener('click', () => s.close())); $('#lo2', s.body).onclick = () => doLogout(); };
  window.VIEW_NAV = k => { if (!VIEWS[k]) return false; history.replaceState(null, '', '#' + k); route(); return true; };
  addEventListener('hashchange', route);
  badge(); route();
  setInterval(() => { if (!document.hidden) refresh(); }, 30000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
}
const help = () => waLink(SUPPORT_WHATSAPP, `السلام عليكم، أنا من ${P.name}، شريك توصيل في سوق المشاريع`);
function use(d) { P = d.p; OWN = !!d.owner; PERMS = d.perms; C = { new: d.new, live: d.live, month: d.month }; }
function badge() { $$('[data-badge]').forEach(e => e.textContent = C.new || ''); document.title = (C.new ? `(${C.new}) ` : '') + 'لوحة ' + P.name; }
async function refresh() {
  const { data } = await sb.rpc('partner_home'); if (!data) return;
  const was = C.new; use(data); badge();
  if (C.new > was) { ding(); toast('وصلكم طلب توصيل جديد'); }
  if (C.new !== was && CUR() === 'ship' && !$('.ovl')) vShip();
}
function route() {
  const k = CUR();
  $$('[data-nav]').forEach(a => { const on = a.dataset.nav === k; a.classList.toggle('on', on); if (on) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
  $('#view').innerHTML = '<div class="sk" style="height:200px"></div>'; scrollTo(0, 0);
  if (!NAV.some(x => allow(x[0]))) { $('#view').innerHTML = '<div class="card empty"><b>ما عندك صلاحيات للحين</b>كلم صاحب الشركة يعطيك صلاحية.</div>'; return; }
  VIEWS[k]().catch(e => { console.error(e); $('#view').innerHTML = `<div class="card empty"><b>صار خطأ</b>${esc(errMsg(e))}</div>`; });
}

// ---------- التوصيل ----------
const TABS = [['new', 'جديدة'], ['live', 'جارية'], ['done', 'منتهية']];
const safe = u => /^https:\/\//.test(u || '') ? u : '';
const when = h => h.delivery_date ? `${dayAr(h.delivery_date)}${slotText(h.info) ? ' · ' + slotText(h.info) : ''}` : h.due_at ? whenAr(h.due_at) : 'حسب الاتفاق';
const drvUrl = h => siteUrl() + 'driver?k=' + h.key;
let LIST = [];
async function vShip() {
  const { data, error } = await sb.rpc('partner_ships', { p_tab: tab }); if (error) throw error;
  if (CUR() !== 'ship') return;
  LIST = data; const off = !P.takes || !Object.keys(P.rates || {}).length;
  $('#view').innerHTML = `${H('التوصيل', C.month ? `سلّمتوا ${countAr(C.month, 'طلب')} هالشهر` : 'طلبات المتاجر توصلكم هني')}
<div id="pushBox" hidden style="margin-bottom:14px"></div>
${!P.is_active ? '<div class="note n-bad" style="margin-bottom:14px"><b>حسابكم موقوف من الإدارة.</b> ما توصلكم طلبات جديدة. كلمونا على الواتساب.</div>' : off ? `<div class="note n-warn" style="margin-bottom:14px"><b>المتاجر ما تشوفكم للحين.</b> ${has('rates') ? '<a href="#rates"><b>اكتبوا أسعاركم وشغّلوا الاستقبال</b></a>' : 'صاحب الشركة لازم يكتب الأسعار ويشغّل الاستقبال'}.</div>` : ''}
<div class="tabs" role="tablist" style="max-width:460px;margin-bottom:14px">${TABS.map(([k, l]) => `<button role="tab" data-t="${k}" aria-selected="${k === tab}">${l}${k === 'new' && C.new ? ` (${C.new})` : k === 'live' && C.live ? ` (${C.live})` : ''}</button>`).join('')}</div>
<div class="col" style="gap:12px">${LIST.length ? LIST.map(card).join('') : `<div class="card empty"><b>${{ new: 'ما فيه طلبات جديدة', live: 'ما فيه طلبات جارية', done: 'ما فيه طلبات منتهية' }[tab]}</b>${tab === 'new' ? 'أول ما يرسل لكم متجر طلب يطلع هني.' : ''}</div>`}</div>`;
  pushCard($('#pushBox'), { title: 'تنبيه طلبات التوصيل على جوالك', why: 'يوصلك إشعار أول ما يرسل لكم متجر طلب' });
  $$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; vShip(); });
  $$('[data-a]').forEach(b => b.onclick = () => act(LIST.find(h => h.id === b.dataset.h), b.dataset.a, b));
}
function card(h) {
  const [l, c] = h.status === 'sent' ? ['ينتظر ردكم', 'b-gold'] : SHIP_ST[h.status], s = h.store, cu = h.customer;
  const B = (a, t, k = 'btn-l') => `<button class="btn ${k}" data-a="${a}" data-h="${h.id}">${t}</button>`;
  const pick = s.lat ? gmaps(s.lat, s.lng) : '';
  const acts = { sent: `<div class="g sm-2" style="gap:8px">${B('accept', ic('check', 18) + ' نقبل الطلب', 'btn-p')}${B('reject', 'نعتذر', 'btn-bad')}</div>`,
    accepted: `${h.driver ? '' : B('driver', ic('user', 18) + ' حدد السايق', 'btn-p btn-block')}<div class="g sm-2" style="gap:8px">${B('picked', 'استلمناه من المتجر', h.driver ? 'btn-p' : 'btn-l')}${B('reject', 'نعتذر', 'btn-bad')}</div>`,
    picked: `<div class="g sm-2" style="gap:8px">${B('delivered', ic('check', 18) + ' تسلّم', 'btn-p')}${B('failed', 'ما تسلّم', 'btn-bad')}</div>`,
    failed: `<div class="g sm-2" style="gap:8px">${B('picked', 'نحاول مرة ثانية', 'btn-p')}${B('returned', 'رجعناه للمتجر')}</div>` }[h.status] || '';
  return `<article class="card ocard"><div class="oh"><b class="num" style="font-size:16px">${esc(h.number)}</b><span class="badge ${c}">${l}</span>${h.status === 'accepted' && !['ready', 'out'].includes(h.order_status) ? '<span class="badge b-warn">المتجر يجهزه</span>' : h.status === 'accepted' ? '<span class="badge b-ok">جاهز للاستلام</span>' : ''}<span class="grow"></span><span class="small muted">${ago(h.closed_at || h.sent_at)}</span></div>
<div class="ob">
<div class="kv"><span>${ic('store', 15)} من</span><span><b>${esc(s.name)}</b> · ${esc([s.area, s.emirate].filter(Boolean).join('، '))}</span></div>
<div class="kv"><span>${ic('pin', 15)} إلى</span><span><b>${esc(regionName(h.region))}</b>${cu?.area ? ' · ' + esc(cu.area) : ''}</span></div>
${['delivered', 'returned', 'rejected', 'cancelled'].includes(h.status) ? '' : `<div class="kv"><span>${ic('clock', 15)} الموعد</span><span>${esc(when(h))}</span></div>`}
<div class="kv"><span>${ic('box', 15)} القطع</span><span>${h.items.map(i => `${esc(i.name)} × ${i.qty}`).join('، ')}</span></div>
<div class="kv"><span>${ic('wallet', 15)} يحصّل السايق</span><b class="num">${h.collected != null ? money(h.collected) : h.collect > 0 ? money(h.collect) : 'ولا شي'}</b></div>
<div class="kv"><span>أجرة التوصيل</span><b class="num">${money(h.price)}</b></div>
${cu && !['delivered', 'returned'].includes(h.status) ? `<div class="kv"><span>${ic('user', 15)} العميل</span><span>${esc(cu.name || '')} · <a href="tel:+${esc(cu.phone)}" dir="ltr">${esc(localPhone(cu.phone))}</a></span></div>` : ''}
${h.note ? `<div class="note n-info small">${ic('edit', 13)} ${esc(h.note)}</div>` : ''}${h.reason ? `<div class="note ${h.status === 'failed' ? 'n-warn' : 'n-bad'} small">${esc(h.reason)}</div>` : ''}
${h.driver && !['rejected', 'cancelled'].includes(h.status) ? `<div class="card row" style="padding:10px 12px;gap:10px;box-shadow:none;background:var(--cream)">${ic('truck', 18)}<span class="grow small">السايق: <b>${esc(h.driver)}</b></span>${h.key ? `<button class="link small" data-a="driver" data-h="${h.id}">غيّره</button><button class="btn btn-wa btn-sm" data-a="wa" data-h="${h.id}">${ic('wa', 15)} أرسل الرابط</button>` : ''}</div>` : ''}
${acts}
${cu && ['accepted', 'picked', 'failed'].includes(h.status) ? `<div class="row wrapx" style="gap:14px">${pick ? `<a class="small" href="${esc(pick)}" target="_blank" rel="noopener">${ic('pin', 14)} موقع المتجر</a>` : ''}${safe(cu.location) ? `<a class="small" href="${esc(cu.location)}" target="_blank" rel="noopener">${ic('pin', 14)} موقع العميل</a>` : ''}${s.phone ? `<a class="small" href="${waLink(s.phone, `السلام عليكم، بخصوص توصيل الطلب ${h.number}`)}" target="_blank" rel="noopener">${ic('wa', 14)} كلّم المتجر</a>` : ''}</div>` : ''}
</div></article>`;
}
async function run(h, a, p = {}) {
  const { error } = await sb.rpc('ship_act', { p_id: h.id, p_action: a, p });
  if (error) { if (/bad_transition|not_allowed/.test(error.message)) { $$('.ovl').forEach(x => x.remove()); document.body.style.overflow = ''; vShip(); } toast(errMsg(error), true); return false; }
  const { data } = await sb.rpc('partner_home'); if (data) { use(data); badge(); }
  return true;
}
const drvMsg = h => `${h.driver}، عندك توصيل ${h.number} من ${h.store.name} إلى ${regionName(h.region)}.\nالتفاصيل والموقع هني، واضغط بعد كل خطوة:\n${drvUrl(h)}`;
async function act(h, a, btn) {
  if (!h) return;
  if (a === 'wa') return open(waLink(h.driver_phone, drvMsg(h)), '_blank', 'noopener');
  if (a === 'accept') { busy(btn, true); const ok = await run(h, 'accept'); busy(btn, false); if (ok) { toast('قبلتوا الطلب، ووصل المتجر تنبيه'); tab = 'live'; vShip(); } return; }
  if (a === 'picked') { if (!await confirmBox(h.status === 'failed' ? 'بتحاولون مرة ثانية؟ العميل يوصله تنبيه إن الطلب في الطريق.' : 'استلمتوا الطلب من المتجر؟ العميل يوصله تنبيه إنه في الطريق.', 'نعم')) return; busy(btn, true); const ok = await run(h, 'picked'); busy(btn, false); if (ok) vShip(); return; }
  if (a === 'driver') {
    let last = null; try { last = JSON.parse(localStorage.getItem('sq_drv') || '[]'); } catch { } last = last || [];
    const s = sheet('السايق', `<form class="col" id="df" style="gap:12px" novalidate>${last.length ? `<div class="row wrapx" style="gap:6px">${last.map((d, i) => `<button type="button" class="chip" data-d="${i}">${esc(d.n)}</button>`).join('')}</div>` : ''}
<div class="field"><label class="label" for="dn">اسمه</label><input class="input" id="dn" maxlength="60" value="${esc(h.driver || '')}"></div><div class="field"><label class="label" for="dp">جواله (واتساب)</label><input class="input" id="dp" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(localPhone(h.driver_phone))}"><span class="hint">نجهز له رابط فيه الموقع والمبلغ وأزرار التسليم، بدون حساب. إذا غيّرت السايق، الرابط القديم يوقف.</span></div><div class="err" id="de" role="alert"></div><button class="btn btn-p">احفظ وجهّز الرابط</button></form>`);
    $$('[data-d]', s.body).forEach(b => b.onclick = () => { const d = last[+b.dataset.d]; $('#dn', s.body).value = d.n; $('#dp', s.body).value = localPhone(d.p); });
    $('#df', s.body).onsubmit = async e => {
      e.preventDefault(); const nm = $('#dn', s.body).value.trim(), ph = normPhone($('#dp', s.body).value);
      if (nm.length < 2) return $('#de', s.body).textContent = 'اكتب اسم السايق'; if (!/^\d{11,15}$/.test(ph)) return $('#de', s.body).textContent = 'اكتب جواله صح، مثال 0501234567';
      busy(e.submitter, true); const ok = await run(h, 'driver', { name: nm, phone: ph }); busy(e.submitter, false); if (!ok) return;
      try { localStorage.setItem('sq_drv', JSON.stringify([{ n: nm, p: ph }, ...last.filter(d => d.p !== ph)].slice(0, 8))); } catch { }
      s.close(); await vShip(); const x = LIST.find(y => y.id === h.id); if (!x?.key) return;
      const z = sheet('رابط السايق جاهز', `<div class="col" style="gap:12px"><p class="small" style="margin:0;line-height:1.9">أرسله لـ <b>${esc(nm)}</b>. يشوف فيه موقع المتجر والعميل والمبلغ، ويضغط "استلمته" و"سلّمته"، والكل يوصله التحديث.</p><a class="btn btn-wa" href="${waLink(ph, drvMsg(x))}" target="_blank" rel="noopener">${ic('wa', 18)} أرسل له على الواتساب</a><button class="btn btn-l" id="cpd">${ic('copy', 16)} انسخ الرابط</button></div>`);
      $('#cpd', z.body).onclick = () => copy(drvUrl(x), 'نسخنا الرابط');
    };
    return;
  }
  if (a === 'delivered') return doneSheet(h, async amt => { const ok = await run(h, 'delivered', { amount: amt }); if (ok) { toast('انسجل التسليم'); vShip(); } return ok; });
  const R = { reject: ['الاعتذار عن الطلب', ['ما عندنا سايق متوفر', 'المنطقة بعيدة', 'الموعد ما يناسب'], 'اعتذرنا', 'المتجر يشوف السبب ويختار شركة ثانية.'], failed: ['ما تسلّم الطلب', ['العميل ما يرد', 'العنوان غلط', 'العميل طلب موعد ثاني', 'العميل رفض يستلم'], 'انسجل', 'يوصل المتجر على طول. بعدها تحاولون مرة ثانية أو ترجعونه.'], returned: ['رجوع الطلب للمتجر', ['العميل رفض يستلم', 'ما قدرنا نوصل للعميل'], 'انسجل الرجوع', h.return_fee > 0 ? `تنحسب رسوم الرجوع ${h.return_fee} درهم على المتجر.` : ''] }[a];
  reasonSheet(R, h.reason, async t => { const ok = await run(h, a, { text: t }); if (ok) { toast(R[2]); vShip(); } return ok; });
}
export function reasonSheet([title, opts, , hint], val, done) {
  const s = sheet(title, `<form class="col" id="rf" style="gap:12px" novalidate><div class="row wrapx" style="gap:6px">${opts.map(o => `<button type="button" class="chip" data-o>${o}</button>`).join('')}</div><div class="field"><label class="label" for="rt">السبب</label><input class="input" id="rt" maxlength="200" value="${esc(val || '')}">${hint ? `<span class="hint">${hint}</span>` : ''}</div><div class="err" id="re" role="alert"></div><button class="btn btn-p">أكد</button></form>`);
  $$('[data-o]', s.body).forEach(b => b.onclick = () => $('#rt', s.body).value = b.textContent);
  $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const t = $('#rt', s.body).value.trim(); if (!t) return $('#re', s.body).textContent = 'اكتب السبب أو اختر واحد'; busy(e.submitter, true); const ok = await done(t); busy(e.submitter, false); if (ok) s.close(); };
}
export function doneSheet(h, done) {
  const s = sheet('تسلّم الطلب', `<form class="col" id="xf" style="gap:12px" novalidate><div class="field"><label class="label" for="xa">كم حصّل السايق من العميل؟ (درهم)</label><input class="input" id="xa" inputmode="decimal" value="${h.collect}"><span class="hint">${h.collect > 0 ? `المطلوب ${h.collect} درهم. إذا استلم أقل أو أكثر، اكتب المبلغ الصحيح.` : 'المتجر كتب إنه ما فيه تحصيل. إذا ما استلم شي، خله صفر.'}</span></div><div class="err" id="xe" role="alert"></div><button class="btn btn-p">أكد التسليم</button></form>`);
  $('#xf', s.body).onsubmit = async e => {
    e.preventDefault(); const v = parseNum($('#xa', s.body).value) ?? 0; if (!(v >= 0)) return $('#xe', s.body).textContent = 'اكتب المبلغ رقم';
    if (Math.abs(v - h.collect) > 0.009 && !await confirmBox(`المطلوب ${h.collect} درهم وأنت كاتب ${v}. متأكد؟`, 'نعم، هذا الصحيح')) return;
    busy(e.submitter, true); const ok = await done(v); busy(e.submitter, false); if (ok) s.close();
  };
}

// ---------- الأسعار ----------
async function vRates() {
  const R = P.rates || {};
  $('#view').innerHTML = `${H('الأسعار', 'المتجر يشوف سعركم لإمارة العميل، ويرسل لكم الطلب بضغطة')}
<form id="rf" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:10px"><label class="switch"><input type="checkbox" id="tk" ${P.takes ? 'checked' : ''}><span class="tr"></span><span>نستقبل طلبات الحين</span></label><span class="hint">إذا طفيته ما توصلكم طلبات جديدة، واللي عندكم تكملونها عادي.</span></div>
<fieldset class="card pad col" style="gap:10px;border:1px solid var(--line);margin:0"><legend class="sr">من وين تستلمون</legend><b class="h3">من وين تستلمون؟</b><span class="hint" style="margin-top:-6px">متاجر الإمارات اللي تختارونها بس تشوفكم. إذا ما اخترتوا شي، كل الإمارات.</span><div class="row wrapx" style="gap:8px">${EMIRATES.map(e => `<label class="chip" style="cursor:pointer"><input type="checkbox" data-e value="${e}" ${(P.emirates || []).includes(e) ? 'checked' : ''} style="accent-color:var(--g)"> ${e}</label>`).join('')}</div></fieldset>
<div class="card pad col" style="gap:10px"><b class="h3">سعر التوصيل إلى</b><span class="hint" style="margin-top:-6px">بالدرهم. المنطقة اللي ما توصلون لها خلوها فاضية.</span><div class="g sm-2 md-3" style="gap:10px">${REGIONS.map((r, i) => `<div class="field" style="margin:0"><label class="label" for="r${i}">${regionName(r)}</label><input class="input" id="r${i}" data-r="${r}" inputmode="decimal" value="${R[r] ?? ''}" placeholder="ما نوصل"></div>`).join('')}</div></div>
<div class="card pad col" style="gap:12px"><div class="field" style="margin:0"><label class="label" for="rfee">رسوم الرجوع إذا العميل ما استلم (درهم)</label><input class="input" id="rfee" inputmode="decimal" value="${P.return_fee || ''}" placeholder="0" style="max-width:180px"><span class="hint">يشوفها المتجر قبل ما يرسل لكم.</span></div>
<div class="field" style="margin:0"><label class="label" for="nt">ملاحظة للمتاجر (اختياري)</label><input class="input" id="nt" maxlength="200" value="${esc(P.ship_note || '')}" placeholder="مثال: نستلم لين 6 المغرب، وعندنا سيارات مبردة"></div></div>
<div class="err" id="er" role="alert"></div><button class="btn btn-p">احفظ</button></form>`;
  $('#rf').onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#er').textContent = m; $('#er').scrollIntoView({ block: 'center' }); }, rates = {}; er('');
    for (const x of $$('[data-r]')) { if (!x.value.trim()) continue; const v = parseNum(x.value); if (!(v >= 0 && v <= 2000)) { x.focus(); return er(`سعر ${regionName(x.dataset.r)} لازم رقم من 0 إلى 2000`); } rates[x.dataset.r] = v; }
    const fee = parseNum($('#rfee').value) ?? 0; if (!(fee >= 0 && fee <= 2000)) return er('رسوم الرجوع لازم رقم');
    if ($('#tk').checked && !Object.keys(rates).length) return er('اكتبوا سعر منطقة وحدة على الأقل عشان تستقبلون طلبات');
    busy(e.submitter, true); const { error } = await sb.rpc('partner_save', { p: { rates, takes: $('#tk').checked, return_fee: fee, ship_note: $('#nt').value.trim(), emirates: $$('[data-e]:checked').map(c => c.value) } }); busy(e.submitter, false);
    if (error) return er(errMsg(error)); const { data } = await sb.rpc('partner_home'); use(data); toast('انحفظ'); 
  };
}

// ---------- الحساب مع المتاجر ----------
const SET_ST = { sent: ['ينتظر تأكيد المتجر', 'b-warn'], ok: ['مؤكد', 'b-ok'], disputed: ['المتجر اعترض', 'b-bad'] };
async function vMoney() {
  const { data: D, error } = await sb.rpc('partner_money'); if (error) throw error;
  if (CUR() !== 'money') return;
  const give = D.stores.filter(s => s.net > 0).reduce((a, s) => a + Number(s.net), 0), take = D.stores.filter(s => s.net < 0).reduce((a, s) => a - Number(s.net), 0);
  $('#view').innerHTML = `${H('الحساب', 'اللي حصّله السايق ناقص أجرة التوصيل')}
<div class="g sm-2" style="gap:12px;margin-bottom:14px"><div class="card kpi"><span>عليكم للمتاجر</span><b class="num">${money(give)}</b></div><div class="card kpi"><span>لكم عند المتاجر</span><b class="num">${money(take)}</b></div></div>
<div class="note n-info small" style="margin-bottom:14px">سوق المشاريع ما يستلم أي مبلغ. حوّلوا للمتجر مباشرة، وسجّلوها هني عشان يأكد ويتقفل الحساب.</div>
<div class="col" style="gap:12px">${D.stores.length ? D.stores.map(s => `<article class="card pad col" style="gap:8px"><div class="row between wrapx"><b>${esc(s.name)}</b><b class="num" style="color:${s.net >= 0 ? 'var(--g)' : '#8A6510'}">${s.net >= 0 ? 'عليكم' : 'لكم'} ${money(Math.abs(s.net))}</b></div>
<span class="small muted">${countAr(s.n, 'طلب')} · حصّلتوا ${money(s.collected)} · أجرتكم ${money(s.charge)}</span>
<details><summary class="small">التفاصيل</summary><div class="col" style="gap:0;margin-top:6px">${s.list.map(x => `<div class="row between small" style="padding:7px 0;border-top:1px dashed var(--line)"><span>${esc(x.number)}${x.status === 'returned' ? ' · رجع' : ''} <span class="tiny muted">${dateAr(x.at)}</span></span><span class="num">${n(x.collected)} − ${n(x.charge)}</span></div>`).join('')}</div></details>
<div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-s="${s.id}">${s.net >= 0 ? 'سجّل إنكم حولتوا' : 'سجّل إنكم استلمتوا'}</button>${s.phone ? `<a class="btn btn-wa btn-sm" href="${waLink(s.phone, `السلام عليكم، من ${P.name}. حساب التوصيل: ${s.net >= 0 ? 'لكم عندنا' : 'لنا عندكم'} ${Math.abs(s.net)} درهم عن ${s.n} طلبات.`)}" target="_blank" rel="noopener">${ic('wa', 15)} كلّمه</a>` : ''}</div></article>`).join('') : '<div class="card empty"><b>الحسابات مقفولة</b>أول ما يتسلّم طلب جديد يطلع حسابه هني.</div>'}</div>
${D.settles.length ? `<h2 class="h3" style="margin:20px 0 10px">السجل</h2><div class="card pad col" style="gap:0">${D.settles.map(t => `<div class="col" style="gap:3px;padding:10px 0;border-top:1px solid var(--line)"><div class="row between wrapx small"><span><b>${esc(t.store || 'متجر')}</b> · ${t.amount >= 0 ? 'حولتوا' : 'استلمتوا'} <b class="num">${money(Math.abs(t.amount))}</b> · ${esc(t.method)}</span><span class="badge ${SET_ST[t.status][1]}">${SET_ST[t.status][0]}</span></div><span class="tiny muted">${dateAr(t.at)} · ${countAr(t.n, 'طلب')}${t.note ? ' · ' + esc(t.note) : ''}</span>${t.reply ? `<span class="small" style="color:var(--bad)">${esc(t.reply)}</span>` : ''}</div>`).join('')}</div>` : ''}`;
  $$('[data-s]').forEach(b => b.onclick = () => {
    const st = D.stores.find(x => x.id == b.dataset.s), g = st.net >= 0;
    const s = sheet(g ? 'تحويل للمتجر' : 'استلام من المتجر', `<form class="col" id="sf" style="gap:12px"><div class="note n-info small">${esc(st.name)}: <b class="num">${money(Math.abs(st.net))}</b> عن ${countAr(st.n, 'طلب')}. ${g ? 'سجّلها بعد ما تحولون المبلغ كامل.' : 'سجّلها بعد ما تستلمون المبلغ كامل.'}</div><div class="field"><label class="label" for="sm">الطريقة</label><select class="select" id="sm"><option>تحويل بنكي</option><option>كاش</option></select></div><div class="field"><label class="label" for="sn">ملاحظة (اختياري)</label><input class="input" id="sn" maxlength="120" placeholder="مثال: رقم الحوالة"></div><div class="err" id="se" role="alert"></div><button class="btn btn-p">${g ? 'حولنا المبلغ' : 'استلمنا المبلغ'}</button></form>`);
    $('#sf', s.body).onsubmit = async e => { e.preventDefault(); busy(e.submitter, true); const { error } = await sb.rpc('partner_settle', { p_store: st.id, p_net: st.net, p_method: $('#sm', s.body).value, p_note: $('#sn', s.body).value.trim() || null }); busy(e.submitter, false); if (error) { $('#se', s.body).textContent = errMsg(error); return; } s.close(); toast('انسجلت، ووصل المتجر تنبيه يأكد'); vMoney(); };
  });
}

// ---------- الموظفين وبيانات الشركة ----------
async function vStaff() { const X = await import('./dash-extra.js?v=48'); X.init({}); await X.staffView('partner', H, P.name); }
async function vInfo() {
  const f = (id, l, v, a = '') => `<div class="field"><label class="label" for="${id}">${l}</label><input class="input" id="${id}" value="${esc(v || '')}" ${a}></div>`;
  $('#view').innerHTML = `${H('بيانات الشركة', 'هذا اللي تشوفه المتاجر في دليل الشركاء')}<form id="nf" class="card pad col" style="gap:12px" novalidate>
<div class="note n-info small">الاسم والشعار تغيرهم الإدارة. <a href="${help()}" target="_blank" rel="noopener">كلمنا على الواتساب</a></div>
${f('sv', 'الخدمات باختصار', P.services, 'maxlength="300" placeholder="مثال: توصيل نفس اليوم، مبرد"')}<div class="field"><label class="label" for="ab">نبذة</label><textarea class="textarea" id="ab" maxlength="600">${esc(P.about || '')}</textarea></div>
<div class="g sm-1 md-2" style="gap:10px">${f('wa', 'واتساب', localPhone(P.whatsapp), 'inputmode="tel" dir="ltr" style="text-align:right"')}${f('ph', 'هاتف', P.phone, 'inputmode="tel" dir="ltr" style="text-align:right" maxlength="20"')}${f('ws', 'الموقع', P.website, 'dir="ltr" maxlength="120"')}${f('ig', 'انستقرام', P.instagram, 'dir="ltr" maxlength="60"')}</div>
<div class="err" id="ne" role="alert"></div><button class="btn btn-p">احفظ</button></form>`;
  $('#nf').onsubmit = async e => { e.preventDefault(); $('#ne').textContent = ''; busy(e.submitter, true); const { error } = await sb.rpc('partner_save', { p: { about: $('#ab').value.trim(), services: $('#sv').value.trim(), whatsapp: $('#wa').value.trim() ? normPhone($('#wa').value) : '', phone: $('#ph').value.trim(), website: $('#ws').value.trim(), instagram: $('#ig').value.trim() } }); busy(e.submitter, false); if (error) return $('#ne').textContent = errMsg(error); const { data } = await sb.rpc('partner_home'); use(data); toast('انحفظ'); };
}
if (!location.pathname.startsWith('/driver')) boot();
