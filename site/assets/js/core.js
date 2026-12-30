// سوق المشاريع — الأساسيات المشتركة لكل الصفحات (النسخة 2.1)
import { createClient } from '../vendor/supabase.js?v=59';
import * as CFG from './config.js?v=59';
const { SUPABASE_URL, SUPABASE_ANON_KEY, SUPPORT_WHATSAPP, SUPPORT_EMAIL, SITE_URL, ADSENSE_CLIENT, GOOGLE_LOGIN } = CFG;
// أي شي ثانوي (إحصائيات، إعلانات، تخزين) ينتظر لين تخلص الصفحة، عشان ما يبطّئ أول فتحة
export const later = (fn, ms = 1500) => { const go = () => setTimeout(() => (window.requestIdleCallback || setTimeout)(fn), ms); document.readyState === 'complete' ? go() : addEventListener('load', go, { once: true }); };
// Google Analytics
if (CFG.GA_ID && !/^(localhost|127\.)/.test(location.hostname)) {
  later(() => { const g = document.createElement('script'); g.async = true; g.src = 'https://www.googletagmanager.com/gtag/js?id=' + CFG.GA_ID; document.head.appendChild(g); }, 2500);
  window.dataLayer = window.dataLayer || []; window.gtag = function () { dataLayer.push(arguments); }; gtag('js', new Date()); gtag('config', CFG.GA_ID, { anonymize_ip: true });
}

export { SUPPORT_WHATSAPP, SUPPORT_EMAIL, GOOGLE_LOGIN };
// رابط استرجاع كلمة المرور: لو وصل لأي صفحة غير الدخول (مثلاً لما Supabase يرجع لرابط الموقع الأساسي)، نحوله لصفحة الدخول
export const RECOVERY = /(^|[#&?])type=recovery(&|$)/.test(location.hash + '&' + location.search);
if (RECOVERY && !/\/login(\.html)?$/.test(location.pathname)) {
  location.replace('/login?reset=1' + location.hash);
  await new Promise(() => {});
}
export const sb = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
});
export const CONFIGURED = !SUPABASE_URL.includes('YOUR-PROJECT');

// ---------- شبكة أمان: ما نخلي أي صفحة معلقة ----------
const MISSING = /PGRST20[25]|42883|42P01|schema cache|does not exist/;
export const isMissing = e => MISSING.test(`${e?.code || ''} ${e?.message || ''} ${e?.details || ''}`);
function failCard(updating, err) {
  // لوحة التاجر أو الإدارة مفتوحة: ما نشيل الصفحة كلها عشان جزء ما تحمل، نقول السبب مكانه
  const view = document.getElementById('view');
  if (view && !updating) {
    const sk = view.querySelector('.sk'); if (!sk) return;
    const box = document.createElement('div'); box.className = 'card empty'; box.setAttribute('role', 'alert');
    box.innerHTML = `<b>هذا الجزء ما تحمل</b><span></span><div style="margin-top:12px"><button class="btn btn-l btn-sm" onclick="location.reload()">جرّب مرة ثانية</button></div>`;
    box.querySelector('span').textContent = err ? errMsg(err) : 'جرّب مرة ثانية، وإذا تكرر كلمنا.';
    sk.replaceWith(box); return;
  }
  const app = document.getElementById('app'); if (!app || document.getElementById('failcard')) return;
  const loading = !app.textContent.trim() || app.querySelector('.sk');
  if (!loading && !updating) return;
  const card = document.createElement('main'); card.id = 'failcard';
  card.innerHTML = `<div class="wrap" style="max-width:560px;padding-block:40px"><div class="card pad col" style="gap:12px;text-align:center;align-items:center">
<b style="font-size:18px;color:var(--g)">${updating ? 'الموقع يتحدث الحين' : 'صار خطأ بسيط'}</b>
<p class="small muted" style="margin:0;line-height:1.9">${updating ? 'نضيف تحديثات جديدة، وبيرجع كل شي يشتغل خلال دقائق. جرب بعد شوي.' : 'ما قدرنا نحمل الصفحة. جرب مرة ثانية، وإذا تكرر كلمنا.'}</p>
<div class="row wrapx" style="gap:8px;justify-content:center"><button class="btn btn-p" onclick="sessionStorage.clear();location.reload()">جرب مرة ثانية</button><a class="btn btn-l" href="/">الرئيسية</a><a class="btn btn-l" href="https://wa.me/${SUPPORT_WHATSAPP}" target="_blank" rel="noopener">واتساب الدعم</a></div></div></div>`;
  app.style.display = 'none'; app.removeAttribute('id'); app.insertAdjacentElement('afterend', card);
}
let UPDATING = false;
window.addEventListener('unhandledrejection', e => { console.error(e.reason); failCard(UPDATING || isMissing(e.reason), e.reason); });
window.addEventListener('error', e => { if (e.error) failCard(UPDATING, e.error); });
// فحص خفيف إن قاعدة البيانات محدثة (مرة كل 10 دقائق لكل زائر)
later(async () => {
  if (!CONFIGURED) return true;
  try { const c = JSON.parse(sessionStorage.getItem('sq_schema') || 'null'); if (c && Date.now() - c < 10 * 60e3) return true; } catch { }
  const { error } = await sb.from('posts').select('id').limit(1);
  if (error && isMissing(error)) { UPDATING = true; failCard(true); return false; }
  try { sessionStorage.setItem('sq_schema', Date.now()); } catch { }
  return true;
}, 2500);
// ملفات الموقع تنحفظ في الجهاز بعد أول زيارة، فتفتح الصفحات بعدها فوراً (sw.js)
if ('serviceWorker' in navigator && location.protocol === 'https:') later(() => navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch(() => { }), 3000);
// بيانات الصفحة: رأس الصفحة (HTML) يطلبها قبل ما ينزل ملف البرمجة، فنستلمها جاهزة. وإذا ما فيه، نطلبها هني
const early = (fn, args) => {
  const k = fn + '?' + new URLSearchParams(Object.entries(args).filter(([, v]) => v != null)), P = window.__pre, p = P && P[k];
  if (p) delete P[k];
  return p || null;
};
export async function pageData(fn, args = {}) {
  const got = await early(fn, args); if (got) return got;
  const { data, error } = await sb.rpc(fn, args);
  if (error) throw error;
  return data;
}
// ---------- اللغة ----------
// النسخة الإنجليزية تتولد من هالملفات (tools/en) في assets/en. رأس الصفحة يختار الملفات حسب لغة الزائر
export const LANG = 'ar', DL = LANG === 'ar' ? 'ar-AE' : 'en-AE';
const OTHER = LANG === 'ar' ? ['en', 'English'] : ['ar', 'العربية'];
export const langBtn = (cls = 'acct') => `<button type="button" class="${cls}" data-lang lang="${OTHER[0]}">${cls === 'acct' ? '' : ic('globe')}<span${cls === 'acct' ? '' : ' class="grow"'}>${OTHER[1]}</span></button>`;
document.addEventListener('click', e => {
  if (!e.target.closest?.('[data-lang]')) return;
  const u = new URL(location.href); u.searchParams.delete('lang');
  try { localStorage.setItem('sq_lang', OTHER[0]); } catch { u.searchParams.set('lang', OTHER[0]); }
  u.href === location.href ? location.reload() : location.replace(u.href);
});
// التنبيهات والإيميلات تطلع بنفس لغة الموقع عنده
async function langSync() {
  let was = 'ar'; try { was = localStorage.getItem('sq_lang_s') || 'ar'; } catch { return; }
  if (was === LANG) return;
  const s = PUSH.can() ? await PUSH.sub().catch(() => null) : null, { data: { session } } = await sb.auth.getSession();
  if (s) { const { error } = await sb.rpc('push_lang', { p_endpoint: s.endpoint, p_lang: LANG }); if (error) return; }
  if (session && (session.user.user_metadata?.lang || 'ar') !== LANG) { const { error } = await sb.auth.updateUser({ data: { lang: LANG === 'ar' ? null : LANG } }); if (error) return; }
  localStorage.setItem('sq_lang_s', LANG);
}
later(() => langSync().catch(() => { }), 4000);
export const VERSION_NOTE = 'نسخة تجريبية للتطوير';

// ---------- أدوات صغيرة ----------
export const $ = (s, r = document) => r.querySelector(s);
export const $$ = (s, r = document) => [...r.querySelectorAll(s)];
export const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const pathParam = base => { const m = location.pathname.match(new RegExp('^/' + base + '/([^/?#]+)')); return m ? decodeURIComponent(m[1]) : ''; };
export const qs = k => new URLSearchParams(location.search).get(k);
export const siteUrl = () => (SITE_URL || location.origin).replace(/\/?$/, '/');
export const storeUrl = slug => siteUrl() + 'store/' + encodeURIComponent(slug);
export const productUrl = id => '/product/' + encodeURIComponent(id);
export const trackUrl = token => siteUrl() + 'track?t=' + encodeURIComponent(token);
const nf = new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 });
// رمز الدرهم الرسمي (U+20C3) يسار الرقم دايماً حسب دليل المصرف المركزي. الخط الصغير اللي يرسمه في app.css
export const DH = '\u20C3';
export const money = v => v == null || v === '' ? '' : `\u2066${Number(v) < 0 ? '−' : ''}${DH}\u00A0${nf.format(Math.abs(Number(v)))}\u2069`;
// للرسايل اللي تطلع برا الموقع (واتساب): أجهزة كثيرة ما تعرف الرمز للحين، فنكتبها كلمة
export const moneyT = v => v == null || v === '' ? '' : nf.format(Number(v)) + ' درهم';
export const n = v => nf.format(Number(v || 0));
export const debounce = (fn, ms = 300) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };
export const ago = d => {
  const s = (Date.now() - new Date(d)) / 1000;
  if (s < 60) return 'الحين';
  if (s < 3600) return `قبل ${Math.floor(s / 60)} د`;
  if (s < 86400) return s < 7200 ? 'قبل ساعة' : `قبل ${countAr(Math.floor(s / 3600), 'ساعة')}`;
  if (s < 86400 * 7) return s < 172800 ? 'أمس' : `قبل ${countAr(Math.floor(s / 86400), 'يوم')}`;
  return new Date(d).toLocaleDateString(DL, { day: 'numeric', month: 'short' });
};
export const dateAr = d => d ? new Date(d).toLocaleDateString(DL, { day: 'numeric', month: 'long', year: 'numeric' }) : '';
export const whenAr = d => d ? new Date(d).toLocaleString(DL, { weekday: 'long', day: 'numeric', month: 'long', hour: 'numeric', minute: '2-digit' }) : '';
export const dayAr = d => d ? new Date(d).toLocaleDateString(DL, { weekday: 'long', day: 'numeric', month: 'long' }) : '';

