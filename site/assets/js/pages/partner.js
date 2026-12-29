// لوحة الشريك: نفس الهيكل لكل الأنواع، وأقسامها حسب نوع الشريك
import { sb, $, $$, esc, ic, ago, toast, sheet, busy, errMsg, waLink, normPhone, localPhone, brand, logout as doLogout, myRole, setTitle, CONFIGURED, pushCard, ding, parseNum, SUPPORT_WHATSAPP, langBtn } from '../core.js?v=56';
import { KINDS, pic, stars, emChips, field, empty } from './pt-ui.js?v=56';

const app = $('#app');
let P, OWN = false, PERMS = null, C = { new: 0 }, V = {}, NAV = [], K = 'delivery';
const has = p => OWN || (PERMS || []).includes(p);
// [المفتاح، الاسم، الأيقونة، الصلاحية]
const TAIL = [['staff', 'الموظفين', 'users', 'owner'], ['info', 'بيانات الشريك', 'settings', 'owner']];
const NAVS = {
  delivery: [['home', 'الرئيسية', 'home', 'any'], ['ship', 'التوصيل', 'truck', 'ship'], ['money', 'الحساب', 'wallet', 'money'], ['drivers', 'السايقين', 'user', 'ship'], ['rates', 'الأسعار', 'edit', 'rates']],
  accountant: [['home', 'الرئيسية', 'home', 'any'], ['books', 'المتاجر', 'store', 'books']],
  supplier: [['home', 'الرئيسية', 'home', 'any'], ['quotes', 'طلبات السعر', 'orders', 'quotes'], ['items', 'منتجاتي', 'box', 'items']],
  sponsor: [['home', 'الرئيسية', 'home', 'any'], ['programs', 'البرامج', 'gift', 'programs'], ['joins', 'المسجلين', 'store', 'joins']]
};
NAVS.courier = NAVS.delivery;
const FILES = { delivery: 'pt-delivery', courier: 'pt-delivery', accountant: 'pt-accountant', supplier: 'pt-supplier', sponsor: 'pt-sponsor' };
const BADGE = { delivery: 'ship', courier: 'ship', accountant: 'books', supplier: 'quotes', sponsor: 'joins' };
const NEWS = { delivery: 'وصلكم طلب توصيل جديد', courier: 'وصلك طلب توصيل جديد', accountant: 'متجر جديد يبيك محاسب له', supplier: 'وصلكم طلب عرض سعر', sponsor: 'متجر جديد سجل في برنامجكم' };
const allow = k => { const x = NAV.find(v => v[0] === k); return !!x && (x[3] === 'any' || (x[3] === 'owner' ? OWN : has(x[3]))); };
const path = () => decodeURIComponent(location.hash.slice(1)).split('/');
const CUR = () => allow(path()[0]) ? path()[0] : 'home';
const H = (t, s = '', r = '') => `<div class="row between wrapx" style="gap:10px;margin-bottom:14px"><div><h1 class="h2">${t}</h1>${s ? `<p class="small muted" style="margin:2px 0 0">${s}</p>` : ''}</div>${r}</div>`;
const fail = (m, retry = true) => { app.innerHTML = `<div class="wrap sec"><div class="card empty"><h1 class="h3">${m}</h1><div style="margin-top:14px">${retry ? '<button class="btn btn-p" id="again">جرّب مرة ثانية</button>' : '<a class="btn btn-p" href="/account">حسابي</a>'}</div></div></div>`; const b = $('#again'); if (b) b.onclick = () => location.reload(); };
const help = () => waLink(SUPPORT_WHATSAPP, `السلام عليكم، أنا من ${P.name}، ${KINDS[K][0]} في سوق المشاريع`);
const ctx = { get P() { return P; }, get C() { return C; }, get OWN() { return OWN; }, has, H, CUR, args: () => path().slice(1), go: h => { location.hash = '#' + h; }, reload: async () => { const { data } = await sb.rpc('partner_home'); if (data) { use(data); badge(); } } };

