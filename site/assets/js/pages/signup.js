import { sb, $, esc, ic, qs, errMsg, busy, loadCats, EMIRATES, normPhone, siteUrl, toast, brand, CONFIGURED, countAr, GOOGLE_LOGIN, GOOGLE_ICON, localPhone, IN_APP, inAppNote, openStore, langBtn, LANG } from '../core.js?v=58';
import { confirmWait, waiting, stopWaiting } from '../confirm-wait.js?v=58';

// صفحة بدون هيدر كامل: تركيز على التسجيل
document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('افتح متجرك')}<span class="grow"></span>${langBtn()}<a class="acct" href="/login?next=${encodeURIComponent('/signup' + location.search)}">${ic('user', 18)}<span>عندي حساب</span></a></div></div></header>`);
const app = $('#app');
const claim = (qs('claim') || '').trim().toUpperCase();
const PK = 'sq_pending_store';
let data = { name: qs('name') || '', category: '', emirate: '', whatsapp: '', instagram: '' };
let CI = null; // بيانات المتجر اللي نسلمه

async function start() {
  if (!CONFIGURED) { app.innerHTML = '<div class="wrap sec"><div class="note n-warn">الموقع غير مربوط بقاعدة البيانات بعد.</div></div>'; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (claim) {
    const { data: ci } = await sb.rpc('claim_info', { p_code: claim });
    CI = ci;
    // صاحب المتجر فتح نفس الرابط مرة ثانية: نوديه لوحته
    if (!CI && session) { const { data: mine } = await sb.from('stores').select('id').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle(); if (mine) { location.replace('/dashboard'); return; } }
    if (!CI) return claimFail('الرابط غير صحيح، أو المتجر انستلم من قبل. إذا هو متجرك تواصل مع إدارة سوق المشاريع.');
    if (session) return claimLoggedIn(session);
    if (waiting('signup')) return checkEmail(waiting('signup').email);
    return stepAccount();
  }
  if (session) {
    const { data: st } = await sb.from('stores').select('id').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle();
    if (st) { location.replace('/dashboard'); return; }
    // أكّد إيميله وفتح الصفحة من جديد: بيانات مشروعه محفوظة، واللوحة تكمّل فتح المتجر
    if (session.user.user_metadata?.pending_store) { stopWaiting(); location.replace('/dashboard'); return; }
    return stepStore(true, session.user.email);
  }
  const w = waiting('signup');
  if (w) { try { data = { ...data, ...JSON.parse(localStorage.getItem(PK) || '{}') }; } catch { } return checkEmail(w.email); }
  stepStore(false);
}

function shell(step, inner) {
  const steps = claim ? ['الحساب', 'استلام المتجر'] : ['مشروعك', 'الحساب'];
  app.innerHTML = `<div class="wrap" style="max-width:560px;padding-block:22px">
  <div class="row" style="gap:8px;margin-bottom:16px" aria-label="الخطوات">${steps.map((s, i) => `<div class="grow col" style="gap:6px"><div style="height:6px;border-radius:4px;background:${i <= step ? 'var(--g)' : 'var(--line2)'}"></div><span class="tiny ${i === step ? '' : 'muted'}" style="font-weight:700">${i + 1}. ${s}</span></div>`).join('')}</div>
  <div class="card pad col" style="gap:14px;padding:20px">${inner}</div>
  <p class="tiny muted" style="text-align:center;margin-top:14px">بالتسجيل توافق على <a href="/terms">الشروط</a> و<a href="/privacy">سياسة الخصوصية</a>.</p></div>`;
}

async function stepStore(loggedIn, mail = '') {
  const cats = await loadCats();
  shell(loggedIn ? 1 : 0, `<div><h1 class="h2">خبرنا عن مشروعك</h1><p class="small muted" style="margin:4px 0 0">هذا اللي يطلع للعملاء. تقدر تعدله بعدين.</p></div>
  ${loggedIn ? `<div class="note n-info small col" style="gap:6px"><span>أنت داخل بحساب <b dir="ltr">${esc(mail)}</b> وإيميله مؤكد، فالمتجر ينفتح عليه على طول بدون رسالة تأكيد.</span><button type="button" class="link small" id="lo2" style="align-self:flex-start">أبي أفتحه بإيميل ثاني</button></div>` : ''}
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="n">اسم المشروع</label><input class="input" id="n" required minlength="2" maxlength="60" value="${esc(data.name)}" placeholder="مثال: حلويات أم سالم"></div>
    <div class="field"><label class="label" for="c">التصنيف</label><select class="select" id="c" required><option value="">اختر التصنيف</option>${cats.map(c => `<option value="${c.slug}" ${data.category === c.slug ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="e">الإمارة</label><select class="select" id="e" required><option value="">اختر الإمارة</option>${EMIRATES.map(e => `<option ${data.emirate === e ? 'selected' : ''}>${e}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="ch">وين يكلمك العميل؟</label><select class="select" id="ch"><option value="w">واتساب</option><option value="i" ${data.instagram ? 'selected' : ''}>انستقرام</option></select></div>
    <div class="field" id="fI" ${data.instagram ? '' : 'hidden'}><label class="label" for="ig">حسابك في انستقرام</label><input class="input" id="ig" dir="ltr" style="text-align:right" maxlength="60" placeholder="username" value="${esc(data.instagram)}"><span class="hint">الطلبات توصلك في لوحة متجرك. فعّل التنبيهات فيها عشان ما يفوتك طلب.</span></div>
    <div class="field" id="fW" ${data.instagram ? 'hidden' : ''}><label class="label" for="w">رقم الواتساب</label><input class="input" id="w" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(localPhone(data.whatsapp))}" ><span class="hint">الطلبات توصلك في لوحة متجرك، والعميل يكلمك على هذا الرقم.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${loggedIn ? 'افتح متجري' : 'التالي ←'}</button>
  </form>`);
  $('#n').focus();
  $('#ch').onchange = e => { const i = e.target.value === 'i'; $('#fI').hidden = !i; $('#fW').hidden = i; $(i ? '#ig' : '#w').focus(); };
  if ($('#lo2')) $('#lo2').onclick = async e => { busy(e.target, true); await sb.auth.signOut(); location.reload(); };
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    data = { name: $('#n').value.trim(), category: $('#c').value, emirate: $('#e').value, ...($('#ch').value === 'i' ? { whatsapp: '', instagram: $('#ig').value.trim().replace(/^(https?:\/\/)?(www\.|m\.)?instagram\.com\//i, '').replace(/[?#\/].*$/, '').replace(/^@/, '') } : { whatsapp: normPhone($('#w').value), instagram: '' }) };
    const bad = data.name.length < 2 ? 'اكتب اسم المشروع' : !data.category ? 'اختر التصنيف' : !data.emirate ? 'اختر الإمارة' : $('#ch').value === 'i' ? /^[\w.]{1,30}$/.test(data.instagram) ? '' : 'اكتب اسم حسابك في انستقرام صح، مثل glowtan.ae' : !/^9715\d{8}$/.test(data.whatsapp) ? 'رقم الواتساب لازم يكون رقم جوال إماراتي، مثل 0501234567' : '';
    if (bad) { $('#er').textContent = bad; return; }
    if (loggedIn) return createStore(ev.submitter);
    stepAccount();
  };
}

function stepAccount() {
  if (claim) return claimForm();
  shell(claim ? 0 : 1, `<div><h1 class="h2">${claim ? 'استلم متجرك' : 'سوّ حسابك'}</h1><p class="small muted" style="margin:4px 0 0">${claim ? 'سوّ حساب بإيميلك عشان نربط متجرك فيه. إذا عندك حساب، <a href="/login?next=' + encodeURIComponent('/signup?claim=' + claim) + '">سجل دخول</a>.' : 'بهذا الإيميل وكلمة المرور تدخل لوحة متجرك.'}</p></div>
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">الإيميل</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>
    <div class="field"><label class="label" for="pw">كلمة المرور</label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-left:52px"><button type="button" class="ibtn" id="eye" aria-label="إظهار كلمة المرور" style="position:absolute;left:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div><span class="hint">8 أحرف أو أكثر. وبعدها نرسل لك رسالة تأكد منها إيميلك.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${claim ? 'سجل واستلم متجرك' : 'افتح متجري'}</button>
    ${claim ? '' : '<button type="button" class="link small" id="back" style="align-self:center">رجوع لتعديل بيانات المشروع</button>'}
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  const gg = $('#gg'); if (gg) gg.onclick = async () => { busy(gg, true); localStorage.setItem(PK, JSON.stringify({ claim })); const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: siteUrl() + 'signup?auto=1&claim=' + encodeURIComponent(claim) } }); if (error) { busy(gg, false); toast(errMsg(error), true); } };
  const bk = $('#back'); if (bk) bk.onclick = () => stepStore(false);
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = 'اكتب الإيميل صح';
    if (password.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
    const b = ev.submitter; busy(b, true, 'نسوي حسابك…'); $('#er').textContent = '';
    localStorage.setItem(PK, JSON.stringify(claim ? { claim, email } : { ...data, email }));
    const pend = claim ? { claim } : { name: data.name, category: data.category, emirate: data.emirate, whatsapp: data.whatsapp, instagram: data.instagram };
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed', data: { pending_store: pend, ...(LANG === 'ar' ? {} : { lang: LANG }) } } });
    busy(b, false);
    if (error) { $('#er').textContent = errMsg(error); return; }
    if (res.user && Array.isArray(res.user.identities) && !res.user.identities.length) { $('#er').innerHTML = `هذا الإيميل عنده حساب من قبل، فما نرسل له رسالة تأكيد. <a href="/login?next=${encodeURIComponent('/signup')}&em=${encodeURIComponent(email)}">ادخل بحسابك</a> وبعدها تفتح متجرك، أو اكتب إيميل ثاني.`; return; }
    if (!res.session) return checkEmail(email, password);
    claim ? doClaim() : createStore();
  };
}