export const EMIRATES = ['أبوظبي', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة'];
export const MODES = { open: ['يستقبل طلبات', 'b-ok'], busy: ['مشغول (الطلبات تتأخر)', 'b-warn'], closed: ['مغلق مؤقتاً', 'b-bad'] };
export const ORDER_STATUS = {
  new: ['طلب جديد', 'b-gold'], confirmed: ['مؤكد', 'b-new'], preparing: ['قيد التحضير', 'b-new'], ready: ['جاهز', 'b-ok'],
  out: ['في الطريق', 'b-ok'], delivered: ['تم التسليم', 'b-ok'], cancelled: ['ملغي', 'b-bad'], declined: ['اعتذر المتجر', 'b-bad'],
  no_show: ['ما استلم', 'b-bad'], expired: ['انتهى بدون رد', 'b-bad']
};
// الشحنة عند شركة التوصيل
export const SHIP_ST = { sent: ['ينتظر رد الشركة', 'b-gold'], accepted: ['مقبول', 'b-new'], picked: ['في الطريق', 'b-ok'], failed: ['ما تسلّم للحين', 'b-warn'], delivered: ['تم التسليم', 'b-ok'], returned: ['رجع للمتجر', 'b-bad'], rejected: ['اعتذرت الشركة', 'b-bad'], cancelled: ['ملغي', 'b-bad'] };
export const partnerUrl = c => siteUrl() + 'account?partner=' + c;
export const OPEN_STATUSES = ['new', 'confirmed', 'preparing', 'ready', 'out'];
export const FULFILL = { delivery: 'توصيل', pickup: 'استلام من الفرع', courier: 'توصيل من طرف العميل' };
export const PLANS = { free: 'المجانية', founder: 'المؤسس', pro: 'الاحترافية', premium: 'المميزة' };
export const PRICES = { pro: { m: 29, y: 290 }, premium: { m: 59, y: 590 }, founder: 19 };
export const LEVELS = { new: ['جديد', 'b-new'], trusted: ['موثوق', 'b-trust'], star: ['نجم', 'b-star'] };
export const ALLERGENS = { nuts: 'مكسرات', milk: 'حليب', wheat: 'قمح', egg: 'بيض', sesame: 'سمسم', seafood: 'مأكولات بحرية', soy: 'صويا' };
// صيغة العدد بالعربي: منتج واحد، منتجين، 3 منتجات، 11 منتجاً
const NOUNS = {
  'منتج': ['منتج', 'منتجين', 'منتجات', 'منتجاً', 'واحد'], 'متجر': ['متجر', 'متجرين', 'متاجر', 'متجراً', 'واحد'],
  'طلب': ['طلب', 'طلبين', 'طلبات', 'طلباً', 'واحد'], 'تقييم': ['تقييم', 'تقييمين', 'تقييمات', 'تقييماً', 'واحد'],
  'شريك': ['شريك', 'شريكين', 'شركاء', 'شريكاً', 'واحد'], 'عميل': ['عميل', 'عميلين', 'عملاء', 'عميلاً', 'واحد'],
  'نقطة': ['نقطة', 'نقطتين', 'نقاط', 'نقطة', 'وحدة'], 'يوم': ['يوم', 'يومين', 'أيام', 'يوماً', 'واحد'],
  'مرة': ['مرة', 'مرتين', 'مرات', 'مرة', 'وحدة'], 'ساعة': ['ساعة', 'ساعتين', 'ساعات', 'ساعة', 'وحدة'],
  'دقيقة': ['دقيقة', 'دقيقتين', 'دقائق', 'دقيقة', 'وحدة'], 'تذكرة': ['تذكرة', 'تذكرتين', 'تذاكر', 'تذكرة', 'وحدة'],
  'بلاغ': ['بلاغ', 'بلاغين', 'بلاغات', 'بلاغاً', 'واحد'], 'مشكلة': ['مشكلة', 'مشكلتين', 'مشاكل', 'مشكلة', 'وحدة'],
  'فلتر': ['فلتر', 'فلترين', 'فلاتر', 'فلتراً', 'واحد'], 'زائر': ['زائر', 'زائرين', 'زوار', 'زائراً', 'واحد'], 'حساب': ['حساب', 'حسابين', 'حسابات', 'حساباً', 'واحد'],
  'ملاحظة': ['ملاحظة', 'ملاحظتين', 'ملاحظات', 'ملاحظة', 'وحدة'], 'فاتورة': ['فاتورة', 'فاتورتين', 'فواتير', 'فاتورة', 'وحدة'], 'معاملة': ['معاملة', 'معاملتين', 'معاملات', 'معاملة', 'وحدة'],
  'صنف': ['صنف', 'صنفين', 'أصناف', 'صنفاً', 'واحد'], 'عرض': ['عرض', 'عرضين', 'عروض', 'عرضاً', 'واحد'], 'برنامج': ['برنامج', 'برنامجين', 'برامج', 'برنامجاً', 'واحد']
};
export function countAr(n, w) {
  const f = NOUNS[w], k = Math.round(+String(n ?? 0).replace(/[٠-٩]/g, x => '٠١٢٣٤٥٦٧٨٩'.indexOf(x)).replace(/[^0-9.-]/g, '') || 0), v = nf.format(k);
  if (!f) return `${v} ${w}`;
  const m = k % 100;
  if (k === 1) return `${f[0]} ${f[4]}`;
  if (k === 2) return f[1];
  if (m >= 3 && m <= 10) return `${v} ${f[2]}`;
  if (m >= 11) return `${v} ${f[3]}`;
  return `${v} ${f[0]}`;
}
export const FOOD_CATS = ['food', 'sweets', 'drinks'];
// نوع النشاط: يحدد الأمثلة والحقول المطلوبة
export const kindOf = cat => FOOD_CATS.includes(cat) ? 'food' : ['perfume', 'care', 'spices'].includes(cat) ? 'care' : ['crafts', 'gifts', 'fashion', 'art', 'kids'].includes(cat) ? 'made' : 'other';
export const EX = {
  food: { note: 'مثلاً: بدون بصل، أو سكر خفيف', cart: 'مثال: حساسية من المكسرات، أو أبيه مغلف كهدية', desc: 'الحجم، يكفي كم شخص، طريقة الحفظ…', ingL: 'المكونات', ing: 'مثال: طحين، سكر، زبدة، بيض، فانيلا', sec: 'مثال: كيك، معجنات، عروض', g: [['الحجم', 'صغير، وسط، كبير'], ['النكهة', 'شوكولاتة، فانيلا']], prop: 'مثال: النكهة اللي اخترتها خلصت اليوم، نسويها فانيلا بنفس السعر؟' },
  care: { note: 'مثلاً: أبيه بريحة خفيفة', cart: 'مثال: بشرتي حساسة، أو أبيه مغلف كهدية', desc: 'الحجم أو الوزن، طريقة الاستخدام، الثبات أو الصلاحية…', ingL: 'المكونات', ing: 'مثال: دهن عود، مسك، زيت لوز', sec: 'مثال: دهن عود، بخور، عروض', g: [['الحجم', '6 مل، 12 مل، 50 مل'], ['الريحة', 'عود، ورد، مسك']], prop: 'مثال: الحجم الكبير خلص، نرسل لك حجمين صغار بنفس السعر؟' },
  made: { note: 'مثلاً: اكتب اسم "سارة" عليها، أو أبي اللون أزرق', cart: 'مثال: أبيها جاهزة قبل الخميس، أو أبيها مغلفة كهدية', desc: 'المقاس، الخامة، الألوان المتوفرة، مدة التنفيذ…', ingL: 'الخامات والمواد', ing: 'مثال: خشب زان، أكريليك، خيط قطن', sec: 'مثال: ميداليات، لوحات، عروض', g: [['المقاس', 'صغير، وسط، كبير'], ['اللون', 'أبيض، أسود، ذهبي']], prop: 'مثال: اللون اللي اخترته خلص، نسويها باللون الذهبي بنفس السعر؟' },
  other: { note: 'مثلاً: تفاصيل تبي المتجر يعرفها', cart: 'مثال: الوقت المناسب للتواصل معك', desc: 'وش يشمل، المدة، طريقة التسليم…', ingL: 'التفاصيل', ing: '', sec: 'مثال: باقات، عروض', g: [['الباقة', 'أساسية، متقدمة']], prop: 'مثال: نقدر نسلمها بعد يومين بدل بكرة، يناسبك؟' }
};
export const exFor = cat => EX[kindOf(cat)];
// خيارات المنتج: مجموعات (الحجم، النكهة…) والعميل يختار وحدة من كل مجموعة
export const optGroups = p => Array.isArray(p?.option_groups) && p.option_groups.length ? p.option_groups.filter(g => g?.v?.length) : (p?.option_values || []).length ? [{ n: p.option_name || 'النوع', v: p.option_values }] : [];
// خيار واحد ممكن يحدد السعر (مثل الحجم): g.p = { الاختيار: سعره }
export const pricedGroup = p => optGroups(p).findIndex(g => g.p);
export const priceFrom = p => p?.from ?? optGroups(p).some(g => g.p && new Set(Object.values(g.p).map(Number)).size > 1);
export function optPrice(p, picks) {
  const i = pricedGroup(p), v = i < 0 ? null : optGroups(p)[i].p[picks?.[i]];
  return v != null ? Number(v) : p.price;
}
export const priceHtml = p => `${priceFrom(p) ? '<span class="small" style="font-weight:400">من</span> ' : ''}${money(p.price)}`;
// الاختيارات اللي في السلة للحين موجودة عند المتجر؟
export const optOk = (p, i) => { const g = optGroups(p); return !g.length || !i.opts || (i.opts.length === g.length && g.every((x, k) => x.v.includes(i.opts[k]))); };
// الحد اليومي للطلبات: اكتمل اليوم؟
// تاريخ أي وقت محفوظ بتوقيت الإمارات. للملفات اللي تتصدر: القص المباشر يعطي تاريخ أمس من 12 إلى 4 الفجر
export const dubaiDate = t => t ? new Date(new Date(t).getTime() + 4 * 36e5).toISOString().slice(0, 10) : '';
export const dubaiDay = () => new Date(Date.now() + 4 * 3600e3).toISOString().slice(0, 10);
export const dayFull = s => !!(s && (s.full ?? (s.full_days || []).includes(dubaiDay())));
// الخيار للعرض: الزائر الإنجليزي يشوف ترجمة المتجر (opt_t من lang.js)، واللي ينرسل وينحفظ يبقى النص الأصلي
export const optT = (p, s) => {
  const m = p?.opt_t, t = x => m && Object.hasOwn(m, x) ? m[x] : x; if (!m || !s) return s;
  return t(s) !== s ? t(s) : s.split(' · ').map(x => { const i = x.indexOf(': '); return i < 0 ? t(x) : `${t(x.slice(0, i))}: ${t(x.slice(i + 2))}`; }).join(' · ');
};
export const optLabel = (groups, picks) => groups.map((g, i) => `${g.n}: ${picks[i]}`).join(' · ');
// شو ناقص في المنتج عشان يقدر العميل يختار ويطلب
export function missingInfo(p, cat) {
  const k = kindOf(cat), m = [];
  if (!(p.images || []).length) m.push('صورة وحدة على الأقل');
  if ((p.description || '').trim().length < 20) m.push('وصف واضح (20 حرف على الأقل)');
  if (p.price == null) m.push('السعر');
  if (k !== 'other' && (p.ingredients || '').trim().length < 3) m.push(EX[k].ingL);
  return m;
}
export const CASE_KINDS = { not_as_described: 'المنتج مو مثل الوصف', damaged: 'وصل تالف أو ناقص', late: 'تأخر عن الموعد', not_received: 'ما وصلني الطلب', other: 'شي ثاني' };

// قراءة رقم كتبه التاجر: 1,200 = ألف ومئتين، و12٫5 = 12.5، ويقبل العربي والفارسي وكلمة "درهم". فاضي = null، ومو رقم = NaN
export function parseNum(v) {
  let s = String(v ?? '').replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d))
    .replace(/درهم|دراهم|د\.?\s?إ\.?|إ\.?\s?د\.?|aed|dhs?\.?|\u20c3/gi, '').replace(/[\s٬'\u200e\u200f\u2066-\u2069\u00a0]/g, '').replace(/٫/g, '.').replace(/،/g, ',');
  if (s === '') return null;
  if (s.includes(',')) {
    if (/^-?[1-9]\d{0,2}(,\d{3})+(\.\d+)?$/.test(s)) s = s.replace(/,/g, '');
    else if (/^-?[1-9]\d{0,2}(\.\d{3})+,\d+$/.test(s)) s = s.replace(/\./g, '').replace(',', '.');
    else if (/^-?\d*,\d+$/.test(s)) s = s.replace(',', '.');
    else return NaN;
  }
  return /^-?(\d+\.?\d*|\.\d+)$/.test(s) ? Number(s) : NaN;
}
export const localDay = (d = 0) => new Date(Date.now() + 4 * 36e5 + d * 864e5).toISOString().slice(0, 10); // تاريخ اليوم في الإمارات

// رقم إماراتي إلى صيغة واتساب
export function normPhone(v) {
  let d = String(v || '').replace(/[٠-٩]/g, x => '٠١٢٣٤٥٦٧٨٩'.indexOf(x)).replace(/[^0-9]/g, '');
  if (d.startsWith('00')) d = d.slice(2);
  if (d.startsWith('05')) d = '971' + d.slice(1);
  else if (d.length === 9 && d.startsWith('5')) d = '971' + d;
  return d;
}
export const localPhone = v => v && String(v).startsWith('971') ? '0' + String(v).slice(3) : (v || '');
// أي قناة كتبها المتجر تكفي للتواصل. الواتساب يفتح الرسالة جاهزة، والباقي ننسخها للعميل ويلصقها
export const CH = ['whatsapp', 'instagram', 'phone', 'snapchat', 'tiktok', 'public_email', 'website'];
export function contactOf(s, text = '') {
  if (!s) return null; const u = x => encodeURIComponent(String(x).trim().replace(/^@/, '')), k = CH.find(c => String(s[c] || '').trim()), v = s[k]; if (!k) return null;
  const [i, on, h] = { whatsapp: ['wa', 'على الواتساب', () => waLink(v, text)], instagram: ['insta', 'على الانستا', () => 'https://ig.me/m/' + u(v)], phone: ['phone', 'بالهاتف', () => 'tel:' + String(v).replace(/[^\d+]/g, '')], snapchat: ['share', 'على السناب', () => 'https://www.snapchat.com/add/' + u(v)], tiktok: ['share', 'على التيك توك', () => 'https://www.tiktok.com/@' + u(v)], public_email: ['mail', 'بالإيميل', () => `mailto:${v}?body=${encodeURIComponent(text)}`], website: ['globe', 'من موقعه', () => /^https?:/.test(v) ? v : 'https://' + v] }[k];
  return { k: k === 'whatsapp' ? 'wa' : k, i, on, h: h(), a: text && ['instagram', 'snapchat', 'tiktok', 'website'].includes(k) ? `data-cm="${esc(text)}"` : '' };
}
// متجر ما استلمه صاحبه: طلبه يروح لقناته مباشرة (viaWa في السلة). نقولها للعميل قبل السلة، وتختفي بروحها لما يستلمه
export const orderVia = s => {
  const C = s?.claimed === false && s.mode !== 'closed' ? contactOf(s) : null; if (!C) return '';
  return `<div class="small muted row" style="gap:6px;align-items:flex-start;line-height:1.7" data-via><span style="flex:none;margin-top:3px">${ic(C.i, 15)}</span><span>هذا المتجر يستقبل طلباته ${C.on} للحين. ${C.k === 'phone' ? 'نجهز لك تفاصيل الطلب وأنت تتصل.' : 'نجهز لك الرسالة وأنت ترسلها.'}</span></div>`;
};
document.addEventListener('click', e => { const a = e.target.closest?.('[data-cm]'); if (a && copyNow(a.dataset.cm)) toast('نسخنا لك رسالة، الصقها للمتجر'); });
export const waLink = (num, text) => `https://wa.me/${normPhone(num)}${text ? '?text=' + encodeURIComponent(text) : ''}`;
export const waShare = text => 'https://wa.me/?text=' + encodeURIComponent(text);

// رسائل الأخطاء بالعربي
const ERR = {
  bad_image: 'ما قدرنا نفتح الصورة. لو هي HEIC من آيفون، ارفعها من الجوال نفسه أو احفظها JPG', not_image: 'الملف لازم يكون صورة', too_big: 'الصورة أكبر من 25 ميغا', 'exceeded the maximum allowed size': 'الملف كبير. صغّره وجرب مرة ثانية',
  slug_taken: 'هذا الرابط مستخدم، اختر رابط ثاني', whatsapp_required: 'رقم الواتساب لازم، الطلبات توصلك عليه', 'numeric field overflow': 'الرقم كبير بزيادة، راجعه',
  email_exists: 'هذا الإيميل مستخدم في حساب ثاني', 'already been registered': 'هذا الإيميل مستخدم في حساب ثاني', 'should be different from the old': 'كلمة المرور الجديدة نفس القديمة، اختر غيرها',
  not_allowed: 'ما عندك صلاحية لهذي العملية', status_locked: 'حالة المتجر مقفلة من الإدارة',
  plan_limit_products: 'وصلت الحد الأعلى للمنتجات (500)', comments_closed: 'التعليقات مقفلة على هذا الموضوع', bad_vote: 'تصويت غير صحيح',
  staff_has_store: 'حسابك عنده متجر، وصاحب المتجر ما يصير موظف بنفس الحساب. ادخل بإيميل ثاني', staff_busy: 'حسابك موظف في مكان ثاني. لازم يوقفونك هناك أول', staff_exists: 'هذا الإيميل مضاف من قبل', staff_self: 'هذا إيميلك أنت، والصلاحيات كلها عندك',
  perms_required: 'اختر صلاحية وحدة على الأقل', bad_email: 'الإيميل مب صحيح', invite_gone: 'الدعوة ملغاة أو قديمة. اطلب دعوة جديدة', invite_other_email: 'الدعوة لإيميل ثاني. اطلع وادخل بالإيميل اللي وصلته الدعوة',
  owner_only: 'هذا لصاحب المتجر بس', channel_required: 'اختر وين صار البيع', channel_site: 'فاتورة طلبات الموقع تطلع بروحها عند التسليم، ما تتسوى يدوي', inv_date: 'تاريخ البيع لازم يكون اليوم أو قبله بـ 3 أيام كحد أقصى',
  inv_customer: 'اكتب اسم العميل وجواله، لأن عليه باقي', inv_trn: 'للفاتورة الضريبية الكاملة: رقم ضريبي 15 رقم يبدأ بـ 100، والاسم، والعنوان', inv_item_name: 'اكتب اسم الصنف', inv_part: 'العربون لازم يكون أقل من الإجمالي', inv_closed: 'الفاتورة ملغاة أو عند الإدارة للمراجعة',
  store_unavailable: 'المتجر غير متاح حالياً', store_closed: 'المتجر مغلق مؤقتاً وما يستقبل طلبات',
  bad_whatsapp: 'رقم الجوال غير صحيح، اكتبه مثل 0501234567', bad_items: 'السلة فاضية', too_many_orders: 'وصلت الحد اليومي للطلبات، جرب بكرة',
  product_unavailable: 'فيه منتج في سلتك صار غير متوفر. حدّث السلة وجرب مرة ثانية',
  out_of_stock: 'الكمية المتوفرة أقل من طلبك', option_required: 'اختر النوع للمنتج', product_incomplete: 'بيانات المنتج ناقصة', cannot_edit: 'ما تقدر تعدل الطلب بعد ما تأكد', empty_order: 'لازم يبقى منتج واحد على الأقل', product_blocked: 'هذا المنتج مخفي من الإدارة. شوف السبب وعدّله، وبعدها تواصل مع الدعم', support_access_required: 'لازم صاحب المتجر يسمح للدعم أول (من لوحة متجره › الدعم الفني)', proposal_rejected: 'العميل رفض التعديل',
  emirate_required: 'اختر إمارتك عشان التوصيل', address_required: 'اكتب عنوان التوصيل أو أرسل موقعك', store_unclaimed: 'هذا المتجر يستقبل طلباته على الواتساب للحين. حدّث السلة وأرسل طلبك من زر الواتساب',
  name_required: 'اكتب اسمك', no_delivery: 'هذا المتجر ما يوصل، اختر الاستلام', no_delivery_area: 'المتجر ما يوصل لمنطقتك', no_pickup: 'هذا المتجر ما عنده استلام من الفرع',
  no_courier: 'اختر الاستلام من الفرع أو التوصيل', bad_delivery_date: 'هذا اليوم ما عاد متاح للتوصيل، اختر يوم ثاني', blocked: 'ما نقدر نرسل طلبك لهذا المتجر',
  too_many_tries: 'محاولات كثيرة غلط. جرّب بعد ساعة، أو افتح طلبك من "طلباتي" على نفس الجهاز',
  too_many_noshows: 'رقمك عليه أكثر من طلب ما انستلم، فالطلب متوقف مؤقتاً. تواصل مع الدعم',
  below_min: 'طلبك أقل من الحد الأدنى للمتجر', order_not_found: 'ما لقينا الطلب. تأكد من الرقم والجوال',
  cannot_cancel: 'ما تقدر تلغي بعد ما أكد المتجر. تواصل معه', no_proposal: 'ما فيه تعديل ينتظر الرد',
  bad_qty: 'الكمية لازم رقم أكبر من صفر', driver_exists: 'هذا الجوال مسجل لسايق ثاني', wa_required: 'اكتب رقم الواتساب عشان المتاجر تقدر تتواصل معك', month_open: 'الشهر ما خلص للحين. راجعه بعد نهايته', acc_exists: 'متجرك عنده محاسب أو طلب مفتوح. أوقفه أول', own_partner: 'هذي لوحتك أنت، ما تقدر تتعامل مع نفسك',
  lines_required: 'اختر صنف واحد على الأقل', item_gone: 'فيه صنف ما عاد متوفر. افتح القائمة من جديد', days_required: 'اكتب مدة التجهيز بالأيام', price_required: 'اكتب سعر صنف واحد على الأقل', offer_expired: 'انتهت مدة العرض. اطلب سعر جديد', title_required: 'اكتب اسم البرنامج', about_required: 'اكتب تفاصيل أكثر',
  bad_link: 'الرابط لازم يبدأ بـ https://', code_required: 'اكتب كود الخصم', program_off: 'هذا البرنامج ما عاد مفتوح', program_full: 'اكتمل العدد في هذا البرنامج', joined: 'متجرك مسجل فيه من قبل', not_worked: 'التقييم بعد ما تتعامل معه', partner_kind: 'النوع ما يتغير بعد ما تنربط اللوحة',
  over_cap: 'هذا الطلب فوق حدك اليومي', refunded_more: 'المبلغ أقل من اللي رجع للعميل. راجع المتجر قبل ما تصححه',
  over_collect: 'المبلغ أكبر من الباقي على العميل في هذا الطلب. راجع الرقم', proposal_wait: 'المتجر يعدّل الطلب وينتظر موافقة العميل. لا تستلمه لين يوافق', ship_settled: 'المبلغ داخل في تسوية. إذا المتجر اعترض عليها تقدر تصححه',
  stock_short: 'الكمية عندك ما تكفي هذا الطلب. زد الكمية، أو اقترح تعديل، أو اعتذر عنه', min_qty: 'الكمية أقل من الحد عند المورد', store_no_wa: 'هذا المتجر ما يستقبل طلبات للحين', contact_required: 'خل قناة تواصل وحدة على الأقل، عشان العميل يوصل لك',
  with_courier: 'الطلب مع شركة التوصيل، وهي اللي تقفله عند التسليم. إذا ما قفلته بعد 12 ساعة تقدر تقفله أنت', ship_exists: 'الطلب مرسل لشركة توصيل من قبل', partner_off: 'هذي الشركة ما تستقبل طلبات الحين. اختر غيرها',
  price_changed: 'الشركة غيّرت سعرها الحين. افتح القائمة من جديد', ship_late: 'الشركة استلمت الطلب، ما ينلغي من هني. كلمهم', partner_busy: 'عنده شحنات مفتوحة. لازم تتقفل أول', driver_required: 'اكتب اسم السايق وجواله صح',
  link_gone: 'الرابط وقف. كلم شركة التوصيل', rates_required: 'اكتبوا سعر منطقة وحدة على الأقل', nothing_due: 'ما فيه مبلغ مفتوح مع هذا المتجر', net_changed: 'انضاف طلب جديد وتغير المبلغ. حدّث الصفحة وراجعه', bad_amount: 'المبلغ مب صحيح',
  one_priced_option: 'السعر يتحدد من خيار واحد بس (مثل الحجم)', bad_option_price: 'اكتب سعر لكل اختيار، رقم أكبر من صفر',
  day_full: 'اكتملت طلبات اليوم عند هذا المتجر. جرّب بكرة، وسلتك محفوظة', date_full: 'اكتملت طلبات هذا اليوم. اختر يوم ثاني', stores_day_cap_ok: 'حد الطلبات لازم يكون بين 1 و500',
  refs_off: 'هذا المتجر ما يستقبل صور مع الطلب', bad_ref: 'ما قدرنا نرفق الصورة. شيلها وأضفها مرة ثانية',
  view_only: 'هذا الرابط للمشاهدة بس. افتح الطلب من الجهاز اللي طلبت منه، أو من حسابك', agreed_price: 'اتفقت مع المتجر على سعر لهذا الطلب. كلمه إذا تبي تغير الكمية',
  own_store: 'ما تقدر تقيّم متجرك', review_limit: 'قيّمت هذا المتجر اليوم. جرّب بكرة', too_many_open: 'عندك 3 طلبات عند هذا المتجر تنتظر رده. انتظر رده أو ألغ واحد منها',
  too_many_orders: 'وصلت الحد لعدد الطلبات. جرّب بعد شوي', bad_location: 'رابط الموقع غير صحيح. اضغط "أرسل موقعي الحالي" من جديد',
  proposal_pending: 'فيه تعديل ينتظر موافقة العميل', bad_transition: 'هذي الخطوة ما تناسب حالة الطلب الحين',
  due_required: 'حدد موعد التسليم', reason_required: 'اكتب السبب', cannot_review: 'التقييم متاح بعد التسليم ولمدة 14 يوم',
  already_reviewed: 'قيّمت هذا الطلب من قبل', case_exists: 'فيه مشكلة مفتوحة على هذا الطلب',
  cannot_open_case: 'تقدر تفتح مشكلة خلال 48 ساعة من التسليم، أو إذا تأخر الطلب عن موعده',
  details_required: 'اكتب التفاصيل', cannot_escalate: 'تقدر تحولها للإدارة بعد رد المتجر أو بعد 48 ساعة',
  has_store: 'حسابك مربوط بمتجر', license_expired: 'تاريخ انتهاء الرخصة لازم يكون بعد اليوم',
  wait_for_admin: 'انتظر رد الدعم قبل ما ترسل رسالة ثانية', too_many: 'وصلت الحد اليومي، جرب بكرة',
  contact_required: 'اكتب رقم الهاتف أو الإيميل', returns_not_allowed: 'هذا المتجر ما يقبل إرجاع', return_expired: 'خلصت مدة الإرجاع حسب سياسة المتجر', return_exists: 'فيه طلب إرجاع على هذا الطلب', return_not_delivered: 'الإرجاع بعد التسليم بس', invoice_not_ready: 'الفاتورة تطلع بعد ما يتسلم الطلب', bad_amount: 'اكتب مبلغ صحيح', period_closed: 'هذا الشهر انقفل. إذا فيه شي ناقص، كلّم المحاسب', bad_trn: 'الرقم الضريبي لازم 15 رقم ويبدأ بـ 100', license_required: 'لازم تنعتمد رخصة المتجر أول', over_paid: 'المبلغ أكبر من الباقي على الطلب', bad_date: 'التاريخ غير صحيح', no_store: 'ما عندك متجر بعد', login_required: 'سجل دخول أول',
  'Invalid login credentials': 'الإيميل أو كلمة المرور غلط', 'Email not confirmed': 'فعّل حسابك من الرسالة اللي وصلتك على الإيميل أول',
  'User already registered': 'هذا الإيميل مسجل من قبل. سجل دخول بدل التسجيل',
  'duplicate key value violates unique constraint "stores_slug_key"': 'هذا الرابط مستخدم، اختر رابط ثاني',
  'Failed to fetch': 'ما قدرنا نتصل. تأكد من الإنترنت وجرب مرة ثانية',
  'Invalid TOTP code': 'الرمز غلط أو انتهى. اكتب الرمز الجديد من التطبيق'
};
export function errMsg(e) {
  const m = (e && (e.message || e.error_description || e.msg)) || String(e || '');
  for (const k in ERR) if (m.includes(k)) {
    const extra = m.match(/^(out_of_stock|option_required|product_incomplete|stock_short|min_qty):(.+)$/);
    return ERR[k] + (extra ? ` (${extra[2]})` : '');
  }
  if (/check constraint/.test(m)) return 'فيه حقل قيمته غير مقبولة، راجع البيانات';
  if (/rate limit/i.test(m)) return 'محاولات كثيرة، انتظر شوي وجرب';
  if (/Password should be/i.test(m)) return 'كلمة المرور لازم تكون 8 أحرف أو أكثر';
  return 'صار خطأ: ' + m;
}

// ---------- أيقونات ----------
const P = {
  home: '<path d="M3 11l9-7 9 7"/><path d="M5 10v10h14V10"/>',
  grid: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
  cart: '<circle cx="9" cy="20" r="1.5"/><circle cx="18" cy="20" r="1.5"/><path d="M2 3h3l2.5 12h11.5l2-8H6.5"/>',
  heart: '<path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"/>',
  more: '<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
  check: '<path d="M20 6L9 17l-5-5"/>',
  wa: '<path d="M21 12a8.5 8.5 0 0 1-12.6 7.4L3 21l1.6-5.2A8.5 8.5 0 1 1 21 12z"/><path d="M9 9.5c.4 2 1.7 3.6 3.8 4.6l1.2-1 2 .8c-.2 1.2-1.1 1.8-2.2 1.6-3-.6-5.6-3.2-6.2-6.2-.2-1.1.4-2 1.6-2.2l.8 2z"/>',
  wallet: '<rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18"/><path d="M16 14.5h2"/>',
  bell: '<path d="M18 16v-5a6 6 0 0 0-12 0v5l-2 2h16z"/><path d="M10 21a2 2 0 0 0 4 0"/>',
  share: '<circle cx="18" cy="5" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="19" r="2.5"/><path d="M8.2 10.8l7.6-4.4M8.2 13.2l7.6 4.4"/>',
  phone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>',
  pin: '<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  truck: '<path d="M3 7h11v9H3z"/><path d="M14 10h4l3 3v3h-7z"/><circle cx="7" cy="18" r="1.6"/><circle cx="17" cy="18" r="1.6"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
  edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/>',
  x: '<path d="M6 6l12 12M18 6L6 18"/>',
  insta: '<rect x="3.5" y="3.5" width="17" height="17" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.2" cy="6.8" r=".8"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18"/>',
  mail: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 7l9 6 9-6"/>',
  image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>',
  chart: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  orders: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6"/>',
  box: '<path d="M21 8l-9-5-9 5 9 5z"/><path d="M3 8v8l9 5 9-5V8"/><path d="M12 13v8"/>',
  store: '<path d="M3 9l2-5h14l2 5"/><path d="M4 9v11h16V9"/><path d="M3 9h18"/><path d="M9 20v-6h6v6"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 0 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 0 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 0 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 0 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
  qr: '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><path d="M14 14h3v3h-3zM20 14v.01M14 20h.01M17 17h4v4h-4"/>',
  shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/>',
  help: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6V14"/><path d="M12 17.5v.01"/>',
  logout: '<path d="M15 4h4v16h-4M10 8l-4 4 4 4M6 12h10"/>',
  eye: '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  star: '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
  flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
  copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V5a1 1 0 0 0-1-1H5a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h3"/>',
  back: '<path d="M9 6l6 6-6 6"/>',
  fwd: '<path d="M15 6l-6 6 6 6"/>',
  users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.5a3.5 3.5 0 0 1 0 7M18 14a6 6 0 0 1 3.5 6"/>',
  user: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/>',
  gov: '<path d="M3 21h18"/><path d="M5 21V10l7-5 7 5v11"/><path d="M9 21v-6h6v6"/>',
  gift: '<rect x="3" y="8" width="18" height="5" rx="1"/><path d="M5 13v8h14v-8M12 8v13M12 8C9 8 7.5 4 10 4c1.5 0 2 2 2 4zM12 8c3 0 4.5-4 2-4-1.5 0-2 2-2 4z"/>',
  bolt: '<path d="M13 3L4 14h7l-1 7 9-11h-7z"/>',
  lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  download: '<path d="M12 4v11M7 10l5 5 5-5M5 20h14"/>',
  locate: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/><circle cx="12" cy="12" r="7"/>',
  alert: '<path d="M12 3l10 18H2z"/><path d="M12 10v5M12 18h.01"/>',
  ban: '<circle cx="12" cy="12" r="9"/><path d="M5.6 5.6l12.8 12.8"/>',
  trophy: '<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4"/><path d="M12 13v4M8 21h8M9 17h6v4H9z"/>',
  filter: '<path d="M4 5h16l-6 8v6l-4-2v-4z"/>',
  bank: '<path d="M3 10l9-6 9 6z"/><path d="M5 10v8M10 10v8M14 10v8M19 10v8M3 20h18"/>',
  card: '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M2.5 10h19M6 15h4"/>',
  link: '<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>',
  food: '<path d="M4 11h16a8 8 0 0 1-16 0z"/><path d="M8 7c0-1.5 1-2 1-3M12 7c0-1.5 1-2 1-3M16 7c0-1.5 1-2 1-3"/>',
  cake: '<path d="M4 20h16v-7H4z"/><path d="M4 16c2 1.5 4-1.5 6 0s4-1.5 6 0 4-1.5 4 0"/><path d="M8 13V9M12 13V9M16 13V9"/>',
  cup: '<path d="M5 8h12v6a6 6 0 0 1-12 0z"/><path d="M17 10h1.5a2.5 2.5 0 0 1 0 5H17"/><path d="M8 3v2M11 3v2M14 3v2"/>',
  smoke: '<path d="M7 21h10l-1.5-6h-7z"/><path d="M12 12c-2-2 2-3 0-5s2-3 0-4"/>',
  spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5L18 18M6 18l2.5-2.5M15.5 8.5L18 6"/>',
  shirt: '<path d="M8 3l-5 3 2 4 2-1v12h10V9l2 1 2-4-5-3c0 2-2 3-4 3s-4-1-4-3z"/>',
  hand: '<path d="M7 11V5a1.5 1.5 0 0 1 3 0v5M10 10V4a1.5 1.5 0 0 1 3 0v6M13 10V5a1.5 1.5 0 0 1 3 0v6M16 11V8a1.5 1.5 0 0 1 3 0v6a7 7 0 0 1-7 7 6 6 0 0 1-5-3l-3-5a1.5 1.5 0 0 1 2.5-1.5L7 14"/>',
  leaf: '<path d="M5 19c0-9 5-14 15-14 0 10-5 15-14 15"/><path d="M5 19l8-8"/>',
  palette: '<path d="M12 3a9 9 0 0 0 0 18c1.5 0 2-1 2-2s-1-1.5-1-2.5 1-1.5 2-1.5h2a4 4 0 0 0 4-4c0-4.5-4-8-9-8z"/><circle cx="7.5" cy="11" r="1"/><circle cx="10" cy="7" r="1"/><circle cx="15" cy="7" r="1"/>',
  toy: '<rect x="4" y="4" width="16" height="16" rx="3"/><circle cx="9" cy="9" r="1.3"/><circle cx="15" cy="15" r="1.3"/><circle cx="15" cy="9" r="1.3"/><circle cx="9" cy="15" r="1.3"/>',
  google: ''
};
export const ic = (k, s = 20, extra = '') => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" ${/fill=/.test(extra) ? '' : 'fill="none" '}stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" ${extra}>${P[k] || ''}</svg>`;
export const GOOGLE_ICON = '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.6a4.8 4.8 0 0 1-2.1 3.1v2.6h3.4c2-1.8 3.1-4.5 3.1-7.5z"/><path fill="#34A853" d="M12 22c2.8 0 5.2-.9 6.9-2.5l-3.4-2.6c-.9.6-2.1 1-3.5 1-2.7 0-5-1.8-5.8-4.3H2.7v2.7A10 10 0 0 0 12 22z"/><path fill="#FBBC05" d="M6.2 13.6a6 6 0 0 1 0-3.8V7.1H2.7a10 10 0 0 0 0 9.2z"/><path fill="#EA4335" d="M12 6c1.5 0 2.9.5 4 1.5l3-3A10 10 0 0 0 2.7 7.1l3.5 2.7C7 7.8 9.3 6 12 6z"/></svg>';
export const CAT_ICONS = { food: 'food', sweets: 'cake', drinks: 'cup', perfume: 'smoke', care: 'spark', fashion: 'shirt', crafts: 'hand', gifts: 'gift', spices: 'leaf', art: 'palette', plants: 'leaf', kids: 'toy', digital: 'globe', tools: 'box', other: 'grid' };

// ---------- زائر مجهول (للعدادات فقط) ----------
export function visitor() {
  let v = localStorage.getItem('sq_v');
  if (!v) { v = 'v' + Math.random().toString(36).slice(2, 12) + Date.now().toString(36); localStorage.setItem('sq_v', v); }
  return v;
}
export function track(store, kind, product = null) {
  if (!CONFIGURED) return;
  sb.rpc('track_event', { p_store: store, p_kind: kind, p_visitor: visitor(), p_product: product }).then(() => {}, () => {});
}

// ---------- الحساب: دخول واحد، وكل واحد يروح لمكانه ----------
let ROLE = null;
export async function getSession() { const { data } = await sb.auth.getSession(); return data.session; }
export async function myRole(force = false) {
  const s = await getSession();
  if (!s) { ROLE = null; sessionStorage.removeItem('sq_role'); return null; }
  if (!force) {
    const c = JSON.parse(sessionStorage.getItem('sq_role') || 'null');
    if (c && c.uid === s.user.id && Date.now() - c.at < 5 * 60e3) return (ROLE = c.r);
  }
  const { data, error } = await sb.rpc('my_role');
  if (error && isMissing(error)) { UPDATING = true; failCard(true); throw error; }
  ROLE = { ...(data || {}), email: s.user.email, uid: s.user.id };
  sessionStorage.setItem('sq_role', JSON.stringify({ uid: s.user.id, at: Date.now(), r: ROLE }));
  return ROLE;
}
export const homeFor = r => !r ? '/login' : r.invites?.length && !r.store && !r.admin && !r.partner ? '/account' : r.admin ? '/admin' : r.store ? '/dashboard' : r.partner ? '/partner' : '/account';
export async function logout(to = '/') { await sb.auth.signOut(); sessionStorage.removeItem('sq_role'); location.replace(to); }

// ---------- السلة ----------
const CK = 'sq_cart_v3';
const keyOf = (id, opt) => id + (opt ? '|' + opt : '');
export const cart = {
  all() {
    try {
      const a = JSON.parse(localStorage.getItem(CK));
      if (a) return a;
      const old = JSON.parse(localStorage.getItem('sq_cart_v2') || '[]');
      return old.map(i => ({ ...i, key: keyOf(i.id), opt: null }));
    } catch { return []; }
  },
  save(a) { localStorage.setItem(CK, JSON.stringify(a)); updateCounts(); },
  count() { return this.all().reduce((s, i) => s + i.qty, 0); },
  add(p, store, qty = 1, opt = null, opts = null) {
    const a = this.all(); const k = keyOf(p.id, opt); const f = a.find(i => i.key === k);
    if (f) f.qty = Math.min(50, f.qty + qty);
    else a.push({ key: k, id: p.id, opt, opts, name: p.name, price: p.price, img: p.img || (p.images || [])[0] || '', qty, store_id: store.id, store_name: store.name, store_slug: store.slug });
    this.save(a);
  },
  setQty(k, q) { let a = this.all(); const f = a.find(i => i.key === k); if (!f) return; if (q <= 0) a = a.filter(i => i.key !== k); else f.qty = Math.min(50, q); this.save(a); },
  clearStore(sid) { this.save(this.all().filter(i => i.store_id !== sid)); }
};

// ---------- المفضلة: المنتجات والمتاجر، تتزامن مع الحساب ----------
const FK = 'sq_fav_v3';
let FAV_UID = null;
export const fav = {
  _get() {
    try { const v = JSON.parse(localStorage.getItem(FK)); if (v) return v; } catch { }
    let old = []; try { old = JSON.parse(localStorage.getItem('sq_fav_v2') || '[]'); } catch { }
    return { store: old.map(String), product: [] };
  },
  _set(v) { localStorage.setItem(FK, JSON.stringify(v)); },
  all(kind) { return this._get()[kind] || []; },
  has(kind, id) { return this.all(kind).includes(String(id)); },
  toggle(kind, id) {
    const v = this._get(); id = String(id); const list = v[kind] || [];
    const on = !list.includes(id);
    v[kind] = on ? [id, ...list] : list.filter(x => x !== id); this._set(v); updateCounts();
    if (FAV_UID) (on ? sb.from('favorites').upsert({ user_id: FAV_UID, kind, ref: id }) : sb.from('favorites').delete().match({ user_id: FAV_UID, kind, ref: id })).then(() => {}, () => {});
    return on;
  },
  async sync(uid) {
    FAV_UID = uid;
    const { data, error } = await sb.from('favorites').select('kind,ref');
    if (error) return;
    const v = this._get(); const server = { store: [], product: [] };
    (data || []).forEach(r => server[r.kind].push(r.ref));
    const missing = [];
    ['store', 'product'].forEach(k => (v[k] || []).forEach(id => { if (!server[k].includes(id)) missing.push({ user_id: uid, kind: k, ref: id }); }));
    if (missing.length) await sb.from('favorites').upsert(missing);
    this._set({ store: [...new Set([...(v.store || []), ...server.store])], product: [...new Set([...(v.product || []), ...server.product])] });
    updateCounts();
  }
};
export function favBtn(kind, id, label) {
  const on = fav.has(kind, id);
  return `<button class="favb${on ? ' on' : ''}" data-fav="${kind}:${esc(id)}" aria-pressed="${on}" aria-label="${on ? 'شيل' : 'أضف'} ${esc(label)} ${on ? 'من' : 'إلى'} المفضلة">${ic('heart', 22, on ? 'fill="currentColor"' : '')}</button>`;
}
export function bindFavs(root = document) {
  $$('[data-fav]', root).forEach(b => b.onclick = e => {
    e.preventDefault(); e.stopPropagation();
    const [kind, id] = b.dataset.fav.split(':');
    const on = fav.toggle(kind, id);
    b.classList.toggle('on', on); b.setAttribute('aria-pressed', on);
    b.querySelector('svg').setAttribute('fill', on ? 'currentColor' : 'none');
    toast(on ? 'انضاف للمفضلة' : 'انشال من المفضلة');
  });
}

// ---------- طلباتي على هذا الجهاز (للي يطلب بدون حساب) ----------
const OK = 'sq_orders_v1';
export const myOrders = {
  all() { try { return JSON.parse(localStorage.getItem(OK)) || []; } catch { return []; } },
  // key: مفتاح العميل (يوافق ويلغي ويقيّم)، يبقى على جهازه وما يطلع في الرابط
  key(t, n) { return this.all().find(x => x.key && (x.token === t || x.key === t || (n && x.number === n)))?.key || null; },
  add(o) { const l = this.all(), old = l.find(x => x.token === o.token || (o.number && x.number === o.number)), a = l.filter(x => x !== old); a.unshift({ ...o, ...(o.key || old?.key ? { key: o.key || old.key } : {}), at: o.at || new Date().toISOString() }); localStorage.setItem(OK, JSON.stringify(a.slice(0, 40))); updateCounts(); },
  remove(t) { localStorage.setItem(OK, JSON.stringify(this.all().filter(x => x.token !== t))); }
};
export const me = {
  get() { return { name: localStorage.getItem('sq_name') || '', phone: localStorage.getItem('sq_me') || '', area: localStorage.getItem('sq_area') || '', region: localStorage.getItem('sq_region') || '' }; },
  set(k, v) { localStorage.setItem({ name: 'sq_name', phone: 'sq_me', area: 'sq_area', region: 'sq_region' }[k], v || ''); }
};

export function updateCounts() {
  const c = cart.count();
  $$('[data-cart-count]').forEach(e => e.textContent = c ? c : '');
  const f = fav.all('product').length + fav.all('store').length;
  $$('[data-fav-count]').forEach(e => e.textContent = f ? f : '');
}
// بيانات المتاجر والمنتجات للعميل: من الدالة العامة (بدون الخانات الداخلية). وإذا القاعدة ما تحدثت للحين، من الجدول
export async function pubRows(kind, ids) {
  if (!ids.length) return [];
  const { data, error } = await sb.rpc(kind + '_public', { p_ids: ids });
  if (!error) return data || [];
  return (await sb.from(kind).select('*').in('id', ids)).data || [];
}
// عناصر المفضلة جاهزة للعرض في البطاقات
export async function favItems(kind) {
  const ids = fav.all(kind); if (!ids.length) return [];
  if (kind === 'product') {
    const ps = await pubRows('products', ids.slice(0, 100));
    const sids = [...new Set((ps || []).map(p => p.store_id))];
    const ss = await pubRows('stores', sids);
    return ids.map(i => (ps || []).find(p => p.id === i)).filter(Boolean).map(p => ({ ...p, img: p.images?.[0], available: p.is_available, store: (ss || []).find(s => s.id === p.store_id) })).filter(p => p.store);
  }
  await loadCats();
  const data = await pubRows('stores', ids.map(Number).filter(Boolean));
  return ids.map(i => (data || []).find(s => String(s.id) === i)).filter(Boolean).map(withRating);
}

// ---------- الصور ----------
export const thumb = u => u && !/^assets\/legacy\/.*-sq\.webp$/.test(u) ? u.replace(/(\.\w+)(\?.*)?$/, '_t$1') : (u || '');
export function img(u, alt, { sizes = '(min-width:1100px) 25vw, 50vw', cls = '', eager = false, full = false, small = false } = {}) {
  if (!u) return '';
  const t = thumb(u);
  // في البطاقات المصغرة (480px) تكفي وتخفف التحميل كثير
  // eager: 2 = أول ما يشوفه الزائر (أولوية عالية)، 1 = اللي تحته مباشرة، 0 = لين يوصل لها
  const pr = Number(eager) > 1 || eager === true ? 'fetchpriority="high" decoding="sync"' : eager ? 'decoding="async"' : 'loading="lazy" decoding="async"';
  if (small) return `<img src="${esc(t)}" alt="${esc(alt || '')}" ${pr} class="${cls}" onerror="this.onerror=null;if(this.src!=='${esc(u)}')this.src='${esc(u)}'">`;
  return `<img src="${esc(full ? u : t)}" srcset="${esc(t)} 480w, ${esc(u)} 1200w" sizes="${esc(sizes)}" alt="${esc(alt || '')}" ${pr} class="${cls}" onerror="this.onerror=null;if(this.src!=='${esc(u)}'){this.removeAttribute('srcset');this.src='${esc(u)}'}">`;
}
export const initial = name => esc((String(name || '؟').trim()[0]) || '؟');

// ---------- صور الطلب (مخزن خاص، والرابط يشتغل 10 دقايق) ----------
export async function refsSheet(paths) {
  const s = sheet('صور الطلب', `<div class="col" style="gap:12px" id="refB"><div class="sk" style="height:220px"></div></div>`);
  const u = await Promise.all(paths.map(p => sb.storage.from('refs').createSignedUrl(p, 600).then(r => r.data?.signedUrl).catch(() => null)));
  const ok = u.filter(Boolean);
  $('#refB', s.body).innerHTML = (ok.length ? ok.map((x, i) => `<a href="${esc(x)}" target="_blank" rel="noopener" style="display:block"><img src="${esc(x)}" alt="صورة ${i + 1} من العميل" style="width:100%;border-radius:12px;border:1px solid var(--line)"></a>`).join('') : '<div class="note n-warn small">الصور ما عادت متوفرة. نحذفها بعد 60 يوم من انتهاء الطلب.</div>')
    + (ok.length ? '<span class="tiny muted">اضغط الصورة تفتح كاملة. تنحذف بعد 60 يوم من انتهاء الطلب.</span>' : '');
}

// ---------- تنبيهات ونوافذ ----------
export function toast(msg, bad = false) {
  $$('.toast').forEach(t => t.remove());
  const t = document.createElement('div');
  t.className = 'toast' + (bad ? ' bad' : ''); t.setAttribute('role', 'status'); t.textContent = msg;
  document.body.appendChild(t); setTimeout(() => t.remove(), 3400);
}
export function sheet(title, body, { onClose, wide = false } = {}) {
  const prev = document.activeElement;
  const o = document.createElement('div'); o.className = 'ovl';
  o.innerHTML = `<div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(title)}" style="${wide ? 'max-width:720px' : ''}"><div class="sheet-h"><strong class="h3">${esc(title)}</strong><button class="ibtn" data-close aria-label="إغلاق">${ic('x')}</button></div><div data-body></div></div>`;
  const b = $('[data-body]', o); if (typeof body === 'string') b.innerHTML = body; else b.appendChild(body);
  let dirty = false, asking = false;
  const close = () => { o.remove(); document.removeEventListener('keydown', key); if (!$('.ovl')) document.body.style.overflow = ''; onClose && onClose(); prev && prev.focus && prev.focus(); };
  // كتب شي وما حفظه؟ نسأله قبل ما نسكر
  const leave = async () => {
    if (!dirty) return close(); if (asking) return; asking = true;
    const yes = await confirmBox('عندك شي كتبته وما انحفظ. تسكر وتضيعه؟', 'اسكر بدون حفظ', true); asking = false; if (yes) close();
  };
  const top = () => { const a = $$('.ovl'); return a[a.length - 1] === o; };
  const key = e => { if (e.key === 'Escape' && top()) { e.stopImmediatePropagation(); leave(); } };
  b.addEventListener('input', e => { if (e.target.matches('textarea,input:not([type=search]):not([type=radio]):not([type=checkbox])') && !e.target.closest('[data-nodirty]')) dirty = true; });
  o.addEventListener('click', e => { if (e.target === o || e.target.closest('[data-close]')) leave(); });
  document.addEventListener('keydown', key);
  document.body.appendChild(o); document.body.style.overflow = 'hidden';
  setTimeout(() => ($('input:not([type=hidden]),select,textarea', b) || $('[data-close]', o)).focus(), 30);
  return { el: o, body: b, close };
}
export function confirmBox(text, okLabel = 'تأكيد', bad = false) {
  return new Promise(res => {
    const s = sheet('تأكيد', `<p class="lead" style="margin-bottom:16px">${esc(text)}</p><div class="row"><button class="btn ${bad ? 'btn-bad' : 'btn-p'} grow" data-ok>${esc(okLabel)}</button><button class="btn btn-l grow" data-close>رجوع</button></div>`, { onClose: () => res(false) });
    $('[data-ok]', s.body).onclick = () => { res(true); s.close(); };
  });
}
export async function share(title, url, text = '') {
  if (navigator.share) { try { await navigator.share({ title, text, url }); return; } catch (e) { if (e.name === 'AbortError') return; } }
  copy(url, 'نسخنا الرابط');
}
// فتح المتجر من بيانات التسجيل، ومعه الانستا إذا اختاره
export async function openStore(d) {
  const r = await sb.rpc('create_my_store', { p_name: d.name, p_category: d.category, p_emirate: d.emirate, p_whatsapp: d.whatsapp || '' });
  if (!r.error && d.instagram && r.data?.id) await sb.from('stores').update({ instagram: d.instagram }).eq('id', r.data.id);
  return r;
}
// نسخ فوري داخل الضغطة نفسها، قبل ما ينفتح تطبيق ثاني
export function copyNow(text) { try { const t = document.createElement('textarea'); t.value = text; t.setAttribute('readonly', ''); t.style.cssText = 'position:fixed;opacity:0'; document.body.appendChild(t); t.select(); const ok = document.execCommand('copy'); t.remove(); return ok; } catch { return false; } }
export async function copy(text, msg = 'نسخناه') {
  try { await navigator.clipboard.writeText(text); return toast(msg); } catch { }
  try { const t = document.createElement('textarea'); t.value = text; t.setAttribute('readonly', ''); t.style.cssText = 'position:fixed;opacity:0'; document.body.appendChild(t); t.select(); const ok = document.execCommand('copy'); t.remove(); if (ok) return toast(msg); } catch { }
  const s = sheet('انسخ', `<div class="col" style="gap:10px">${/\n/.test(text) ? `<textarea class="textarea" readonly id="cpx" style="min-height:160px">${esc(text)}</textarea>` : `<input class="input" dir="ltr" readonly value="${esc(text)}" id="cpx">`}<span class="tiny muted">اضغط على النص مطولاً واختر نسخ.</span></div>`);
  const i = s.body.querySelector('#cpx'); i.focus(); i.select();
}
export function busy(btn, on, label) {
  if (!btn) return;
  if (on) { btn.dataset.t = btn.innerHTML; btn.disabled = true; btn.innerHTML = label || 'لحظة…'; }
  else { btn.disabled = false; if (btn.dataset.t) btn.innerHTML = btn.dataset.t; }
}

