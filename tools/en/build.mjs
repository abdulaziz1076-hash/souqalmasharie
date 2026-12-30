// يبني النسخة الإنجليزية من ملفات الموقع العربية: node tools/en/build.mjs [مجلد الموقع] [--check]
// كل نص عربي في الكود لازم يكون له ترجمة في en.json. لو ناقص نص يوقف ويقول وينه، فما ينزل عربي في النسخة الإنجليزية
import fs from 'node:fs'; import path from 'node:path'; import * as acorn from './acorn.mjs';
const HERE = path.dirname(new URL(import.meta.url).pathname), SITE = process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2] : path.join(HERE, '../../site');
const CHECK = process.argv.includes('--check'), SRC = path.join(SITE, 'assets/js'), DST = path.join(SITE, 'assets/en');
const D = JSON.parse(fs.readFileSync(path.join(HERE, 'en.json'), 'utf8')), AR = /[\u0621-\u064A]/, USED = new Set(), MISS = [];
const files = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? files(path.join(d, e.name)) : e.name.endsWith('.js') && !['config.js', 'seo.js'].includes(e.name) ? [path.join(d, e.name)] : []);
const P0 = 0xE000, PUA = /[\uE000-\uF8FF]/g;
const punct = s => s.replace(/،/g, ',').replace(/؛/g, ';').replace(/؟/g, '?');
// النص ينقسم على وسوم HTML والأسطر، وكل قطعة تنترجم لحالها. المتغيرات {0} {1} بترتيب ظهورها
function runs(t) {
  const out = []; let i = 0, st = 0; const n = t.length;
  const push = (a, b) => { const s = t.slice(a, b); if (!AR.test(s)) return; out.push([a + s.match(/^\s*/)[0].length, b - s.match(/\s*$/)[0].length]); };
  while (i < n) {
    if (t[i] === '<' && /[a-zA-Z\/!]/.test(t[i + 1] || '')) {
      push(st, i); let j = i + 1, q = '';
      while (j < n) { const c = t[j]; if (q) { if (c === q) { push(st, j); q = ''; } } else if (c === '"' || c === "'") { q = c; st = j + 1; } else if (c === '>') break; j++; }
      i = j + 1; st = i; continue;
    }
    if (t[i] === '\n') { push(st, i); st = i + 1; }
    i++;
  }
  push(st, n); return out;
}
const norm = s => { const m = []; return [s.replace(PUA, c => { let i = m.indexOf(c); if (i < 0) { m.push(c); i = m.length - 1; } return `{${i}}`; }).replace(/[ \t]+/g, ' '), m]; };
let F = '';
function translate(t, bi) {
  let o = '', p = 0;
  for (const [a, b] of runs(t)) {
    const [k, m] = norm(t.slice(a, b)); let e = D[F + '|' + k] ?? D[k]; USED.add(D[F + '|' + k] != null ? F + '|' + k : k);
    if (e == null) { MISS.push(F + ' | ' + k); e = k; }
    if (bi && e !== k && e.length > 1 && !/\{\d/.test(k) && k.length < 34) e = k + ' / ' + e;
    // العربي يلزّق حرف العطف في الكلمة، والإنجليزي يحتاج مسافة قبل وبعد الوسم
    if (e !== k) { if (/[\w)”,]$/.test(e) && /^<(b|a|span|strong|i)[ >]/.test(t.slice(b)) && !/^<span class="(badge|cnt|dot)/.test(t.slice(b))) e += ' '; if (/^[\w(“]/.test(e) && /<\/(b|a|strong|span)>$/.test(t.slice(0, a))) e = ' ' + e; }
    o += punct(t.slice(p, a)) + e.replace(/\{(\d+)(#[^}]*)?\}/g, (_, i, w) => m[i] + (w ? '\uF8FE' + w.slice(1) + '\uF8FF' + m[i] : '')); p = b;
  }
  return o + punct(t.slice(p));
}
// الفاتورة: عربي وجنبه إنجليزي، لأنها مستند رسمي
const BI = new Set(['المنتجات', 'الخصم', 'التوصيل', 'المجموع بدون الضريبة', 'قيمة المرتجع', 'رجع للعميل', 'الباقي على العميل', 'طرق الدفع', 'رقم الفاتورة', 'رقم الطلب', 'تاريخ الإصدار', 'نقطة البيع', 'الطلب', 'العميل', 'المدفوع', 'موعد السداد', 'الإجمالي', 'الصنف', 'الكمية', 'السعر', 'المجموع', 'بدون الضريبة', 'الضريبة', 'فاتورة إلى', 'ملاحظة', 'إشعارات دائنة ضريبية', 'إشعارات دائنة', 'ملغاة', 'قيد المراجعة', 'مدفوعة', 'مدفوعة جزئياً', 'غير مدفوعة', 'عميل نقدي', 'امسح وافتح متجرنا']);
const biT = t => F === 'invoice.js' && runs(t).some(([a, b]) => BI.has(norm(t.slice(a, b))[0]));
function emit(src) {
  const ast = acorn.parse(src, { ecmaVersion: 'latest', sourceType: 'module' }), E = [];
  const rep = [];
  const go = (n, par, up) => {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) return n.forEach(x => go(x, par, up));
    if (typeof n.type !== 'string') return;
    if (n.type === 'CallExpression' && n.callee.name === 'countAr') { go(n.arguments[0], n); return; } // اسم العد يبقى مفتاح عربي
    if (n.type === 'MemberExpression' && n.object.type === 'Literal') return;               // '٠١٢٣'.indexOf
    if (n.type === 'Property' && !n.computed) { if (n.shorthand && n.value.type === 'Identifier') return; go(n.value, n); return; }
    if (n.type === 'Literal') {
      if (n.regex || typeof n.value !== 'string' || !/[\u0600-\u06FF]/.test(n.value)) return;
      rep.push([n.start, n.end, JSON.stringify(translate(n.value, biT(n.value))).replace(/[\u2066\u2069]/g, c => '\\u' + c.charCodeAt(0).toString(16))]); return;
    }
    if (n.type === 'TemplateLiteral') {
      if (!n.quasis.some(q => /[\u0600-\u06FF]/.test(q.value.raw))) { n.expressions.forEach(x => go(x, n)); return; }
      const t = n.quasis.map((q, i) => q.value.raw + (i < n.expressions.length ? String.fromCharCode(P0 + i) : '')).join('');
      const ex = n.expressions.map(x => sub(x)), tr = translate(t, biT(t));
      rep.push([n.start, n.end, '`' + tr.replace(/[\uE000-\uF8FD](\uF8FE([^\uF8FF]*)\uF8FF[\uE000-\uF8FD])?/g, (c, g, w) => { const s = ex[c.charCodeAt(0) - P0]; if (!g) return '${' + s + '}'; const [one, many] = w.split('|'); return '${' + s + '} ${+(' + s + `) === 1 ? '${one}' : '${many}'}`; }) + '`']); return;
    }
    for (const k in n) if (k !== 'type' && k !== 'start' && k !== 'end' && n[k] && typeof n[k] === 'object') go(n[k], n);
  };
  const apply = (a, b, list) => { let o = '', p = a; for (const [s, e, t] of list.sort((x, y) => x[0] - y[0])) { o += src.slice(p, s) + t; p = e; } return o + src.slice(p, b); };
  function sub(x) { const keep = rep.splice(0); go(x); const o = apply(x.start, x.end, rep.splice(0)); rep.push(...keep); return o; }
  go(ast); return apply(0, src.length, rep);
}
// تعديلات الكود الخاصة بالإنجليزي: كل وحدة لازم تنطبق مرة وحدة بالضبط
const PATCH = (await import('./patch.mjs')).default;
const styleSwap = s => s.replace(/text-align:right/g, 'text-align:left').replace(/style="[^"]*"/g, x => /position:absolute|^style="top:|left:auto|padding-left:52px/.test(x) ? x.replace(/(^|[;"])(padding-)?(left|right):/g, (_, a, b = '', c) => `${a}${b}${c === 'left' ? 'right' : 'left'}:`) : x);
const OUT = {};
for (const f of files(SRC)) {
  F = path.basename(f); let s = fs.readFileSync(f, 'utf8');
  for (const [file, a, b, n = 1] of PATCH) if (file === F) { const c = typeof a === 'string' ? s.split(a).length - 1 : (s.match(a) || []).length; if (c !== n) throw new Error(`patch ${F}: ${c} × ${String(a).slice(0, 90)}`); s = typeof a === 'string' ? s.split(a).join(b) : s.replace(a, b); }
  s = emit(s.replace(/^\s*\/\/.*[\u0600-\u06FF].*$/gm, ''));
  s = styleSwap(s).replace("from './config.js", "from '../js/config.js").replace("from '../seo.js", "from '../../js/seo.js");
  acorn.parse(s, { ecmaVersion: 'latest', sourceType: 'module' }); OUT[path.relative(SRC, f)] = s;
}
const V = (OUT['core.js'].match(/\?v=(\d+)/) || [])[1];
OUT['lang.js'] = fs.readFileSync(path.join(HERE, 'lang.js'), 'utf8').replace(/\?v=\d+/g, '?v=' + V);
const rows = fs.readFileSync(path.join(HERE, 'db.txt'), 'utf8').split('\n').map(l => l.split('|')), cut = rows.findIndex(r => r[0].startsWith('# التنبيهات')), cl = rows.slice(0, cut).filter(r => r.length === 3), pick = t => cl.filter(r => r[0] === t).map(r => [r[1], r[2]]);
const nouns = { 'منتج': 'product', 'متجر': 'store', 'طلب': 'order', 'تقييم': 'review', 'شريك': 'partner', 'عميل': 'customer', 'نقطة': 'point', 'يوم': 'day', 'مرة': 'time', 'ساعة': 'hour', 'دقيقة': 'minute', 'تذكرة': 'ticket', 'بلاغ': 'report', 'مشكلة': 'issue', 'فلتر': 'filter', 'زائر': 'visitor', 'حساب': 'account', 'ملاحظة': 'note', 'فاتورة': 'invoice', 'معاملة': 'transaction', 'صنف': 'item', 'عرض': 'quote', 'برنامج': 'programme' };
OUT['db.js'] = '// النصوص اللي تكتبها القاعدة. تتولد من tools/en/db.txt\nexport default ' + JSON.stringify({ x: pick('X'), m: pick('M'), p: pick('P'), n: nouns }) + ';\n';
if (MISS.length) { console.error('نصوص بدون ترجمة:\n' + [...new Set(MISS)].join('\n')); process.exit(1); }
const dead = Object.keys(D).filter(k => !USED.has(k)); if (dead.length) console.log('ترجمة ما عادت مستخدمة:', dead.length, process.env.DEAD ? dead.join('\n') : '');
let bad = 0;
for (const [f, s] of Object.entries(OUT)) {
  const p = path.join(DST, f);
  if (CHECK) { if (!fs.existsSync(p) || fs.readFileSync(p, 'utf8') !== s) { console.error('قديم:', f); bad++; } continue; }
  fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, s);
}
if (bad) process.exit(1);
console.log('en ok', Object.keys(OUT).length);
