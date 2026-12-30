import { sb, $, $$, esc, ic, qs, errMsg, busy, siteUrl, toast, brand, myRole, homeFor, me, normPhone, GOOGLE_LOGIN, GOOGLE_ICON, CONFIGURED, RECOVERY, SUPPORT_WHATSAPP, IN_APP, inAppNote, langBtn, LANG } from '../core.js?v=58';
import { confirmWait, waiting, stopWaiting } from '../confirm-wait.js?v=58';

document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand("Log in")}<span class="grow"></span>${langBtn()}<a class="acct" href="/">${ic('home', 18)}<span>Home</span></a></div></div></header>`);
const app = $('#app');
const rawNext = qs('next') || '';
const next = rawNext && (/^\/(?!\/)[a-z0-9_\-\/]*([?#][^\s]*)?$/i.test(rawNext) || /^[a-z0-9_-]+\.html([?#][^\s]*)?$/i.test(rawNext)) ? rawNext : '';
let mode = qs('mode') === 'signup' ? 'signup' : 'login';

const shell = inner => app.innerHTML = `<div class="wrap" style="max-width:480px;padding-block:24px"><div class="card col" style="gap:16px;padding:22px">${inner}</div>
<div class="card pad row" style="margin-top:14px;gap:12px;background:#FBF4DC;border-color:#EEDB9C">${ic('store', 22, 'style="color:#8A6510;flex:none"')}<span class="grow small">Do you have a home business?</span><a class="btn btn-g btn-sm" href="/signup">Open your store</a></div></div>`;

async function go() {
  sessionStorage.removeItem('sq_role');
  const r = await myRole(true).catch(() => null);
  const { data: { session } } = await sb.auth.getSession();
  if (r && !r.store && !r.admin && session?.user?.user_metadata?.pending_store) return location.replace('/dashboard');
  if (r && !r.store && !r.admin && !r.profile) {
    const m = me.get();
    await sb.rpc('ensure_profile', { p_name: m.name || session?.user?.user_metadata?.name || null, p_phone: m.phone ? normPhone(m.phone) : null }).then(() => {}, () => {});
  }
  location.replace(next && !(next === '/account' && (r?.store || r?.admin)) ? next : homeFor(r));
}

function form() {
  const su = mode === 'signup';
  shell(`<div class="tabs" role="tablist"><button role="tab" data-m="login" aria-selected="${!su}">Log in</button><button role="tab" data-m="signup" aria-selected="${su}">New account</button></div>
  <div><h1 class="h2">${su ? "Create your account" : "Welcome"}</h1><p class="small muted" style="margin:4px 0 0">${su ? "So your orders and favourites are with you on any device." : "One login for customers, store owners and admins. We take you to the right place."}</p></div>
  ${GOOGLE_LOGIN && IN_APP ? inAppNote() : GOOGLE_LOGIN ? `<button class="btn btn-o" id="gg" type="button" style="border-color:var(--line2)">${GOOGLE_ICON} ${su ? "Sign up" : "Log in"} with Google</button>${su ? "<span class=\"tiny muted\" style=\"text-align:center;margin-top:-8px\">Faster: no password and no confirmation message.</span>" : ''}<div class="row small muted" style="gap:10px"><span class="grow hr"></span> or with email <span class="grow hr"></span></div>` : ''}
  <form id="f" class="col" novalidate>
    ${su ? `<div class="field"><label class="label" for="nm">Your name</label><input class="input" id="nm" autocomplete="name" maxlength="60" value="${esc(me.get().name)}" required></div>` : ''}
    <div class="field"><label class="label" for="em">Email</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:left" required></div>
    <div class="field"><label class="label" for="pw">Password</label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="${su ? 'new-password' : 'current-password'}" ${su ? 'minlength="8"' : ''} required style="padding-right:52px"><button type="button" class="ibtn" id="eye" aria-label="Show password" style="position:absolute;right:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div>${su ? "<span class=\"hint\">8 characters or more. Then we send you a message to confirm your email.</span>" : ''}</div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${su ? "Create account" : "Log in"}</button>
    ${su ? '' : "<button type=\"button\" class=\"link small\" id=\"fg\" style=\"align-self:center\">Forgot your password?</button>"}
    <span class="tiny muted" style="text-align:center">By signing up, with Google or email, you agree to the <a href="/terms">Terms</a> and <a href="/privacy">privacy policy</a>.</span>
  </form>`);
  $$('[data-m]').forEach(b => b.onclick = () => { mode = b.dataset.m; form(); });
  ($('#nm') || $('#em')).focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  const fg = $('#fg'); if (fg) fg.onclick = () => forgot('', $('#em').value.trim());
  const gg = $('#gg'); if (gg) gg.onclick = async () => {
    const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: siteUrl() + 'login' + (next ? '?next=' + encodeURIComponent(next) : '') } });
    if (error) toast(errMsg(error), true);
  };
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const b = ev.submitter; $('#er').textContent = '';
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = "Enter a valid email";
    if (su) {
      const name = $('#nm').value.trim();
      if (name.length < 2) return $('#er').textContent = "Enter your name";
      if (password.length < 8) return $('#er').textContent = "The password must be 8 characters or more";
      busy(b, true, "Creating your account…"); me.set('name', name);
      const { data, error } = await sb.auth.signUp({ email, password, options: { data: { name, ...(LANG === 'ar' ? {} : { lang: LANG }) }, emailRedirectTo: siteUrl() + 'confirmed' + (next ? '?next=' + encodeURIComponent(next) : '') } });
      busy(b, false);
      if (error) return $('#er').textContent = errMsg(error);
      if (data.user && Array.isArray(data.user.identities) && !data.user.identities.length) { mode = 'login'; form(); $('#em').value = email; $('#pw').focus(); return $('#er').textContent = "This email already has an account, so we won’t send a confirmation message. If you signed up with Google, press “Log in with Google”. If not, enter your password or press “Forgot your password?”"; }
      if (!data.session) return checkEmail(email, password);
      return go();
    }
    busy(b, true, "Logging you in…");
    const { error } = await sb.auth.signInWithPassword({ email, password });
    busy(b, false);
    if (error && /not confirmed/i.test(error.message)) return confirmCode(email, password);
    if (error) {
      $('#er').innerHTML = esc(errMsg(error)) + (/invalid/i.test(error.message) ? `${GOOGLE_LOGIN ? "<span class=\"tiny\" style=\"display:block;margin-top:6px;color:var(--ink2)\">Did you first sign up with Google? Press “Log in with Google” above, you don’t need a password.</span>" : ''}<span class="tiny" style="display:block;margin-top:6px;color:var(--ink2)">Do you have a store from the old version of the site? Old accounts weren’t moved. <a href="https://wa.me/${SUPPORT_WHATSAPP}?text=${encodeURIComponent("Hello, I have a store on the old version and I’d like to take it over")}" target="_blank" rel="noopener">Message us on WhatsApp</a> and we’ll send you a link to take over your store.</span>` : '');
      return;
    }
    busy(b, true, "Logging you in…");
    go();
  };
}
function checkEmail(email, password = '') {
  confirmWait({ page: 'login', view: shell, email, password, next, onDone: go, onBack: form });
}
function forgot(msg = '', email = '') {
  shell(`<div><h1 class="h2">Reset password</h1><p class="small muted" style="margin:4px 0 0">We’ll email you a link to change your password.</p></div>${msg ? `<div class="note n-warn small" role="alert">${esc(msg)}</div>` : ''}
  <form id="f" class="col" novalidate><div class="field"><label class="label" for="em">Email</label><input class="input" id="em" type="email" dir="ltr" style="text-align:left" required></div>
  <div class="err" id="er" role="alert"></div><button class="btn btn-p">Send link</button><button type="button" class="link small" id="bk" style="align-self:center">Back to login</button></form>`);
  $('#em').value = email; $('#em').focus(); $('#bk').onclick = () => { mode = 'login'; form(); };
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const b = ev.submitter; busy(b, true);
    const { error } = await sb.auth.resetPasswordForEmail($('#em').value.trim(), { redirectTo: siteUrl() + 'login?reset=1' });
    busy(b, false);
    if (error) return $('#er').textContent = errMsg(error);
    shell(`<div class="col" style="gap:10px;text-align:center;align-items:center"><span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span><h1 class="h2">Check your email</h1><p class="lead" style="margin:0">If the email is registered with us, you’ll get a link to change your password within minutes.</p><a class="btn btn-l" href="/login">Back to login</a></div>`);
  };
}
function newPassword() {
  shell(`<div><h1 class="h2">New password</h1></div>
  <form id="f" class="col" novalidate><div class="field"><label class="label" for="pw">New password</label><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required><span class="hint">8 characters or more.</span></div>
  <div class="err" id="er" role="alert"></div><button class="btn btn-p">Save</button></form>`);
  $('#pw').focus();
  $('#f').onsubmit = async ev => {
    ev.preventDefault(); const pw = $('#pw').value; if (pw.length < 8) return $('#er').textContent = "The password must be 8 characters or more";
    const b = ev.submitter; busy(b, true);
    const { error } = await sb.auth.updateUser({ password: pw }); busy(b, false);
    if (error) return $('#er').textContent = errMsg(error);
    toast("Password changed"); setTimeout(go, 700);
  };
}

if (!CONFIGURED) shell("<div class=\"note n-warn\">The site isn’t connected to a database yet.</div>");
else {
  let recovering = !!qs('reset') || RECOVERY;
  sb.auth.onAuthStateChange(ev => { if (ev === 'PASSWORD_RECOVERY') { recovering = true; newPassword(); } });
  const { data: { session } } = await sb.auth.getSession();
  if (recovering && session) newPassword();
  else if (session && !recovering) { stopWaiting(); go(); }
  else if (recovering) { history.replaceState(null, '', '/login'); forgot("The password link has expired or was already used. Enter your email and we’ll send you a new link. Use the latest message you receive."); }
  else if (waiting('login') && !qs('em') && !location.hash) checkEmail(waiting('login').email);
  else {
    form(); if (qs('em')) { $('#em').value = qs('em'); $('#pw').focus(); }
    const h = new URLSearchParams(location.hash.slice(1));
    if (h.get('error_code') || h.get('error')) {
      const er = $('#er'); if (er) er.textContent = /expired|invalid/.test(h.get('error_code') + h.get('error_description')) ? "The email link is old or was already used. Log in with your email and password below: if your email isn’t confirmed yet, we’ll send you a new confirmation email. If you forgot your password, press “Forgot your password?”." : "We couldn’t continue from the email link. Try again.";
      history.replaceState(null, '', location.pathname + location.search);
    }
  }
}

async function confirmCode(email, password) {
  const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: siteUrl() + 'confirmed' + (next ? '?next=' + encodeURIComponent(next) : '') } });
  checkEmail(email, password);
  toast(error ? errMsg(error) : "Your email isn’t confirmed yet. We sent you a new message", !!error);
}