async function boot() {
  setTitle('لوحة الشريك');
  if (!CONFIGURED) return;
  const { data: { session } } = await sb.auth.getSession();
  if (!session) return location.replace('/login?next=' + encodeURIComponent('/partner'));
  const { data, error } = await sb.rpc('partner_home');
  if (error) return fail(esc(errMsg(error)));
  if (!data) { const r = await myRole(true).catch(() => null); return r?.store || r?.admin ? fail('هذا الحساب ما عنده لوحة شريك', false) : location.replace('/account'); }
  use(data); K = NAVS[P.kind] ? P.kind : 'delivery'; NAV = [...NAVS[K], ...TAIL];
  try { V = (await import(`./${FILES[K]}.js?v=56`)).views(ctx); } catch (e) { console.error(e); return fail('ما قدرنا نفتح اللوحة. تأكد من الإنترنت.'); }
  document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('لوحة الشريك')}<span class="grow row" style="justify-content:flex-end;min-width:0;gap:10px"><b class="clamp1" style="font-size:15px">${esc(P.name)}</b></span>${langBtn()}</div></div></header>`);
  const L = NAV.filter(x => allow(x[0])), bn = L.slice(0, L.length > 4 ? 3 : 4), more = L.slice(bn.length);
  app.innerHTML = `<div class="wrap dash"><nav class="dnav" aria-label="أقسام اللوحة"><div class="pt-id">${pic(P.logo_url, KINDS[K][1], 44, 12)}<span class="col" style="gap:0;min-width:0"><b class="clamp1">${esc(P.name)}</b><span class="tiny muted">${KINDS[K][0]}</span></span></div>${L.map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 19)}<span>${l}</span>${k === BADGE[K] ? '<span class="dot" data-badge></span>' : ''}</a>`).join('')}<div class="hr" style="margin:8px 0"></div><a href="${help()}" target="_blank" rel="noopener">${ic('wa', 19)}<span>كلم الإدارة</span></a><a href="/account">${ic('user', 19)}<span>حسابي</span></a><button id="lo1">${ic('logout', 19)}<span>خروج</span></button></nav>
<div style="min-width:0"><section id="view" aria-live="polite"></section></div></div>
<nav class="botnav" aria-label="التنقل">${bn.map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 22)}${k === BADGE[K] ? '<span class="cnt" data-badge></span>' : ''}${l}</a>`).join('')}<button id="more">${ic('more', 22)}المزيد</button></nav>`;
  document.body.classList.add('has-bn');
  $('#lo1').onclick = () => doLogout();
  $('#more').onclick = () => { const s = sheet('المزيد', `<div class="menu-list">${more.map(([k, l, i]) => `<a href="#${k}">${ic(i)}<span class="grow">${l}</span></a>`).join('')}<a href="${help()}" target="_blank" rel="noopener">${ic('wa')}<span class="grow">كلم الإدارة على واتساب</span></a><a href="/account">${ic('user')}<span class="grow">حسابي</span></a><button id="lo2">${ic('logout')}<span class="grow">خروج</span></button></div>`); $$('a[href^="#"]', s.body).forEach(a => a.addEventListener('click', () => s.close())); $('#lo2', s.body).onclick = () => doLogout(); };
  window.VIEW_NAV = k => { if (!NAV.some(x => x[0] === k.split('/')[0])) return false; if (location.hash === '#' + k) route(); else { history.pushState(null, '', '#' + k); route(); } return true; };
  addEventListener('hashchange', route); addEventListener('popstate', route);
  badge(); route();
  setInterval(() => { if (!document.hidden) refresh(); }, 30000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) refresh(); });
}
function use(d) { P = d.p; OWN = !!d.owner; PERMS = d.perms; C = d; }
function badge() { $$('[data-badge]').forEach(e => e.textContent = C.new || ''); document.title = (C.new ? `(${C.new}) ` : '') + 'لوحة ' + P.name; }
async function refresh() {
  const { data } = await sb.rpc('partner_home'); if (!data) return;
  const was = C.new; use(data); badge();
  if (C.new > was && has(BADGE[K])) { ding(); toast(NEWS[K]); }
  if (C.new !== was && [BADGE[K], 'home'].includes(CUR()) && !path()[1] && !$('.ovl') && !$('#view input:focus')) route(true);
}
let last = '';
function route(quiet) {
  const k = CUR(), key = location.hash; $$('[data-nav]').forEach(a => { const on = a.dataset.nav === k; a.classList.toggle('on', on); if (on) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
  if (quiet !== true) { if (key !== last || !$('#view').children.length) $('#view').innerHTML = '<div class="sk" style="height:200px"></div>'; $$('.ovl').forEach(o => o.remove()); document.body.style.overflow = ''; scrollTo(0, 0); } last = key;
  const f = { home, info: vInfo, staff: vStaff }[k] || V[k];
  f().catch(e => { console.error(e); $('#view').innerHTML = empty('صار خطأ', esc(errMsg(e))); });
}

// ---------- الرئيسية: وش ناقص، ووش ينتظرك، وأرقامك ----------
async function home() {
  const steps = OWN ? [...(V.steps?.() || []), [!!P.logo_url, 'أضف شعارك', '#info'], [!!P.about && !!P.whatsapp, 'اكتب نبذة ورقم الواتساب', '#info']] : [], done = steps.filter(x => x[0]).length, on = P.is_active && (K === 'sponsor' ? C.live > 0 : P.takes);
  $('#view').innerHTML = `<div class="pt-hero"><div class="row" style="gap:14px;align-items:center">${pic(P.logo_url, KINDS[K][1], 60, 16)}<div class="grow col" style="gap:3px;min-width:0"><h1 class="h2" style="color:#fff">${esc(P.name)}</h1><span class="small row wrapx" style="gap:10px;color:#CFE0D6">${KINDS[K][0]}${stars(P)}</span></div></div>
