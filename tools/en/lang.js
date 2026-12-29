// النسخة الإنجليزية: أسماء العد، وترجمة النصوص اللي تجي من القاعدة، وإرجاعها عربي وقت الحفظ
import D from './db.js?v=54';
import * as CFG from '../js/config.js?v=54';
const AR = /[\u0621-\u064A]/, E = s => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const X = new Map(D.x), R = new Map(D.x.map(([a, e]) => [e, a])), M = new Map([...D.x, ...D.m]), N = new Map();
const PL = D.p.map(([a, e]) => { const o = []; return [new RegExp('^' + a.split(/(\{\d[#@]?\})/).map(x => { const m = x.match(/^\{(\d)([#@]?)\}$/); if (!m) return E(x); o.push(+m[1]); return m[2] === '#' ? '([\\w./-]+)' : '([\\s\\S]+?)'; }).join('') + '$'), e, o]; });
const memo = new Map();
export function tr(s, d = 0) {
  if (typeof s !== 'string' || !AR.test(s)) return s;
  const k = s.trim(); if (M.has(k)) return M.get(k); if (N.has(k)) return N.get(k);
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
export const out = (v, k) => typeof v === 'string' ? (/^(password|email|code|slug)$/.test(k) ? v : ar(v)) : Array.isArray(v) ? v.map(x => out(x)) : v && typeof v === 'object' ? Object.fromEntries(Object.entries(v).map(([a, b]) => [R.get(a) || a, out(b, a)])) : v;
// صفحات العميل تعرض الاسم الإنجليزي اللي كتبه المتجر. لوحات التعديل تبقى على الأصل
const STAFF = /^\/(dashboard|admin|partner|driver|invoice)(\/|\.|$)/.test(location.pathname);
const inn = v => {
  if (typeof v === 'string') return tr(v);
  if (Array.isArray(v)) return v.map(inn);
  if (!v || typeof v !== 'object') return v;
  const r = {}; for (const [a, b] of Object.entries(v)) r[X.get(a) || a] = inn(b);
  if (!STAFF) for (const a in v) if (a.endsWith('_en') && v[a]) r[a.slice(0, -3)] = v[a];
  return r;
};
let NP;
const names = () => NP ||= STAFF ? Promise.resolve() : Promise.race([new Promise(r => setTimeout(r, 2500)), (async () => {
  let c = null; try { c = JSON.parse(sessionStorage.getItem('sq_ent') || 'null'); } catch { }
  if (!c || Date.now() - c.at > 6e5) {
    const r = await fetch(CFG.SUPABASE_URL + '/rest/v1/rpc/en_texts?apikey=' + CFG.SUPABASE_ANON_KEY);
    c = { at: Date.now(), d: r.ok ? await r.json() : {} }; try { sessionStorage.setItem('sq_ent', JSON.stringify(c)); } catch { }
  }
  for (const [a, e] of Object.entries(c.d || {})) N.set(a.trim(), e);
})().catch(() => { })]);
if (!STAFF) names();
export const enData = async d => { await names(); return inn(d); };
export async function enFetch(url, o = {}) {
  let u = String(url?.url || url);
  if (!/\/(rest|auth|functions)\/v1\//.test(u)) return fetch(url, o);
  if (typeof o.body === 'string' && /^[[{]/.test(o.body)) try { o = { ...o, body: JSON.stringify(out(JSON.parse(o.body))) }; } catch { }
  if (u.includes('/rest/') && u.includes('?')) {
    const q = new URL(u); let ch = false;
    for (const [k, v] of [...q.searchParams]) {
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