// ---------- الإعلانات (بس في صفحات التصفح والمحتوى) ----------
function ads() {
  if (!ADSENSE_CLIENT || document.querySelector('script[data-ads]')) return;
  const s = document.createElement('script'); s.async = true; s.dataset.ads = '1'; s.crossOrigin = 'anonymous';
  s.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + ADSENSE_CLIENT;
  document.head.appendChild(s);
}

// ---------- البحث ----------
// نفس تبسيط الكتابة في قاعدة البيانات: أ إ آ = ا، ة = ه، ى = ي، وبدون "ال" وبدون تشكيل
export const normAr = s => String(s ?? '').toLowerCase().replace(/[\u064B-\u065F\u0670\u0640]/g, '').replace(/[أإآٱ]/g, 'ا').replace(/ة/g, 'ه').replace(/[ىئ]/g, 'ي').replace(/ؤ/g, 'و')
  .replace(/[^\u0621-\u064Aa-z0-9٠-٩]+/g, ' ').trim().split(' ').map(w => w.replace(/^ال(?=.{3,})/, '')).join(' ');
export const matchAr = (term, ...texts) => { const h = ' ' + texts.map(normAr).join(' '), c = h.replace(/ /g, ''); return normAr(term).split(' ').every(w => !w || h.includes(w) || c.includes(w) || (w.length > 3 && /[هاي]$/.test(w) && h.includes(w.slice(0, -1)))); };
export const lastQ = { all() { try { return JSON.parse(localStorage.getItem('sq_q') || '[]').filter(x => typeof x === 'string').slice(0, 5); } catch { return []; } },
  add(q) { q = String(q || '').trim().slice(0, 60); if (q.length < 2) return; try { localStorage.setItem('sq_q', JSON.stringify([q, ...this.all().filter(x => normAr(x) !== normAr(q))].slice(0, 5))); } catch { } },
  clear() { try { localStorage.removeItem('sq_q'); } catch { } } };