<span class="pt-live ${on ? 'on' : ''}">${!P.is_active ? 'موقوف من الإدارة' : on ? (K === 'sponsor' ? 'برامجكم ظاهرة للمتاجر' : 'ظاهر للمتاجر ويستقبل') : 'المتاجر ما ترسل لك للحين'}</span></div>
<div id="pushBox" hidden style="margin-bottom:14px"></div>
${!P.is_active ? `<div class="note n-bad" style="margin-bottom:14px"><b>حسابكم موقوف من الإدارة.</b> ما يوصلكم شي جديد. <a href="${help()}" target="_blank" rel="noopener">كلمونا على الواتساب</a></div>` : ''}
${V.alerts?.() || ''}
<div class="g sm-2 lg-4" style="gap:12px;margin-bottom:14px">${V.kpis?.() || ''}</div>
<div class="g lg-2" style="gap:14px;align-items:start"><div id="hMain" class="col" style="gap:14px"></div>
<div class="col" style="gap:14px">${OWN && done < steps.length ? `<div class="card pad col" style="gap:10px"><div class="row between"><b class="h3">جهّز لوحتك</b><span class="small" style="font-weight:800;color:var(--g)">${done}/${steps.length}</span></div><div class="bar"><span style="width:${done / steps.length * 100}%"></span></div><div class="col" style="gap:0">${steps.map(([ok, t, h]) => `<a href="${h}" class="pt-step ${ok ? 'ok' : ''}"><i>${ok ? ic('check', 14) : ''}</i><span class="grow">${t}</span>${ok ? '' : ic('fwd', 15)}</a>`).join('')}</div></div>` : ''}
<div id="hRev"></div>
<div class="card pad col" style="gap:8px"><b class="h3">كيف تشتغل اللوحة؟</b><ol class="pt-how">${(V.how || []).map(x => `<li>${x}</li>`).join('')}</ol></div></div></div>`;
  pushCard($('#pushBox'), { title: 'تنبيهات اللوحة على جوالك', why: 'يوصلك إشعار أول ما يتواصل معك متجر' });
  V.main?.($('#hMain'))?.catch?.(e => console.error(e));
  if (P.stars_n) { const { data } = await sb.rpc('partner_reviews'), el = $('#hRev'); if (el && data?.length) el.innerHTML = `<div class="card pad col" style="gap:0"><div class="row between"><b class="h3">تقييم المتاجر</b>${stars(P)}</div>${data.slice(0, 5).map(r => `<div class="pt-row"><span class="grow"><b class="small">${esc(r.store)}</b>${r.note ? `<br><span class="small muted">${esc(r.note)}</span>` : ''}</span><span class="small" style="white-space:nowrap">${'★'.repeat(r.stars)}<br><span class="tiny muted">${ago(r.at)}</span></span></div>`).join('')}</div>`; }
}

async function vStaff() { const X = await import('./dash-extra.js?v=56'); X.init({}); await X.staffView('partner', H, P.name, K === 'courier' ? 'delivery' : K); }

// ---------- بيانات الشريك ----------
async function vInfo() {
  let logo = ''; const dl = ['delivery', 'courier'].includes(K);
  const SV = { delivery: 'مثال: توصيل نفس اليوم، مبرد', courier: 'مثال: توصيل مسائي بسيارة مبردة', accountant: 'مثال: مسك دفاتر، إقرار ضريبي، قوائم مالية', supplier: 'مثال: علب كيك، أكياس، ملصقات بالطلب', sponsor: 'مثال: حاضنة أعمال، تمويل مشاريع منزلية' }[K];
  $('#view').innerHTML = `${H('بيانات الشريك', 'هذا اللي تشوفه المتاجر عنك')}<form id="nf" class="col" style="gap:14px" novalidate>
