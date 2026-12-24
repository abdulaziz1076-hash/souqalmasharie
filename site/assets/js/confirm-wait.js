// انتظار تأكيد الإيميل: الصفحة اللي أرسلت العميل لبريده تتحدث بروحها أول ما يأكد. مشتركة بين حساب العميل وفتح المتجر
import { sb, $, esc, ic, siteUrl, errMsg, busy, toast } from './core.js?v=41';

const K = 'sq_wait';
// لو الجوال سكّر الصفحة وهو في البريد، نرجع له نفس الشاشة (بدون كلمة المرور، ما نحفظها أبداً)
export const waiting = page => { try { const w = JSON.parse(sessionStorage.getItem(K) || 'null'); return w && w.page === page && Date.now() - w.at < 36e5 ? w : null; } catch { return null; } };
export const stopWaiting = () => { try { sessionStorage.removeItem(K); } catch { } };

// view(html) ترسم داخل بطاقة الصفحة. onDone تشتغل بعد التأكيد بنفس الإيميل بس
export function confirmWait({ page, view, email, password = '', opens = 'حسابك', next = '', extra = '', onDone, onBack }) {
  const same = s => !!s?.user?.email && s.user.email.toLowerCase() === email.toLowerCase();
  const to = siteUrl() + 'confirmed' + (next ? '?next=' + encodeURIComponent(next) : '');
  try { sessionStorage.setItem(K, JSON.stringify({ page, email, next, extra, at: Date.now() })); } catch { }
  view(`<div class="col" style="gap:12px;text-align:center;align-items:center">
  <span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span>
  <h1 class="h2">باقي خطوة: أكّد إيميلك</h1>
  <p class="lead" style="margin:0">أرسلنا رسالة إلى <b dir="ltr">${esc(email)}</b>. افتحها واضغط الزر اللي فيها، وارجع هني.</p>
  <div class="note n-info small row" style="gap:8px;align-items:center;text-align:start" id="wait"><span class="spin" aria-hidden="true"></span><span>خل هالصفحة مفتوحة: أول ما تأكد تتحدث بروحها ويفتح ${opens}. وقبل التأكيد ما تتحرك.</span></div>
  <div class="note n-gold small" style="text-align:start;line-height:1.9"><b>ما لقيت الرسالة؟</b> شوف الرسائل غير المرغوبة (Spam أو Junk). وإذا كانت هناك، انقلها للوارد أول، لأن الزر ما يشتغل وهي في السبام.</div>
  <div class="row wrapx" style="gap:8px;justify-content:center"><button class="btn btn-p" id="ck">أكدت، كمّل</button><button class="btn btn-l" id="rs">أرسل رسالة جديدة</button></div>
  <span class="tiny muted">استخدم <b>آخر</b> رسالة وصلتك بس، القديمة ما تشتغل.</span>
  ${onBack ? '<button type="button" class="link small" id="wb">كتبت الإيميل غلط؟ غيّره</button>' : ''}</div>`);
  let done = false, trying = false, tries = 0, t = 0;
  const finish = () => {
    if (done) return; stop(); stopWaiting();
    view(`<div class="col" style="gap:12px;text-align:center;align-items:center" role="status"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 34)}</span><h1 class="h2" style="margin:0">تأكد إيميلك ✓</h1><p class="lead" style="margin:0">لحظة، نفتح ${opens}…</p><span class="spin" aria-hidden="true"></span></div>`);
    setTimeout(onDone, 900);
  };
  const check = async manual => {
    if (done || trying) return; trying = true;
    try {
      // أكّد في نفس المتصفح: الجلسة موجودة. أكّد من جهاز ثاني: نجرب الدخول
      const { data: { session } } = await sb.auth.getSession();
      if (same(session)) return finish();
      if (session) { if (manual) toast('هذا المتصفح داخل بحساب ثاني. اطلع منه وجرّب', true); return; }
      if (!password) { if (manual) location.href = '/login?' + new URLSearchParams({ em: email, ...(next ? { next } : {}) }); return; }
      const { data, error } = await sb.auth.signInWithPassword({ email, password });
      if (same(data?.session)) return finish();
      if (manual) toast(error && /confirm/i.test(error.message) ? 'ما تأكد الإيميل للحين. افتح الرسالة واضغط الزر اللي فيها' : errMsg(error), true);
    } catch (e) { if (manual) toast(errMsg(e), true); } finally { trying = false; }
  };
  const seen = () => { if (!document.hidden) check(false); };
  const store = e => { if (e.key && /auth-token/.test(e.key) && e.newValue) check(false); };
  const { data: { subscription } } = sb.auth.onAuthStateChange((ev, s) => { if (ev === 'SIGNED_IN' && same(s)) setTimeout(finish, 0); });
  const stop = () => { done = true; clearInterval(t); subscription.unsubscribe(); removeEventListener('focus', seen); removeEventListener('pageshow', seen); removeEventListener('storage', store); document.removeEventListener('visibilitychange', seen); };
  t = setInterval(() => { if (++tries > 150) return clearInterval(t); seen(); }, 12000); // 12 ثانية عشان ما نعدي حد محاولات الدخول
  addEventListener('focus', seen); addEventListener('pageshow', seen); addEventListener('storage', store); document.addEventListener('visibilitychange', seen);
  $('#ck').onclick = () => check(true);
  $('#rs').onclick = async e => { busy(e.target, true); const { error } = await sb.auth.resend({ type: 'signup', email, options: { emailRedirectTo: to } }); busy(e.target, false); toast(error ? errMsg(error) : 'أرسلنا رسالة جديدة. استخدم هذي الأخيرة', !!error); };
  if ($('#wb')) $('#wb').onclick = () => { stop(); stopWaiting(); onBack(); };
  if (!password) check(false);
}
