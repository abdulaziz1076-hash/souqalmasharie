import { sb, $, ic, brand, CONFIGURED, langBtn } from '../core.js?v=54';

document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('')}<span class="grow"></span>${langBtn()}</div></div></header>`);
const app = $('#app');
const h = new URLSearchParams(location.hash.slice(1)), q = new URLSearchParams(location.search);
const next = q.get('next'), cont = '/login' + (next ? '?next=' + encodeURIComponent(next) : '');
const chg = q.get('type') === 'email_change' || h.get('type') === 'email_change' || q.get('chg');
const bad = h.get('error') || h.get('error_code') || q.get('error');

async function start() {
  let ok = false, store = false, why = h.get('error_description') || q.get('error_description') || '';
  const th = q.get('token_hash');
  if (CONFIGURED && th) {

    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:60px;text-align:center"><span class="spin" style="display:inline-block;width:28px;height:28px"></span><p class="lead">Confirming your email…</p></div>`;
    const { data, error } = await sb.auth.verifyOtp({ token_hash: th, type: q.get('type') || 'email' });
    ok = !!data?.session;
    if (!ok) { const { data: { session } } = await sb.auth.getSession(); ok = !!session && !error; }
    if (error) why = error.message;
  } else if (CONFIGURED && !bad) {
    for (let i = 0; i < 6 && !ok; i++) {
      const { data: { session } } = await sb.auth.getSession();
      ok = !!session; if (!ok) await new Promise(r => setTimeout(r, 500));
    }
  }

  if (chg && (ok || /other email/i.test(h.get('message') || ''))) {
    const half = /other email/i.test(h.get('message') || ''); history.replaceState(null, '', location.pathname);
    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic(half ? 'mail' : 'check', 36)}</span>
<h1 class="h2" style="margin:0">${half ? "One message left" : "We got your confirmation"}</h1><p class="lead" style="margin:0;line-height:1.9">${half ? "You confirmed from one email. Now open the message we sent to the other email and confirm from there too." : "If you also received a message on the other email, confirm from that one too. Then log in with your new email."}</p><a class="btn btn-p" href="/account">My account</a></div></div>`;
    return;
  }
  if (!ok) {
    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px">
<span class="ring" style="background:var(--licb)">${ic('alert', 34)}</span>
<h1 class="h2" style="margin:0">This link is old or was already used</h1>
<p class="lead" style="margin:0;line-height:1.9">If you already confirmed your email, go back to the first page you signed up from. You’ll find it open.<br>If not, log in with your email and password and we’ll send you a new confirmation email.</p>
<a class="btn btn-p" href="/login">Log in to my account</a>${why ? `<span class="tiny muted" dir="ltr">${why.replace(/[<>&]/g, '')}</span>` : ''}</div></div>`;
    return;
  }
  { const { data: { session } } = await sb.auth.getSession(); store = !!session?.user?.user_metadata?.pending_store; }
  history.replaceState(null, '', location.pathname);
  app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px">
<span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 36)}</span>
<h1 class="h2" style="margin:0">Your email is confirmed</h1>
<p class="lead" style="margin:0;line-height:1.9"><b>Go back to the first page you signed up from</b>: it has updated by itself and opened ${store ? "your store" : "your account"}. You can close this page.</p>
<span class="small muted">Closed the first page? Continue from here:</span>
<a class="btn btn-p" href="${cont}">${store ? "Open my store" : "Open my account"} ${ic('fwd', 16)}</a></div></div>`;
}
start();