let SID = 0;
function bindSearch(form) {
  const inp = form.querySelector('input'), box = document.createElement('div'), id = 'sg' + (++SID);
  box.className = 'sgs'; box.id = id; box.hidden = true; box.setAttribute('role', 'listbox'); box.setAttribute('aria-label', 'اقتراحات البحث'); form.append(box);
  Object.entries({ role: 'combobox', autocomplete: 'off', 'aria-autocomplete': 'list', 'aria-expanded': 'false', 'aria-controls': id }).forEach(([k, v]) => inp.setAttribute(k, v));
  let run = 0, t = 0, cur = -1; const memo = {};
  const open = html => { cur = -1; box.innerHTML = html; box.hidden = !html; inp.setAttribute('aria-expanded', String(!!html)); inp.removeAttribute('aria-activedescendant'); $$('a', box).forEach((a, i) => { a.id = id + '-' + i; a.setAttribute('role', 'option'); a.tabIndex = -1; }); };
  const close = () => open('');
  const go = q => '/market?q=' + encodeURIComponent(q);
  const row = (href, left, name, sub = '', end = '') => `<a href="${esc(href)}"><span class="sg-i">${left}</span><span class="grow col" style="gap:0;min-width:0"><b class="clamp1">${esc(name)}</b>${sub ? `<span class="tiny muted clamp1">${esc(sub)}</span>` : ''}</span>${end}</a>`;
  const empty = async () => {
    const r = lastQ.all(), cs = (await loadCats().catch(() => [])).slice(0, 8);
    if (inp.value.trim() || document.activeElement !== inp) return;
    open(`${r.length ? `<div class="sg-h"><span>بحثت عنه قبل</span><button type="button" class="link small" data-clr>مسح</button></div>${r.map(q => row(go(q), ic('clock', 17), q)).join('')}` : ''}${cs.length ? `<div class="sg-h"><span>الأقسام</span></div><div class="sg-c">${cs.map(c => `<a class="chip" href="/market?cat=${esc(c.slug)}">${esc(c.name)}</a>`).join('')}</div>` : ''}`);
    const c = $('[data-clr]', box); if (c) c.onclick = () => { lastQ.clear(); inp.focus(); empty(); };
  };
  const draw = (q, d) => {
    const P = d.products || [], S = d.stores || [], C = d.cats || [];
    if (!P.length && !S.length && !C.length) return open(`<div class="sg-n">ما لقينا "${esc(q)}". جرّب كلمة أقصر أو <a href="/market">تصفح السوق</a>.</div>`);
    open(`${C.map(c => row('/market?cat=' + c.slug, ic(CAT_ICONS[c.slug] || 'grid', 18), c.name, 'قسم')).join('')}${S.map(s => row('/store/' + encodeURIComponent(s.slug), s.logo ? `<img src="${esc(thumb(s.logo))}" alt="">` : ic('store', 18), s.name, 'متجر')).join('')}${P.length ? `${d.near ? '<div class="sg-h"><span>أقرب شي لبحثك</span></div>' : ''}${P.map(p => row('/product/' + p.id, p.img ? `<img src="${esc(thumb(p.img))}" alt="">` : ic('box', 18), p.name, p.store, p.price != null ? `<span class="num small">${money(p.price)}</span>` : '')).join('')}` : ''}${d.n > P.length ? `<a class="sg-all" href="${esc(go(q))}">اعرض كل النتائج (${d.n})</a>` : ''}`);
  };
  const ask = async () => {
    const q = inp.value.trim(), my = ++run;
    if (!q) return empty();
    if (normAr(q).length < 2 || !CONFIGURED) return close();
    let d = memo[q];
    if (!d) { const r = await sb.rpc('search_suggest', { p_q: q }, { get: true }); if (r.error) return; d = memo[q] = r.data || {}; }
    if (my === run && document.activeElement === inp) draw(q, d);
  };
  inp.addEventListener('input', () => { clearTimeout(t); t = setTimeout(ask, 180); });
  inp.addEventListener('focus', ask);
  inp.addEventListener('keydown', e => {
    const as = $$('a', box);
    if (e.key === 'Escape') { if (!box.hidden) { e.preventDefault(); close(); } return; }
    if ((e.key === 'ArrowDown' || e.key === 'ArrowUp') && as.length) { e.preventDefault(); cur = (cur + (e.key === 'ArrowDown' ? 1 : -1) + as.length) % as.length; as.forEach((a, i) => { a.classList.toggle('on', i === cur); a.setAttribute('aria-selected', String(i === cur)); }); inp.setAttribute('aria-activedescendant', as[cur].id); as[cur].scrollIntoView({ block: 'nearest' }); }
    if (e.key === 'Enter' && cur >= 0 && as[cur]) { e.preventDefault(); as[cur].click(); }
  });
  box.addEventListener('mousedown', e => { if (!e.target.closest('input')) e.preventDefault(); }); // ما يضيع التركيز قبل الضغطة
  box.addEventListener('click', e => { if (e.target.closest('a')) lastQ.add(inp.value); });
  form.addEventListener('submit', e => { if (!inp.value.trim()) { e.preventDefault(); location.href = '/market'; return; } lastQ.add(inp.value); });
  document.addEventListener('pointerdown', e => { if (!form.contains(e.target)) close(); });
  form.addEventListener('focusout', e => { if (e.relatedTarget && !form.contains(e.relatedTarget)) close(); });
}

