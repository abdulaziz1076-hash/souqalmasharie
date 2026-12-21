import { sb, $, esc, ic, qs, errMsg, busy, loadCats, EMIRATES, normPhone, siteUrl, toast, brand, CONFIGURED, countAr, GOOGLE_LOGIN, GOOGLE_ICON } from '../core.js?v=24';

// صفحة بدون هيدر كامل: تركيز على التسجيل
document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('افتح متجرك')}<span class="grow"></span><a class="acct" href="login.html?next=${encodeURIComponent('signup.html' + location.search)}">${ic('user', 18)}<span>عندي حساب</span></a></div></div></header>`);
const app = $('#app');
const claim = (qs('claim') || '').trim().toUpperCase();
const PK = 'sq_pending_store';
let data = { name: qs('name') || '', category: '', emirate: '', whatsapp: '' };
let CI = null; // بيانات المتجر اللي نسلمه

async function start() {
  if (!CONFIGURED) { app.innerHTML = '<div class="wrap sec"><div class="note n-warn">الموقع غير مربوط بقاعدة البيانات بعد.</div></div>'; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (claim) {
    const { data: ci } = await sb.rpc('claim_info', { p_code: claim });
    CI = ci;
    if (!CI) return claimFail('الرابط غير صحيح، أو المتجر انستلم من قبل. إذا هو متجرك تواصل مع إدارة سوق المشاريع.');
    if (session) return claimLoggedIn(session);
    return stepAccount();
  }
  if (session) {
    const { data: st } = await sb.from('stores').select('id').eq('owner_id', session.user.id).maybeSingle();
    if (st) { location.replace('dashboard.html'); return; }
    if (claim) return doClaim();
    return stepStore(true);
  }
  claim ? stepAccount() : stepStore(false);
}

function shell(step, inner) {
  const steps = claim ? ['الحساب', 'استلام المتجر'] : ['مشروعك', 'الحساب'];
  app.innerHTML = `<div class="wrap" style="max-width:560px;padding-block:22px">
  <div class="row" style="gap:8px;margin-bottom:16px" aria-label="الخطوات">${steps.map((s, i) => `<div class="grow col" style="gap:6px"><div style="height:6px;border-radius:4px;background:${i <= step ? 'var(--g)' : 'var(--line2)'}"></div><span class="tiny ${i === step ? '' : 'muted'}" style="font-weight:700">${i + 1}. ${s}</span></div>`).join('')}</div>
  <div class="card pad col" style="gap:14px;padding:20px">${inner}</div>
  <p class="tiny muted" style="text-align:center;margin-top:14px">بالتسجيل توافق على <a href="terms.html">الشروط</a> و<a href="privacy.html">سياسة الخصوصية</a>.</p></div>`;
}

async function stepStore(loggedIn) {
  const cats = await loadCats();
  shell(loggedIn ? 1 : 0, `<div><h1 class="h2">خبرنا عن مشروعك</h1><p class="small muted" style="margin:4px 0 0">هذا اللي يطلع للعملاء. تقدر تعدله بعدين.</p></div>
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="n">اسم المشروع</label><input class="input" id="n" required minlength="2" maxlength="60" value="${esc(data.name)}" placeholder="مثال: حلويات أم سالم"></div>
    <div class="field"><label class="label" for="c">التصنيف</label><select class="select" id="c" required><option value="">اختر التصنيف</option>${cats.map(c => `<option value="${c.slug}" ${data.category === c.slug ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="e">الإمارة</label><select class="select" id="e" required><option value="">اختر الإمارة</option>${EMIRATES.map(e => `<option ${data.emirate === e ? 'selected' : ''}>${e}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="w">رقم واتساب الطلبات</label><input class="input" id="w" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(data.whatsapp)}" required><span class="hint">الطلبات توصلك على هذا الرقم.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${loggedIn ? 'افتح متجري' : 'التالي ←'}</button>
  </form>`);
  $('#n').focus();
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    data = { name: $('#n').value.trim(), category: $('#c').value, emirate: $('#e').value, whatsapp: normPhone($('#w').value) };
    const bad = data.name.length < 2 ? 'اكتب اسم المشروع' : !data.category ? 'اختر التصنيف' : !data.emirate ? 'اختر الإمارة' : !/^9715\d{8}$/.test(data.whatsapp) ? 'رقم الواتساب لازم يكون رقم جوال إماراتي، مثل 0501234567' : '';
    if (bad) { $('#er').textContent = bad; return; }
    if (loggedIn) return createStore(ev.submitter);
    stepAccount();
  };
}

function stepAccount() {
  if (claim) return claimForm();
  shell(claim ? 0 : 1, `<div><h1 class="h2">${claim ? 'استلم متجرك' : 'سوّ حسابك'}</h1><p class="small muted" style="margin:4px 0 0">${claim ? 'سوّ حساب بإيميلك عشان نربط متجرك فيه. إذا عندك حساب، <a href="login.html?next=' + encodeURIComponent('signup.html?claim=' + claim) + '">سجل دخول</a>.' : 'بهذا الإيميل وكلمة المرور تدخل لوحة متجرك.'}</p></div>
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">الإيميل</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>
    <div class="field"><label class="label" for="pw">كلمة المرور</label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-left:52px"><button type="button" class="ibtn" id="eye" aria-label="إظهار كلمة المرور" style="position:absolute;left:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div><span class="hint">8 أحرف أو أكثر.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${claim ? 'سجل واستلم متجرك' : 'افتح متجري'}</button>
    ${claim ? '' : '<button type="button" class="link small" id="back" style="align-self:center">رجوع لتعديل بيانات المشروع</button>'}
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  const gg = $('#gg'); if (gg) gg.onclick = async () => { busy(gg, true); localStorage.setItem(PK, JSON.stringify({ claim })); const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: siteUrl() + 'signup.html?auto=1&claim=' + encodeURIComponent(claim) } }); if (error) { busy(gg, false); toast(errMsg(error), true); } };
  const bk = $('#back'); if (bk) bk.onclick = () => stepStore(false);
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = 'اكتب الإيميل صح';
    if (password.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
    const b = ev.submitter; busy(b, true, 'نسوي حسابك…'); $('#er').textContent = '';
    localStorage.setItem(PK, JSON.stringify(claim ? { claim } : data));
    const pend = claim ? { claim } : { name: data.name, category: data.category, emirate: data.emirate, whatsapp: data.whatsapp };
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed.html', data: { pending_store: pend } } });
    busy(b, false);
    if (error) { $('#er').textContent = errMsg(error); return; }
    if (!res.session) return checkEmail(email, password);
    claim ? doClaim() : createStore();
  };
}