function checkEmail(email, password = '') {
  confirmWait({ page: 'signup', view: h => shell(1, h), email, password, opens: 'متجرك', onDone: () => claim ? doClaim() : createStore(), onBack: () => stepAccount() });
}

async function createStore(btn) {
  busy(btn, true, 'نجهز متجرك…');
  const { error } = await openStore(data);
  busy(btn, false);
  // بعد التأكيد ما فيه زر في الصفحة: اللوحة تكمّل فتح المتجر من بياناته المحفوظة
  if (error) { if (!btn) return location.replace('/dashboard'); toast(errMsg(error), true); return; }
  localStorage.removeItem(PK);
  await sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {}); // خلص، ما ينفتح مرة ثانية بروحه
  location.replace('/dashboard?welcome=1');
}

const storeBox = () => `<div class="card row" style="gap:12px;padding:12px;background:var(--cream)"><span style="width:56px;height:56px;border-radius:50%;overflow:hidden;background:#fff;border:2px solid #fff;box-shadow:0 2px 8px rgba(0,0,0,.1);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:var(--g)">${CI.logo_url ? `<img src="${esc(CI.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc((CI.name || '?')[0])}</span><span class="col" style="gap:2px"><b>${esc(CI.name)}</b><span class="small muted">${esc(CI.emirate || '')}${CI.products ? ` · ${countAr(CI.products, 'منتج')} جاهز` : ''}</span></span></div>`;
function claimFail(m) {
  app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>ما قدرنا نسلمك المتجر</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="/">الرئيسية</a></div></div></div>`;
}
async function claimLoggedIn(session) {
  const { data: st } = await sb.from('stores').select('id,name').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle();
  if (!st && qs('auto')) return doClaim();
  shell(1, `<div><h1 class="h2">هذا متجرك</h1><p class="small muted" style="margin:4px 0 0">جاهز ينربط بحسابك.</p></div>${storeBox()}
  ${st ? `<div class="note n-warn small">حسابك <b dir="ltr">${esc(session.user.email)}</b> مربوط بمتجر "${esc(st.name)}". كل حساب له متجر واحد، فاطلع وسجل بإيميل ثاني.</div><button class="btn btn-l" id="lo">اطلع وسجل بإيميل ثاني</button>`
       : `<button class="btn btn-p" id="go">${ic('check', 18)} استلم المتجر على حسابي</button><span class="tiny muted" style="text-align:center">الحساب: <b dir="ltr">${esc(session.user.email)}</b> · <button class="link tiny" id="lo">مو حسابي</button></span>`}`);
  const go = $('#go'); if (go) go.onclick = () => { busy(go, true, 'نسلمك المتجر…'); doClaim(); };
  $('#lo').onclick = async () => { await sb.auth.signOut(); location.reload(); };
}
function claimForm() {
  shell(0, `<div><h1 class="h2">استلم متجرك</h1><p class="small muted" style="margin:4px 0 0;line-height:1.8">جهزنا متجرك بمنتجاته. بحساب Google تدخل على طول. وبالإيميل: تختار كلمة مرور، ونرسل لك رسالة تأكد منها إيميلك، وبعدها يفتح متجرك.</p></div>${storeBox()}
  ${GOOGLE_LOGIN && IN_APP ? inAppNote() : GOOGLE_LOGIN ? `<button class="btn btn-o" id="gg" type="button" style="border-color:var(--line2)">${GOOGLE_ICON} استلم متجرك بحساب Google</button><div class="row small muted" style="gap:10px"><span class="grow" style="height:1px;background:var(--line2)"></span>أو<span class="grow" style="height:1px;background:var(--line2)"></span></div>` : ''}
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">إيميلك</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>
    <div class="field"><label class="label" for="pw">كلمة مرور جديدة <span class="tiny muted" style="font-weight:400">(8 أحرف أو أكثر)</span></label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-left:52px"><button type="button" class="ibtn" id="eye" aria-label="إظهار كلمة المرور" style="position:absolute;left:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">استلم متجري</button>
    <span class="tiny muted" style="text-align:center">سجلت قبل بهذا الإيميل؟ <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">ادخل بحسابك</a></span>
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = 'اكتب الإيميل صح';
    if (password.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
    const b = ev.submitter; busy(b, true, 'نجهز حسابك…'); $('#er').textContent = '';
    localStorage.setItem(PK, JSON.stringify({ claim, email }));
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed', data: { pending_store: { claim }, ...(LANG === 'ar' ? {} : { lang: LANG }) } } });
    busy(b, false);
    if (error) { $('#er').innerHTML = /already|registered/i.test(error.message) ? `هذا الإيميل مسجل من قبل. <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">ادخل بحسابك</a> وبعدها تستلم المتجر.` : esc(errMsg(error)); return; }
    if (res.user && Array.isArray(res.user.identities) && !res.user.identities.length) { $('#er').innerHTML = `هذا الإيميل مسجل من قبل. <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">ادخل بحسابك</a> (وإذا نسيت كلمة المرور، من صفحة الدخول اضغط "نسيت كلمة المرور").`; return; }
    if (!res.session) return checkEmail(email, password);
    doClaim();
  };
}

async function doClaim() {
  let { data: st, error } = await sb.rpc('claim_store', { p_code: claim });
  if (!error && !st?.id) error = { message: 'bad_code' };
  if (error) {
    const m = /bad_code/.test(error.message) ? 'رابط التسليم غير صحيح أو انتهى. تواصل مع إدارة سوق المشاريع.' : /already_claimed/.test(error.message) ? 'هذا المتجر مستلم من قبل.' : /has_store/.test(error.message) ? 'حسابك مربوط بمتجر ثاني. سجل بإيميل ثاني لاستلام هذا المتجر.' : errMsg(error);
    app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>ما قدرنا نسلمك المتجر</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="/dashboard">لوحتي</a></div></div></div>`;
    localStorage.removeItem(PK); return;
  }
  localStorage.removeItem(PK);
  await sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {}); // خلص، ما ينفتح مرة ثانية بروحه
  location.replace('/dashboard?welcome=claim&n=' + encodeURIComponent(st.name));
}

start();