${dl || K === 'sponsor' ? '' : `<div class="card pad col" style="gap:10px"><label class="switch"><input type="checkbox" id="tk" ${P.takes ? 'checked' : ''}><span class="tr"></span><span>${K === 'accountant' ? 'أستقبل متاجر جديدة' : 'نستقبل طلبات عروض السعر'}</span></label><span class="hint">إذا طفيته يبقى اسمك في الدليل، وما توصلك طلبات جديدة. واللي عندك تكمله عادي.</span></div>`}
<div class="card pad col" style="gap:14px"><div class="row" style="gap:14px"><span id="lg">${pic(P.logo_url, KINDS[K][1], 72, 18)}</span><div class="col" style="gap:6px"><b>${esc(P.name)}</b><label class="btn btn-l btn-sm" for="lgf" style="align-self:flex-start">${P.logo_url ? 'غيّر الشعار' : 'أضف الشعار'}</label><input type="file" id="lgf" accept="image/*" class="sr"><span class="tiny muted">الاسم والنوع تغيرهم الإدارة</span></div></div>
${field('sv', 'خدماتك باختصار', P.services, `maxlength="300" placeholder="${SV}"`)}<div class="field"><label class="label" for="ab">نبذة عنك</label><textarea class="textarea" id="ab" maxlength="600">${esc(P.about || '')}</textarea></div>
${K === 'accountant' ? field('pf', 'أتعابك الشهرية تبدأ من (درهم)', P.price_from ?? '', 'inputmode="decimal" placeholder="مثال: 300" style="max-width:220px"', 'يشوفها المتجر قبل ما يطلبك. الدفع بينك وبينه مباشرة.') : K === 'supplier' ? field('pf', 'أقل قيمة طلب (درهم، اختياري)', P.price_from ?? '', 'inputmode="decimal" style="max-width:220px"') : ''}</div>
${dl ? '' : `<fieldset class="card pad col" style="gap:10px;border:1px solid var(--line);margin:0"><legend class="sr">الإمارات</legend><b class="h3">الإمارات اللي تخدمها</b><span class="hint" style="margin-top:-6px">إذا ما اخترت شي، كل الإمارات.</span>${emChips(P.emirates)}</fieldset>`}
<div class="card pad"><b class="h3">التواصل</b><div class="g sm-1 md-2" style="gap:12px;margin-top:10px">${field('wa', 'واتساب', localPhone(P.whatsapp), 'inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx"')}${field('ph', 'هاتف (اختياري)', P.phone, 'inputmode="tel" dir="ltr" style="text-align:right" maxlength="20"')}${field('ws', 'الموقع (اختياري)', P.website, 'dir="ltr" maxlength="120"')}${field('ig', 'انستقرام (اختياري)', P.instagram, 'dir="ltr" maxlength="60"')}</div></div>
<div class="err" id="ne" role="alert"></div><button class="btn btn-p">احفظ</button></form>`;
  $('#lgf').onchange = async e => { const f = e.target.files[0]; if (!f) return; const lb = $('label[for=lgf]'); lb.textContent = 'نرفع الشعار…'; try { const { uploadImage } = await import('../image.js?v=56'); logo = await uploadImage('pt' + P.id, f, { folder: 'l', max: 400, thumb: 0, square: true }); $('#lg').innerHTML = pic(logo, 'image', 72, 18); lb.textContent = 'جاهز، اضغط احفظ'; } catch (er) { lb.textContent = 'أضف الشعار'; toast(errMsg(er), true); } };
  $('#nf').onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#ne').textContent = m; }; er('');
    const v = x => $(x)?.value.trim() ?? '', wa = v('#wa') ? normPhone(v('#wa')) : '', pf = parseNum(v('#pf'));
    if (wa && !/^\d{11,15}$/.test(wa)) return er('رقم الواتساب مب صحيح، مثال 0501234567'); if ($('#tk')?.checked && !wa) return er('اكتب رقم الواتساب عشان المتاجر تقدر تتواصل معك');
    if (v('#pf') && !(pf >= 0)) return er('السعر لازم رقم');
    busy(e.submitter, true); const { error } = await sb.rpc('partner_save', { p: { about: v('#ab'), services: v('#sv'), whatsapp: wa, phone: v('#ph'), website: v('#ws'), instagram: v('#ig'), ...(logo ? { logo_url: logo } : {}), price_from: pf || null, takes: !!$('#tk')?.checked, emirates: $$('[data-e]:checked').map(c => c.value) } }); busy(e.submitter, false);
    if (error) return er(errMsg(error)); await ctx.reload(); toast('انحفظ'); $$('.pt-id .pt-pic').forEach(x => x.outerHTML = pic(P.logo_url, KINDS[K][1], 44, 12)); vInfo();
  };
}
boot();
