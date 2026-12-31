import { sb, $, $$, esc, ic, md, copy, money, n, ago, dateAr, toast, sheet, confirmBox, busy, errMsg, waLink, siteUrl, storeUrl, trackUrl, debounce, brand, logout, myRole, stars, EMIRATES, ORDER_STATUS, LEVELS, CASE_KINDS, setTitle, CONFIGURED, countAr, viewRouter, pushCard, deliveryGroups, regionsText, planText, feeText, refsSheet, SHIP_ST, partnerUrl, langBtn, dubaiDate } from '../core.js?v=63';
import { TICKET_KINDS } from '../support.js?v=63';
import { uploadImage } from '../image.js?v=63';

const app = $('#app');
const TABS = [['home', 'نظرة عامة', 'chart'], ['stores', 'المتاجر', 'store'], ['licenses', 'الرخص', 'shield'], ['orders', 'الطلبات', 'orders'], ['cases', 'المشاكل', 'alert'], ['finance', 'المالية', 'wallet'], ['reviews', 'التقييمات', 'star'], ['partners', 'الشركاء', 'users'], ['blog', 'المدونة', 'edit'], ['tickets', 'التذاكر', 'help'], ['reports', 'البلاغات', 'flag'], ['team', 'الموظفين', 'users'], ['log', 'السجل والنسخ', 'lock'], ['deletions', 'حذف الحسابات', 'trash']];
const STATUS = { active: ['ظاهر', 'b-ok'], disabled: ['مخفي من التاجر', 'b-warn'], suspended: ['موقوف', 'b-bad'], expired: ['انتهت التجربة', 'b-bad'], deleted: ['محذوف', 'b-bad'] };
// موظف المنصة يشوف أقسامه بس. والمالك (بدون perms) يشوف كل شي
const NEEDP = { stores: 'stores', licenses: 'stores', orders: 'orders', cases: 'orders', finance: 'finance', reviews: 'support', partners: 'content', blog: 'content', tickets: 'support', reports: 'support', team: 'owner', log: 'owner', deletions: 'owner' };
let AP = null;
const allow = v => !AP || !NEEDP[v] || AP.includes(NEEDP[v]);
let CUR = () => 'home';
let OV = {};

async function boot() {
  setTitle('الإدارة');
  if (!CONFIGURED) { app.innerHTML = '<div class="wrap sec"><div class="note n-warn">الموقع غير مربوط بقاعدة البيانات.</div></div>'; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (!session) { location.replace('/login?next=/admin'); return; }
  const { data: me } = await sb.from('admin_users').select('*').eq('user_id', session.user.id).maybeSingle();
  if (!me) { app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>هذي الصفحة للإدارة بس</b>حسابك (${esc(session.user.email)}) ما عنده صلاحية إدارة.<div style="margin-top:12px"><a class="btn btn-p" href="/dashboard">لوحة متجري</a></div></div></div>`; return; }
  AP = me.perms || null;
  document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('الإدارة')}<span class="grow"></span>${langBtn()}<button class="acct" id="lo">${ic('logout', 16)}<span>خروج</span></button></div></div></header>`);
  $('#lo').onclick = () => logout();
  if (!await mfaGate()) return;
  app.innerHTML = `<div class="wrap dash"><nav class="dnav">${TABS.filter(t => allow(t[0])).map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 19)}<span>${l}</span><span class="dot" data-b="${k}"></span></a>`).join('')}</nav>
  <div><nav class="scroll-x lt-lg" style="margin-bottom:14px">${TABS.filter(t => allow(t[0])).map(([k, l]) => `<a class="chip" href="#${k}" data-nav="${k}">${l} <span class="cnt" style="position:static" data-b="${k}"></span></a>`).join('')}</nav><section id="view"></section></div></div>`;
  CUR = viewRouter('admin', V, route); await badges(); route();
}
async function badges() {
  const { data } = await sb.rpc('admin_overview'); OV = data || {};
  const m = { licenses: OV.licenses_pending, tickets: OV.tickets_open, reports: OV.reports_new, partners: (OV.partners_new || 0) + (OV.programs_review || 0), cases: OV.cases_escalated, deletions: OV.deletions };
  $$('[data-b]').forEach(e => e.textContent = m[e.dataset.b] || '');
}
function route() {
  $$('.ovl').forEach(o => o.remove()); document.body.style.overflow = '';
  const v = CUR();
  $$('[data-nav]').forEach(a => a.classList.toggle('on', a.dataset.nav === v));
  $('#view').innerHTML = '<div class="sk" style="height:200px"></div>';
  if (!allow(v)) { $('#view').innerHTML = '<div class="card empty"><b>هذا القسم مقفل عليك</b>مالك المنصة هو اللي يعطي الصلاحيات.</div>'; return; }
  V[v]().catch(e => $('#view').innerHTML = `<div class="card empty"><b>صار خطأ</b>${esc(errMsg(e))}</div>`);
}
const H = (t, s = '') => `<div style="margin-bottom:14px"><h1 class="h2">${t}</h1>${s ? `<p class="small muted" style="margin:2px 0 0">${s}</p>` : ''}</div>`;

async function vHome() {
  await badges();
  const c = (v, l, h, warn) => !allow(h.slice(1)) ? '' : `<a class="card kpi" href="${h}" style="text-decoration:none;${warn && v ? 'border-color:#E9C98F;background:#FFFBF2' : ''}"><span>${l}</span><b class="num">${n(v)}</b></a>`;
  const { data: P } = AP ? { data: null } : await sb.rpc('admin_platform_stats');
  if (CUR() !== 'home') return;
  const k = (v, l, sub) => `<div class="card kpi"><span>${l}</span><b class="num">${n(v)}</b>${sub ? `<span class="tiny muted">${sub}</span>` : ''}</div>`;
  const plat = P ? `<h2 class="h3" style="margin:4px 0 10px">مين يستخدم المنصة</h2><div class="g sm-2 lg-4" style="gap:12px;margin-bottom:18px">
${k(P.customers, 'عملاء مسجلين', `${countAr(P.accounts_7d, 'حساب')} جديد هالأسبوع`)}${k(P.guest_buyers, 'عملاء طلبوا بدون حساب', 'برقم الجوال')}${k(P.buyers_repeat, 'عملاء رجعوا وطلبوا', `من ${countAr(P.buyers, 'عميل')}`)}${k(P.visitors_7d, 'زوار المتاجر', 'آخر 7 أيام')}
${k(P.merchants, 'تجار بحسابات', `${countAr(P.stores_unclaimed, 'متجر')} بدون صاحب`)}${k(P.merchants_active, 'تجار نشطين', 'جاهم طلب آخر 30 يوم')}${k(P.products, 'منتجات معروضة')}${k(P.partners, 'شركاء في الدليل')}
${k(P.orders_7d, 'طلبات هالأسبوع', `${countAr(P.orders_30d, 'طلب')} آخر 30 يوم`)}${k(P.delivered_30d, 'طلبات تسلمت', 'آخر 30 يوم')}${k(P.sales_30d, 'مبيعات (درهم)', 'المسلّمة، آخر 30 يوم')}${k(P.expired_30d, 'طلبات انتهت بدون رد', 'آخر 30 يوم')}</div>
<h2 class="h3" style="margin:4px 0 10px">تنتظرك</h2>` : '';
  $('#view').innerHTML = `${H('نظرة عامة')}<div id="pushBox" hidden style="margin-bottom:16px"></div><div id="mfaBox" hidden style="margin-bottom:16px"></div>${plat}
<div class="g sm-2 lg-4" style="gap:12px">
${c(OV.stores_active, 'متاجر ظاهرة', '#stores')}${c(OV.stores_trial, 'في فترة التجربة', '#stores')}${c(OV.stores_total, 'كل المتاجر', '#stores')}
${c(OV.licenses_pending, 'رخص تنتظر المراجعة', '#licenses', 1)}${c(OV.tickets_open, 'تذاكر تنتظر رد', '#tickets', 1)}${c(OV.reports_new, 'بلاغات جديدة', '#reports', 1)}${c(OV.partners_new, 'طلبات شراكة جديدة', '#partners', 1)}${OV.programs_review ? c(OV.programs_review, 'برامج دعم تنتظر موافقتك', '#partners', 1) : ''}
${c(OV.cases_escalated, 'مشاكل محولة للإدارة', '#cases', 1)}${c(OV.deletions, 'طلبات حذف حساب', '#deletions', 1)}${c(OV.stores_unclaimed, 'متاجر بدون صاحب', '#stores', 1)}${c(OV.partners_active, 'شركاء في الدليل', '#partners')}
${c(OV.orders_7d, 'طلبات آخر 7 أيام', '#orders')}${c(OV.delivered_7d, 'انسلمت آخر 7 أيام', '#orders')}${c(OV.views_7d, 'زيارات متاجر آخر 7 أيام', '#stores')}${c(OV.cases_open, 'مشاكل مفتوحة', '#cases')}
</div>
<div class="note n-info small" style="margin-top:14px" ${allow('stores') ? '' : 'hidden'}>المتاجر اللي ما لها صاحب (المنقولة من النسخة الأولى) تلقاها في <a href="#stores">المتاجر</a> بعلامة "بدون صاحب". افتح المتجر واضغط "رابط التسليم" وأرسله لصاحبه.</div>`;
  pushCard($('#pushBox'), { title: 'تنبيهات الإدارة على جوالك', why: 'يوصلك إشعار بالتذاكر والبلاغات والرخص ومشاكل الطلبات' });
  mfaCard(); cleanRefs();
}
// صور الطلبات اللي خلصت مدتها (60 يوم) أو انرفعت بدون طلب: نحذفها بهدوء
async function cleanRefs() {
  const { data } = await sb.rpc('refs_old'); if (!data?.length) return;
  await sb.storage.from('refs').remove(data).catch(() => null);
  await sb.rpc('refs_done', { p_paths: data });
}

let sf = { q: '', st: '' };
async function vStores() {
  $('#view').innerHTML = `${H('المتاجر')}
<div class="row wrapx" style="gap:8px;margin-bottom:12px"><div class="hsearch card grow" style="min-width:200px;border-color:var(--line2)">${ic('search', 18)}<label class="sr" for="aq">بحث</label><input id="aq" placeholder="اسم المتجر أو الرابط" value="${esc(sf.q)}"></div>
<label class="sr" for="ast">الحالة</label><select class="select" id="ast" style="width:auto;min-height:44px"><option value="">كل الحالات</option><option value="noowner">بدون صاحب</option><option value="trial">في التجربة</option>${Object.entries(STATUS).map(([k, [l]]) => `<option value="${k}">${l}</option>`).join('')}</select></div>
<div id="slist" class="col" style="gap:8px"></div>`;
  $('#ast').value = sf.st;
  const load = async () => {
    let q = sb.from('stores').select('*').order('created_at', { ascending: false }).limit(200);
    const t = sf.q.replace(/[,()*%]/g, ' ').trim(); if (t) q = q.or(`name.ilike.*${t}*,slug.ilike.*${t}*`);
    if (sf.st === 'noowner') q = q.is('owner_id', null); else if (sf.st === 'trial') q = q.is('approved_at', null).eq('status', 'active'); else if (sf.st) q = q.eq('status', sf.st);
    const { data, error } = await q; if (error) throw error;
    window.__st = data;
    $('#slist').innerHTML = data.length ? data.map(s => `<button class="card row" data-s="${s.id}" style="padding:10px 12px;gap:12px;text-align:right;cursor:pointer;width:100%">
