import { savePend, readPend } from '../lang.js?v=62';
import { sb, $, esc, ic, qs, errMsg, busy, loadCats, EMIRATES, normPhone, siteUrl, toast, brand, CONFIGURED, countAr, GOOGLE_LOGIN, GOOGLE_ICON, localPhone, IN_APP, inAppNote, openStore, langBtn, LANG } from '../core.js?v=62';
import { confirmWait, waiting, stopWaiting } from '../confirm-wait.js?v=62';

document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand("Open your store")}<span class="grow"></span>${langBtn()}<a class="acct" href="/login?next=${encodeURIComponent('/signup' + location.search)}">${ic('user', 18)}<span>I have an account</span></a></div></div></header>`);
const app = $('#app');
const claim = (qs('claim') || '').trim().toUpperCase();
const PK = 'sq_pending_store';
let data = { name: qs('name') || '', category: '', emirate: '', whatsapp: '', instagram: '' };
let CI = null; // بيانات المتجر اللي نسلمه

async function start() {
  if (!CONFIGURED) { app.innerHTML = "<div class=\"wrap sec\"><div class=\"note n-warn\">The site isn’t connected to a database yet.</div></div>"; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (claim) {
    const { data: ci } = await sb.rpc('claim_info', { p_code: claim });
    CI = ci;

    if (!CI && session) { const { data: mine } = await sb.from('stores').select('id').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle(); if (mine) { location.replace('/dashboard'); return; } }
    if (!CI) return claimFail("The link isn’t valid, or the store was already taken over. If it’s your store, contact the Souq Almasharie team.");
    if (session) return claimLoggedIn(session);
    if (waiting('signup')) return checkEmail(waiting('signup').email);
    return stepAccount();
  }
  if (session) {
    const { data: st } = await sb.from('stores').select('id').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle();
    if (st) { location.replace('/dashboard'); return; }

    if (session.user.user_metadata?.pending_store) { stopWaiting(); location.replace('/dashboard'); return; }
    return stepStore(true, session.user.email);
  }
  const w = waiting('signup');
  if (w) { try { data = { ...data, ...JSON.parse(readPend(localStorage.getItem(PK) || '{}')) }; } catch { } return checkEmail(w.email); }
  stepStore(false);
}

function shell(step, inner) {
  const steps = claim ? ["Account", "Take over a store"] : ["Your business", "Account"];
  app.innerHTML = `<div class="wrap" style="max-width:560px;padding-block:22px">
  <div class="row" style="gap:8px;margin-bottom:16px" aria-label="Steps">${steps.map((s, i) => `<div class="grow col" style="gap:6px"><div style="height:6px;border-radius:4px;background:${i <= step ? 'var(--g)' : 'var(--line2)'}"></div><span class="tiny ${i === step ? '' : 'muted'}" style="font-weight:700">${i + 1}. ${s}</span></div>`).join('')}</div>
  <div class="card pad col" style="gap:14px;padding:20px">${inner}</div>
  <p class="tiny muted" style="text-align:center;margin-top:14px">By signing up you agree to the <a href="/terms">Terms</a> and <a href="/privacy">privacy policy</a>.</p></div>`;
}

async function stepStore(loggedIn, mail = '') {
  const cats = await loadCats();
  shell(loggedIn ? 1 : 0, `<div><h1 class="h2">Tell us about your business</h1><p class="small muted" style="margin:4px 0 0">This is what customers see. You can change it later.</p></div>
  ${loggedIn ? `<div class="note n-info small col" style="gap:6px"><span>You’re logged in as <b dir="ltr">${esc(mail)}</b> and the email is confirmed, so the store opens on this account right away with no confirmation message.</span><button type="button" class="link small" id="lo2" style="align-self:flex-start">I want to open it with another email</button></div>` : ''}
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="n">Business name</label><input class="input" id="n" required minlength="2" maxlength="60" value="${esc(data.name)}" placeholder="E.g. Um Salem Sweets"></div>
    <div class="field"><label class="label" for="c">Category</label><select class="select" id="c" required><option value="">Choose a category</option>${cats.map(c => `<option value="${c.slug}" ${data.category === c.slug ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="e">Emirate</label><select class="select" id="e" required><option value="">Choose an emirate</option>${EMIRATES.map(e => `<option ${data.emirate === e ? 'selected' : ''}>${e}</option>`).join('')}</select></div>
    <div class="field"><label class="label" for="ch">Where can customers contact you?</label><select class="select" id="ch"><option value="w">WhatsApp</option><option value="i" ${data.instagram ? 'selected' : ''}>Instagram</option></select></div>
    <div class="field" id="fI" ${data.instagram ? '' : 'hidden'}><label class="label" for="ig">Your Instagram account</label><input class="input" id="ig" dir="ltr" style="text-align:left" maxlength="60" placeholder="username" value="${esc(data.instagram)}"><span class="hint">Orders reach you in your store dashboard. Turn on notifications there so you don’t miss an order.</span></div>
    <div class="field" id="fW" ${data.instagram ? 'hidden' : ''}><label class="label" for="w">WhatsApp number</label><input class="input" id="w" inputmode="tel" dir="ltr" style="text-align:left" placeholder="05xxxxxxxx" value="${esc(localPhone(data.whatsapp))}" ><span class="hint">Orders reach you in your store dashboard, and customers contact you on this number.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${loggedIn ? "Open my store" : "Next →"}</button>
  </form>`);
  $('#n').focus();
  $('#ch').onchange = e => { const i = e.target.value === 'i'; $('#fI').hidden = !i; $('#fW').hidden = i; $(i ? '#ig' : '#w').focus(); };
  if ($('#lo2')) $('#lo2').onclick = async e => { busy(e.target, true); await sb.auth.signOut(); location.reload(); };
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    data = { name: $('#n').value.trim(), category: $('#c').value, emirate: $('#e').value, ...($('#ch').value === 'i' ? { whatsapp: '', instagram: $('#ig').value.trim().replace(/^(https?:\/\/)?(www\.|m\.)?instagram\.com\//i, '').replace(/[?#\/].*$/, '').replace(/^@/, '') } : { whatsapp: normPhone($('#w').value), instagram: '' }) };
    const bad = data.name.length < 2 ? "Enter the business name" : !data.category ? "Choose a category" : !data.emirate ? "Choose an emirate" : $('#ch').value === 'i' ? /^[\w.]{1,30}$/.test(data.instagram) ? '' : "Enter a valid Instagram username, such as glowtan.ae" : !/^9715\d{8}$/.test(data.whatsapp) ? "The WhatsApp number must be a UAE mobile number, such as 0501234567" : '';
    if (bad) { $('#er').textContent = bad; return; }
    if (loggedIn) return createStore(ev.submitter);
    stepAccount();
  };
}

function stepAccount() {
  if (claim) return claimForm();
  shell(claim ? 0 : 1, `<div><h1 class="h2">${claim ? "Take over your store" : "Create your account"}</h1><p class="small muted" style="margin:4px 0 0">${claim ? "Create an account with your email so we can link your store to it. If you already have an account, <a href=\"/login?next=" + encodeURIComponent('/signup?claim=' + claim) + "\">log in</a>." : "You log in to your store dashboard with this email and password."}</p></div>
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">Email</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:left" required></div>
    <div class="field"><label class="label" for="pw">Password</label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-right:52px"><button type="button" class="ibtn" id="eye" aria-label="Show password" style="position:absolute;right:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div><span class="hint">8 characters or more. Then we send you a message to confirm your email.</span></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">${claim ? "Sign up and take over your store" : "Open my store"}</button>
    ${claim ? '' : "<button type=\"button\" class=\"link small\" id=\"back\" style=\"align-self:center\">Back to edit business details</button>"}
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  const gg = $('#gg'); if (gg) gg.onclick = async () => { busy(gg, true); localStorage.setItem(PK, savePend(JSON.stringify({ claim }))); const { error } = await sb.auth.signInWithOAuth({ provider: 'google', options: { redirectTo: siteUrl() + 'signup?auto=1&claim=' + encodeURIComponent(claim) } }); if (error) { busy(gg, false); toast(errMsg(error), true); } };
  const bk = $('#back'); if (bk) bk.onclick = () => stepStore(false);
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = "Enter a valid email";
    if (password.length < 8) return $('#er').textContent = "The password must be 8 characters or more";
    const b = ev.submitter; busy(b, true, "Creating your account…"); $('#er').textContent = '';
    localStorage.setItem(PK, savePend(JSON.stringify(claim ? { claim, email } : { ...data, email })));
    const pend = claim ? { claim } : { name: data.name, category: data.category, emirate: data.emirate, whatsapp: data.whatsapp, instagram: data.instagram };
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed', data: { pending_store: pend, ...(LANG === 'ar' ? {} : { lang: LANG }) } } });
    busy(b, false);
    if (error) { $('#er').textContent = errMsg(error); return; }
    if (res.user && Array.isArray(res.user.identities) && !res.user.identities.length) { $('#er').innerHTML = `This email already has an account, so we won’t send a confirmation message. <a href="/login?next=${encodeURIComponent('/signup')}&em=${encodeURIComponent(email)}">Log in to your account</a> and then open your store, or enter another email.`; return; }
    if (!res.session) return checkEmail(email, password);
    claim ? doClaim() : createStore();
  };
}

function checkEmail(email, password = '') {
  confirmWait({ page: 'signup', view: h => shell(1, h), email, password, opens: "your store", onDone: () => claim ? doClaim() : createStore(), onBack: () => stepAccount() });
}

async function createStore(btn) {
  busy(btn, true, "Setting up your store…");
  const { error } = await openStore(data);
  busy(btn, false);

  if (error) { if (!btn) return location.replace('/dashboard'); toast(errMsg(error), true); return; }
  localStorage.removeItem(PK);
  await sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {}); // خلص، ما ينفتح مرة ثانية بروحه
  location.replace('/dashboard?welcome=1');
}

const storeBox = () => `<div class="card row" style="gap:12px;padding:12px;background:var(--cream)"><span style="width:56px;height:56px;border-radius:50%;overflow:hidden;background:#fff;border:2px solid #fff;box-shadow:0 2px 8px rgba(0,0,0,.1);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:var(--g)">${CI.logo_url ? `<img src="${esc(CI.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc((CI.name || '?')[0])}</span><span class="col" style="gap:2px"><b>${esc(CI.name)}</b><span class="small muted">${esc(CI.emirate || '')}${CI.products ? ` · ${countAr(CI.products, 'منتج')} ready` : ''}</span></span></div>`;
function claimFail(m) {
  app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>We couldn’t hand over the store</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="/">Home</a></div></div></div>`;
}
async function claimLoggedIn(session) {
  const { data: st } = await sb.from('stores').select('id,name').eq('owner_id', session.user.id).neq('status', 'deleted').maybeSingle();
  if (!st && qs('auto')) return doClaim();
  shell(1, `<div><h1 class="h2">This is your store</h1><p class="small muted" style="margin:4px 0 0">Ready to be linked to your account.</p></div>${storeBox()}
  ${st ? `<div class="note n-warn small">your account <b dir="ltr">${esc(session.user.email)}</b> is linked to the store “${esc(st.name)}”. Each account has one store, so log out and sign up with another email.</div><button class="btn btn-l" id="lo">Log out and sign up with another email</button>`
       : `<button class="btn btn-p" id="go">${ic('check', 18)} Take over the store with my account</button><span class="tiny muted" style="text-align:center">Account: <b dir="ltr">${esc(session.user.email)}</b> · <button class="link tiny" id="lo">Not my account</button></span>`}`);
  const go = $('#go'); if (go) go.onclick = () => { busy(go, true, "Handing over the store…"); doClaim(); };
  $('#lo').onclick = async () => { await sb.auth.signOut(); location.reload(); };
}
function claimForm() {
  shell(0, `<div><h1 class="h2">Take over your store</h1><p class="small muted" style="margin:4px 0 0;line-height:1.8">We’ve set up your store with its products. With Google you’re in right away. With email: you choose a password, we send you a message to confirm your email, and then your store opens.</p></div>${storeBox()}
  ${GOOGLE_LOGIN && IN_APP ? inAppNote() : GOOGLE_LOGIN ? `<button class="btn btn-o" id="gg" type="button" style="border-color:var(--line2)">${GOOGLE_ICON} Take over your store with Google</button><div class="row small muted" style="gap:10px"><span class="grow" style="height:1px;background:var(--line2)"></span> or <span class="grow" style="height:1px;background:var(--line2)"></span></div>` : ''}
  <form id="f" class="col" novalidate>
    <div class="field"><label class="label" for="em">Your email</label><input class="input" id="em" type="email" autocomplete="email" dir="ltr" style="text-align:left" required></div>
    <div class="field"><label class="label" for="pw">New password <span class="tiny muted" style="font-weight:400">(8 characters or more)</span></label><div style="position:relative"><input class="input" id="pw" type="password" autocomplete="new-password" minlength="8" required style="padding-right:52px"><button type="button" class="ibtn" id="eye" aria-label="Show password" style="position:absolute;right:2px;top:2px;border:0;background:transparent">${ic('eye', 18)}</button></div></div>
    <div class="err" id="er" role="alert"></div>
    <button class="btn btn-p">Take over my store</button>
    <span class="tiny muted" style="text-align:center">Already signed up with this email? <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">Log in to your account</a></span>
  </form>`);
  $('#em').focus();
  $('#eye').onclick = () => { const p = $('#pw'); p.type = p.type === 'password' ? 'text' : 'password'; };
  $('#f').onsubmit = async ev => {
    ev.preventDefault();
    const email = $('#em').value.trim(), password = $('#pw').value;
    if (!/^\S+@\S+\.\S+$/.test(email)) return $('#er').textContent = "Enter a valid email";
    if (password.length < 8) return $('#er').textContent = "The password must be 8 characters or more";
    const b = ev.submitter; busy(b, true, "Setting up your account…"); $('#er').textContent = '';
    localStorage.setItem(PK, savePend(JSON.stringify({ claim, email })));
    const { data: res, error } = await sb.auth.signUp({ email, password, options: { emailRedirectTo: siteUrl() + 'confirmed', data: { pending_store: { claim }, ...(LANG === 'ar' ? {} : { lang: LANG }) } } });
    busy(b, false);
    if (error) { $('#er').innerHTML = /already|registered/i.test(error.message) ? `This email is already registered. <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">Log in to your account</a> and then take over the store.` : esc(errMsg(error)); return; }
    if (res.user && Array.isArray(res.user.identities) && !res.user.identities.length) { $('#er').innerHTML = `This email is already registered. <a href="/login?next=${encodeURIComponent('/signup?claim=' + claim)}">Log in to your account</a> (If you forgot your password, press “Forgot your password?” on the login page).`; return; }
    if (!res.session) return checkEmail(email, password);
    doClaim();
  };
}

async function doClaim() {
  let { data: st, error } = await sb.rpc('claim_store', { p_code: claim });
  if (!error && !st?.id) error = { message: 'bad_code' };
  if (error) {
    const m = /bad_code/.test(error.message) ? "The handover link isn’t valid or has expired. Contact the Souq Almasharie team." : /already_claimed/.test(error.message) ? "This store was already taken over." : /has_store/.test(error.message) ? "Your account is linked to another store. Sign up with another email to take over this one." : errMsg(error);
    app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>We couldn’t hand over the store</b>${esc(m)}<div style="margin-top:14px"><a class="btn btn-p" href="/dashboard">My dashboard</a></div></div></div>`;
    localStorage.removeItem(PK); return;
  }
  localStorage.removeItem(PK);
  await sb.auth.updateUser({ data: { pending_store: null } }).catch(() => {}); // خلص، ما ينفتح مرة ثانية بروحه
  location.replace('/dashboard?welcome=claim&n=' + encodeURIComponent(st.name));
}

start();