// ---------- الهيدر والفوتر والشريط السفلي ----------
export function brand(sub = '') {
  return `<a class="logo" href="/" aria-label="سوق المشاريع، الرئيسية"><img src="assets/img/logo-w.webp" alt="سوق المشاريع" width="62" height="44">${sub ? `<span class="logo-sub md-up">${esc(sub)}</span>` : ''}</a>`;
}
export function chrome({ active = '', tab = '', search = true, bottom = true, ad = false } = {}) {
  const a = (k, l, h) => `<a href="${h}"${k === active ? ' class="on" aria-current="page"' : ''}>${l}</a>`;
  const q = esc(qs('q') || '');
  const hdr = document.createElement('header'); hdr.className = 'hdr';
  hdr.innerHTML = `<div class="wrap"><div class="hdr-in">
${brand()}
<nav class="nav md-up" aria-label="القائمة الرئيسية">${a('market', 'السوق', '/market')}${a('offers', 'العروض', '/market?f=offers')}${a('blog', 'المدونة', '/blog')}</nav>
<span class="grow"></span>
<form class="hsearch hsearch-d lg-up" action="/market" role="search">${ic('search', 18)}<label class="sr" for="hq">ابحث</label><input id="hq" name="q" value="${q}" placeholder="ابحث عن منتج أو متجر أو قسم" enterkeyhint="search"></form>
<a href="/favorites" class="ibtn md-up" aria-label="المفضلة">${ic('heart')}<span class="cnt" data-fav-count></span></a>
<a href="/orders" class="ibtn md-up" aria-label="طلباتي">${ic('orders')}</a>
<a href="/cart" class="ibtn md-up" aria-label="السلة">${ic('cart')}<span class="cnt" data-cart-count></span></a>
${langBtn()}
<a class="acct" href="/login" data-acct>${ic('user', 18)}<span>دخول</span></a>
</div>${search ? `<form class="lt-lg" action="/market" role="search" style="padding-bottom:12px"><div class="hsearch grow">${ic('search', 18)}<label class="sr" for="hq2">ابحث</label><input id="hq2" name="q" value="${q}" placeholder="ابحث عن منتج أو متجر أو قسم" enterkeyhint="search"></div></form>` : ''}</div>`;
  document.body.prepend(hdr);
  $$('form[role=search]', hdr).forEach(bindSearch);

  const ftr = document.createElement('footer'); ftr.className = 'ftr';
  ftr.innerHTML = `<div class="wrap ftr-in"><div class="ftr-g">
<div class="ftr-brand"><img src="assets/img/logo-w.webp" alt="سوق المشاريع" width="84" height="60"><span class="ftr-tag">سوق للمشاريع المنزلية في الإمارات: تطلب من صاحب المشروع مباشرة، وتتابع طلبك خطوة بخطوة.</span></div>
<nav class="ftr-col" aria-label="للعملاء"><strong>للعملاء</strong><a class="md-up" href="/market">السوق</a><a href="/market?f=offers">العروض</a><a class="md-up" href="/orders">طلباتي</a><a href="/guide?to=order">كيف تطلب؟</a></nav>
<nav class="ftr-col" aria-label="لأصحاب المشاريع"><strong>لأصحاب المشاريع</strong><a href="/merchants">افتح متجرك</a><a href="/post/home-business-licenses-uae">دليل التراخيص</a><a href="/login">دخول لوحة المتجر</a><a href="/partners?to=join">انضم كشريك</a></nav>
<nav class="ftr-col" aria-label="عن المنصة"><strong>عن المنصة</strong><a href="/blog">المدونة</a><a href="/guide?to=about">من نحن</a><a href="${waLink(SUPPORT_WHATSAPP)}" target="_blank" rel="noopener">تواصل معنا</a><a href="#feedback" data-feedback>شكوى أو اقتراح</a></nav>
</div>
<div class="ftr-bot"><span>© ${new Date().getFullYear()} سوق المشاريع</span><span class="ftr-legal"><a href="/terms">الشروط</a><i>·</i><a href="/privacy">الخصوصية</a></span><span class="ftr-ver">نسخة تجريبية</span></div></div>`;
  document.body.appendChild(ftr);

  if (bottom) {
    const t = (k, l, h, i, x = '') => `<a href="${h}"${k === tab ? ' class="on" aria-current="page"' : ''}>${ic(i, 22)}${x}${l}</a>`;
    const bn = document.createElement('nav'); bn.className = 'botnav'; bn.setAttribute('aria-label', 'التنقل');
    bn.innerHTML = t('home', 'الرئيسية', '/', 'home') + t('market', 'الأقسام', '/market', 'grid') + t('fav', 'المفضلة', '/favorites', 'heart', '<span class="cnt" data-fav-count></span>') + t('cart', 'السلة', '/cart', 'cart', '<span class="cnt" data-cart-count></span>') + t('orders', 'طلباتي', '/orders', 'orders');
    document.body.appendChild(bn); document.body.classList.add('has-bn');
  }
  updateCounts();
  if (!CONFIGURED) {
    const w = document.createElement('div'); w.className = 'wrap'; w.style.paddingTop = '12px';
    w.innerHTML = '<div class="note n-warn">الموقع غير مربوط بقاعدة البيانات. افتح <b>assets/js/config.js</b> وحط رابط Supabase والمفتاح العام.</div>';
    hdr.after(w);
  }
  // الإعلانات ثقيلة (أثقل من الموقع كله)، فتنزل مع أول لمسة أو بعد 6 ثواني
  if (ad) { const go = () => { EV.forEach(e => removeEventListener(e, go)); ads(); }, EV = ['scroll', 'pointerdown', 'keydown']; later(() => EV.forEach(e => addEventListener(e, go, { passive: true })), 1500); later(go, 6000); }
  myRole().then(r => {
    if (!r) return;
    $$('[data-auth]').forEach(e => e.hidden = false);
    $$('[data-acct]').forEach(e => { e.href = homeFor(r); e.querySelector('span').textContent = r.admin ? 'الإدارة' : r.store ? 'لوحة متجري' : r.partner ? 'لوحة الشريك' : 'حسابي'; });
    fav.sync(r.uid);
  }).catch(() => {});
  window.addEventListener('storage', updateCounts);
}