<span style="width:44px;height:44px;border-radius:50%;background:var(--g);color:var(--gold);overflow:hidden;flex:none;display:flex;align-items:center;justify-content:center;font-weight:800">${s.logo_url ? `<img src="${esc(s.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc(s.name[0])}</span>
<span class="grow col" style="gap:2px;min-width:0"><b class="clamp1">${esc(s.name)}</b><span class="tiny muted">${esc(s.emirate)} · ${countAr(s.orders_done, 'طلب')} مكتمل · ${ago(s.created_at)}</span></span>
<span class="col" style="gap:4px;align-items:flex-end">${s.owner_id ? '' : '<span class="badge b-warn">بدون صاحب</span>'}<span class="badge ${STATUS[s.status][1]}">${STATUS[s.status][0]}</span>${s.is_featured ? '<span class="badge b-feat">مميز</span>' : ''}${s.license_status === 'approved' ? '<span class="badge b-lic">مرخص</span>' : !s.approved_at && s.status === 'active' ? `<span class="badge b-new">تجربة: ${countAr(Math.max(0, Math.ceil((new Date(s.trial_ends_at) - Date.now()) / 864e5)), 'يوم')}</span>` : ''}</span></button>`).join('') : '<div class="card empty"><b>ما فيه نتائج</b></div>';
    $$('[data-s]').forEach(b => b.onclick = () => storeSheet(window.__st.find(x => x.id == b.dataset.s), load));
  };
  $('#aq').oninput = debounce(e => { sf.q = e.target.value; load(); }, 350);
  $('#ast').onchange = e => { sf.st = e.target.value; load(); };
  await load();
}
function storeSheet(s, reload) {
  const sh = sheet(s.name, `<div class="col" style="gap:14px">
<div id="prof">${'<div class="card" style="height:120px"></div>'}</div>
<div class="row wrapx" style="gap:8px"><a class="btn btn-l btn-sm" href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${ic('eye', 16)} صفحة المتجر</a>${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp)}" target="_blank" rel="noopener">${ic('wa', 16)} واتساب المتجر</a>` : ''}</div>
${s.owner_id ? '' : `<div class="card pad col" style="gap:8px;background:var(--licb);border-color:#EBDDB8"><b>المتجر بدون صاحب حساب</b><span class="small">سوّ رابط تسليم وأرسله لصاحب المتجر. يسجل فيه ويستلم المتجر بكل منتجاته.</span><div id="claimBox"><button class="btn btn-p btn-sm" id="mkClaim">${ic('lock', 16)} سوّ رابط التسليم</button></div></div>`}
<div class="g sm-2" style="gap:10px">
<div class="field"><label class="label" for="xs">الحالة</label><select class="select" id="xs">${Object.entries(STATUS).map(([k, [l]]) => `<option value="${k}" ${k === s.status ? 'selected' : ''}>${l}</option>`).join('')}</select></div>

<div class="field" style="justify-content:flex-end"><label class="switch" style="min-height:48px"><input type="checkbox" id="xf" ${s.is_featured ? 'checked' : ''}><span class="tr"></span><span>متجر مميز</span></label></div></div>
<div class="field"><label class="label" for="xr">سبب الحالة (يشوفه التاجر)</label><input class="input" id="xr" value="${esc(s.status_reason || '')}" maxlength="200"></div>
${!s.approved_at ? `<div class="row between small"><span>التجربة تنتهي: <b>${dateAr(s.trial_ends_at)}</b></span><button class="btn btn-l btn-sm" id="ext">+7 أيام</button></div>` : `<span class="small muted">معتمد منذ ${dateAr(s.approved_at)}</span>`}
<div class="row wrapx small muted" style="gap:12px"><span>المستوى: <b>${LEVELS[s.level][0]}</b></span><span>مكتملة: ${n(s.orders_done)}</span><span>اعتذار: ${n(s.orders_declined)}</span><span>تقييم: ${s.rating_count ? (s.rating_sum / s.rating_count).toFixed(1) + ' (' + s.rating_count + ')' : '—'}</span>${s.license_expires ? `<span>الرخصة تنتهي: ${dateAr(s.license_expires)}</span>` : ''}</div>
<button class="btn btn-p" id="xsave">احفظ</button></div>`);
  storeProfile(s.id, $('#prof', sh.body));
  const mk = $('#mkClaim', sh.body);
  if (mk) mk.onclick = async () => {
    busy(mk, true); const { data: code, error } = await sb.rpc('admin_claim_code', { p_store: s.id }); busy(mk, false);
    if (error) return toast(errMsg(error), true);
    const link = siteUrl() + 'signup?claim=' + code;
    const msg = `السلام عليكم ورحمة الله،
معك إدارة سوق المشاريع 🌿

يسعدنا نبلغكم إن متجركم "${s.name}" صار جاهز في النسخة الجديدة من الموقع، بكل منتجاته.

لاستلام المتجر افتحوا الرابط، واكتبوا إيميلكم واختاروا كلمة مرور:
${link}

بعد الدخول، يا ليت تكملون هالبيانات عشان الزبون يطلب منكم بسهولة: رقم الواتساب، طرق الدفع، مناطق التوصيل، ومكونات المنتجات.

وللعلم، هذي نسخة تجريبية ولا زلنا في مرحلة التطوير، فممكن تلاحظون تحديثات أو أشياء تحتاج تحسين. رأيكم يهمنا كثير، وأي ملاحظة أو صعوبة أرسلوها لنا هني ونتابعها معكم.

شاكرين ثقتكم، وبالتوفيق إن شاء الله.`;
    $('#claimBox', sh.body).innerHTML = `<div class="col" style="gap:8px"><div class="card small" dir="ltr" style="padding:8px 10px;word-break:break-all;text-align:left">${esc(link)}</div><div class="row wrapx" style="gap:8px">${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, msg)}" target="_blank" rel="noopener">${ic('wa', 16)} أرسله لصاحب المتجر</a>` : ''}<button class="btn btn-l btn-sm" id="cpm">${ic('copy', 16)} نسخ الرسالة مع الرابط</button><button class="btn btn-l btn-sm" id="cpc">${ic('copy', 16)} نسخ الرابط بس</button></div><span class="tiny muted">الرابط يشتغل مرة وحدة. إذا سويت رابط جديد، القديم يبطل.</span></div>`;
    $('#cpc', sh.body).onclick = () => copy(link, 'نسخنا الرابط');
    $('#cpm', sh.body).onclick = () => copy(msg, 'نسخنا الرسالة');
  };
  const ext = $('#ext', sh.body);
  if (ext) ext.onclick = async () => { const d = new Date(Math.max(Date.now(), new Date(s.trial_ends_at))); d.setDate(d.getDate() + 7); const { error } = await sb.from('stores').update({ trial_ends_at: d.toISOString(), status: s.status === 'expired' ? 'active' : s.status }).eq('id', s.id); if (error) return toast(errMsg(error), true); toast('تمددت التجربة'); sh.close(); reload(); };
  $('#xsave', sh.body).onclick = async e => {
    busy(e.target, true);
    const { error } = await sb.from('stores').update({ status: $('#xs', sh.body).value, is_featured: $('#xf', sh.body).checked, status_reason: $('#xr', sh.body).value.trim() || null }).eq('id', s.id);
    busy(e.target, false); if (error) return toast(errMsg(error), true);
    toast('انحفظ'); sh.close(); reload(); badges();
  };
}

async function vLicenses() {
  const { data } = await sb.from('license_requests').select('*').order('created_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(r => r.store_id))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name,slug,emirate').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  $('#view').innerHTML = `${H('الرخص', 'راجع الملف وتأكد إنه رخصة سارية باسم صاحب المشروع')}
<div class="col" style="gap:8px">${data.length ? data.map(r => `<div class="card pad row wrapx" style="gap:10px"><div class="grow"><b>${esc(sm[r.store_id]?.name || '#' + r.store_id)}</b><div class="tiny muted">${esc(sm[r.store_id]?.emirate || '')} · ${ago(r.created_at)}${r.note ? ' · ' + esc(r.note) : ''}</div></div>
<span class="badge ${{ pending: 'b-new', approved: 'b-ok', rejected: 'b-bad' }[r.status]}">${{ pending: 'تنتظر', approved: 'معتمدة', rejected: 'مرفوضة' }[r.status]}</span>
<button class="btn btn-l btn-sm" data-view="${esc(r.file_path)}">${ic('eye', 16)} الملف</button>
${r.status === 'pending' ? `<button class="btn btn-p btn-sm" data-ap="${r.id}">اعتمد</button><button class="btn btn-bad btn-sm" data-rj="${r.id}">ارفض</button>` : ''}</div>`).join('') : '<div class="card empty"><b>ما فيه رخص</b></div>'}</div>`;
  $$('[data-view]').forEach(b => b.onclick = async () => { const { data: u, error } = await sb.storage.from('licenses').createSignedUrl(b.dataset.view, 600); if (error) return toast(errMsg(error), true); open(u.signedUrl, '_blank', 'noopener'); });
  $$('[data-ap]').forEach(b => b.onclick = async () => { if (!await confirmBox('تعتمد الرخصة؟ المتجر بياخذ شارة مرخص ويبقى ظاهر بشكل دائم.', 'اعتمد')) return; const { error } = await sb.rpc('review_license', { p_request: +b.dataset.ap, p_approve: true }); if (error) return toast(errMsg(error), true); toast('اعتمدت'); badges(); vLicenses(); });
  $$('[data-rj]').forEach(b => b.onclick = () => {
    const s = sheet('سبب الرفض', `<form class="col" id="rf"><label class="sr" for="rn">السبب</label><textarea class="textarea" id="rn" required placeholder="مثال: الرخصة منتهية، أو الصورة غير واضحة"></textarea><button class="btn btn-bad">ارفض</button></form>`);
    $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const { error } = await sb.rpc('review_license', { p_request: +b.dataset.rj, p_approve: false, p_note: $('#rn', s.body).value.trim() }); if (error) return toast(errMsg(error), true); s.close(); toast('انرفضت'); badges(); vLicenses(); };
  });
}

