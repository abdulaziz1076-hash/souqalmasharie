import { sb, $, $$, esc, ic, qs, errMsg, busy, siteUrl, toast, sheet, brand, myRole, homeFor, me, normPhone, GOOGLE_LOGIN, GOOGLE_ICON, CONFIGURED, RECOVERY, SUPPORT_WHATSAPP } from '../core.js?v=24';

document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('الدخول')}<span class="grow"></span><a class="acct" href="index.html">${ic('home', 18)}<span>الرئيسية</span></a></div></div></header>`);
const app = $('#app');
const rawNext = qs('next') || '';
const next = rawNext && /^[a-z0-9_-]+\.html([?#][^\s]*)?$/i.test(rawNext) ? rawNext : '';
let mode = qs('mode') === 'signup' ? 'signup' : 'login';

const shell = inner => app.innerHTML = `<div class="wrap" style="max-width:480px;padding-block:24px"><div class="card col" style="gap:16px;padding:22px">${inner}</div>
<div class="card pad row" style="margin-top:14px;gap:12px;background:#FBF4DC;border-color:#EEDB9C">${ic('store', 22, 'style="color:#8A6510;flex:none"')}<span class="grow small">عندك مشروع من البيت؟</span><a class="btn btn-g btn-sm" href="signup.html">افتح متجرك</a></div></div>`;

async function go() {
  sessionStorage.removeItem('sq_role');
  const r = await myRole(true).catch(() => null);
  const { data: { session } } = await sb.auth.getSession();
  if (r && !r.store && !r.admin && session?.user?.user_metadata?.pending_store) return location.replace('dashboard.html');
  if (r && !r.store && !r.admin && !r.profile) {
    const m = me.get();
    await sb.rpc('ensure_profile', { p_name: m.name || session?.user?.user_metadata?.name || null, p_phone: m.phone ? normPhone(m.phone) : null }).then(() => {}, () => {});
  }
  location.replace(next && !(next === 'account.html' && (r?.store || r?.admin)) ? next : homeFor(r));
}

function form() {
  const su = mode === 'signup';
  shell(`<div class="tabs" role="tablist"><button role="tab" data-m="login" aria-selected="${!su}">دخول</button><button role="tab" data-m="signup" aria-selected="${su}">حساب جديد</button></div>
  <div><h1 class="h2">${su ? 'سوّ حسابك' : 'أهلاً فيك'}</h1><p class="small muted" style="margin:4px 0 0">${su ? 'عشان طلباتك ومفضلتك تكون معك في أي جهاز.' : 'دخول واحد للعملاء والتجار والإدارة، ونوديك لمكانك.'}</p></div>
  ${GOOGLE_LOGIN ? `<button class="btn btn-o" id="gg" type="button" style="border-color:var(--line2)">${GOOGLE_ICON} ${su ? 'سجّل' : 'ادخل'} بحساب Google</button><div class="row small muted" style="gap:10px"><span class="grow hr"></span>أو بالإيميل<span class="grow hr"></span></div>` : ''}
  <form id="f" class="col" novalidate>
    ${su ? `<div class="field"><label class="label" for="nm">اسمك</label><input class="input" id="nm" autocomplete="name" maxlength="60" value="${esc(me.get().name)}" required></div>` : ''}
    <div class="field"><label class="label" for="em">الإيميل</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>
    <div class="field"><label class="label" for="pw">كلمة المرور</label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="${su ? 'new-password' : 'current-password'}" ${su ? 'minlength="8"' : ''} required style="padding-left:52px"><button type="button" class="ibtn" id="eye" aria-label="إظهار كلمة المرور" style="position:absolute;left:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div>${su ? '<span class="hint">8 أحرف أو أكثر.</span>' : ''}</div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${su ? 'سوّ الحساب' : 'دخول'}</button>
    ${su ? '<span class="tiny muted" style="text-align:center">بالتسجيل توافق على <a href="terms.html">الشروط</a> و<a href="privacy.html">سياسة الخصوصية</a>.</span>' : '<button type="button" class="link small" id="fg" style="align-self:center">نسيت كلمة المرور؟</button>'}
  </form>`);
  $$('[data-m]').forEach(b => b.onclick = () => { mode = b.dataset.m; form(); });
  ($('#nm') || $('#em')).focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  const fg = $('#fg'); if (fg) fg.onclick = forgot;
  const gg = $('#gg'); if (gg) gg.onclick = async () => {
    const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: siteUrl() + 'login.html' + (next ? '?next=' + encodeURIComponent(next) : '') } });
    if (error) toast(errMsg(error), true);
  };
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const b = ev.submitter; $('#er').textContent = '';
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = 'اكتب الإيميل صح';
    if (su) {
      const name = $('#nm').value.trim();
      if (name.length < 2) return $('#er').textContent = 'اكتب اسمك';
      if (password.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
      busy(b, true, 'نسوي حسابك…'); me.set('name', name);
      const { data, error } = await sb.auth.signUp({ email, password, options: { data: { name }, emailRedirectTo: siteUrl() + 'confirmed.html' + (next ? '?next=' + encodeURIComponent(next) : '') } });
      busy(b, false);
      if (error) return $('#er').textContent = errMsg(error);
      if (!data.session) return checkEmail(email);
      return go();
    }
    busy(b, true, 'ندخلك…');
    const { error } = await sb.auth.signInWithPassword({ email, password });
    busy(b, false);
    if (error && /not confirmed/i.test(error.message)) return confirmCode(email, password);
    if (error) {
      $('#er').innerHTML = esc(errMsg(error)) + (/invalid/i.test(error.message) ? `<span class="tiny" style="display:block;margin-top:6px;color:var(--ink2)">عندك متجر من النسخة القديمة للموقع؟ الحسابات القديمة ما انتقلت. <a href="https://wa.me/${SUPPORT_WHATSAPP}?text=${encodeURIComponent('السلام عليكم، عندي متجر في النسخة القديمة وأبي أستلمه')}" target="_blank" rel="noopener">كلمنا واتساب</a> ونرسل لك رابط تستلم فيه متجرك.</span>` : '');
      return;
    }
    busy(b, true, 'ندخلك…');
    go();
  };
}
function checkEmail(email) {
  shell(`<div class="col" style="gap:12px;text-align:center;align-items:center"><span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span><h1 class="h2">فعّل حسابك</h1><p class="lead" style="margin:0">أرسلنا رابط تفعيل إلى <b dir="ltr">${esc(email)}</b>. افتحه وتدخل تلقائياً.</p><span class="small muted">ما وصلك؟ شوف مجلد الرسائل غير المرغوبة (Spam).</span><button class="btn btn-l" id="rs">أرسل الرابط مرة ثانية</button></div>`);
  $('#rs').onclick = async e => { busy(e.target, true); const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: siteUrl() + 'confirmed.html' } }); busy(e.target, false); toast(error ? errMsg(error) : 'أرسلناه مرة ثانية', !!error); };
}
function forgot() {
  shell(`<div><h1 class="h2">استرجاع كلمة المرور</h1><p class="small muted" style="margin:4px 0 0">نرسل لك رابط على إيميلك تغير فيه كلمة المرور.</p></div>
  <form id="f" class="col" novalidate><div class="field"><label class="label" for="em">الإيميل</label><input class="input" id="em" type="email" dir="ltr" style="text-align:right" required></div>
  <div class="err" id="er" role="alert"></div><button class="btn btn-p">أرسل الرابط</button><button type="button" class="link small" id="bk" style="align-self:center">رجوع للدخول</button></form>`);
  $('#em').focus(); $('#bk').onclick = () => { mode = 'login'; form(); };
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const b = ev.submitter; busy(b, true);
    const { error } = await sb.auth.resetPasswordForEmail($('#em').value.trim(), { redirectTo: siteUrl() + 'login.html?reset=1' });
    busy(b, false);
    if (error) return $('#er').textContent = errMsg(error);
    shell(`<div class="col" style="gap:10px;text-align:center;align-items:center"><span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span><h1 class="h2">شيك على إيميلك</h1><p class="lead" style="margin:0">إذا الإيميل مسجل عندنا، بيوصلك رابط تغيير كلمة المرور خلال دقائق.</p><a class="btn btn-l" href="login.html">رجوع للدخول</a></div>`);
  };
}
function newPassword() {
  shell(`<div><h1 class="h2">كلمة مرور جديدة</h1></div>
  <form id="f" class="col" novalidate><div class="field"><label class="label" for="pw">كلمة المرور الجديدة</label><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required><span class="hint">8 أحرف أو أكثر.</span></div>
  <div class="err" id="er" role="alert"></div><button class="btn btn-p">احفظ</button></form>`);
  $('#pw').focus();
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const pw = $('#pw').value; if (pw.length < 8) return $('#er').textContent = 'كلمة المرور لازم 8 أحرف أو أكثر';
    const b = ev.submitter; busy(b, true);
    const { error } = await sb.auth.updateUser({ password: pw }); busy(b, false);
    if (error) return $('#er').textContent = errMsg(error);
    toast('تغيرت كلمة المرور'); setTimeout(go, 700);
  };
}

if (!CONFIGURED) shell('<div class="note n-warn">الموقع غير مربوط بقاعدة البيانات بعد.</div>');
else {
  let recovering = !!qs('reset') || RECOVERY;
  sb.auth.onAuthStateChange(ev => { if (ev === 'PASSWORD_RECOVERY') { recovering = true; newPassword(); } });
  const { data: { session } } = await sb.auth.getSession();
  if (recovering && session) newPassword();
  else if (session && !recovering) go();
  else {
    form();
    const h = new URLSearchParams(location.hash.slice(1));
    if (h.get('error_code') || h.get('error')) {
      const er = $('#er'); if (er) er.textContent = /expired|invalid/.test(h.get('error_code') + h.get('error_description')) ? 'رابط الإيميل قديم أو انستخدم قبل. ادخل بإيميلك وكلمة المرور تحت: إذا إيميلك ما تأكد، نرسل لك رمز جديد تكتبه هني. وإذا نسيت كلمة المرور اضغط "نسيت كلمة المرور؟".' : 'ما قدرنا نكمل من رابط الإيميل. جرب مرة ثانية.';
      history.replaceState(null, '', location.pathname + location.search);
    }
  }
}

// الإيميل ما تأكد: نرسل رمز جديد ويكتبه هني بدل الرابط
async function confirmCode(email, password) {
  await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: siteUrl() + 'confirmed.html' } });
  const s = sheet('أكّد إيميلك', `<form class="col" id="cf" novalidate style="gap:10px"><p class="small" style="margin:0;line-height:1.8">إيميلك <b dir="ltr">${esc(email)}</b> ما تأكد للحين. أرسلنا لك إيميل جديد: اكتب الرمز اللي فيه، أو اضغط الزر اللي فيه.</p>
<input class="input" id="cc" inputmode="numeric" autocomplete="one-time-code" maxlength="10" dir="ltr" style="text-align:center;font-size:22px;letter-spacing:6px" placeholder="••••••" aria-label="الرمز">
<div class="err" id="ce" role="alert"></div><button class="btn btn-p">تأكيد وادخل</button><span class="tiny muted">استخدم آخر إيميل وصلك بس.</span></form>`);
  $('#cf', s.body).onsubmit = async e => {
    e.preventDefault(); const token = $('#cc', s.body).value.replace(/\D/g, '');
    if (token.length < 6) return $('#ce', s.body).textContent = 'اكتب الرمز كامل';
    const b = e.submitter; busy(b, true);
    const { data: r, error } = await sb.auth.verifyOtp({ email, token, type: 'signup' });
    if (!r?.session && password) await sb.auth.signInWithPassword({ email, password });
    busy(b, false);
    const { data: { session } } = await sb.auth.getSession();
    if (session) { s.close(); return go(); }
    $('#ce', s.body).textContent = error && /expired|invalid/i.test(error.message) ? 'الرمز غلط أو انتهى. تأكد إنه من آخر إيميل.' : errMsg(error);
  };
}
