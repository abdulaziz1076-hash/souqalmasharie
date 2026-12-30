
import { sb, $, esc, ic, siteUrl, errMsg, busy, toast } from './core.js?v=60';

const K = 'sq_wait';

export const waiting = page => { try { const w = JSON.parse(sessionStorage.getItem(K) || 'null'); return w && w.page === page && Date.now() - w.at < 36e5 ? w : null; } catch { return null; } };
export const stopWaiting = () => { try { sessionStorage.removeItem(K); } catch { } };

export function confirmWait({ page, view, email, password = '', opens = "your account", next = '', extra = '', onDone, onBack }) {
  const same = s => !!s?.user?.email && s.user.email.toLowerCase() === email.toLowerCase();
  const to = siteUrl() + 'confirmed' + (next ? '?next=' + encodeURIComponent(next) : '');
  try { sessionStorage.setItem(K, JSON.stringify({ page, email, next, extra, at: Date.now() })); } catch { }
  view(`<div class="col" style="gap:12px;text-align:center;align-items:center">
  <span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span>
  <h1 class="h2">One step left: confirm your email</h1>
  <p class="lead" style="margin:0">We sent a message to <b dir="ltr">${esc(email)}</b>. Open it, press the button inside, then come back here.</p>
  <div class="note n-info small row" style="gap:8px;align-items:center;text-align:start" id="wait"><span class="spin" aria-hidden="true"></span><span>Keep this page open: as soon as you confirm, it updates by itself and opens ${opens}. Until then it stays as it is.</span></div>
  <div class="note n-gold small" style="text-align:start;line-height:1.9"><b>Can’t find the message?</b> Check your Spam or Junk folder. If it’s there, move it to your inbox first, because the button doesn’t work from the spam folder.</div>
  <div class="row wrapx" style="gap:8px;justify-content:center"><button class="btn btn-p" id="ck">I confirmed, continue</button><button class="btn btn-l" id="rs">Send a new message</button></div>
  <span class="tiny muted">Use only the <b>latest</b> message you received. Older ones don’t work.</span>
  ${onBack ? "<button type=\"button\" class=\"link small\" id=\"wb\">Wrong email? Change it</button>" : ''}</div>`);
  let done = false, trying = false, tries = 0, t = 0;
  const finish = () => {
    if (done) return; stop(); stopWaiting();
    view(`<div class="col" style="gap:12px;text-align:center;align-items:center" role="status"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 34)}</span><h1 class="h2" style="margin:0">Email confirmed ✓</h1><p class="lead" style="margin:0">One moment, opening ${opens}…</p><span class="spin" aria-hidden="true"></span></div>`);
    setTimeout(onDone, 900);
  };
  const check = async manual => {
    if (done || trying) return; trying = true;
    try {

      const { data: { session } } = await sb.auth.getSession();
      if (same(session)) return finish();
      if (session) { if (manual) toast("This browser is logged in with another account. Log out and try again", true); return; }
      if (!password) { if (manual) location.href = '/login?' + new URLSearchParams({ em: email, ...(next ? { next } : {}) }); return; }
      const { data, error } = await sb.auth.signInWithPassword({ email, password });
      if (same(data?.session)) return finish();
      if (manual) toast(error && /confirm/i.test(error.message) ? "Your email isn’t confirmed yet. Open the message and press the button inside" : errMsg(error), true);
    } catch (e) { if (manual) toast(errMsg(e), true); } finally { trying = false; }
  };
  const seen = () => { if (!document.hidden) check(false); };
  const store = e => { if (e.key && /auth-token/.test(e.key) && e.newValue) check(false); };
  const { data: { subscription } } = sb.auth.onAuthStateChange((ev, s) => { if (ev === 'SIGNED_IN' && same(s)) setTimeout(finish, 0); });
  const stop = () => { done = true; clearInterval(t); subscription.unsubscribe(); removeEventListener('focus', seen); removeEventListener('pageshow', seen); removeEventListener('storage', store); document.removeEventListener('visibilitychange', seen); };
  t = setInterval(() => { if (++tries > 150) return clearInterval(t); seen(); }, 12000); // 12 ثانية عشان ما نعدي حد محاولات الدخول
  addEventListener('focus', seen); addEventListener('pageshow', seen); addEventListener('storage', store); document.addEventListener('visibilitychange', seen);
  $('#ck').onclick = () => check(true);
  $('#rs').onclick = async e => { busy(e.target, true); const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: to } }); busy(e.target, false); toast(error ? errMsg(error) : "We sent a new message. Use this latest one", !!error); };
  if ($('#wb')) $('#wb').onclick = () => { stop(); stopWaiting(); onBack(); };
  if (!password) check(false);
}