// ---------- ملفات المشرف: كل شي عن المتجر أو العميل ----------
const KV = (l, v, ltr) => v == null || v === '' ? '' : `<div class="kv small"><span class="muted">${l}</span><b ${ltr ? 'dir="ltr"' : ''} style="text-align:left;word-break:break-word">${v}</b></div>`;
const box = (t, body, open = true) => body.trim() ? `<details class="card" ${open ? 'open' : ''} style="padding:10px 12px"><summary style="cursor:pointer;font-weight:800">${t}</summary><div class="col" style="gap:4px;margin-top:8px">${body}</div></details>` : '';
const when = d => d ? `${dateAr(d)} (${ago(d)})` : '';
const yes = v => v ? 'نعم' : 'لا';
async function storeProfile(id, el) {
  const { data: r, error } = await sb.rpc('admin_store_info', { p_store: id });
  if (error) { el.innerHTML = `<div class="note n-warn small">ما قدرنا نجيب ملف المتجر: ${esc(errMsg(error))}</div>`; return; }
  const s = r.store, o = r.owner || null, os = r.orders.by_status || {};
  const st = Object.entries(os).map(([k, c]) => `${ORDER_STATUS[k]?.[0] || k}: ${c}`).join(' · ');
  const soc = [['instagram', 'https://instagram.com/'], ['tiktok', 'https://tiktok.com/@'], ['snapchat', 'https://snapchat.com/add/']].filter(([k]) => s[k]).map(([k, u]) => `<a href="${u}${encodeURIComponent(s[k])}" target="_blank" rel="noopener" dir="ltr">${esc(k)}: ${esc(s[k])}</a>`).join('<br>');
  el.innerHTML = `<div class="col" style="gap:8px">
<div class="row wrapx" style="gap:6px">${r.cases_open ? `<span class="badge b-bad">${countAr(r.cases_open, 'مشكلة')} مفتوحة</span>` : ''}${r.reports_new ? `<span class="badge b-bad">${countAr(r.reports_new, 'بلاغ')} جديد</span>` : ''}${r.tickets_open ? `<span class="badge b-warn">${countAr(r.tickets_open, 'تذكرة')} تنتظر</span>` : ''}${r.products.no_image || r.products.no_price ? '<span class="badge b-warn">منتجات ناقصة</span>' : ''}<span class="badge b-new">${countAr(r.orders.total, 'طلب')}</span><span class="badge b-new">${countAr(r.products.total, 'منتج')}</span></div>
${box('👤 صاحب المتجر', o ? `${KV('الإيميل', `<a href="mailto:${esc(o.email)}">${esc(o.email)}</a>`, 1)}${KV('الاسم', esc(o.name || ''))}${KV('جواله', esc(o.phone || ''), 1)}${KV('رقم الحساب (المعرف)', `<span style="font-size:11px">${esc(o.id)}</span>`, 1)}${KV('سجل', when(o.joined))}${KV('آخر دخول', when(o.last_login))}${KV('فعّل الإيميل', yes(o.confirmed))}
<button type="button" class="btn btn-l btn-sm" id="cpo" style="align-self:flex-start;margin-top:4px">${ic('copy', 14)} انسخ رقم الحساب</button>` : '<span class="small muted">بدون صاحب حساب (متجر منقول). سوّ له رابط تسليم تحت.</span>')}
${box('🏪 بيانات المتجر', `${KV('رقم المتجر', s.id)}${KV('الرابط', `<a href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${esc(s.slug)}</a>`, 1)}${KV('التصنيف', esc(s.category))}${KV('الإمارة / المنطقة', esc([s.emirate, s.area].filter(Boolean).join(' · ')))}${KV('واتساب الطلبات', s.whatsapp ? `<a href="${waLink(s.whatsapp)}" target="_blank" rel="noopener">${esc(s.whatsapp)}</a>` : '', 1)}${KV('جوال', esc(s.phone || ''), 1)}${KV('إيميل المتجر', esc(s.public_email || ''), 1)}${KV('الموقع', s.website ? `<a href="${esc(/^https?:/.test(s.website) ? s.website : 'https://' + s.website)}" target="_blank" rel="noopener">${esc(s.website)}</a>` : '', 1)}${KV('التواصل', soc)}${KV('الوصف المختصر', esc(s.tagline || ''))}${KV('عن المتجر', s.about ? `<span style="white-space:pre-line;font-weight:400">${esc(s.about)}</span>` : '')}${KV('أنشئ', when(s.created_at))}${KV('آخر تعديل', when(s.updated_at))}`)}
${box('🚚 التشغيل والتوصيل', `${KV('الوضع', s.mode === 'closed' ? 'مغلق مؤقتاً' : 'يستقبل طلبات')}${KV('مغلق لين', s.closed_until ? dateAr(s.closed_until) : '')}${KV('إعلان للعملاء', esc(s.notice || ''))}${KV('يوصل', yes(s.delivers))}${KV('أسعار ومواعيد التوصيل', deliveryGroups(s).map(g => `${g.fee ? money(g.fee) : 'مجاني'}: ${esc(regionsText(g.regions))}${g.plan ? ` (${esc(planText(g.plan))})` : ''}`).join('<br>') || (s.fee_amount != null ? money(s.fee_amount) : ''))}${KV('مجاني فوق', s.free_over != null ? money(s.free_over) : '')}${KV('استلام من الفرع', yes(s.pickup))}${KV('الحد الأدنى', s.min_order != null ? money(s.min_order) : '')}${KV('وقت التجهيز', esc(s.prep_time || ''))}${KV('ملاحظة التوصيل', esc(s.delivery_note || ''))}${KV('موقع الاستلام', r.location ? `<a href="https://maps.google.com/?q=${r.location.lat},${r.location.lng}" target="_blank" rel="noopener">على الخريطة</a>${r.location.note ? ' · ' + esc(r.location.note) : ''}` : '')}${KV('سياسة الإلغاء', esc(s.policy_cancel || ''))}${KV('الاسترجاع', esc(s.policy_return || ''))}${KV('العربون', esc(s.deposit_note || ''))}`, false)}
${box('📄 الرخصة', `${KV('الحالة', esc(s.license_status || 'ما رفع'))}${KV('تنتهي', s.license_expires ? dateAr(s.license_expires) : '')}${KV('آخر طلب', r.license ? `${esc(r.license.status)} · ${ago(r.license.at)}` : '')}${KV('ملاحظة', esc(s.license_note || r.license?.note || ''))}`, false)}
${box('📊 الأرقام', `${KV('الطلبات', `${n(r.orders.total)}${st ? `<br><span style="font-weight:400">${esc(st)}</span>` : ''}`)}${KV('المبيعات (المسلّمة)', money(r.orders.sales))}${KV('عملاء مختلفين', n(r.orders.customers))}${KV('آخر طلب', when(r.orders.last))}${KV('سرعة التأكيد', s.confirms_total ? Math.round(s.confirms_fast / s.confirms_total * 100) + '% خلال ساعة' : '')}${KV('المنتجات', `${n(r.products.total)} (متوفر ${n(r.products.available)}${r.products.no_image ? ` · بدون صورة ${r.products.no_image}` : ''}${r.products.no_price ? ` · بدون سعر ${r.products.no_price}` : ''})`)}${KV('التقييمات', `${n(r.reviews)}${s.rating_count ? ` · ${(s.rating_sum / s.rating_count).toFixed(1)} نجوم` : ''}`)}${KV('المشاكل', `${n(r.cases)} (مفتوحة ${n(r.cases_open)})`)}${KV('البلاغات', `${n(r.reports)} (جديدة ${n(r.reports_new)})`)}${KV('التذاكر', `${n(r.tickets)} (تنتظر ${n(r.tickets_open)})`)}${KV('أرقام محظورة', n(r.blocks))}`, false)}
</div>`;
  const cp = $('#cpo', el); if (cp) cp.onclick = () => copy(o.id, 'نسخنا رقم الحساب');
  // المنتجات: إخفاء المخالف، ودخول الدعم بإذن التاجر
  const ok = s.support_until && new Date(s.support_until) > new Date();
  const { data: ps } = await sb.from('products').select('id,name,price,is_available,blocked_reason').eq('store_id', id).order('sort');
  el.insertAdjacentHTML('beforeend', `<div class="col" style="gap:8px;margin-top:8px">
${box('🛠️ دخول الدعم', ok ? `<div class="note n-ok small">صاحب المتجر سامح للدعم لين ${dateAr(s.support_until)} (${ago(s.support_until).replace('قبل', 'باقي')})</div><a class="btn btn-p btn-sm" href="/dashboard?store=${s.id}" target="_blank" rel="noopener" style="align-self:flex-start">${ic('edit', 14)} افتح لوحة المتجر وعدّل</a>`
  : `<span class="small muted">ما تقدر تعدل محتوى المتجر إلا إذا صاحبه سمح للدعم من لوحته (الدعم الفني › دخول الدعم). تقدر تخفي منتج مخالف تحت بدون إذن.</span><a class="btn btn-l btn-sm" href="/dashboard?store=${s.id}" target="_blank" rel="noopener" style="align-self:flex-start">${ic('eye', 14)} شوف لوحته (قراءة بس)</a>`, false)}
${box(`📦 المنتجات (${(ps || []).length})`, (ps || []).map(p => `<div class="row between wrapx" style="gap:6px;padding:4px 0;border-bottom:1px solid #EFEBE4"><span class="small grow">${esc(p.name)} ${p.blocked_reason ? `<span class="badge b-bad">مخفي: ${esc(p.blocked_reason)}</span>` : p.is_available ? '' : '<span class="badge b-new">مو متوفر</span>'}</span>
${p.blocked_reason ? `<button type="button" class="btn btn-l btn-sm" data-ub="${p.id}">ارفع الإخفاء</button>` : `<button type="button" class="btn btn-l btn-sm" data-bk="${p.id}">${ic('ban', 14)} أخفِ</button>`}</div>`).join('') || '<span class="small muted">ما فيه منتجات</span>', false)}</div>`);
  $$('[data-bk]', el).forEach(b => b.onclick = () => {
    const sh = sheet('أخفِ منتج مخالف', `<form class="col" id="bkf" style="gap:10px"><p class="small muted" style="margin:0">المنتج يختفي من السوق، والتاجر يشوف السبب وما يقدر يرجعه بنفسه.</p><label class="label" for="bkr">السبب (يشوفه التاجر)</label><input class="input" id="bkr" maxlength="200" required placeholder="مثال: صورة ما تخص المنتج"><button class="btn btn-bad">أخفِ المنتج</button></form>`);
    $('#bkf', sh.body).onsubmit = async e => { e.preventDefault(); const r = $('#bkr', sh.body).value.trim(); if (r.length < 3) return toast('اكتب السبب', true);
      const { error } = await sb.rpc('admin_block_product', { p_id: b.dataset.bk, p_reason: r }); if (error) return toast(errMsg(error), true); sh.close(); toast('انخفى المنتج'); storeProfile(id, el); };
  });
  $$('[data-ub]', el).forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_block_product', { p_id: b.dataset.ub, p_reason: null }); if (error) return toast(errMsg(error), true); toast('انرفع الإخفاء. التاجر يرجعه متوفر من لوحته'); storeProfile(id, el); });
}
async function customerProfile(el, { user = null, phone = null } = {}) {
  const { data: r, error } = await sb.rpc('admin_customer_info', { p_user: user, p_phone: phone });
  if (error) { el.innerHTML = `<div class="note n-warn small">${esc(errMsg(error))}</div>`; return; }
  const a = r.account, p = r.profile || {}, os = r.orders.by_status || {};
  el.innerHTML = box('👤 العميل', `${a ? `${KV('الإيميل', `<a href="mailto:${esc(a.email)}">${esc(a.email)}</a>`, 1)}${KV('رقم الحساب', `<span style="font-size:11px">${esc(a.id)}</span>`, 1)}${KV('سجل', when(a.joined))}${KV('آخر دخول', when(a.last_login))}` : KV('الحساب', 'طلب بدون حساب (زائر)')}
${KV('الاسم', esc(p.name || ''))}${KV('الجوال', r.phone ? `<a href="${waLink(r.phone)}" target="_blank" rel="noopener">${esc(r.phone)}</a>` : '', 1)}${KV('المستوى والنقاط', p.level ? `${esc(LEVELS[p.level]?.[0] || p.level)} · ${countAr(p.points, 'نقطة')}` : '')}
${KV('طلباته', `${countAr(r.orders.total, 'طلب')} من ${countAr(r.orders.stores, 'متجر')}${Object.keys(os).length ? `<br><span style="font-weight:400">${esc(Object.entries(os).map(([k, c]) => `${ORDER_STATUS[k]?.[0] || k}: ${c}`).join(' · '))}</span>` : ''}`)}
${KV('ما استلم', os.no_show ? `<span style="color:var(--bad)">${countAr(os.no_show, 'مرة')}</span>` : '')}${r.noshows_now ? KV('الحظر', `${r.noshow_stop ? '<span class="badge b-bad">متوقف من كل السوق</span> ' : ''}<button class="link small" id="nsClr">امسح تسجيلات "ما استلم"</button>`) : ''}${KV('محظور عند', r.blocked_by ? `${countAr(r.blocked_by, 'متجر')}` : '')}${KV('مشاكل فتحها', r.cases || '')}${KV('تذاكر', r.tickets || '')}${KV('عنده متجر', r.store ? esc(r.store.name) : '')}
${r.recent.length ? `<div class="col" style="gap:4px;margin-top:6px;border-top:1px solid #EFEBE4;padding-top:6px"><b class="tiny">آخر طلباته</b>${r.recent.map(x => `<div class="row between tiny"><span>${esc(x.number)} · ${esc(x.store)}</span><span>${ORDER_STATUS[x.status]?.[0] || x.status} · ${x.total > 0 ? money(x.total) : '—'} · ${ago(x.at)}</span></div>`).join('')}</div>` : ''}
${a ? `<button type="button" class="btn btn-l btn-sm" id="cpc" style="align-self:flex-start;margin-top:4px">${ic('copy', 14)} انسخ رقم الحساب</button>` : ''}`);
  const nc = $('#nsClr', el); if (nc) nc.onclick = async () => {
    if (!await confirmBox('تمسح تسجيلات "ما استلم" عن هذا الرقم؟ بيقدر يطلب من جديد. الطلبات نفسها ما تتغير.', 'امسحها')) return;
    const { error } = await sb.rpc('admin_clear_noshows', { p_phone: r.phone }); toast(error ? errMsg(error) : 'انمسحت، ويقدر يطلب الحين', !!error); if (!error) customerProfile(el, { user, phone });
  };
  const cp = $('#cpc', el); if (cp) cp.onclick = () => copy(a.id, 'نسخنا رقم الحساب');
}
function orderSheet(o, sm) {
  const total = Number(o.subtotal) + Number(o.delivery_fee || 0);
  const sh = sheet(`الطلب ${o.number}`, `<div class="col" style="gap:10px">
<div class="row wrapx" style="gap:6px"><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span>${o.proposal_status ? `<span class="badge b-gold">التعديل: ${({ pending: "ينتظر العميل", accepted: o.proposal?.by === "store" ? "وافق على الواتساب (سجلها المتجر)" : "وافق العميل", rejected: "رفضه العميل" })[o.proposal_status] || ""}</span>` : ''}<a class="btn btn-l btn-sm" href="${trackUrl(o.token)}" target="_blank" rel="noopener">صفحة التتبع</a><button class="btn btn-l btn-sm" id="ost">ملف المتجر: ${esc(sm[o.store_id] || '')}</button></div>
${box('🧾 الطلب', `${o.items.map(i => KV(`${esc(i.name)}${i.opt ? ` (${esc(i.opt)})` : ''} × ${i.qty}`, i.price != null ? money(i.price * i.qty) : 'حسب الاتفاق')).join('')}${KV('التوصيل', o.fulfillment === 'delivery' ? feeText(o.delivery_fee) : o.fulfillment === 'pickup' ? 'استلام' : 'مندوب العميل')}${KV('الإجمالي', money(total))}${KV('المنطقة', esc(o.customer_area || ''))}${KV('الموقع', esc(o.customer_location || ''))}${KV('يفضل', esc(o.preferred_time || ''))}${KV('ملاحظة العميل', esc(o.customer_note || ''))}${(o.refs || []).length ? KV('صور العميل', `<button class="link small" id="oRefs">شوفها (${o.refs.length})</button>`) : ''}${KV('الموعد', o.due_at ? dateAr(o.due_at) : '')}${KV('سبب الإلغاء/الاعتذار', esc(o.decline_reason || ''))}${KV('وصل', when(o.created_at))}${KV('تأكد', when(o.confirmed_at))}${KV('تسلّم', when(o.delivered_at))}`)}
<div id="oShip"></div><div id="cprof"><div class="card" style="height:90px"></div></div></div>`);
  if (o.fulfillment === 'delivery') (async () => {
    const { data: hs } = await sb.from('shipments').select('*').eq('order_id', o.id).order('sent_at', { ascending: false }); if (!hs?.length) return;
    const { data: ps } = await sb.from('partners').select('id,name').in('id', [...new Set(hs.map(h => h.partner_id))]);
    $('#oShip', sh.body).innerHTML = box('🚚 شركة التوصيل', hs.map(h => KV(`${esc((ps || []).find(x => x.id === h.partner_id)?.name || '')} · ${SHIP_ST[h.status][0]}`, `أجرتها ${money(h.price)} · ${h.collected != null ? 'حصّل ' + money(h.collected) : 'يحصّل ' + money(h.collect)}${h.driver_name ? ' · ' + esc(h.driver_name) : ''}${h.reason ? '<br>' + esc(h.reason) : ''}`)).join(''));
  })();
  const rf = $('#oRefs', sh.body); if (rf) rf.onclick = () => refsSheet(o.refs);
  customerProfile($('#cprof', sh.body), { user: o.customer_user, phone: o.customer_whatsapp });
  $('#ost', sh.body).onclick = async () => { const { data: st } = await sb.from('stores').select('*').eq('id', o.store_id).maybeSingle(); if (st) { sh.close(); storeSheet(st, () => {}); } };
}