// ---------- بطاقات ----------
export function levelBadge(l) { const x = LEVELS[l]; return x && l !== 'new' ? `<span class="badge ${x[1]}">${l === 'star' ? ic('star', 12, 'fill="currentColor"') : ''}${x[0]}</span>` : ''; }
export const licBadge = on => on ? `<span class="badge b-lic">${ic('shield', 13)} مرخص</span>` : '';
export function stars(r, size = 14) { const v = Math.round(Number(r) || 0); return `<span class="stars" role="img" aria-label="${r} من 5">${[1, 2, 3, 4, 5].map(i => ic('star', size, i <= v ? 'fill="currentColor"' : '')).join('')}</span>`; }

export function storeCard(s, { sizes } = {}) {
  const lic = s.license_status === 'approved';
  const cat = catName(s.category);
  return `<a class="card scard" href="/store/${encodeURIComponent(s.slug)}">
<div class="cv">${s.cover_url ? img(s.cover_url, '', { small: true }) : `<div class="ph" style="background:${tint(s.id)}"></div>`}
<div class="tags">${s.is_featured ? '<span class="badge b-feat">مميز</span>' : ''}${s.mode === 'closed' ? '<span class="badge b-bad">مغلق مؤقتاً</span>' : ''}</div></div>
<div class="bd"><span class="lg">${s.logo_url ? `<img src="${esc(s.logo_url)}" alt="" loading="lazy">` : initial(s.name)}</span>
<strong class="clamp1" style="font-size:15px">${esc(s.name)}</strong><span class="small muted clamp1">${esc(s.emirate)}${cat ? ' · ' + esc(cat) : ''}</span>
<span class="row" style="gap:4px;flex-wrap:wrap;margin-top:4px">${licBadge(lic)}${levelBadge(s.level)}${s.rating ? `<span class="badge b-gold">${ic('star', 12, 'fill="currentColor"')} ${s.rating}</span>` : ''}${!lic && !s.rating && s.level === 'new' ? '<span class="badge b-new">جديد</span>' : ''}</span></div></a>`;
}
// العرض: عليه خصم، أو المتجر حطه في قسم العروض (هدية، باقة…)
export const isOffer = p => (p.old_price && p.price && p.old_price > p.price) || /^((ال)?عرو?ض|offers?)$/i.test((p.section || '').trim());
// بطاقة منتج من browse_products
export function prodCard(p, { sizes = '(min-width:1100px) 22vw, (min-width:700px) 33vw, 50vw', showStore = true, eager = false } = {}) {
  const s = p.store || {};
  const off = p.old_price && p.price && p.old_price > p.price ? Math.round((1 - p.price / p.old_price) * 100) : 0;
  const needsOpt = (p.option_values || []).length > 0;
  const soldOut = p.stock === 0 || p.available === false;
  return `<article class="card pcard">
<a class="im" href="${productUrl(p.id)}" aria-label="${esc(p.name)}">${p.img ? img(p.img, p.name, { small: true, eager }) : `<span class="ph" style="background:${tint(s.id)}">${initial(p.name)}</span>`}</a>
${favBtn('product', p.id, p.name)}
<div class="ptags">${off ? `<span class="badge b-gold">خصم ${off}%</span>` : isOffer(p) ? `<span class="badge b-gold">${ic('gift', 12)} عرض</span>` : ''}${p.prep_days > 0 ? `<span class="badge b-gold">${ic('clock', 12)} طلب مسبق</span>` : s.mode !== 'closed' && !soldOut ? (dayFull(s) ? '<span class="badge b-warn">اكتملت طلبات اليوم</span>' : '<span class="badge b-ok">متوفر اليوم</span>') : ''}</div>
${soldOut ? '<span class="soldout">نفدت الكمية</span>' : ''}
<div class="bd"><a href="${productUrl(p.id)}" class="nm clamp2">${esc(p.name)}</a>
${showStore ? `<a href="/store/${encodeURIComponent(s.slug)}" class="tiny muted clamp1" style="text-decoration:none">${esc(s.name)} · ${esc(s.emirate)}</a>` : ''}
<div class="row between" style="margin-top:auto;gap:6px"><span><span class="price">${p.price != null ? priceHtml(p) : '<span class="small">اسأل عن السعر</span>'}</span>${off ? ` <span class="oldp">${money(p.old_price)}</span>` : ''}</span>
${s.mode === 'closed' || soldOut ? '' : needsOpt ? `<a class="addb" href="${productUrl(p.id)}" aria-label="اختر نوع ${esc(p.name)}">${ic('plus', 18)}</a>` : `<button class="addb" data-add="${p.id}" aria-label="أضف ${esc(p.name)} للسلة">${ic('plus', 18)}</button>`}</div></div></article>`;
}
// يختار أولوية الصورة حسب ترتيب البطاقة في الشاشة
export const prio = i => i < 4 ? 2 : i < 8 ? 1 : 0;
export const skelCards = n => Array.from({ length: n }, () => '<div class="card pcard" aria-hidden="true"><div class="im sk"></div><div class="bd sk-b"><i class="sk"></i><i class="sk"></i><i class="sk"></i></div></div>').join('');
// لمس منتج: نحفظ صورته المصغرة عشان تطلع فوراً في صفحته، ونبدأ ننزل الكبيرة قبل ما تفتح
document.addEventListener('pointerdown', e => {
  const a = e.target.closest?.('.pcard a[href^="/product/"]'), im = a && a.closest('.pcard').querySelector('.im img'); if (!im) return;
  const t = im.getAttribute('src'), id = a.getAttribute('href').split('/')[2];
  try { sessionStorage.setItem('sq_pv', JSON.stringify({ id, t })); } catch { }
  new Image().src = t.replace(/_t(\.\w+)(\?.*)?$/, '$1');
}, { passive: true });
export function bindAdds(root, list) {
  $$('[data-add]', root).forEach(b => b.onclick = () => {
    const p = list.find(x => x.id === b.dataset.add); if (!p) return;
    cart.add(p, p.store, 1, null); toast('انضاف للسلة');
  });
  bindFavs(root);
}
const TINTS = ['#E9F2EC', '#F4EBD9', '#EAEFF4', '#F3E6E1', '#ECEAF3', '#E6F0EE'];
export const tint = id => TINTS[Number(id || 0) % TINTS.length];

// ---------- التصنيفات ----------
let CATS = null, CATP = null;
try { const c = JSON.parse(localStorage.getItem('sq_cats3') || 'null'); if (c && Date.now() - c.at < 6 * 36e5) CATS = c.d; } catch { }
export const setCats = c => { if (c?.length) { CATS = c; try { localStorage.setItem('sq_cats3', JSON.stringify({ at: Date.now(), d: c })); } catch { } } };
export const catName = slug => (CATS || []).find(c => c.slug === slug)?.name || '';
export async function loadCats() {
  if (CATS) return CATS;
  CATP ||= sb.from('categories').select('slug,name,sort').order('sort').then(({ data }) => { CATP = null; if (data?.length) setCats(data); return data || []; });
  return CATP;
}

export const STORE_PUBLIC = 'id,slug,name,tagline,category,emirate,area,logo_url,cover_url,mode,license_status,is_featured,plan,level,rating_sum,rating_count,orders_done,created_at';
export const withRating = s => s && ({ ...s, rating: s.rating_count ? Math.round(s.rating_sum / s.rating_count * 10) / 10 : null });

