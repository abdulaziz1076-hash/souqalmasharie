// النسخة الإنجليزية: أسماء العد، وترجمة النصوص اللي تجي من القاعدة، وإرجاعها عربي وقت الحفظ
import D from './db.js?v=61';
import * as CFG from '../js/config.js?v=61';
import { autoText, autoWord, loadAuto } from './auto.js?v=61';
const AR = /[\u0621-\u064A]/, E = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const X = new Map(D.x), R = new Map(D.x.map(([a, e]) => [e, a])), M = new Map([...D.x, ...D.m]);
const PL = D.p.map(([a, e]) => { const o = []; return [new RegExp('^' + a.split(/(\{\d[#@]?\})/).map(x => { const m = x.match(/^\{(\d)([#@]?)\}$/); if (!m) return E(x); o.push(+m[1]); return m[2] === '#' ? '([\\w./-]+)' : '([\\s\\S]+?)'; }).join('') + '$'), e, o]; });
const memo = new Map();
export function tr(s, d = 0) {
  if (typeof s !== 'string' || !AR.test(s)) return s;
  const k = s.trim(); if (M.has(k)) return M.get(k);
  if (d > 2 || k.length > 400) return s;
  if (!d && memo.has(k)) return memo.get(k);
  let r = s;
  for (const [re, e, o] of PL) { const m = re.exec(k); if (m) { r = e.replace(/\{(\d)\}/g, (_, i) => tr(m[o.indexOf(+i) + 1], d + 1)); break; } }
  if (r === s) { const i = k.indexOf(': '); if (i > 0 && X.has(k.slice(0, i))) r = X.get(k.slice(0, i)) + k.slice(i); }
  if (!d) memo.set(k, r); return r;
}
// نفس الشي بالعكس: اللي ينحفظ في القاعدة يبقى عربي، عشان المتاجر والعملاء بالعربي يشوفونه صح
export function ar(s) {
  if (typeof s !== 'string') return s;
  if (R.has(s)) return R.get(s);
  if (s.includes(',') && s.split(',').every(x => R.has(x))) return s.split(',').map(x => R.get(x)).join(',');
  const i = s.indexOf(': '); return i > 0 && R.has(s.slice(0, i)) ? R.get(s.slice(0, i)) + s.slice(i) : s;
}
// قالب جاهز اختاره المتجر من القائمة الإنجليزية ينحفظ عربي. واللي ما تغير يبقى مثل ما هو بالحرف
export const arNew = (v, was) => v === (was ?? '') ? v : ar(v);
const STAFF = /^\/(dashboard|admin|partner|driver|invoice)(\/|\.|$)/.test(location.pathname), ADMIN = /^\/admin(\/|\.|$)/.test(location.pathname);
// ---------- نصوص يكتبها الناس: ما تنترجم في خانات التعديل، وتنحفظ مثل ما هي ----------
// أي خانة نص جديدة في اللوحات لازم ينضاف اسمها هني. الاختبار v57 يكشف الناقص
const OWN = new Set('en en_auto name option_name option_values option_groups opt opts store_name customer_name title excerpt'.split(' '));
const TYPED = new Set([...OWN, ...'section tagline about description descr ingredients area address customer_area notice pickup_note delivery_note deposit_note pay_note prep_time return_terms policy_cancel policy_return vat_name vat_address co unit inv_prefs services ship_note who reply driver driver_name courier_name contact org loc_note'.split(' '), ...(ADMIN ? ['status_reason', 'admin_note', 'outcome'] : [])]);
const isRaw = (k, v, o) => {
  if (k === 'name') return !('slug' in o && !('id' in o) && !('logo' in o) && !('logo_url' in o)) && !/^(فرق )?السعر المتفق عليه$/.test(v);   // اسم التصنيف، وبند الفاتورة اللي تكتبه القاعدة، ينترجمون
  if (k === 'store') return typeof v === 'string';
  if (!STAFF) return OWN.has(k) || k === 'profile';
  if (k === 'note') return !('amount' in o || 'party' in o || 'auto' in o);   // ملاحظة السند تكتبها القاعدة
  if (k === 'body') return 'slug' in o;
  return TYPED.has(k);
};
export const out = (v, k) => typeof v === 'string' ? (/^(password|email|code|slug)$/.test(k) ? v : ar(v)) : Array.isArray(v) ? v.map(x => out(x)) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([a, b]) => [R.get(a) || a, TYPED.has(a.replace(/^p_/, '')) || a.endsWith('_en') ? b : out(b, a)])) : v;
// ---------- الاسم الإنجليزي اللي كتبه المتجر: مربوط برقم المتجر أو المنتج، مب بالنص ----------
// صفحات العميل تعرضه. لوحات التعديل تبقى على الأصل
let EN = null;
const TEXTS = 'about area notice prep_time pickup_note delivery_note pay_note deposit_note return_terms policy_cancel policy_return ingredients'.split(' ');
// ---------- الترجمة التلقائية: للي ما كتبه المتجر بالإنجليزي وما هو في القاموس. وأي شي كتبه المتجر يسبقها ----------
let AU = null;
const ALL = ['name', 'tagline', 'description', ...TEXTS];
const autos = (v, r) => {
  if (!AU) return;
  const st = o => o?.id != null && AU.s[o.id] || AU.g[o?.slug], own = o => o && typeof o === 'object' && !Array.isArray(o) ? o : {};
  const S = v.slug && 'name' in v && ('logo_url' in v || 'logo' in v) ? st(v) : null, P = !S && typeof v.id === 'string' && 'name' in v ? AU.p[v.id] : null, E = S || P;
  if (E) {
    for (const k of ALL) if (v[k] && AR.test(r[k])) { const t = autoText(E, k, v[k]); if (t) { r[k] = t; if (k === 'name') r.name_ar = v.name; if (k === 'ingredients') r.ing_ar = v.ingredients; } }
    if (v.section && !r.section_t && AR.test(r.section)) r.section_t = autoText(E, 'section', v.section) || undefined;
    if (E.opts) r.opt_t = { ...Object.fromEntries(Object.entries(E.opts).filter(([, t]) => t)), ...r.opt_t };   // null = ما نجحت ترجمته، يبقى عربي
    for (const [g, p] of Object.entries(own(v.delivery_plan))) { const q = r.delivery_plan[X.get(g) || g]; if (p?.co && AR.test(q.co)) q.co = autoWord(E, 'co', p.co) || q.co; }
  }
  const O = v.store_id != null ? AU.s[v.store_id] : AU.g[v.store_slug];
  if (O) for (const k of ['store_name', 'store']) if (typeof v[k] === 'string' && AR.test(r[k])) r[k] = autoText(O, 'name', v[k]) || r[k];
  // صفحة المتجر: وصف المكان. وصفحة التتبع: شركة التوصيل وشروط الإرجاع
  const Z = st(own(v.s)) || st(own(v.store)); if (!Z) return;
  if (v.loc?.note && AR.test(r.loc.note)) r.loc.note = autoText(Z, 'note', v.loc.note) || r.loc.note;
  if (v.delivery_info?.co && AR.test(r.delivery_info.co)) r.delivery_info.co = autoWord(Z, 'co', v.delivery_info.co) || r.delivery_info.co;
  if (v.return_policy?.terms && AR.test(r.return_policy.terms)) r.return_policy.terms = autoText(Z, 'return_terms', v.return_policy.terms) || r.return_policy.terms;
};
const named = (v, r) => {
  for (const a in v) if (a.endsWith('_en') && v[a]) r[a.slice(0, -3)] = v[a];
  if (r.name !== v.name && 'name_en' in v) r.name_ar = v.name;   // رسائل الطلب للمتجر تستخدم اسمه الأصلي
  // باقي الخانات (تحديث 59) في عمود en: خانات معروفة بس، والنص العربي لازم يكون موجود
  const own = o => o && typeof o === 'object' && !Array.isArray(o) ? o : {}, co = (m, c) => c && Object.hasOwn(own(m), c) ? m[c] : null;
  if (v.en) {
    const e = own(v.en); delete r.en; delete r.en_auto;
    for (const k of TEXTS) if (e[k] && v[k]) r[k] = e[k];
    if (e.section && v.section) r.section_t = e.section;
    if (e.opts) r.opt_t = own(e.opts);
    for (const [g, p] of Object.entries(own(v.delivery_plan))) { const c = co(e.co, p?.co); if (c) r.delivery_plan[X.get(g) || g].co = c; }
  }
  const se = own(own(v.store).en), oc = co(se.co, v.delivery_info?.co);   // صفحة التتبع
  if (oc) r.delivery_info.co = oc;
  if (se.return_terms && v.return_policy?.terms) r.return_policy.terms = se.return_terms;
  if (!EN) return;
  const st = o => typeof o.id === 'number' ? EN.s[o.id] : EN.g[o.slug], s2 = v.store_id != null ? EN.s[v.store_id] : v.store_slug ? EN.g[v.store_slug] : null;
  if (v.slug && 'name' in v && ('logo_url' in v || 'logo' in v)) { const e = st(v); if (e) { if (e[0]) r.name = e[0]; if (e[1] && 'tagline' in v) r.tagline = e[1]; } }
  else if (typeof v.id === 'string' && 'name' in v && EN.p[v.id]) { r.name = EN.p[v.id]; r.name_ar = v.name; }
  else if (v.slug && 'title' in v && EN.t[v.id]) { const e = EN.t[v.id]; if (e[0]) r.title = e[0]; if (e[1] && 'excerpt' in v) r.excerpt = e[1]; }
  const x = typeof v.id === 'string' && 'name' in v && EN.x[v.id];
  if (x) { if (x.s && v.section) r.section_t ||= x.s; if (x.o) r.opt_t ||= x.o; }
  // أصناف المرتجع بدون رقم منتج: نطابقها بأصناف نفس الطلب بس
  if (Array.isArray(v.items) && Array.isArray(r.return?.items)) { const m = new Map(v.items.map((i, n) => [i.name, r.items[n].name])); r.return.items = r.return.items.map(i => m.has(i.name) ? { ...i, name: m.get(i.name) } : i); }
  if (s2?.[0]) { if ('store_name' in v) r.store_name = s2[0]; if (typeof v.store === 'string') r.store = s2[0]; }
};
const inn = v => {
  if (typeof v === 'string') return tr(v);
  if (Array.isArray(v)) return v.map(inn);
  if (!v || typeof v !== 'object') return v;
  const r = {}; for (const [a, b] of Object.entries(v)) r[X.get(a) || a] = isRaw(a, b, v) ? b : inn(b);
  if (!STAFF) { named(v, r); autos(v, r); }
  return r;
};
let NP;
const names = () => NP ||= STAFF ? Promise.resolve() : Promise.race([new Promise(r => setTimeout(r, 2500)), Promise.all([loadAuto().then(d => {
  if (!d) return; const g = Object.create(null); for (const e of Object.values(d.s)) if (e.slug) g[e.slug] = e; AU = { ...d, g };
}), (async () => {
  let c = null; try { sessionStorage.removeItem('sq_ent'); c = JSON.parse(sessionStorage.getItem('sq_en2') || 'null'); } catch { }
  if (!c || Date.now() - c.at > 6e5) {
    const r = await fetch(CFG.SUPABASE_URL + '/rest/v1/rpc/en_texts?apikey=' + CFG.SUPABASE_ANON_KEY), d = r.ok ? await r.json() : null;
    if (d?.v !== 2) return;   // قاعدة ما وصلها تحديث 57: الأسماء تبقى عربي، وما نستخدم القاموس القديم
    c = { at: Date.now(), d }; try { sessionStorage.setItem('sq_en2', JSON.stringify(c)); } catch { }
  }
  EN = { s: c.d.s || {}, p: c.d.p || {}, t: c.d.t || {}, x: c.d.x || {}, g: Object.create(null) }; for (const e of Object.values(EN.s)) EN.g[e[2]] = e;
})().catch(() => { })])]);
if (!STAFF) names();
export const enData = async d => { await names(); return inn(d); };
export async function enFetch(url, o = {}) {
  let u = String(url?.url || url);
  if (!/\/(rest|auth|functions)\/v1\//.test(u)) return fetch(url, o);
  if (typeof o.body === 'string' && /^[[{]/.test(o.body)) try { o = { ...o, body: JSON.stringify(out(JSON.parse(o.body))) }; } catch { }
  if (u.includes('/rest/') && u.includes('?')) {
    const q = new URL(u); let ch = false;
    for (const [k, v] of [...q.searchParams]) {
      if (TYPED.has(k)) continue;
      const m = v.match(/^((?:not\.)?(?:eq|neq|is|like|ilike)\.)([\s\S]*)$/), i = v.match(/^((?:not\.)?in\.\()([\s\S]*)\)$/);
      const w = m ? m[1] + ar(m[2]) : i ? i[1] + i[2].split(',').map(x => ar(x.replace(/^"|"$/g, ''))).join(',') + ')' : ar(v);
      if (w !== v) { q.searchParams.set(k, w); ch = true; }
    }
    if (ch) u = q.href;
  }
  const r = await fetch(u, o);
  if ((o.method || 'GET') === 'HEAD' || [204, 205, 304].includes(r.status) || !/json/.test(r.headers.get('content-type') || '')) return r;
  const t = await r.text(); let b = t;
  if (AR.test(t) || t.includes('\\u06')) try { b = JSON.stringify(await enData(JSON.parse(t))); } catch { }
  const h = new Headers(r.headers); h.delete('content-length'); h.delete('content-encoding');
  return new Response(b, { status: r.status, statusText: r.statusText, headers: h });
}
export const savePend = s => { try { return JSON.stringify(out(JSON.parse(s))); } catch { return s; } };
export const readPend = s => { try { return JSON.stringify(inn(JSON.parse(s))); } catch { return s; } };
// العد: 1 product، 2 products
const W = D.n, nf = new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 });
export function countAr(n, w) {
  const k = Math.round(+String(n ?? 0).replace(/[^0-9.-]/g, '') || 0), f = W[w] || Object.values(W).find(x => x === String(w).toLowerCase()); if (!f) throw new Error('noun: ' + w);
  return `${nf.format(k)} ${k === 1 ? f : f.endsWith('y') && !/[aeiou]y$/.test(f) ? f.slice(0, -1) + 'ies' : f + 's'}`;
}
// العنوان والنصوص المكتوبة في ملف الصفحة نفسه
document.querySelectorAll('[data-en]').forEach(e => e.textContent = e.dataset.en);