async function vOrders() {
  const { data } = await sb.from('orders').select('*').order('created_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(o => o.store_id))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s.name]));
  $('#view').innerHTML = `${H('الطلبات', 'آخر 100 طلب في المنصة')}
<div class="card tscroll" tabindex="0" role="region" aria-label="جدول يتحرك يمين ويسار"><table class="tbl wide"><thead><tr><th>الرقم</th><th>المتجر</th><th>المنتجات</th><th>الإجمالي</th><th>الحالة</th><th>الوقت</th><th></th></tr></thead><tbody>
${data.length ? data.map(o => `<tr><td class="num">${esc(o.number)}</td><td>${esc(sm[o.store_id] || '')}</td><td class="small">${o.items.map(i => `${i.qty}× ${esc(i.name)}`).join('، ')}</td><td class="num">${o.subtotal > 0 ? money(Number(o.subtotal) + Number(o.delivery_fee || 0)) : '—'}</td><td><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span></td><td class="small muted nowrap">${ago(o.created_at)}</td><td><button class="btn btn-l btn-sm" data-o="${o.id}">الملف</button></td></tr>`).join('') : '<tr><td colspan="7" class="muted" style="text-align:center">ما فيه طلبات بعد</td></tr>'}
</tbody></table></div>`;
  $$('[data-o]').forEach(b => b.onclick = () => orderSheet(data.find(o => o.id === b.dataset.o), sm));
}

async function vTickets() {
  const { data } = await sb.from('tickets').select('*').order('updated_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(t => t.store_id).filter(Boolean))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s.name]));
  const L = { open: ['تنتظر ردك', 'b-warn'], answered: ['رديت', 'b-new'], closed: ['مغلقة', 'b-ok'] };
  $('#view').innerHTML = `${H('التذاكر', 'من العملاء والتجار')}<div class="col" style="gap:8px">${data.length ? data.map(t => `<button class="card pad row" data-t="${t.id}" style="gap:10px;text-align:right;cursor:pointer;width:100%"><span class="grow col" style="gap:3px"><b>${t.kind === 'delete' ? '<span class="badge b-bad">حذف حساب</span> ' : ''}${esc(t.subject)}</b><span class="tiny muted">#${t.id} · ${esc(TICKET_KINDS[t.kind] || '')} · ${t.store_id ? 'تاجر: ' + esc(sm[t.store_id] || '') : 'عميل'}${t.user_email ? ' · <span dir="ltr">' + esc(t.user_email) + '</span>' : ''} · ${ago(t.updated_at)}</span></span><span class="badge ${L[t.status][1]}">${L[t.status][0]}</span></button>`).join('') : '<div class="card empty"><b>ما فيه تذاكر</b></div>'}</div>`;
  $$('[data-t]').forEach(b => b.onclick = async () => {
    const t = data.find(x => x.id == b.dataset.t);
    const [{ data: m }, { data: u, error: ue }] = await Promise.all([
      sb.from('ticket_messages').select('*').eq('ticket_id', t.id).order('created_at'),
      sb.rpc('admin_ticket_info', { p_ticket: t.id })]);
    const who = ue || !u ? `<div class="note n-warn small">ما قدرنا نجيب بيانات الحساب: ${esc(errMsg(ue))}</div>` : `<div class="card pad col" style="gap:6px;background:var(--cream)">
<div class="row between"><b class="small">صاحب التذكرة</b>${u.exists ? '' : '<span class="badge b-bad">الحساب محذوف</span>'}</div>
<div class="kv small"><span>الإيميل</span><b dir="ltr">${esc(u.email || '—')}</b></div>
${u.name ? `<div class="kv small"><span>الاسم</span><b>${esc(u.name)}</b></div>` : ''}${u.phone ? `<div class="kv small"><span>الجوال</span><b dir="ltr">${esc(u.phone)}</b></div>` : ''}
<div class="kv small"><span>المتجر</span><b>${u.store ? `<a href="/store/${encodeURIComponent(u.store.slug)}" target="_blank" rel="noopener">${esc(u.store.name)}</a>${u.store.status === 'deleted' ? ' (محذوف)' : ''}` : 'بدون متجر'}</b></div>
<div class="kv small"><span>طلبات بحسابه</span><b>${u.orders}</b></div>${u.joined ? `<div class="kv small"><span>سجل</span><b>${ago(u.joined)}</b></div>` : ''}
<div class="row wrapx" style="gap:6px;margin-top:4px"><button type="button" class="btn btn-l btn-sm" id="cpu">${ic('copy', 14)} انسخ رقم الحساب</button>${u.exists ? `<button type="button" class="btn btn-bad btn-sm" id="delu">${ic('trash', 14)} احذف الحساب${u.store ? ' والمتجر' : ''} نهائياً</button>` : ''}</div></div>`;
    const s = sheet(t.subject, `<div class="col" style="gap:12px">${who}<div class="col" style="gap:8px">${m.map(x => x.sender === 'system' ? `<div class="tiny muted" style="text-align:center">${esc(x.body)}</div>` : `<div style="max-width:85%;align-self:${x.sender === 'admin' ? 'flex-start' : 'flex-end'};background:${x.sender === 'admin' ? 'var(--okb)' : 'var(--cream)'};border-radius:14px;padding:10px 12px"><div class="tiny" style="font-weight:800;color:var(--g)">${x.sender === 'admin' ? 'الدعم' : 'صاحب التذكرة'}</div><div style="white-space:pre-line;font-size:14px">${esc(x.body)}</div><div class="tiny muted">${ago(x.created_at)}</div></div>`).join('')}</div>
${t.status !== 'closed' ? `<form class="col" id="rf"><label class="sr" for="rb">الرد</label><textarea class="textarea" id="rb" maxlength="2000" placeholder="اكتب ردك"></textarea><div class="row" style="gap:8px"><button class="btn btn-p grow">أرسل</button><button type="button" class="btn btn-l" id="rc">رد وأغلق</button></div></form>` : '<div class="note n-ok small">مغلقة</div>'}</div>`);
    const cpu = $('#cpu', s.body); if (cpu) cpu.onclick = () => copy(u.user_id, 'نسخنا رقم الحساب');
    const delu = $('#delu', s.body); if (delu) delu.onclick = async () => {
      if (!await confirmBox(`بنحذف حساب ${u.email || ''} نهائياً${u.store ? ` ونخفي متجر "${u.store.name}"` : ''}، ونمسح بياناته الشخصية. الطلبات تبقى بدون ربط بالحساب. ما ترجع. متأكد؟`, 'احذف نهائياً', true)) return;
      busy(delu, true); const { error } = await sb.rpc('admin_delete_user', { p_user: u.user_id }); busy(delu, false);
      if (error) return toast(errMsg(error), true);
      await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: 'حذفنا حسابك وبياناتك نهائياً. شكراً لك.', p_close: true });
      s.close(); toast('انحذف الحساب وانغلقت التذكرة'); badges(); vTickets();
    };
    const f = $('#rf', s.body); if (!f) return;
    const send = async close => { const body = $('#rb', s.body).value.trim(); if (!body && !close) return; const { error } = await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: body || null, p_close: close }); if (error) return toast(errMsg(error), true); s.close(); toast('انرسل'); badges(); vTickets(); };
    f.onsubmit = e => { e.preventDefault(); send(false); };
    $('#rc', s.body).onclick = () => send(true);
  });
}

let RF = 'new';
async function vReports() {
  let q = sb.from('reports').select('*').order('created_at', { ascending: false }).limit(150);
  if (RF === 'new') q = q.eq('status', 'new'); else if (RF === 'suggestion') q = q.eq('reason', 'suggestion'); else if (RF === 'general') q = q.is('store_id', null);
  const { data, error } = await q; if (error) throw error;
  const ids = [...new Set(data.map(r => r.store_id).filter(Boolean))];
  const { data: st } = ids.length ? await sb.from('stores').select('*').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  const R = { quality: 'مشكلة في الجودة', no_reply: 'ما يرد على الطلبات', wrong_info: 'معلومات أو صور غلط', unlicensed: 'يشك إنه غير مرخص', other: 'شكوى', suggestion: 'اقتراح' };
  const S = { new: ['جديد', 'b-warn'], reviewed: ['تمت المراجعة', 'b-new'], closed: ['مغلق', 'b-ok'] };
  const kind = r => r.reason === 'suggestion' ? ['اقتراح', 'b-feat'] : !r.store_id ? ['شكوى عامة', 'b-gold'] : /^\[(منتج|Product):/.test(r.details || '') ? ['بلاغ عن منتج', 'b-bad'] : ['بلاغ عن متجر', 'b-bad'];
  const contact = c => { if (!c) return ''; const ph = c.replace(/\D/g, ''); return /@/.test(c) ? `<span dir="ltr">${esc(c)}</span>` : ph.length >= 9 ? `<a href="${waLink(ph.startsWith('05') ? '971' + ph.slice(1) : ph)}" target="_blank" rel="noopener" dir="ltr">${ic('wa', 14)} ${esc(c)}</a>` : esc(c); };
  $('#view').innerHTML = `${H('البلاغات والشكاوي والاقتراحات', 'كل اللي يرسله الزوار والعملاء عن المتاجر والمنتجات والموقع')}
<div class="scroll-x" style="margin-bottom:12px">${[['new', 'الجديدة'], ['all', 'الكل'], ['general', 'الشكاوي العامة'], ['suggestion', 'الاقتراحات']].map(([k, l]) => `<button class="chip${RF === k ? ' on' : ''}" data-rf="${k}">${l}</button>`).join('')}</div>
<div class="col" style="gap:10px">${data.length ? data.map(r => { const s = sm[r.store_id], [kl, kc] = kind(r); return `<div class="card pad col" style="gap:8px">
<div class="row between wrapx" style="gap:6px"><span class="row wrapx" style="gap:6px"><span class="badge ${kc}">${kl}</span>${r.store_id ? `<b>${R[r.reason] || ''}</b>` : ''}</span><span class="row" style="gap:6px"><span class="badge ${S[r.status][1]}">${S[r.status][0]}</span><span class="tiny muted">${ago(r.created_at)}</span></span></div>
${s ? `<div class="row wrapx small" style="gap:8px">المتجر: <b>${esc(s.name)}</b><button class="btn btn-l btn-sm" data-sp="${s.id}">${ic('store', 14)} ملف المتجر</button>${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, `السلام عليكم، معك إدارة سوق المشاريع بخصوص متجركم "${s.name}". وصلنا بلاغ: ${(r.details || '').slice(0, 200)}`)}" target="_blank" rel="noopener">${ic('wa', 14)} كلّم التاجر</a>` : ''}</div>` : ''}
<p style="margin:0;white-space:pre-line;line-height:1.8">${esc(r.details || '—')}</p>
${r.contact ? `<span class="small">المرسل: ${contact(r.contact)}</span>` : '<span class="tiny muted">المرسل ما ترك رقم أو إيميل</span>'}
<div class="field" style="margin:0"><label class="sr" for="rn${r.id}">ملاحظة الإدارة</label><input class="input" id="rn${r.id}" data-rn="${r.id}" maxlength="300" value="${esc(r.admin_note || '')}" placeholder="ملاحظتك: وش سويت؟ (تشوفها أنت بس)"></div>
<div class="row wrapx" style="gap:8px">${r.status !== 'reviewed' ? `<button class="btn btn-l btn-sm" data-rs="${r.id}" data-v="reviewed">تمت المراجعة</button>` : ''}${r.status !== 'closed' ? `<button class="btn btn-p btn-sm" data-rs="${r.id}" data-v="closed">${ic('check', 14)} انحلت، أغلق</button>` : `<button class="btn btn-l btn-sm" data-rs="${r.id}" data-v="new">رجّعه جديد</button>`}</div></div>`; }).join('') : `<div class="card empty"><b>${RF === 'new' ? 'ما فيه بلاغات جديدة' : 'ما فيه شي هني'}</b>البلاغات توصل من صفحات المتاجر والمنتجات، والشكاوي والاقتراحات من رابط "شكوى أو اقتراح" تحت كل صفحة.</div>`}</div>`;
  $$('[data-rf]').forEach(b => b.onclick = () => { RF = b.dataset.rf; vReports(); });
  $$('[data-sp]').forEach(b => b.onclick = () => storeSheet(sm[b.dataset.sp], () => {}));
  $$('[data-rs]').forEach(b => b.onclick = async () => {
    const id = b.dataset.rs, note = $(`#rn${id}`).value.trim() || null;
    const { error } = await sb.from('reports').update({ status: b.dataset.v, admin_note: note }).eq('id', id); if (error) return toast(errMsg(error), true);
    toast('انحفظ'); badges(); vReports();
  });
  $$('[data-rn]').forEach(i => i.onchange = async () => { const { error } = await sb.from('reports').update({ admin_note: i.value.trim() || null }).eq('id', i.dataset.rn); if (error) toast(errMsg(error), true); });
}