// ---------- نص المقالات: ماركداون مبسط وآمن ----------
export function md(src) {
  const inline = t => esc(t)
    .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
    .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, (m, a, h) => `<a href="${h}" target="_blank" rel="noopener nofollow">${a}</a>`);
  const L = String(src || '').replace(/\r/g, '').split('\n');
  const out = []; let i = 0;
  const take = re => { const g = []; while (i < L.length && re.test(L[i].trim())) g.push(L[i++].trim()); return g; };
  while (i < L.length) {
    const t = L[i].trim();
    if (!t) { i++; continue; }
    if (t.startsWith('### ')) { out.push(`<h3 class="h3">${inline(t.slice(4))}</h3>`); i++; continue; }
    if (t.startsWith('## ')) { out.push(`<h2 class="h2" style="font-size:20px">${inline(t.slice(3))}</h2>`); i++; continue; }
    if (t.startsWith('# ')) { out.push(`<h2 class="h2">${inline(t.slice(2))}</h2>`); i++; continue; }
    if (t.startsWith('|')) {
      const rows = take(/^\|/).filter(l => !/^\|[\s:|-]+\|?$/.test(l)).map(l => l.replace(/^\||\|$/g, '').split('|').map(c => c.trim()));
      const [h, ...r] = rows;
      out.push(`<div class="tscroll" style="margin:10px 0;border:1px solid var(--line);border-radius:12px"><table class="tbl"><thead><tr>${h.map(c => `<th>${inline(c)}</th>`).join('')}</tr></thead><tbody>${r.map(x => `<tr>${x.map(c => `<td>${inline(c)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`);
      continue;
    }
    if (/^[-•*]\s/.test(t)) { out.push(`<ul>${take(/^[-•*]\s/).map(l => `<li>${inline(l.replace(/^[-•*]\s/, ''))}</li>`).join('')}</ul>`); continue; }
    if (/^\d+[.)]\s/.test(t)) { out.push(`<ol>${take(/^\d+[.)]\s/).map(l => `<li>${inline(l.replace(/^\d+[.)]\s/, ''))}</li>`).join('')}</ol>`); continue; }
    if (/^>\s?/.test(t)) { out.push(`<blockquote class="note n-gold">${take(/^>/).map(l => inline(l.replace(/^>\s?/, ''))).join('<br>')}</blockquote>`); continue; }
    const p = []; while (i < L.length && L[i].trim() && !/^(#{1,3} |\||[-•*]\s|\d+[.)]\s|>)/.test(L[i].trim())) p.push(L[i++].trim());
    out.push(`<p>${p.map(inline).join('<br>')}</p>`);
  }
  return out.join('');
}

export function skel(n = 4, h = 220) { return Array.from({ length: n }, () => `<div class="sk" style="height:${h}px"></div>`).join(''); }
export function setTitle(t) { document.title = t ? `${t} · سوق المشاريع` : 'سوق المشاريع'; }

// شكوى أو اقتراح عام (بدون دخول)
export function feedbackSheet() {
  const s = sheet('شكوى أو اقتراح', `<form class="col" id="fbf" novalidate style="gap:12px">
<fieldset style="border:0;margin:0;padding:0"><legend class="label">وش تبي ترسل؟</legend><div class="g sm-2" style="gap:8px">
<label class="choice"><input type="radio" name="fbk" value="other" checked><span>شكوى أو مشكلة</span></label>
<label class="choice"><input type="radio" name="fbk" value="suggestion"><span>اقتراح أو فكرة</span></label></div></fieldset>
<div class="field"><label class="label" for="fbd">اكتب لنا</label><textarea class="textarea" id="fbd" maxlength="1000" required placeholder="وش صار؟ أو وش تقترح؟ إذا عن متجر أو طلب، اذكر اسمه أو رقمه"></textarea></div>
<div class="field"><label class="label" for="fbc">جوالك أو إيميلك <span class="tiny muted" style="font-weight:400">(اختياري، عشان نرد عليك)</span></label><input class="input" id="fbc" maxlength="80" dir="ltr" style="text-align:right"></div>
<div class="err" id="fbe" role="alert"></div><button class="btn btn-p">أرسل</button></form>`);
  $('#fbf', s.body).onsubmit = async e => {
    e.preventDefault(); const d = $('#fbd', s.body).value.trim();
    if (d.length < 5) return $('#fbe', s.body).textContent = 'اكتب التفاصيل';
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('submit_report', { p_store: null, p_reason: $('[name=fbk]:checked', s.body).value, p_details: `[${location.pathname.split('/').pop() || '/'}] ` + d, p_contact: $('#fbc', s.body).value.trim() || null, p_visitor: visitor() });
    busy(b, false); if (error) return $('#fbe', s.body).textContent = errMsg(error);
    s.close(); toast('وصلتنا رسالتك، شكراً لك');
  };
}
document.addEventListener('click', e => { const a = e.target.closest?.('[data-feedback]'); if (a) { e.preventDefault(); feedbackSheet(); } });

// ---------- روابط بدون # ----------
// صفحات اللوحات: /dashboard/orders و /admin/stores (الـ # القديمة تتحول تلقائياً)
export function viewRouter(base, views, onRoute) {
  const cur = () => { const k = location.pathname.split('/')[2] || ''; return views[k] ? k : 'home'; };
  const h = location.hash.slice(1) || new URLSearchParams(location.search).get('v');
  if (h && views[h]) { const q = new URLSearchParams(location.search); q.delete('v'); history.replaceState(null, '', `/${base}${h === 'home' ? '' : '/' + h}${q.toString() ? '?' + q : ''}`); }
  const keep = () => { const q = new URLSearchParams(location.search); ['v', 'welcome', 'to', 't'].forEach(x => q.delete(x)); return q.toString() ? '?' + q : ''; };
  window.VIEW_NAV = k => { if (!views[k]) return false; if (k !== cur()) history.pushState(null, '', `/${base}${k === 'home' ? '' : '/' + k}${keep()}`); onRoute(); return true; };
  addEventListener('popstate', onRoute);
  addEventListener('hashchange', () => { const k = location.hash.slice(1); if (views[k]) { history.replaceState(null, '', `/${base}${k === 'home' ? '' : '/' + k}`); onRoute(); } });
  return cur;
}
// روابط الصفحة نفسها (#قسم): نمرر بدون ما يتغير الرابط
document.addEventListener('click', e => {
  const a = e.target.closest?.('a[href^="#"]');
  if (!a || e.defaultPrevented || a.hasAttribute('data-feedback') || e.ctrlKey || e.metaKey) return;
  const id = decodeURIComponent(a.getAttribute('href').slice(1));
  e.preventDefault();
  if (!id) return;
  if (window.VIEW_NAV && window.VIEW_NAV(id)) return;
  const t = document.getElementById(id); if (t) { t.scrollIntoView({ behavior: 'smooth', block: 'start' }); if (id === 'app') t.focus({ preventScroll: true }); }
});
// ?to=قسم: ننزل له لما يطلع في الصفحة
{
  const to = new URLSearchParams(location.search).get('to');
  if (to) { let k = 0; const t = setInterval(() => { const el = document.getElementById(to); if (el || ++k > 50) { clearInterval(t); el?.scrollIntoView({ block: 'start' }); } }, 100); }
}

// ---------- التنبيهات على الجوال ----------
const b64u = s => { const p = '='.repeat((4 - s.length % 4) % 4), r = atob((s + p).replace(/-/g, '+').replace(/_/g, '/')); return Uint8Array.from(r, c => c.charCodeAt(0)); };
export const PUSH = {
  ios: () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1),
  // آيفون: التنبيهات تحتاج iOS 16.4 أو أحدث (آيفون 8 وفوق)
  iosOld: () => { const m = navigator.userAgent.match(/OS (\d+)_(\d+)/); return PUSH.ios() && !!m && (+m[1] * 100 + +m[2]) < 1604; },
  app: () => matchMedia('(display-mode: standalone)').matches || navigator.standalone === true,
  can: () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window,
  async reg() { return navigator.serviceWorker.register('/sw.js', { scope: '/' }); },
  async sub() { if (!PUSH.can()) return null; const r = await navigator.serviceWorker.getRegistration('/'); return r ? r.pushManager.getSubscription() : null; },
  // on | off | blocked | old (آيفون نظامه قديم) | install (آيفون لازم ينزّل الموقع) | none (الجهاز ما يدعم) | soon (المفتاح ما انحط)
  async state() {
    if (!CFG.VAPID_PUBLIC) return 'soon';
    if (PUSH.iosOld()) return 'old';
    if (!PUSH.can()) return PUSH.ios() && !PUSH.app() ? 'install' : 'none';
    if (Notification.permission === 'denied') return 'blocked';
    return (await PUSH.sub()) ? 'on' : 'off';
  },
  // كل خطوة لها وقت، وإذا وقفت نعرف وين ونسجلها عشان نصلحها
  async step(name, p, ms = 15000) {
    let t; try { return await Promise.race([p, new Promise((_, no) => { t = setTimeout(() => no(new Error('timeout')), ms); })]); }
    catch (e) { if (!e.step) { e.step = name; } throw e; } finally { clearTimeout(t); }
  },
  async on(orderToken = null) {
    try { await PUSH.join(orderToken); try { localStorage.setItem('sq_push', String(Date.now())); } catch { } }
    catch (e) {
      if (!/push_(blocked|dismissed)/.test(e.message)) sb.rpc('push_fail', { p_step: e.step || '', p_error: `${e.name || ''}: ${e.message || e}`.slice(0, 200), p_ua: navigator.userAgent.slice(0, 200) + (PUSH.app() ? ' [app]' : '') }).then(() => { }, () => { });
      throw e;
    }
  },
  // وصف المشكلة بكلام مفهوم
  say(e) {
    if (e.message === 'push_blocked') return PUSH.ios() ? 'التنبيهات مرفوضة. الإعدادات › الإشعارات › سوق المشاريع › السماح بالإشعارات' : 'رفضت التنبيهات من المتصفح';
    if (e.message === 'push_dismissed') return 'ما اخترت "سماح"، اضغط مرة ثانية واختره';
    const w = { sw: 'تجهيز الموقع على الجوال', key: 'التسجيل عند شركة الجوال', save: 'حفظ جهازك عندنا' }[e.step];
    return w ? `وقف التفعيل عند: ${w} (${e.message === 'timeout' ? 'ما رد' : String(e.message || e.name).slice(0, 90)})` : errMsg(e);
  },
  async join(orderToken) {
    const perm = await Notification.requestPermission();
    if (perm !== 'granted') throw new Error(perm === 'denied' ? 'push_blocked' : 'push_dismissed');
    const r = await PUSH.step('sw', PUSH.reg());
    if (!r.active) await PUSH.step('sw', navigator.serviceWorker.ready);
    const key = b64u(CFG.VAPID_PUBLIC); let s = await PUSH.step('key', r.pushManager.getSubscription());
    // اشتراك قديم بمفتاح ثاني: ما توصله التنبيهات، فنجدده
    const old = s?.options?.applicationServerKey && new Uint8Array(s.options.applicationServerKey);
    if (old && (old.length !== key.length || old.some((x, i) => x !== key[i]))) { await s.unsubscribe(); s = null; }
    s ||= await PUSH.step('key', r.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key }), 25000);
    const j = s.toJSON();
    const { error } = await PUSH.step('save', sb.rpc('save_push', { p_endpoint: j.endpoint, p_p256dh: j.keys.p256dh, p_auth: j.keys.auth, p_order_token: orderToken }));
    if (error) throw Object.assign(new Error(error.message), { step: 'save' });
    if (LANG !== 'ar') await sb.rpc('push_lang', { p_endpoint: j.endpoint, p_lang: LANG });
  },
  // الجوال ممكن يغيّر رقم الجهاز أو يشيله بروحه: نتأكد مرة في اليوم إنه للحين مسجل عندنا
  async keep() {
    try {
      const at = +localStorage.getItem('sq_push') || 0;
      if (!CFG.VAPID_PUBLIC || !PUSH.can() || Notification.permission !== 'granted') return;
      const s = await PUSH.sub(); if (at ? (s && Date.now() - at < 864e5) : !s) return;
      await PUSH.on();
    } catch { }
  },
  // نرسل تجربة ونقول وين وقفت بالضبط
  async test() {
    const s = await PUSH.sub(); if (!s) return ['bad', 'هذا الجهاز ما هو مفعّل. اضغط "أوقف التنبيه" وفعّله من جديد.'];
    await PUSH.on(); // يجدد الاشتراك ويربطه بحسابك
    const { error } = await sb.rpc('test_push'); if (error) return ['bad', errMsg(error)];
    let c = null;
    for (let i = 0; i < 9; i++) { await new Promise(r => setTimeout(r, 1300)); const r = await sb.rpc('push_check'); if (r.error) return ['info', 'أرسلنا التجربة. إذا ما وصلت خلال دقيقة، شوف الملاحظات تحت.']; c = r.data; if (c.status || (c.error && c.error !== 'net')) break; }
    let b = {}; try { b = JSON.parse(c.body || '{}'); } catch { }
    if (c.status === 200 && b.sent > 0) return ['ok', `انرسل التنبيه إلى ${b.sent === 1 ? 'جهازك' : b.sent + ' أجهزة'} ✓ وصلك؟`];
    if (c.status === 200 && b.failed > 0) return ['bad', `شركة الجوال رفضت التنبيه${b.why ? ` (${b.why})` : ''}. الأغلب إن مفتاحين التنبيه في Supabase ما هم نفس مفتاح الموقع.`, 1];
    if (c.status === 200) return c.taken ? ['info', 'انرسل مع دفعة ثانية. إذا ما وصل خلال دقيقة، جرّب مرة ثانية.'] : ['bad', 'ما فيه جهاز مسجل على حسابك. أوقف التنبيه وفعّله من جديد.'];
    if (c.status === 401) return ['bad', 'دالة التنبيهات رفضت الطلب (401).', 1];
    if (c.status === 404) return ['bad', 'دالة التنبيهات (push) ما هي موجودة في Supabase (404).', 1];
    if (c.status >= 500) return ['bad', `دالة التنبيهات ما اشتغلت (${c.status}). الأغلب إن مفاتيح VAPID ناقصة في Supabase.`, 1];
    if (!c.kicked) return ['bad', 'قاعدة البيانات ما نادت دالة التنبيهات. الأغلب إن إضافة pg_net مقفلة.', 1];
    return ['info', 'انرسل الطلب وما رجع الرد للحين. إذا ما وصل خلال دقيقة، جرّب مرة ثانية.'];
  },
  async off() { try { localStorage.removeItem('sq_push'); } catch { } const s = await PUSH.sub(); if (!s) return; await sb.rpc('drop_push', { p_endpoint: s.endpoint }); await s.unsubscribe(); }
};
// الموقع مفتوح من داخل تطبيق (انستقرام، سناب…): Google يمنع الدخول من هني، فنقول له يفتح المتصفح
export const IN_APP = /FBAN|FBAV|Instagram|Line\/|Snapchat|TikTok|musical_ly|BytedanceWebview|; wv\)/i.test(navigator.userAgent);
export const inAppNote = () => IN_APP ? `<div class="note n-warn small" style="line-height:1.9">أنت فاتح الموقع من داخل تطبيق، والدخول بـ Google ما يشتغل من هني. اضغط <b>⋯</b> فوق واختر <b>فتح في المتصفح</b>، أو كمّل بالإيميل تحت.<button type="button" class="btn btn-l btn-sm" style="margin-top:8px" onclick="navigator.clipboard.writeText(location.href).then(()=>{this.textContent='انتسخ ✓ الصقه في Safari أو Chrome'},()=>{})">انسخ رابط الصفحة</button></div>` : '';
// بطاقة التفعيل: للمتجر والمشرف والعميل المسجل
export async function pushCard(el, { title = 'تنبيه الطلبات على جوالك', why = 'يوصلك إشعار أول ما يجيك طلب، حتى لو الموقع مسكّر', test = true } = {}) {
  if (!el) return;
  await PUSH.keep();
  const st = await PUSH.state();
  if (st === 'soon') { el.hidden = true; return; }
  const ua = navigator.userAgent, inApp = /FBAN|FBAV|Instagram|Line\/|Snapchat|TikTok|musical_ly|WhatsApp/i.test(ua), v26 = +((ua.match(/Version\/(\d+)/) || [])[1] || 0) >= 26;
  const steps = `${inApp ? '<div class="note n-warn small">أنت فاتح الموقع من داخل تطبيق. افتحه من <b>Safari</b> أول.</div>' : ''}<ol class="small" style="margin:6px 0 0;padding-inline-start:20px;line-height:2.1">
    <li>من <b>Safari</b>، اضغط ${v26 ? '<b>⋯</b> وبعدها ' : ''}<b>مشاركة</b> ${ic('share', 14)}</li><li>اختر <b>إضافة إلى الشاشة الرئيسية</b>، وإذا طلع لك خيار <b>فتح كتطبيق ويب</b> خله مفتوح</li><li>سكّر Safari وافتح <b>سوق المشاريع</b> من الأيقونة الجديدة</li><li>ادخل بحسابك، وارجع لهذي البطاقة واضغط <b>فعّل التنبيه</b> › <b>سماح</b></li></ol>
    <div class="note n-info small" style="line-height:1.9">عندك أيقونة قديمة للموقع وتفتح في Safari؟ احذفها وأضفها من جديد.</div>`;
  const body = {
    on: `<span class="badge b-ok">${ic('check', 12)} مفعّل على هذا الجهاز</span><div class="row wrapx" style="gap:8px;margin-top:8px">${test ? '<button class="btn btn-l btn-sm" id="pTest">جرّب التنبيه</button>' : ''}<button class="btn btn-ghost btn-sm" id="pOff">أوقف التنبيه</button></div><div id="pRes" role="status"></div>`,
    off: `<p class="small muted" style="margin:0">${why}</p><button class="btn btn-p" id="pOn" style="margin-top:8px">${ic('bell', 16)} فعّل التنبيه</button><div id="pRes" role="status"></div>`,
    blocked: `<p class="small" style="margin:0;line-height:1.9">${PUSH.ios() ? 'التنبيهات مقفلة. افتح <b>الإعدادات › الإشعارات › سوق المشاريع</b> وشغّل السماح بالإشعارات، وارجع افتح الموقع من الأيقونة.' : 'التنبيهات مقفلة من المتصفح. افتح إعدادات الموقع في المتصفح (القفل جنب الرابط) › الإشعارات › سماح، وبعدها حدّث الصفحة.'}</p>`,
    install: `<p class="small muted" style="margin:0">${why}. في الآيفون لازم تضيف الموقع للشاشة الرئيسية أول:</p>${steps}`,
    old: `<p class="small" style="margin:0;line-height:1.8">جوالك يحتاج <b>iOS 16.4 أو أحدث</b> عشان التنبيهات (آيفون 8 وفوق). حدّث النظام إذا تقدر، أو فعّلها من جوال ثاني أو من Chrome في الكمبيوتر.</p>${/الطلبات|Order/.test(title) ? '<p class="small muted" style="margin:0;line-height:1.8">لين ذاك الوقت: إذا تأخرت على طلب 10 دقايق، العميل يرسل لك الطلب على الواتساب.</p>' : ''}`,
    none: `<p class="small muted" style="margin:0">هذا المتصفح ما يدعم التنبيهات. جرّب Chrome في أندرويد، أو Safari في الآيفون بعد ما تضيف الموقع للشاشة الرئيسية.</p>`
  }[st];
  el.hidden = false;
  el.innerHTML = `<div class="card pad col push-card" style="gap:6px;${st === 'off' ? 'border:2px solid var(--gold)' : ''}"><b class="h3">${ic('bell', 18)} ${title}</b>${body}</div>`;
  const again = () => pushCard(el, { title, why, test });
  const on = $('#pOn', el); if (on) on.onclick = async () => { busy(on, true); try { await PUSH.on(); toast('تفعّل التنبيه ✓'); } catch (e) { const m = PUSH.say(e); toast(m, true); await again(); const r = $('#pRes', el); if (r) r.innerHTML = `<div class="note n-bad small" style="margin-top:8px;line-height:1.9">${esc(m)}</div>`; return; } again(); };
  const off = $('#pOff', el); if (off) off.onclick = async () => { busy(off, true); await PUSH.off().catch(() => {}); toast('وقف التنبيه على هذا الجهاز'); again(); };
  const tt = $('#pTest', el); if (tt) tt.onclick = async () => {
    busy(tt, true); const [k, m, tech] = await PUSH.test().catch(e => ['bad', PUSH.say(e)]); busy(tt, false);
    const r = $('#pRes', el); if (!r) return;
    const help = PUSH.ios() ? `<ol style="margin:4px 0 0;padding-inline-start:20px;line-height:2"><li>الإعدادات › الإشعارات › <b>سوق المشاريع</b>: شغّل "السماح بالإشعارات" وشاشة القفل والأصوات، وخل التسليم <b>فوري</b> مو "ملخص مجدول"</li><li>تأكد إن "عدم الإزعاج" أو أي "تركيز" مطفي</li><li>اضغط <b>سجّل جهازي من جديد</b> وجرّب والموقع مسكّر</li><li>للحين؟ احذف أيقونة الموقع، وأضفها من Safari مرة ثانية، وأعد تشغيل الجوال</li></ol>`
      : 'تأكد إن إشعارات المتصفح مسموحة في إعدادات الجوال، و"عدم الإزعاج" مطفي.';
    r.innerHTML = `<div class="note n-${k} small col" style="gap:6px;margin-top:8px;line-height:1.9"><b>${esc(m)}</b>${tech ? '<span>هذا من إعداد الموقع مو من جوالك. صوّر الرسالة وأرسلها للدعم.</span>' : k === 'ok' ? '<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-pok>وصلني ✓</button><button class="btn btn-ghost btn-sm" data-pno>ما وصلني</button></div>' : ''}<div data-phelp ${k === 'ok' || tech ? 'hidden' : ''}>${help}<button class="btn btn-l btn-sm" data-pre style="margin-top:6px">سجّل جهازي من جديد</button></div></div>`;
    const q = s => r.querySelector(s);
    if (q('[data-pok]')) q('[data-pok]').onclick = () => { r.innerHTML = ''; toast('ممتاز، التنبيهات شغالة ✓'); };
    if (q('[data-pno]')) q('[data-pno]').onclick = () => { q('[data-phelp]').hidden = false; sb.rpc('push_fail', { p_step: 'show', p_error: 'انرسل وما طلع على الجوال', p_ua: navigator.userAgent.slice(0, 200) + (PUSH.app() ? ' [app]' : '') }).then(() => { }, () => { }); };
    if (q('[data-pre]')) q('[data-pre]').onclick = async e => { busy(e.target, true); try { await PUSH.off().catch(() => { }); await PUSH.on(); toast('انسجل جهازك من جديد ✓ جرّب التنبيه'); await again(); } catch (x) { busy(e.target, false); toast(PUSH.say(x), true); } };
  };
}
// صوت قصير للطلب الجديد (اللوحة مفتوحة)
export function ding() {
  try { const A = new (window.AudioContext || window.webkitAudioContext)(); [0, .18].forEach((t, i) => { const o = A.createOscillator(), g = A.createGain(); o.frequency.value = i ? 1175 : 880; o.connect(g); g.connect(A.destination); g.gain.setValueAtTime(.0001, A.currentTime + t); g.gain.exponentialRampToValueAtTime(.3, A.currentTime + t + .02); g.gain.exponentialRampToValueAtTime(.0001, A.currentTime + t + .3); o.start(A.currentTime + t); o.stop(A.currentTime + t + .32); }); } catch (_) { }
}