function checkEmail(email, password) {
  shell(1, `<div class="col" style="gap:12px;text-align:center;align-items:center">
  <span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span>
  <h1 class="h2">باقي خطوة وحدة</h1>
  <p class="lead" style="margin:0">أرسلنا رابط تأكيد إلى <b dir="ltr">${esc(email)}</b>. افتح الإيميل واضغط الزر اللي فيه.</p>
  <div class="note n-info small row" style="gap:8px;align-items:center" id="wait"><span class="spin" aria-hidden="true"></span><span>خل هالصفحة مفتوحة: أول ما تأكد، تتحدث بروحها و${claim ? 'تفتح لك متجرك' : 'ينفتح متجرك'}، حتى لو أكدت من جوالك.</span></div>
  <span class="small muted">ما وصلك؟ شوف مجلد الرسائل غير المرغوبة (Spam).</span>
  <div class="row wrapx" style="gap:8px;justify-content:center"><button class="btn btn-p" id="ck">أكدت، كمّل</button><button class="btn btn-l" id="rs">أرسل إيميل جديد</button></div>
  <span class="tiny muted">إذا أرسلت أكثر من إيميل، استخدم <b>آخر</b> واحد بس. الإيميلات القديمة ما تشتغل.</span></div>`);
  let done = false, busyTry = false, tries = 0;
  const finish = () => {
    if (done) return; done = true; clearInterval(t);
    shell(1, `<div class="col" style="gap:14px;text-align:center;align-items:center">
  <span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 34)}</span>
  <h1 class="h2" style="margin:0">تم تأكيد بريدك الإلكتروني</h1>
  <p class="lead" style="margin:0">انتظر شوي، نجهز ${claim ? 'متجرك ونربطه بحسابك' : 'متجرك'}…</p>
  <div class="col" style="gap:8px;width:100%;max-width:300px;text-align:right">
    <div class="row small" style="gap:8px">${ic('check', 16)} <span>تأكيد الإيميل</span></div>
    <div class="row small" style="gap:8px"><span class="spin" aria-hidden="true"></span> <span>${claim ? 'ربط المتجر بحسابك' : 'إنشاء المتجر'}</span></div>
    <div class="row small muted" style="gap:8px">${ic('store', 16)} <span>فتح لوحة المتجر</span></div></div>
  <div style="width:100%;max-width:300px;height:6px;border-radius:4px;background:var(--line2);overflow:hidden"><i style="display:block;height:100%;width:8%;background:var(--g);transition:width 2.5s ease" id="pbar"></i></div></div>`);
    requestAnimationFrame(() => requestAnimationFrame(() => { const b = $('#pbar'); if (b) b.style.width = '92%'; }));
    setTimeout(() => claim ? doClaim() : createStore(), 1200);
  };
  const tryIn = async manual => {
    if (done || busyTry || !password) return; busyTry = true;
    const { data: r, error } = await sb.auth.signInWithPassword({ email, password }); busyTry = false;
    if (r?.session) return finish();
    if (manual) toast(error && /confirm/i.test(error.message) ? 'ما تأكد الإيميل للحين. افتح الرسالة واضغط الزر' : errMsg(error), true);
  };
  sb.auth.onAuthStateChange((ev, ses) => { if (ses && (ev === 'SIGNED_IN' || ev === 'INITIAL_SESSION')) finish(); });
  const t = setInterval(() => { if (++tries > 120) return clearInterval(t); if (!document.hidden) tryIn(false); }, 15000);
  addEventListener('focus', () => tryIn(false));
  addEventListener('storage', e => { if (e.key && /auth-token/.test(e.key) && e.newValue) tryIn(false); });
  document.addEventListener('visibilitychange', () => { if (!document.hidden) tryIn(false); });
  $('#ck').onclick = () => tryIn(true);
  $('#rs').onclick = async e => { busy(e.target, true); const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: siteUrl() + 'confirmed.html' } }); busy(e.target, false); toast(error ? errMsg(error) : 'أرسلنا إيميل جديد. استخدم هذا الأخير', !!error); };
}