// ---------- التحقق بخطوتين للمشرف: اختياري، ومن فعّله ما يدخل إلا بالرمز ----------
const codeForm = b => `<form id="mf" class="col" style="gap:10px"><label class="label" for="mc" style="margin:0">الرمز من التطبيق (6 أرقام)</label><input class="input num" id="mc" inputmode="numeric" autocomplete="one-time-code" maxlength="6" dir="ltr" style="text-align:center;font-size:22px;letter-spacing:6px" required><div class="err" id="me" role="alert"></div><button class="btn btn-p">${b}</button></form>`;
function bindCode(root, factorId, done) {
  $('#mf', root).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.auth.mfa.challengeAndVerify({ factorId, code: $('#mc', root).value.trim() });
    busy(b, false);
    if (error) return $('#me', root).textContent = errMsg(error);
    sessionStorage.removeItem('sq_role'); done();
  };
}
async function mfaGate() {
  const r = await myRole(true);
  if (!r?.mfa_required || r.aal === 'aal2') return true;
  const { data: f } = await sb.auth.mfa.listFactors();
  const v = (f?.totp || []).find(x => x.status === 'verified');
  if (!v) return true;
  app.innerHTML = `<div class="wrap" style="max-width:480px;padding-block:24px"><div class="card col" style="gap:14px;padding:22px"><div class="row" style="gap:10px">${ic('shield', 26, 'style="color:var(--g)"')}<h1 class="h2">رمز التحقق</h1></div>
<p class="small muted" style="margin:0">افتح تطبيق المصادقة في جوالك (مثل Google Authenticator) واكتب الرمز اللي فيه لسوق المشاريع.</p>${codeForm('تحقق')}
<button class="link small" id="mOut" style="align-self:center">اطلع وادخل بحساب ثاني</button></div></div>`;
  $('#mc').focus(); $('#mOut').onclick = () => logout('/login');
  return new Promise(ok => bindCode(app, v.id, () => ok(true)));
}
async function mfaCard() {
  const box = $('#mfaBox'); if (!box) return;
  const { data: f, error } = await sb.auth.mfa.listFactors(); if (error || !$('#mfaBox')) return;
  const v = (f.totp || []).find(x => x.status === 'verified');
  box.hidden = false;
  box.innerHTML = `<div class="card pad col" style="gap:6px"><b class="h3">${ic('shield', 18)} رمز التحقق عند الدخول</b>${v
    ? `<div class="row wrapx" style="gap:8px"><span class="badge b-ok">${ic('check', 12)} مفعّل على حسابك</span><button class="btn btn-l btn-sm" id="mOff">وقّفه</button></div>`
    : `<p class="small muted" style="margin:0;line-height:1.8">لو أحد عرف كلمة مرورك، ما يقدر يدخل الإدارة بدون رمز من جوالك. اختياري، ويشتغل على حسابك بس.</p><button class="btn btn-l btn-sm" id="mOn" style="align-self:flex-start;margin-top:4px">فعّله</button>`}</div>`;
  const on = $('#mOn', box); if (on) on.onclick = async () => {
    busy(on, true);
    for (const x of (f.all || []).filter(x => x.status === 'unverified')) await sb.auth.mfa.unenroll({ factorId: x.id });
    const { data, error } = await sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: 'سوق المشاريع ' + Date.now().toString(36) });
    busy(on, false); if (error) return toast(errMsg(error), true);
    const s = sheet('رمز التحقق عند الدخول', `<div class="col" style="gap:12px"><ol class="small" style="margin:0;padding-inline-start:20px;line-height:2"><li>نزّل Google Authenticator أو Microsoft Authenticator في جوالك.</li><li>اضغط + في التطبيق وامسح المربع هذا.</li><li>اكتب الرقم اللي يطلع لك تحت.</li></ol>
<img src="${esc(data.totp.qr_code)}" alt="رمز QR لتطبيق المصادقة" style="width:190px;height:190px;margin:auto;background:#fff;border-radius:12px;padding:8px;border:1px solid var(--line)">
<details class="small"><summary>فاتح من نفس الجوال؟ اكتب المفتاح يدوي في التطبيق</summary><div class="card num" dir="ltr" style="padding:8px;margin-top:6px;word-break:break-all;text-align:left">${esc(data.totp.secret)}</div></details>
<div class="note n-warn small">لا تحذف التطبيق من جوالك. وإذا ضاع الجوال، صاحب المنصة يقدر يلغي الرمز من Supabase.</div>${codeForm('فعّل الرمز')}</div>`);
    bindCode(s.body, data.id, async () => { s.close(); await myRole(true); toast('تفعّل. من الحين الدخول يطلب الرمز ✓'); mfaCard(); });
  };
  const off = $('#mOff', box); if (off) off.onclick = async () => {
    if (!await confirmBox('توقّف رمز التحقق؟ الدخول للإدارة بيصير بكلمة المرور بس.', 'وقّفه', true)) return;
    busy(off, true); const { error } = await sb.auth.mfa.unenroll({ factorId: v.id }); busy(off, false);
    if (error) return toast(errMsg(error), true);
    await sb.auth.refreshSession(); await myRole(true); toast('وقف رمز التحقق'); mfaCard();
  };
}

// ---------- المشاكل على الطلبات ----------
let caseF = 'escalated';
async function vCases() {
  let q = sb.from('order_cases').select('*').order('updated_at', { ascending: false }).limit(150);
  if (caseF === 'escalated') q = q.eq('status', 'escalated'); else if (caseF === 'open') q = q.in('status', ['open', 'replied']); else if (caseF === 'closed') q = q.in('status', ['resolved', 'closed']);
  const { data, error } = await q; if (error) throw error;
  const oids = data.map(c => c.order_id), sids = [...new Set(data.map(c => c.store_id))];
  const [{ data: ords }, { data: sts }] = await Promise.all([
    oids.length ? sb.from('orders').select('id,number,token,customer_name,customer_whatsapp,subtotal,status').in('id', oids) : { data: [] },
    sids.length ? sb.from('stores').select('id,name,slug,whatsapp').in('id', sids) : { data: [] }]);
  const om = Object.fromEntries(ords.map(o => [o.id, o])), sm = Object.fromEntries(sts.map(s => [s.id, s]));
  const CS = { open: ['تنتظر التاجر', 'b-warn'], replied: ['رد التاجر', 'b-new'], escalated: ['عند الإدارة', 'b-bad'], resolved: ['انحلت', 'b-ok'], closed: ['مغلقة', 'b-ok'] };
  $('#view').innerHTML = `${H('المشاكل على الطلبات', 'المحولة للإدارة أول. الدفع خارج المنصة، فدورنا نسمع الطرفين ونوصي ونوقف المتجر اللي تتكرر عليه المشاكل')}
<div class="tabs" role="tablist" aria-label="حالة المشاكل" style="max-width:520px;margin-bottom:12px">${[['escalated', 'عند الإدارة'], ['open', 'مفتوحة'], ['closed', 'منتهية'], ['all', 'الكل']].map(([k, l]) => `<button role="tab" data-cf="${k}" aria-selected="${k === caseF}">${l}</button>`).join('')}</div>
<div class="col" style="gap:10px">${data.length ? data.map(c => { const o = om[c.order_id] || {}, s = sm[c.store_id] || {}; return `<article class="card ocard"><div class="oh"><b>${esc(o.number || '')}</b><span class="badge ${CS[c.status][1]}">${CS[c.status][0]}</span><span class="grow"></span><span class="tiny muted">${ago(c.created_at)}</span></div>
<div class="ob"><span class="small"><b>${CASE_KINDS[c.kind]}</b> · المتجر: <a href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${esc(s.name || '')}</a> · العميل: ${esc(o.customer_name || '')}</span>
<p class="small" style="margin:0;white-space:pre-line"><b>العميل:</b> ${esc(c.details)}</p>
${c.merchant_reply ? `<p class="small" style="margin:0;white-space:pre-line"><b>التاجر:</b> ${esc(c.merchant_reply)}</p>` : '<span class="small err">التاجر ما رد</span>'}
${c.admin_note ? `<div class="note n-gold small"><b>ملاحظة الإدارة:</b> ${esc(c.admin_note)}</div>` : ''}${c.outcome ? `<div class="note n-ok small"><b>النتيجة:</b> ${esc(c.outcome)}</div>` : ''}
<div class="row wrapx" style="gap:8px"><a class="btn btn-l btn-sm" href="${trackUrl(o.token)}" target="_blank" rel="noopener">${ic('eye', 16)} الطلب</a>${o.customer_whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(o.customer_whatsapp, `السلام عليكم، معك إدارة سوق المشاريع بخصوص المشكلة على طلبك ${o.number}`)}" target="_blank" rel="noopener">${ic('wa', 16)} العميل</a>` : ''}${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, `السلام عليكم، معك إدارة سوق المشاريع بخصوص المشكلة على الطلب ${o.number}`)}" target="_blank" rel="noopener">${ic('wa', 16)} التاجر</a>` : ''}<button class="btn btn-p btn-sm" data-dec="${c.id}">قرار الإدارة</button></div></div></article>`; }).join('') : '<div class="card empty"><b>ما فيه مشاكل هني</b></div>'}</div>`;
  $$('[data-cf]').forEach(b => b.onclick = () => { caseF = b.dataset.cf; vCases(); });
  $$('[data-dec]').forEach(b => b.onclick = () => {
    const c = data.find(x => x.id == b.dataset.dec);
    const s = sheet('قرار الإدارة', `<form class="col" id="df"><div class="field"><label class="label" for="ds">الحالة</label><select class="select" id="ds">${[['escalated', 'عند الإدارة (نتابع)'], ['resolved', 'انحلت'], ['closed', 'مغلقة بدون حل']].map(([k, l]) => `<option value="${k}" ${k === c.status ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="dn">ملاحظة داخلية</label><textarea class="textarea" id="dn" maxlength="1000">${esc(c.admin_note || '')}</textarea></div>
<div class="field"><label class="label" for="do">النتيجة (يشوفها العميل والتاجر)</label><input class="input" id="do" maxlength="300" value="${esc(c.outcome || '')}" placeholder="مثال: التاجر عوض العميل بطلب جديد"></div>
<button class="btn btn-p">احفظ</button></form>`);
    $('#df', s.body).onsubmit = async e => { e.preventDefault(); const { error } = await sb.rpc('admin_case', { p_case: c.id, p_status: $('#ds', s.body).value, p_note: $('#dn', s.body).value, p_outcome: $('#do', s.body).value }); if (error) return toast(errMsg(error), true); s.close(); toast('انحفظ'); badges(); vCases(); };
  });
}