// ---------- التوصيل حسب الإمارة ----------
export const REGIONS = ['أبوظبي', 'العين', 'الغربية', 'دبي', 'الشارقة', 'عجمان', 'أم القيوين', 'رأس الخيمة', 'الفجيرة'];
// أبوظبي تنقسم لثلاث مناطق، والاسم الظاهر لكل منطقة
export const ABU = ['أبوظبي', 'العين', 'الغربية'];
export const regionName = r => r === 'الغربية' ? 'المنطقة الغربية' : r;
export const emirateOf = r => ABU.includes(r) ? 'أبوظبي' : r;
// رسوم إمارة: null = ما يوصل لها، 0 = مجاني
export function feeFor(s, region, total = 0) {
  if (!s.delivery_fees) return s.free_over != null && total >= s.free_over ? 0 : s.fee_amount;
  if (!region || !(region in s.delivery_fees)) return null;
  if (s.free_over != null && total >= s.free_over) return 0;
  return Number(s.delivery_fees[region] || 0);
}
// ---------- مواعيد التوصيل ----------
const listAr = a => a.length < 2 ? a.join('') : a.slice(0, -1).join('، ') + ' و' + a[a.length - 1];
export const regionsText = rs => rs.length === REGIONS.length ? 'جميع الإمارات' : REGIONS.filter(r => rs.includes(r)).map(regionName).join('، ');
export const daysText = d => !d?.length || d.length === 7 ? 'كل يوم' : listAr([6, 0, 1, 2, 3, 4, 5].filter(x => d.includes(x)).map(x => DAYS_AR[x]));
export const etaText = p => { const a = +p.a || 1, b = Math.max(a, +p.b || a); return a === b ? (a === 1 ? 'خلال يوم عمل' : a === 2 ? 'خلال يومين عمل' : `خلال ${a} أيام عمل`) : a === 1 && b === 2 ? 'خلال يوم إلى يومين عمل' : `خلال ${a} إلى ${b} ${b > 10 ? 'يوم' : 'أيام'} عمل`; };
export const slotText = p => p?.f && p?.t ? `${timeAr(p.f)} إلى ${timeAr(p.t)}` : '';
export const planText = p => !p ? '' : p.m === 'co' ? `عن طريق ${p.co || 'شركة توصيل'} · ${etaText(p)}` : [daysText(p.d), slotText(p)].filter(Boolean).join(' · ');
// المناطق اللي لها نفس السعر ونفس الموعد تصير بند واحد
export function deliveryGroups(s) {
  const m = new Map();
  REGIONS.filter(r => r in (s.delivery_fees || {})).forEach(r => {
    const fee = Number(s.delivery_fees[r]) || 0, plan = s.delivery_plan?.[r] || null, k = JSON.stringify([fee, plan && [plan.m, plan.d, plan.f, plan.t, plan.co, plan.a, plan.b]]);
    if (!m.has(k)) m.set(k, { fee, plan, regions: [] }); m.get(k).regions.push(r);
  });
  return [...m.values()].sort((a, b) => a.fee - b.fee);
}
// الأيام المتاحة لمنطقة (بتوقيت الإمارات)، نفس حسبة قاعدة البيانات
export function deliveryDates(s, region, prep = 0, max = 6) {
  const p = s.delivery_plan?.[region]; if (!p || p.m !== 'self') return [];
  const now = new Date(Date.now() + 4 * 3600e3), hm = now.toISOString().slice(11, 16), lead = s.delivery_lead || 0;
  const cut = s.delivery_cut || (lead === 0 ? p.t : null);
  const from = Math.max(lead + (cut && hm >= cut ? 1 : 0), prep), out = [];
  for (let i = from; i <= 60 && out.length < max; i++) {
    const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + i));
    if ((p.d || []).includes(d.getUTCDay()) && !(s.full_days || []).includes(d.toISOString().slice(0, 10))) out.push({ iso: d.toISOString().slice(0, 10), day: i === 0 ? 'اليوم' : i === 1 ? 'بكرة' : DAYS_AR[d.getUTCDay()], date: d.toLocaleDateString(DL, { day: 'numeric', month: 'long', timeZone: 'UTC' }) });
  }
  return out;
}
// متجر ما حدد أسعار التوصيل: التوصيل على حساب العميل. والاستلام يطلع إذا المتجر مشغّله، أو ما استلمه صاحبه للحين (نفس حسبة قاعدة البيانات)
export const dlvUnset = s => !!s && !s.delivery_fees && s.fee_amount == null && (s.delivers || !s.pickup);
export const canPickup = s => !!s && (s.pickup || (dlvUnset(s) && (s.claimed === false || !s.delivers)));
// الباقي على فاتورة: قاعدة البيانات تنقص المرتجع والمدفوع
export const invDue = v => Math.max(0, Math.round((v.due ?? v.total - v.paid) * 100) / 100);
export const canDeliver = s => !!s && (s.delivers || dlvUnset(s));
export const feeText = fee => fee == null ? 'على العميل' : fee > 0 ? money(fee) : 'مجاني';
export const dlvHead = s => { const p = canPickup(s), d = canDeliver(s); return [d ? 'truck' : 'store', d && p ? 'الاستلام والتوصيل' : d ? 'التوصيل' : 'الاستلام']; };
// الاستلام والتوصيل في سياسة المتجر
export function deliveryHtml(s) {
  const out = [];
  if (canPickup(s)) out.push(`<div class="dlv-h">${ic('store', 14)} استلام من الفرع${s.pickup_note ? `<span class="dlv-who">${esc(s.pickup_note)}</span>` : ''}</div>`);
  if (canDeliver(s)) {
    const g = deliveryGroups(s);
    const row = (fee, name, sub) => `<div class="dlv-r"><b class="num">${fee}</b><span>${name}${sub ? `<small>${sub}</small>` : ''}</span></div>`;
    const rows = g.length ? g.map(x => row(x.fee ? money(x.fee) : 'مجاني', esc(regionsText(x.regions)), esc(planText(x.plan)))).join('')
      : s.fee_amount != null ? row(s.fee_amount > 0 ? money(s.fee_amount) : 'مجاني', 'كل المناطق اللي نوصل لها') : row('على العميل', 'تتفق مع المتجر على السعر، أو ترسل سائق من عندك');
    const lead = g.some(x => x.plan?.m === 'self') && s.delivery_lead ? `اطلب قبل يوم التوصيل ${({ 1: 'بيوم واحد', 2: 'بيومين' })[s.delivery_lead] || `بـ ${s.delivery_lead} أيام`}${s.delivery_cut ? ' لين ' + timeAr(s.delivery_cut) : ''}` : '';
    out.push(`<div class="dlv-h">${ic('truck', 14)} توصيل</div><div class="dlv-t">${rows}</div>${s.free_over ? `<div class="dlv-x">${ic('gift', 14)} التوصيل مجاني للطلبات فوق ${money(s.free_over)}</div>` : ''}${lead ? `<div class="dlv-x">${ic('clock', 14)} ${lead}</div>` : ''}${s.delivery_note ? `<div class="dlv-x">${ic('edit', 14)} ${esc(s.delivery_note)}</div>` : ''}`);
  }
  if (!out.length) out.push('<div class="dlv-h">اسأل المتجر عن طريقة الاستلام</div>');
  return { html: `<div class="dlv">${out.join('')}</div>` };
}
// طرق الدفع عند المتجر: توضيح للعميل بس، والدفع يصير مع المتجر مو في الموقع
export const PAY = { cod: ['كاش', 'wallet', 'وقت الاستلام أو التوصيل'], transfer: ['تحويل بنكي', 'bank', 'ترسل رقم الحساب للعميل على الواتساب'], link: ['رابط دفع', 'link', 'ترسل له رابط يدفع منه بالبطاقة'], card: ['بطاقة عند الاستلام', 'card', 'عندك جهاز دفع'] };
export const payNames = s => (s?.pay_methods || []).filter(k => PAY[k]).map(k => PAY[k][0]);
export const payText = s => { const l = payNames(s); return l.length ? `${l.join('، ')}${s.pay_note ? `. ${s.pay_note}` : ''}. الدفع مع المتجر مباشرة، مو في الموقع.` : 'المتجر ما حدد طرق الدفع للحين، اسأله قبل ما تدفع. الدفع معه مباشرة، مو في الموقع.'; };
export const payChips = s => { const l = (s?.pay_methods || []).filter(k => PAY[k]); return l.length ? `<div class="row wrapx" style="gap:6px">${l.map(k => `<span class="badge b-new">${ic(PAY[k][1], 13)} ${PAY[k][0]}</span>`).join('')}</div>` : ''; };
// دليل الشركاء: "قريباً" لين تعتمد الإدارة أول شريك، وبعدها ينفتح بروحه
let PO; export const partnersOpen = () => PO ||= sb.rpc('partners_open').then(r => r.data === true, () => false);
export const SOON = '<span class="badge b-gold">قريباً</span>';
// بند الإرجاع كما يشوفه العميل: إرجاع السليم + إذا وصل فيه مشكلة، في بند واحد
export const returnText = s => (s.return_ok ? `يقبل المتجر إرجاع المنتج خلال ${countAr(s.return_days || 3, 'يوم')} من الاستلام، ويرجّع المبلغ خلال ${countAr(s.refund_days || 3, 'يوم')} من قبول الإرجاع.${s.return_terms ? ' الشروط: ' + s.return_terms.replace(/[.\s]+$/, '') + '.' : ''}` : 'ما يقبل المتجر إرجاع المنتج إذا وصل سليم.')
  + ' ' + (s.policy_return || 'وإذا وصلك تالف أو ناقص أو مختلف عن الوصف، افتح مشكلة من صفحة طلبك خلال 48 ساعة من الاستلام.');

// ---------- ساعات العمل (بتوقيت الإمارات) ----------
export const DAYS_AR = ['الأحد', 'الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت'];
const mins = t => { const [h, m] = String(t).split(':').map(Number); return h * 60 + (m || 0); };
export const timeAr = t => { const m = mins(t), h = Math.floor(m / 60) % 24, mm = m % 60; return `${h % 12 || 12}${mm ? ':' + String(mm).padStart(2, '0') : ''} ${h < 12 ? 'الصبح' : h < 16 ? 'الظهر' : h < 19 ? 'العصر' : 'الليل'}`; };
// {open, label} أو null إذا المتجر ما حدد ساعات
export function openInfo(hours) {
  if (!hours || !Object.keys(hours).length) return null;
  const now = Date.now() + 4 * 3600e3, d0 = new Date(now); let best = null;
  for (let d = -1; d <= 7; d++) {
    const day = Date.UTC(d0.getUTCFullYear(), d0.getUTCMonth(), d0.getUTCDate() + d), dow = new Date(day).getUTCDay(), r = hours[dow];
    if (!Array.isArray(r) || r.length < 2) continue;
    const st = day + mins(r[0]) * 6e4; let en = day + mins(r[1]) * 6e4; if (en <= st) en += 864e5;
    if (now >= st && now < en) return { open: true, label: 'مفتوح الحين · يسكّر ' + timeAr(r[1]) };
    if (st > now && (!best || st < best.st)) best = { st, d, dow, t: r[0] };
  }
  if (!best) return { open: false, label: 'مسكّر' };
  const when = best.d === 0 ? 'اليوم' : best.d === 1 ? 'بكرة' : DAYS_AR[best.dow];
  return { open: false, label: `مسكّر · يفتح ${when} ${timeAr(best.t)}` };
}

// ---------- المالية ----------
export const FIN_CATS = {
  receipt: ['مبيعات طلب', 'عربون', 'رأس مال', 'سلفة', 'أخرى'],
  payment: ['مواد خام', 'تغليف', 'توصيل', 'إعلانات', 'أدوات ومعدات', 'رسوم ورخص', 'مرتجعات', 'أخرى']
};
export const FIN_METHODS = ['كاش', 'تحويل بنكي', 'بطاقة', 'أخرى'];
export const RET_STATUS = { requested: ['طلب إرجاع جديد', 'b-warn'], accepted: ['مقبول: ينتظر المنتج', 'b-new'], rejected: ['مرفوض', 'b-bad'], received: ['استلم المنتج', 'b-new'], refunded: ['رجّع المبلغ', 'b-ok'], done: ['خلص', 'b-ok'], escalated: ['عند الإدارة', 'b-bad'], closed: ['قفلته الإدارة', 'b-new'] };