async function createStore(btn) {
  busy(btn, true, 'نجهز متجرك…');
  const { error } = await sb.rpc('create_my_store', { p_name: data.name, p_category: data.category, p_emirate: data.emirate, p_whatsapp: data.whatsapp });
  busy(btn, false);
  if (error) { toast(errMsg(error), true); return; }
  localStorage.removeItem(PK);
  location.replace('dashboard.html?welcome=1');
}

const storeBox = () => `<div class="card row" style="gap:12px;padding:12px;background:var(--cream)"><span style="width:56px;height:56px;border-radius:50%;overflow:hidden;background:#fff;border:2px solid #fff;box-shadow:0 2px 8px rgba(0,0,0,.1);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:var(--g)">${CI.logo_url ? `<img src="${esc(CI.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc((CI.name || '?')[0])}</span><span class="col" style="gap:2px"><b>${esc(CI.name)}</b><span class="small muted">${esc(CI.emirate || '')}${CI.products ? ` · ${countAr(CI.products, 'منتج')} جاهز` : ''}</span></span></div>`;
function claimFail(m) {
  app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>ما قدرنا نسلمك المتجر</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="index.html">الرئيسية</a></div></div></div>`;
}
async function claimLoggedIn(session) {
  const { data: st } = await sb.from('stores').select('id,name').eq('owner_id', session.user.id).maybeSingle();
  if (!st && qs('auto')) return doClaim();
  shell(1, `<div><h1 class="h2">هذا متجرك</h1><p class="small muted" style="margin:4px 0 0">جاهز ينربط بحسابك.</p></div>${storeBox()}
  ${st ? `<div class="note n-warn small">حسابك <b dir="ltr">${esc(session.user.email)}</b> مربوط بمتجر "${esc(st.name)}". كل حساب له متجر واحد، فاطلع وسجل بإيميل ثاني.</div><button class="btn btn-l" id="lo">اطلع وسجل بإيميل ثاني</button>`
       : `<button class="btn btn-p" id="go">${ic('check', 18)} استلم المتجر على حسابي</button><span class="tiny muted" style="text-align:center">الحساب: <b dir="ltr">${esc(session.user.email)}</b> · <button class="link tiny" id="lo">مو حسابي</button></span>`}`);
  const go = $('#go'); if (go) go.onclick = () => { busy(go, true, 'نسلمك المتجر…'); doClaim(); };
  $('#lo').onclick = async () => { await sb.auth.signOut(); location.reload(); };
}
function claimForm() {
  shell(0, `<div><h1 class="h2">استلم متجرك</h1><p class="small muted" style="margin:4px 0 0;line-height:1.8">جهزنا متجرك بمنتجاته. اكتب إيميلك واختر كلمة مرور، وتدخل لوحة متجرك على طول.</p></div>${storeBox()}
  ${GOOGLE_LOGIN ? `<button class="btn btn-o" id="gg" type="button" style="border-color:var(--line2)">${GOOGLE_ICON} استلم متجرك بحساب Google</button><div class="row small muted" style="gap:10px"><span class="grow" style="height:1px;background:var(--line2)"></span>أو<span class="grow" style="height:1px;background:var(--line2)"></span></div>` : ''}
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">إيميلك</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>
    <div class="field"><label class="label" for="pw">كلمة مرور جديدة <span class="tiny muted" style="font-weight:400">(8 أحرف أو أكثر)</span></label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-left:52px"><button type="button" class="ibtn" id="eye" aria-label="إظهار كلمة المرور" style="position:absolute;left:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">استلم متجري</button>
    <span class="tiny muted" style="text-align:center">سجلت قبل بهذا الإيميل؟ <a href="login.html?next=${encodeURIComponent('signup.html?claim=' + claim)}">ادخل بحسابك</a></span>
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = 'اكتب الإيميل صح';
    if (password.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
    const b = ev.submitter; busy(b, true, 'نجهز حسابك…'); $('#er').textContent = '';
    localStorage.setItem(PK, JSON.stringify({ claim }));
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed.html', data: { pending_store: { claim } } } });
    busy(b, false);
    if (error) { $('#er').innerHTML = /already|registered/i.test(error.message) ? `هذا الإيميل مسجل من قبل. <a href="login.html?next=${encodeURIComponent('signup.html?claim=' + claim)}">ادخل بحسابك</a> وبعدها تستلم المتجر.` : esc(errMsg(error)); return; }
    if (res.user && Array.isArray(res.user.identities) && !res.user.identities.length) { $('#er').innerHTML = `هذا الإيميل مسجل من قبل. <a href="login.html?next=${encodeURIComponent('signup.html?claim=' + claim)}">ادخل بحسابك</a> (وإذا نسيت كلمة المرور، من صفحة الدخول اضغط "نسيت كلمة المرور").`; return; }
    if (!res.session) return checkEmail(email, password);
    doClaim();
  };
}

async function doClaim() {
  const { data: st, error } = await sb.rpc('claim_store', { p_code: claim });
  if (error) {
    const m = /bad_code/.test(error.message) ? 'رابط التسليم غير صحيح أو انتهى. تواصل مع إدارة سوق المشاريع.' : /already_claimed/.test(error.message) ? 'هذا المتجر مستلم من قبل.' : /has_store/.test(error.message) ? 'حسابك مربوط بمتجر ثاني. سجل بإيميل ثاني لاستلام هذا المتجر.' : errMsg(error);
    app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>ما قدرنا نسلمك المتجر</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="dashboard.html">لوحتي</a></div></div></div>`;
    localStorage.removeItem(PK); return;
  }
  localStorage.removeItem(PK);
  location.replace('dashboard.html?welcome=claim&n=' + encodeURIComponent(st.name));
}

start();