// ---------- التقييمات ----------
async function vReviews() {
  const { data, error } = await sb.from('reviews').select('*').order('created_at', { ascending: false }).limit(150); if (error) throw error;
  const sids = [...new Set(data.map(r => r.store_id))];
  const { data: st } = sids.length ? await sb.from('stores').select('id,name,slug').in('id', sids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  $('#view').innerHTML = `${H('التقييمات', 'كل تقييم من طلب مكتمل. أخفِ المسيء أو المخالف بس، وما ينحسب في تقييم المتجر')}
<div class="card pad">${data.length ? data.map(r => `<div class="review"><div class="row between wrapx"><span class="small"><b>${esc(r.author || 'عميل')}</b> عن <a href="${storeUrl(sm[r.store_id]?.slug)}" target="_blank" rel="noopener">${esc(sm[r.store_id]?.name || '')}</a> ${r.hidden ? '<span class="badge b-bad">مخفي</span>' : ''}</span><span class="row" style="gap:6px">${stars(r.rating, 13)}<span class="tiny muted">${ago(r.created_at)}</span></span></div>
${r.comment ? `<p class="small" style="margin:0">${esc(r.comment)}</p>` : ''}${r.reply ? `<div class="rp"><b class="tiny">رد المتجر:</b> ${esc(r.reply)}</div>` : ''}
<button class="link small" data-hide="${r.id}" data-h="${r.hidden ? 0 : 1}" style="align-self:flex-start">${r.hidden ? 'أظهره' : 'أخفِه'}</button></div>`).join('') : '<p class="small muted" style="margin:0">ما فيه تقييمات بعد.</p>'}</div>`;
  $$('[data-hide]').forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_hide_review', { p_review: +b.dataset.hide, p_hidden: b.dataset.h === '1' }); if (error) return toast(errMsg(error), true); toast('انحفظ'); vReviews(); });
}

// ---------- الشركاء: الطلبات والدليل ----------
const PK = { delivery: 'شركة توصيل', courier: 'مندوب مستقل', supplier: 'مورد', accountant: 'محاسب مستقل', sponsor: 'جهة داعمة' };
const PGK = { grant: 'دعم أو تمويل', training: 'تدريب واستشارة', discount: 'خصم', event: 'معرض أو فعالية', service: 'خدمة مجانية' }, PGS = { review: ['ينتظر موافقتك', 'b-warn'], live: ['ظاهر', 'b-ok'], rejected: ['مرفوض', 'b-bad'], closed: ['مغلق', 'b-new'] };
let pTab = 'apps';
async function vPartners() {
  const [{ data: apps }, { data: list }, { data: pg }] = await Promise.all([
    sb.from('partner_applications').select('*').order('created_at', { ascending: false }).limit(200),
    sb.from('partners').select('*').order('created_at', { ascending: false }), sb.rpc('admin_programs')]);
  const PG = pg || [], rev = PG.filter(g => g.status === 'review').length;
  $('#view').innerHTML = `${H('الشركاء', 'اقبل الطلب، وأرسل للشريك رابط لوحته، والمتاجر تشوفه في قسم "الشركاء"')}
<div class="row between wrapx" style="gap:8px;margin-bottom:12px"><div class="tabs" role="tablist" style="min-width:300px"><button role="tab" data-pt="apps" aria-selected="${pTab === 'apps'}">الطلبات (${apps.filter(a => a.status === 'new').length})</button><button role="tab" data-pt="dir" aria-selected="${pTab === 'dir'}">الدليل (${list.length})</button><button role="tab" data-pt="prog" aria-selected="${pTab === 'prog'}">البرامج${rev ? ` (${rev})` : ''}</button></div><button class="btn btn-p btn-sm" id="addPt">${ic('plus', 16)} شريك يدوي</button></div>
<div class="col" style="gap:8px">${pTab === 'apps' ? (apps.length ? apps.map(p => `<div class="card pad col" style="gap:6px"><div class="row between wrapx"><b>${esc(p.org_name)} <span class="badge b-new">${PK[p.kind]}</span></b><span class="tiny muted">${ago(p.created_at)}</span></div>
<span class="small">${esc(p.contact_name || '')}${p.emirate ? ' · ' + esc(p.emirate) : ''}</span>
<div class="row wrapx small" style="gap:12px">${p.phone ? `<a href="${waLink(p.phone)}" target="_blank" rel="noopener" dir="ltr">${esc(p.phone)}</a>` : ''}${p.email ? `<a href="mailto:${esc(p.email)}" dir="ltr">${esc(p.email)}</a>` : ''}</div>
${p.details ? `<p class="small muted" style="margin:0;white-space:pre-line">${esc(p.details)}</p>` : ''}
<div class="row wrapx" style="gap:8px"><label class="sr" for="ps${p.id}">الحالة</label><select class="select" id="ps${p.id}" data-p="${p.id}" style="width:auto;min-height:38px;font-size:13.5px">${[['new', 'جديد'], ['contacted', 'تم التواصل'], ['approved', 'مقبول'], ['rejected', 'مرفوض']].map(([k, l]) => `<option value="${k}" ${k === p.status ? 'selected' : ''}>${l}</option>`).join('')}</select>${p.status !== 'approved' ? `<button class="btn btn-p btn-sm" data-ap="${p.id}">${ic('check', 16)} اقبل وأضف للدليل</button>` : '<span class="badge b-ok">في الدليل</span>'}</div></div>`).join('') : '<div class="card empty"><b>ما فيه طلبات</b></div>')
      : pTab === 'prog' ? (PG.length ? PG.map(g => `<article class="card pad col" style="gap:8px"><div class="row between wrapx"><b>${esc(g.title)}</b><span class="badge ${PGS[g.status][1]}">${PGS[g.status][0]}</span></div><span class="small muted">${esc(g.partner)} · ${PGK[g.kind]} · سجل فيه ${g.joins}${g.deadline ? ' · آخر موعد ' + g.deadline : ''}</span><p class="small" style="margin:0;line-height:1.9;white-space:pre-line">${esc(g.about)}</p>${g.who ? `<span class="small"><b>لمين:</b> ${esc(g.who)}</span>` : ''}${g.code ? `<span class="small"><b>الكود:</b> <span dir="ltr">${esc(g.code)}</span></span>` : ''}${g.link ? `<a class="small" href="${esc(g.link)}" target="_blank" rel="noopener nofollow" dir="ltr" style="text-align:right;overflow-wrap:anywhere">${esc(g.link)}</a>` : ''}${g.image_url ? `<img src="${esc(g.image_url)}" alt="" loading="lazy" style="max-height:140px;border-radius:12px;align-self:flex-start">` : ''}${g.admin_note ? `<div class="note n-bad small">${esc(g.admin_note)}</div>` : ''}<div class="row wrapx" style="gap:8px">${g.status !== 'live' && g.status !== 'closed' ? `<button class="btn btn-p btn-sm" data-gy="${g.id}">${ic('check', 15)} وافق، يطلع للمتاجر</button>` : ''}${g.status !== 'rejected' ? `<button class="btn btn-bad btn-sm" data-gn="${g.id}">${g.status === 'review' ? 'ارفض بسبب' : 'أوقفه بسبب'}</button>` : ''}</div></article>`).join('') : '<div class="card empty"><b>ما فيه برامج</b>الجهات الداعمة تضيفها من لوحتها، وتطلع لك هني عشان توافق.</div>')
      : (list.length ? list.map(p => `<button class="card row" data-ed="${p.id}" style="padding:10px 12px;gap:12px;text-align:right;cursor:pointer;width:100%"><span style="width:44px;height:44px;border-radius:12px;background:#EAF2EE;overflow:hidden;flex:none;display:flex;align-items:center;justify-content:center;color:var(--g)">${p.logo_url ? `<img src="${esc(p.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : ic('users', 20)}</span><span class="grow col" style="gap:2px"><b>${esc(p.name)}</b><span class="tiny muted">${PK[p.kind]} · ${p.emirates?.length ? p.emirates.join('، ') : 'كل الإمارات'}</span></span>${p.stars_n ? `<span class="badge b-gold">★ ${(p.stars_sum / p.stars_n).toFixed(1)}</span>` : ''}${p.is_featured ? '<span class="badge b-feat">مميز</span>' : ''}${p.takes ? '<span class="badge b-new">يستقبل</span>' : ''}<span class="badge ${p.is_active ? 'b-ok' : 'b-bad'}">${p.is_active ? 'ظاهر' : 'مخفي'}</span></button>`).join('') : '<div class="card empty"><b>الدليل فاضي</b>اقبل طلبات الشراكة أو أضف شريك يدوي.</div>')}</div>`;
  $$('[data-pt]').forEach(b => b.onclick = () => { pTab = b.dataset.pt; vPartners(); });
  $$('[data-p]').forEach(s => s.onchange = async () => { const { error } = await sb.from('partner_applications').update({ status: s.value }).eq('id', s.dataset.p); if (error) return toast(errMsg(error), true); toast('انحفظ'); badges(); });
  $$('[data-ap]').forEach(b => b.onclick = async () => { busy(b, true); const { data: id, error } = await sb.rpc('admin_approve_partner', { p_app: +b.dataset.ap }); busy(b, false); if (error) return toast(errMsg(error), true); badges(); const { data: p } = await sb.from('partners').select('*').eq('id', id).single(); toast('انضاف للدليل. كمّل بياناته'); partnerSheet(p); });
  $$('[data-ed]').forEach(b => b.onclick = () => partnerSheet(list.find(x => x.id == b.dataset.ed)));
  $('#addPt').onclick = () => partnerSheet(null);
  const gAct = async (id, ok, note) => { const { error } = await sb.rpc('admin_program', { p_id: +id, p_ok: ok, p_note: note }); if (error) { toast(errMsg(error), true); return false; } toast('انحفظ، ووصل الشريك تنبيه'); badges(); vPartners(); return true; };
  $$('[data-gy]').forEach(b => b.onclick = async () => { busy(b, true); await gAct(b.dataset.gy, true, null); busy(b, false); });
  $$('[data-gn]').forEach(b => b.onclick = () => { const s = sheet('السبب', '<form class="col" id="gnf" style="gap:12px"><div class="field"><label class="label" for="gnt">يوصل للشريك</label><textarea class="textarea" id="gnt" maxlength="200" placeholder="مثال: اكتبوا شروط الدعم بوضوح"></textarea></div><button class="btn btn-p">أرسل</button></form>'); $('#gnf', s.body).onsubmit = async e => { e.preventDefault(); if (await gAct(b.dataset.gn, false, $('#gnt', s.body).value.trim())) s.close(); }; });
}
// لوحة الشريك: رابط ينربط بحسابه مرة وحدة
async function partnerAcc(p, el) {
  const { data: d, error } = await sb.rpc('admin_partner_link', { p_id: p.id }); if (error || !el.isConnected) return;
  const url = d.code && partnerUrl(d.code), R = Object.entries(p.rates || {}), dl = ['delivery', 'courier'].includes(p.kind);
  if (d.email) { const k = $('#pk'); if (k) { k.disabled = true; k.title = 'النوع ما يتغير بعد ما تنربط اللوحة'; } }
  el.innerHTML = `<div class="card pad col" style="gap:8px;margin-top:14px"><b class="h3">${ic({ supplier: 'box', accountant: 'chart', sponsor: 'gift' }[p.kind] || 'truck', 18)} لوحة الشريك</b>${d.email ? `<span class="small">مربوطة بـ <b dir="ltr">${esc(d.email)}</b></span><span class="small muted">${p.kind === 'sponsor' ? 'برامجه في تبويب "البرامج"' : p.takes ? 'يستقبل المتاجر الحين' : 'موقف الاستقبال'}${!dl ? (p.price_from ? ` · من ${p.price_from} درهم` : '') : ' · ' + (R.length ? R.map(([k, v]) => `${esc(k)} ${v}`).join('، ') : 'ما كتبت أسعارها')}</span><button type="button" class="btn btn-bad btn-sm" id="paU" style="align-self:flex-start">فك الربط</button>`
    : `<span class="small muted">أرسل لهم الرابط. يفتحونه ويدخلون بحسابهم، وتنربط لهم اللوحة. يشتغل مرة وحدة.</span><div class="row wrapx" style="gap:8px">${p.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(p.whatsapp, `السلام عليكم، هذي لوحة ${p.name} في سوق المشاريع. افتحوا الرابط وادخلوا بحسابكم، وكمّلوا بياناتكم عشان المتاجر تشوفكم:\n${url}`)}" target="_blank" rel="noopener">${ic('wa', 15)} أرسل الرابط</a>` : ''}<button type="button" class="btn btn-l btn-sm" id="paC">${ic('copy', 15)} انسخ الرابط</button></div>`}</div>`;
  const c = $('#paC', el); if (c) c.onclick = () => copy(url, 'نسخنا الرابط');
  const u = $('#paU', el); if (u) u.onclick = async () => { if (!await confirmBox(`تفك ربط ${p.name}؟ ما يقدرون يدخلون لوحتهم، وتوقف طلبات المتاجر لهم، والمحاسب ما يشوف متاجره. السجل يبقى.`, 'فك الربط', true)) return; const { error } = await sb.rpc('admin_partner_unlink', { p_id: p.id }); toast(error ? errMsg(error) : 'انفك الربط', !!error); if (!error) partnerAcc({ ...p, takes: false }, el); };
}
function partnerSheet(p) {
  let logo = p?.logo_url || '';
  const s = sheet(p ? p.name : 'شريك جديد', `<form class="col" id="ptf" novalidate>
<div class="row" style="gap:12px"><span id="lg" style="width:64px;height:64px;border-radius:14px;background:#EAF2EE;overflow:hidden;display:flex;align-items:center;justify-content:center;color:var(--g)">${logo ? `<img src="${esc(logo)}" alt="" style="width:100%;height:100%;object-fit:cover">` : ic('image', 22)}</span><label class="btn btn-l btn-sm" for="lgf">الشعار</label><input type="file" id="lgf" accept="image/*" class="sr"></div>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="pn">الاسم</label><input class="input" id="pn" maxlength="120" value="${esc(p?.name || '')}" required></div>
<div class="field"><label class="label" for="pk">النوع</label><select class="select" id="pk">${Object.entries(PK).map(([k, l]) => `<option value="${k}" ${k === p?.kind ? 'selected' : ''}>${l}</option>`).join('')}</select></div></div>
<div class="field"><label class="label" for="psv">الخدمات باختصار</label><input class="input" id="psv" maxlength="300" value="${esc(p?.services || '')}" placeholder="مثال: توصيل نفس اليوم، مبرد"></div>
<div class="field"><label class="label" for="pa">نبذة</label><textarea class="textarea" id="pa" maxlength="600">${esc(p?.about || '')}</textarea></div>
<div class="field"><span class="label">الإمارات (فاضي = كل الإمارات)</span><div class="row wrapx" style="gap:8px">${EMIRATES.map(e => `<label class="chip" style="cursor:pointer"><input type="checkbox" data-pe value="${e}" ${p?.emirates?.includes(e) ? 'checked' : ''} style="accent-color:var(--g)"> ${e}</label>`).join('')}</div></div>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="pw">واتساب</label><input class="input" id="pw" dir="ltr" value="${esc(p?.whatsapp || '')}" placeholder="9715xxxxxxxx"></div>
<div class="field"><label class="label" for="pph">هاتف</label><input class="input" id="pph" dir="ltr" value="${esc(p?.phone || '')}"></div>
<div class="field"><label class="label" for="pws">الموقع</label><input class="input" id="pws" dir="ltr" value="${esc(p?.website || '')}"></div>
<div class="field"><label class="label" for="pig">انستقرام</label><input class="input" id="pig" dir="ltr" value="${esc(p?.instagram || '')}"></div></div>
<label class="switch"><input type="checkbox" id="pac" ${!p || p.is_active ? 'checked' : ''}><span class="tr"></span><span>ظاهر في الدليل</span></label>
<label class="switch"><input type="checkbox" id="pft" ${p?.is_featured ? 'checked' : ''}><span class="tr"></span><span>شريك مميز (يطلع أول)</span></label>
<div class="err" id="pe" role="alert"></div><button class="btn btn-p">احفظ</button></form><div id="ptA"></div>`);
  if (p) partnerAcc(p, $('#ptA', s.body));
  $('#lgf', s.body).onchange = async e => { const f = e.target.files[0]; if (!f) return; try { logo = await uploadImage('partners', f, { folder: 'l', max: 400, thumb: 0, square: true }); $('#lg', s.body).innerHTML = `<img src="${esc(logo)}" alt="" style="width:100%;height:100%;object-fit:cover">`; } catch (er) { toast(errMsg(er), true); } };
  $('#ptf', s.body).onsubmit = async e => {
    e.preventDefault();
    const wa = $('#pw', s.body).value.replace(/[^0-9]/g, '').replace(/^05/, '9715');
    const row = { name: $('#pn', s.body).value.trim(), kind: $('#pk', s.body).value, services: $('#psv', s.body).value.trim() || null, about: $('#pa', s.body).value.trim() || null,
      emirates: $$('[data-pe]:checked', s.body).map(c => c.value), whatsapp: wa || null, phone: $('#pph', s.body).value.trim() || null, website: $('#pws', s.body).value.trim() || null,
      instagram: $('#pig', s.body).value.trim() || null, logo_url: logo || null, is_active: $('#pac', s.body).checked, is_featured: $('#pft', s.body).checked, updated_at: new Date().toISOString() };
    if (row.name.length < 2) return $('#pe', s.body).textContent = 'اكتب الاسم';
    if (wa && !/^[0-9]{9,15}$/.test(wa)) return $('#pe', s.body).textContent = 'رقم الواتساب غير صحيح';
    const b = e.submitter; busy(b, true);
    const { error } = p ? await sb.from('partners').update(row).eq('id', p.id) : await sb.from('partners').insert(row);
    busy(b, false); if (error) return $('#pe', s.body).textContent = errMsg(error);
    s.close(); toast('انحفظ'); pTab = 'dir'; vPartners();
  };
}


