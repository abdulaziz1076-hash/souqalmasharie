import { sb, $, ic, brand, CONFIGURED, langBtn } from '../core.js?v=54';

// الصفحة اللي يفتحها رابط تأكيد الإيميل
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
    // الرابط الجديد: نأكد هني بالجافاسكربت، فبرامج فحص الإيميل ما تحرق الرابط
    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:60px;text-align:center"><span class="spin" style="display:inline-block;width:28px;height:28px"></span><p class="lead">نأكد بريدك…</p></div>`;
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
  // تغيير الإيميل: Supabase يرسل رسالة للقديم ورسالة للجديد، ولازم الثنتين
  if (chg && (ok || /other email/i.test(h.get('message') || ''))) {
    const half = /other email/i.test(h.get('message') || ''); history.replaceState(null, '', location.pathname);
    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic(half ? 'mail' : 'check', 36)}</span>
<h1 class="h2" style="margin:0">${half ? 'باقي رسالة وحدة' : 'استلمنا تأكيدك'}</h1><p class="lead" style="margin:0;line-height:1.9">${half ? 'أكدت من إيميل، وباقي تفتح الرسالة اللي وصلت للإيميل الثاني وتأكد منها.' : 'إذا وصلتك رسالة على الإيميل الثاني بعد، أكد منها هي الثانية. وبعدها ادخل بإيميلك الجديد.'}</p><a class="btn btn-p" href="/account">حسابي</a></div></div>`;
    return;
  }
  if (!ok) {
    app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px">
<span class="ring" style="background:var(--licb)">${ic('alert', 34)}</span>
<h1 class="h2" style="margin:0">الرابط قديم أو انستخدم قبل</h1>
<p class="lead" style="margin:0;line-height:1.9">إذا أكدت إيميلك قبل، ارجع للصفحة الأولى اللي سجلت منها وبتلقاها فتحت.<br>وإذا لا، ادخل بإيميلك وكلمة المرور ونرسل لك إيميل تأكيد جديد.</p>
<a class="btn btn-p" href="/login">ادخل بحسابي</a>${why ? `<span class="tiny muted" dir="ltr">${why.replace(/[<>&]/g, '')}</span>` : ''}</div></div>`;
    return;
  }
  { const { data: { session } } = await sb.auth.getSession(); store = !!session?.user?.user_metadata?.pending_store; }
  history.replaceState(null, '', location.pathname);
  app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:40px"><div class="card pad col" style="gap:14px;text-align:center;align-items:center;padding:28px 20px">
<span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 36)}</span>
<h1 class="h2" style="margin:0">تم تأكيد بريدك الإلكتروني بنجاح</h1>
<p class="lead" style="margin:0;line-height:1.9"><b>ارجع للصفحة الأولى اللي سجلت منها</b>: بتلقاها تحدثت بروحها وفتحت ${store ? 'متجرك' : 'حسابك'}، وتقدر تسكّر هذي الصفحة.</p>
<span class="small muted">سكّرت الصفحة الأولى؟ كمّل من هنا:</span>
<a class="btn btn-p" href="${cont}">${store ? 'افتح متجري' : 'افتح حسابي'} ${ic('fwd', 16)}</a></div></div>`;
}
start();