// ---------- المدونة ----------
const PKIND = { article: 'دليل', discussion: 'نقاش مفتوح', news: 'خبر' };
let bTab = 'posts';
async function vBlog() {
  const [{ data: posts }, { data: cms }] = await Promise.all([
    sb.from('posts').select('*').order('pinned', { ascending: false }).order('published_at', { ascending: false }),
    sb.from('post_comments').select('*').order('created_at', { ascending: false }).limit(150)]);
  const pm = Object.fromEntries(posts.map(p => [p.id, p]));
  $('#view').innerHTML = `${H('المدونة', 'اكتب أدلة وأخبار، وافتح نقاشات يصوت عليها التجار والعملاء')}
<div class="row between wrapx" style="gap:8px;margin-bottom:12px"><div class="tabs" role="tablist" style="min-width:300px"><button role="tab" data-bt="posts" aria-selected="${bTab === 'posts'}">المواضيع (${posts.length})</button><button role="tab" data-bt="cm" aria-selected="${bTab === 'cm'}">التعليقات (${cms.length})</button></div><button class="btn btn-p btn-sm" id="np">${ic('plus', 16)} موضوع جديد</button></div>
<div class="col" style="gap:8px">${bTab === 'posts' ? posts.map(p => `<button class="card row" data-pe="${p.id}" style="padding:10px 12px;gap:10px;text-align:right;cursor:pointer;width:100%"><span class="grow col" style="gap:2px"><b class="clamp1">${esc(p.title)}</b><span class="tiny muted">${PKIND[p.kind]} · ${n(p.views)} مشاهدة · ${n(p.comments_count)} تعليق${p.kind === 'discussion' ? ` · ${n(p.votes_up)} يؤيد / ${n(p.votes_down)} ما يؤيد` : ''}</span></span>${p.pinned ? '<span class="badge b-feat">مثبت</span>' : ''}<span class="badge ${p.status === 'published' ? 'b-ok' : 'b-warn'}">${p.status === 'published' ? 'منشور' : 'مسودة'}</span></button>`).join('')
      : cms.length ? cms.map(c => `<div class="card pad col" style="gap:4px"><div class="row between wrapx"><span class="small"><b>${esc(c.author)}</b> على <a href="/post/${encodeURIComponent(pm[c.post_id]?.slug || '')}" target="_blank" rel="noopener">${esc(pm[c.post_id]?.title || '')}</a> ${c.hidden ? '<span class="badge b-bad">مخفي</span>' : ''}</span><span class="tiny muted">${ago(c.created_at)}</span></div><p class="small" style="margin:0;white-space:pre-line">${esc(c.body)}</p><button class="link small" data-hc="${c.id}" data-h="${c.hidden ? 0 : 1}" style="align-self:flex-start">${c.hidden ? 'أظهره' : 'أخفِه'}</button></div>`).join('') : '<div class="card empty"><b>ما فيه تعليقات</b></div>'}</div>`;
  $$('[data-bt]').forEach(b => b.onclick = () => { bTab = b.dataset.bt; vBlog(); });
  const EN = !!posts[0] && 'title_en' in posts[0]; $('#np').onclick = () => postSheet(null, EN);
  $$('[data-pe]').forEach(b => b.onclick = () => postSheet(posts.find(p => p.id == b.dataset.pe), EN));
  $$('[data-hc]').forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_hide_comment', { p_comment: +b.dataset.hc, p_hidden: b.dataset.h === '1' }); if (error) return toast(errMsg(error), true); toast('انحفظ'); vBlog(); });
}
function postSheet(p, EN = false) {
  const s = sheet(p ? 'تعديل الموضوع' : 'موضوع جديد', `<form class="col" id="bf" novalidate>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="bk">النوع</label><select class="select" id="bk">${Object.entries(PKIND).map(([k, l]) => `<option value="${k}" ${k === (p?.kind || 'article') ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="bs">الحالة</label><select class="select" id="bs"><option value="published" ${p?.status !== 'draft' ? 'selected' : ''}>منشور</option><option value="draft" ${p?.status === 'draft' ? 'selected' : ''}>مسودة</option></select></div></div>
<div class="field"><label class="label" for="bt">العنوان</label><input class="input" id="bt" maxlength="160" value="${esc(p?.title || '')}" required></div>
<div class="field"><label class="label" for="bsl">الرابط (إنجليزي)</label><input class="input" id="bsl" dir="ltr" maxlength="80" value="${esc(p?.slug || '')}" placeholder="مثال: how-to-price-products"><span class="hint">حروف إنجليزية صغيرة وأرقام وشرطة.</span></div>
<div class="field"><label class="label" for="be">ملخص قصير</label><input class="input" id="be" maxlength="300" value="${esc(p?.excerpt || '')}"></div>
<div class="field"><label class="label" for="bb">النص</label><textarea class="textarea" id="bb" style="min-height:260px;font-size:14px" maxlength="60000">${esc(p?.body || '')}</textarea>
<span class="hint">## عنوان · ### عنوان فرعي · - نقطة · **عريض** · [نص](https://رابط) · سطر فاضي بين الفقرات · الجداول: | عمود | عمود |</span></div>
${EN ? `<details class="card pad" ${p?.title_en ? 'open' : ''}><summary class="small" style="cursor:pointer"><b>بالإنجليزي</b> <span class="muted">(اختياري)</span></summary><div class="col" style="gap:10px;margin-top:10px"><div class="field"><label class="label" for="btE">العنوان بالإنجليزي</label><input class="input" id="btE" dir="ltr" lang="en" maxlength="160" value="${esc(p?.title_en || '')}"></div><div class="field"><label class="label" for="beE">الملخص بالإنجليزي</label><input class="input" id="beE" dir="ltr" lang="en" maxlength="300" value="${esc(p?.excerpt_en || '')}"></div><div class="field"><label class="label" for="bbE">النص بالإنجليزي</label><textarea class="textarea" id="bbE" dir="ltr" lang="en" style="min-height:200px;font-size:14px" maxlength="60000">${esc(p?.body_en || '')}</textarea></div><span class="hint">إذا تركتها فاضية، يطلع العربي في النسخة الإنجليزية.</span></div></details>` : ''}
<details><summary class="small" style="cursor:pointer;font-weight:800">معاينة</summary><div class="card pad prose" id="bpv" style="margin-top:8px"></div></details>
<label class="switch"><input type="checkbox" id="bp" ${p?.pinned ? 'checked' : ''}><span class="tr"></span><span>مثبت أول المدونة</span></label>
<label class="switch"><input type="checkbox" id="bc" ${p?.allow_comments !== false ? 'checked' : ''}><span class="tr"></span><span>التعليقات مفتوحة</span></label>
<div class="err" id="ber" role="alert"></div>
<div class="row" style="gap:8px"><button class="btn btn-p grow">احفظ</button>${p ? `<a class="btn btn-l" href="/post/${encodeURIComponent(p.slug)}" target="_blank" rel="noopener">${ic('eye', 18)}</a><button type="button" class="btn btn-bad" id="bdel" aria-label="حذف">${ic('trash', 18)}</button>` : ''}</div></form>`, { wide: true });
  const pv = () => $('#bpv', s.body).innerHTML = md($('#bb', s.body).value);
  $('#bb', s.body).oninput = pv; pv();
  $('#bt', s.body).oninput = e => { if (!p && !$('#bsl', s.body).dataset.t) $('#bsl', s.body).value = 'post-' + Date.now().toString(36); };
  $('#bsl', s.body).oninput = e => e.target.dataset.t = '1';
  $('#bf', s.body).onsubmit = async e => {
    e.preventDefault();
    const row = { kind: $('#bk', s.body).value, status: $('#bs', s.body).value, title: $('#bt', s.body).value.trim(), slug: $('#bsl', s.body).value.trim().toLowerCase(),
      excerpt: $('#be', s.body).value.trim() || null, body: $('#bb', s.body).value, pinned: $('#bp', s.body).checked, allow_comments: $('#bc', s.body).checked, updated_at: new Date().toISOString(),
      ...(EN ? { title_en: $('#btE', s.body).value.trim() || null, excerpt_en: $('#beE', s.body).value.trim() || null, body_en: $('#bbE', s.body).value.trim() || null } : {}) };
    if (row.title.length < 3) return $('#ber', s.body).textContent = 'اكتب العنوان';
    if (!/^[a-z0-9][a-z0-9-]{2,79}$/.test(row.slug)) return $('#ber', s.body).textContent = 'الرابط لازم حروف إنجليزية صغيرة وأرقام وشرطة (3 أحرف أو أكثر)';
    if (row.status === 'published' && !p?.published_at) row.published_at = new Date().toISOString();
    const b = e.submitter; busy(b, true);
    const { error } = p ? await sb.from('posts').update(row).eq('id', p.id) : await sb.from('posts').insert(row);
    busy(b, false); if (error) return $('#ber', s.body).textContent = /posts_slug_key/.test(error.message) ? 'الرابط مستخدم، اختر غيره' : errMsg(error);
    s.close(); toast('انحفظ'); bTab = 'posts'; vBlog();
  };
  const d = $('#bdel', s.body); if (d) d.onclick = async () => { if (!await confirmBox('تحذف الموضوع وكل تعليقاته؟', 'احذف', true)) return; const { error } = await sb.from('posts').delete().eq('id', p.id); if (error) return toast(errMsg(error), true); s.close(); toast('انحذف'); vBlog(); };
}

// ---------- سجل الإدارة ----------
async function vLog() {
  const { data, error } = await sb.from('admin_log').select('*').order('created_at', { ascending: false }).limit(200); if (error) throw error;
  const A = { 'stores.update': 'تعديل متجر', 'stores.delete': 'حذف متجر', 'products.update': 'تعديل منتج', 'products.delete': 'حذف منتج', 'license_requests.update': 'مراجعة رخصة', 'store_claims.insert': 'رابط تسليم', 'store_claims.update': 'رابط تسليم', 'order_cases.update': 'قرار مشكلة', 'reviews.update': 'إخفاء/إظهار تقييم', 'posts.insert': 'موضوع جديد', 'posts.update': 'تعديل موضوع', 'posts.delete': 'حذف موضوع', 'partners.insert': 'إضافة شريك', 'partners.update': 'تعديل شريك', 'partner_applications.update': 'طلب شراكة', 'reports.update': 'بلاغ' };
  $('#view').innerHTML = `${H('السجل والنسخ الاحتياطي', 'كل تعديل يسويه مشرف ينحفظ هني تلقائياً، وما ينحذف')}
<section class="card pad col" id="bk" style="gap:10px;margin-bottom:16px"></section>
<div class="card tscroll" tabindex="0" role="region" aria-label="جدول يتحرك يمين ويسار"><table class="tbl wide"><thead><tr><th>الوقت</th><th>العملية</th><th>رقم</th><th>التغيير</th></tr></thead><tbody>
${data.length ? data.map(l => `<tr><td class="small muted nowrap">${ago(l.created_at)}</td><td>${A[l.action] || esc(l.action)}</td><td class="num small">${esc(l.target || '')}</td><td class="small" dir="ltr" style="text-align:left;max-width:380px;word-break:break-word">${esc(JSON.stringify(l.details || {})).slice(0, 220)}</td></tr>`).join('') : '<tr><td colspan="4" class="muted" style="text-align:center">ما فيه عمليات بعد</td></tr>'}
</tbody></table></div>`;
  backups();
}

// ---------- النسخ الاحتياطي ----------
// هل نسخة اليوم فيها متاجر أو منتجات أو طلبات أكثر من الموجود الحين؟ النسخة الجديدة تحل محل نسخة اليوم، فنسأل قبل
async function shrunk() {
  const { data, error } = await sb.rpc('admin_backups'); if (error) return { error };
  const t = data.find(b => b.day === dubaiDate(Date.now())); if (!t) return {};
  const c = await Promise.all(['orders', 'products', 'stores'].map(x => sb.from(x).select('id', { count: 'exact', head: true })));
  const bad = c.find(x => x.error || x.count == null); if (bad) return { error: bad.error || new Error('count') };
  const L = [['orders', 'طلب'], ['products', 'منتج'], ['stores', 'متجر']].map(([k, w], i) => [t[k] || 0, c[i].count, w]).filter(([was, now]) => now < was);
  return L.length ? { was: L.map(([was, , w]) => countAr(was, w)).join(' · '), now: L.map(([, now, w]) => countAr(now, w)).join(' · ') } : {};
}
async function backups() {
  const box = $('#bk'); if (!box) return;
  const { data, error } = await sb.rpc('admin_backups');
  if (error) { box.innerHTML = '<b class="h3">النسخ الاحتياطي</b><span class="small muted">شغّل تحديث قاعدة البيانات 44 عشان يشتغل.</span>'; return; }
  const last = data[0], old = !last || Date.now() - new Date(last.at) > 2 * 864e5;
  box.innerHTML = `<div class="row between wrapx" style="gap:8px"><b class="h3">النسخ الاحتياطي</b><span class="badge ${old ? 'b-bad' : 'b-ok'}">${last ? 'آخر نسخة ' + ago(last.at) : 'ما فيه نسخة'}</span></div>
<p class="small muted" style="margin:0;line-height:1.8">نسخة تلقائية كل يوم الساعة 3:10 الفجر، ونحتفظ بآخر 7 أيام. نزّل نسخة على جهازك كل أسبوع. الملف فيه بيانات العملاء وإيميلات الحسابات (بدون كلمات المرور ولا ملفات الصور)، احفظه في مكان خاص ولا ترسله لأحد.</p>
<div class="col" style="gap:0">${data.map(b => `<div class="row between wrapx" style="gap:8px;padding:9px 0;border-top:1px solid var(--line)"><span class="col" style="gap:2px"><b class="small">${dateAr(b.day)}</b><span class="tiny muted">${countAr(b.orders || 0, 'طلب')} · ${countAr(b.products || 0, 'منتج')} · ${countAr(b.stores || 0, 'متجر')}</span></span><button class="btn btn-l btn-sm" data-bk="${b.day}">${ic('download', 15)} نزّل</button></div>`).join('')}</div>
<button class="btn btn-o btn-sm" id="bkNow" style="align-self:flex-start">${ic('plus', 15)} خذ نسخة الحين</button>`;
  $('#bkNow').onclick = async e => {
    busy(e.target, true);
    const less = await shrunk(); if (less.error) { busy(e.target, false); return toast(errMsg(less.error), true); }
    if (less.was) { busy(e.target, false); if (!await confirmBox(`نسخة اليوم فيها ${less.was}، والموجود الحين ${less.now}. إذا بدلتها تضيع نسخة اليوم. نزّلها على جهازك أول.`, 'بدّل نسخة اليوم', true)) return; busy(e.target, true); }
    const { error } = await sb.rpc('admin_backup_now'); if (error) { busy(e.target, false); return toast(errMsg(error), true); } toast('انحفظت نسخة جديدة'); backups();
  };
  $$('[data-bk]', box).forEach(b => b.onclick = async () => {
    busy(b, true); const { data: d, error } = await sb.rpc('admin_backup_get', { p_day: b.dataset.bk }); busy(b, false);
    if (error) return toast(errMsg(error), true);
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([JSON.stringify(d)], { type: 'application/json' })); a.download = `souq-backup-${b.dataset.bk}.json`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5e3);
  });
}

// ---------- طلبات حذف الحساب ----------
async function vDeletions() {
  const { data, error } = await sb.from('deletion_requests').select('*').order('created_at', { ascending: false }).limit(100); if (error) throw error;
  $('#view').innerHTML = `${H('الحسابات المحذوفة', 'العميل يحذف حسابه بنفسه، والتاجر يطلب من التذاكر وأنت تحذفه من هناك')}
<div class="note n-info small" style="margin-bottom:12px">الحذف صار تلقائي ونهائي. الطلبات القديمة اللي عليها "تم الحذف" من النسخة السابقة: احذفها من Supabase › Authentication › Users، بعدها اضغط الزر.</div>
<div class="col" style="gap:8px">${data.length ? data.map(d => `<div class="card pad row wrapx" style="gap:10px"><span class="grow"><b dir="ltr">${esc(d.email || d.user_id)}</b><span class="tiny muted" style="display:block">${ago(d.created_at)}</span></span>${d.done ? '<span class="badge b-ok">تم</span>' : `<button class="btn btn-p btn-sm" data-dn="${d.id}">تم الحذف</button>`}</div>`).join('') : '<div class="card empty"><b>ما فيه طلبات</b></div>'}</div>`;
  $$('[data-dn]').forEach(b => b.onclick = async () => { const { error } = await sb.from('deletion_requests').update({ done: true }).eq('id', b.dataset.dn); if (error) return toast(errMsg(error), true); badges(); vDeletions(); });
}

// ---------- المالية: المحاسب (المشرف لين يصير عندنا محاسب) ----------
async function vFinance() {
  const [{ data: I }, { data: E }, { data: R }, { data: C }] = await Promise.all([
    sb.from('invoices').select('*').eq('status', 'error').order('error_at'),
    sb.from('fin_entries').select('*').eq('status', 'error').order('error_at'),
    sb.from('returns').select('*').eq('status', 'escalated').order('updated_at'),
    sb.from('fin_counts').select('*').eq('status', 'error').order('counted_at')
  ]);
  const { data: VQ } = await sb.from('stores').select('id,name,slug,whatsapp,license_status,license_expires,vat_trn,vat_name,vat_address,vat_requested_at').eq('vat_status', 'pending').order('vat_requested_at');
  if (CUR() !== 'finance') return;
  const sids = [...new Set([...(I || []), ...(E || []), ...(R || [])].map(x => x.store_id))];
  const { data: ss } = sids.length ? await sb.from('stores').select('id,name,whatsapp').in('id', sids) : { data: [] };
  const sm = Object.fromEntries((ss || []).map(s => [s.id, s]));
  const oids = (R || []).map(r => r.order_id);
  const { data: os } = oids.length ? await sb.from('orders').select('id,number,customer_name,customer_whatsapp').in('id', oids) : { data: [] };
  const om = Object.fromEntries((os || []).map(o => [o.id, o]));
  const row = (type, x) => `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${esc(sm[x.store_id]?.name || x.store_name || '')} · ${type === 'invoice' ? 'فاتورة' : x.kind === 'receipt' ? 'سند قبض' : 'سند صرف'} <span class="num">${x.number}</span></b><b class="num">${money(type === 'invoice' ? (x.error_amount ?? x.total) : x.amount)}</b></div>
<span class="small">${ic('alert', 13)} ${esc(x.error_reason || '')}</span><span class="tiny muted">${ago(x.error_at)}${x.note ? ' · ' + esc(x.note) : ''}</span>
<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-fx="${type}:${x.id}:keep">المعاملة صحيحة</button><button class="btn btn-l btn-sm" data-fx="${type}:${x.id}:void">ألغِ المعاملة</button><button class="btn btn-ghost btn-sm" data-fv="${x.store_id}">سند تصحيح</button>${sm[x.store_id]?.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(sm[x.store_id].whatsapp, 'معك المحاسب من سوق المشاريع بخصوص معاملة فيها خطأ')}" target="_blank" rel="noopener">${ic('wa', 15)} التاجر</a>` : ''}</div></article>`;
  $('#view').innerHTML = `${H('المالية', 'أنت المحاسب الحين: الأرقام الضريبية، والمعاملات اللي علّمها التاجر "فيه خطأ"، والمرتجعات اللي وصلت للإدارة')}
<h2 class="h3" style="margin:4px 0 10px">أرقام ضريبية تنتظر المراجعة (${(VQ || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${(VQ || []).map(v => `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${esc(v.name)}</b><span class="badge ${v.license_status === 'approved' ? 'b-lic' : 'b-warn'}">${v.license_status === 'approved' ? 'الرخصة معتمدة' : 'الرخصة مو معتمدة'}</span></div>
<span class="small">TRN: <b class="num">${esc(v.vat_trn)}</b> · ${esc(v.vat_name || '')}</span><span class="small muted">${esc(v.vat_address || '')} · ${ago(v.vat_requested_at)}</span>
<span class="tiny muted">طابق الاسم والرقم مع شهادة التسجيل الضريبي والرخصة. تقدر تتحقق من الرقم في موقع الهيئة الاتحادية للضرائب.</span>
<div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-va="${v.id}" ${v.license_status === 'approved' ? '' : 'disabled'}>اعتمد</button><button class="btn btn-l btn-sm" data-vr="${v.id}">ارفض بسبب</button>${v.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(v.whatsapp, 'معك المحاسب من سوق المشاريع بخصوص رقمك الضريبي')}" target="_blank" rel="noopener">${ic('wa', 15)} التاجر</a>` : ''}</div></article>`).join('') || '<div class="card empty"><b>ما فيه طلبات</b></div>'}</div>
<h2 class="h3" style="margin:4px 0 10px">معاملات فيها خطأ (${(I || []).length + (E || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${[...(I || []).map(x => row('invoice', x)), ...(E || []).map(x => row('entry', x))].join('') || '<div class="card empty"><b>ما فيه أخطاء</b>ما يحتاج زيارة محاسب هالأسبوع.</div>'}</div>
<h2 class="h3" style="margin:4px 0 10px">فروقات الصندوق (${(C || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${(C || []).map(c => `<article class="card pad col" style="gap:6px"><div class="row between"><b>${esc(c.store_name || '')}</b><span class="tiny muted">${ago(c.counted_at)}</span></div><span class="small">عدّ: كاش ${money(c.cash)} · حساب ${money(c.bank)} — المفروض: كاش ${money(c.expected_cash)} · حساب ${money(c.expected_bank)}</span><span class="small">${ic('alert', 13)} ${esc(c.error_reason || '')}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-fx="count:${c.id}:keep">راجعته مع التاجر</button></div></article>`).join('') || '<div class="card empty"><b>ما فيه فروقات</b></div>'}</div>
<h2 class="h3" style="margin:4px 0 10px">مرتجعات عند الإدارة (${(R || []).length})</h2>
<div class="col" style="gap:10px">${(R || []).map(r => { const o = om[r.order_id] || {}; return `<article class="card pad col" style="gap:6px"><div class="row between"><b>${esc(sm[r.store_id]?.name || '')} · ${esc(o.number || '')}</b><b class="num">${money(r.amount)}</b></div><span class="small">${r.items.map(i => `${esc(i.name)} × ${i.qty}`).join('، ')}</span><span class="small muted">سبب العميل: ${esc(r.reason || '')}${r.reject_reason ? ' · رفض التاجر: ' + esc(r.reject_reason) : ''}${r.admin_note ? ' · شكوى العميل: ' + esc(r.admin_note) : ''}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-rc="${r.id}">قفلها بملاحظة</button>${o.customer_whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(o.customer_whatsapp, 'بخصوص المرتجع على ' + (o.number || ''))}" target="_blank" rel="noopener">${ic('wa', 15)} العميل</a>` : ''}${sm[r.store_id]?.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(sm[r.store_id].whatsapp, 'بخصوص المرتجع على ' + (o.number || ''))}" target="_blank" rel="noopener">${ic('wa', 15)} التاجر</a>` : ''}</div></article>`; }).join('') || '<div class="card empty"><b>ما فيه مرتجعات عند الإدارة</b></div>'}</div>`;
  $$('[data-fx]').forEach(b => b.onclick = async () => {
    const [type, id, act] = b.dataset.fx.split(':');
    const note = prompt(act === 'void' ? 'ليش تلغيها؟ (التاجر يشوف الملاحظة)' : 'ملاحظة للتاجر (اختياري)') ; if (note === null) return;
    busy(b, true); const { error } = await sb.rpc('resolve_fin_error', { p_type: type, p_id: +id, p_action: act, p_note: note });
    busy(b, false); if (error) return toast(errMsg(error), true); toast('تم'); vFinance();
  });
  $$('[data-fv]').forEach(b => b.onclick = async () => {
    const kind = confirm('سند قبض؟ (موافق = قبض، إلغاء = صرف)') ? 'receipt' : 'payment';
    const amt = Number(prompt('المبلغ الصحيح (درهم)')); if (!amt || amt <= 0) return;
    const note = prompt('البيان') || '';
    const { error } = await sb.rpc('admin_add_voucher', { p_store: +b.dataset.fv, p_kind: kind, p_amount: amt, p_party: null, p_category: 'تصحيح محاسب', p_note: note });
    toast(error ? errMsg(error) : 'انضاف سند التصحيح', !!error);
  });
  $$('[data-va]').forEach(b => b.onclick = async () => { if (!await confirmBox('تعتمد الرقم الضريبي؟ فواتير المتجر من الحين تطلع ضريبية مبسطة 5%.', 'اعتمد')) return; busy(b, true); const { error } = await sb.rpc('review_vat', { p_store: +b.dataset.va, p_ok: true }); busy(b, false); if (error) return toast(errMsg(error), true); toast('انعتمد'); vFinance(); });
  $$('[data-vr]').forEach(b => b.onclick = async () => { const note = prompt('وش السبب؟ (يوصل للتاجر)'); if (!note) return; const { error } = await sb.rpc('review_vat', { p_store: +b.dataset.vr, p_ok: false, p_note: note }); if (error) return toast(errMsg(error), true); toast('انرفض'); vFinance(); });
  $$('[data-rc]').forEach(b => b.onclick = async () => { const note = prompt('القرار (يوصل للعميل)'); if (!note) return; const { error } = await sb.rpc('return_action', { p_id: +b.dataset.rc, p_action: 'close', p_note: note }); if (error) return toast(errMsg(error), true); toast('تم'); vFinance(); });
}

async function vTeam() { const m = await import('./dash-extra.js?v=63'); await m.staffView('platform', (t, s, a = '') => `<div class="row between wrapx" style="gap:10px;margin-bottom:14px"><div><h1 class="h2">${t}</h1><p class="small muted" style="margin:2px 0 0">${s}</p></div>${a}</div>`, 'فريق سوق المشاريع'); }
const V = { team: vTeam, finance: vFinance, home: vHome, stores: vStores, licenses: vLicenses, orders: vOrders, cases: vCases, reviews: vReviews, partners: vPartners, blog: vBlog, tickets: vTickets, reports: vReports, log: vLog, deletions: vDeletions };
boot();

const __st = document.createElement('style'); __st.textContent = '.prose{line-height:2;color:var(--ink2)}.prose h2,.prose h3{margin:14px 0 6px;color:var(--g)}.prose p{margin:0 0 10px}.prose ul{padding-inline-start:20px}'; document.head.appendChild(__st);
