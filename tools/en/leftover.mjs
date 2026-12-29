// أي نص عربي باقي في ملفات النسخة الإنجليزية (غير المسموح)
import fs from 'node:fs'; import path from 'node:path'; import * as acorn from './acorn.mjs';
const D = path.join(process.argv[2] || path.join(path.dirname(new URL(import.meta.url).pathname), '../../site'), 'assets/en');
const fl = d => fs.readdirSync(d, { withFileTypes: true }).flatMap(e => e.isDirectory() ? fl(path.join(d, e.name)) : [path.join(d, e.name)]);
let n = 0; const AR = /[\u0600-\u06FF]/;
for (const f of fl(D)) { if (/db\.js$/.test(f)) continue; const s = fs.readFileSync(f, 'utf8');
  const say = t => { console.log(path.basename(f), '|', t.replace(/\s+/g, ' ').slice(0, 160)); n++; };
  const go = (x, p) => { if (!x || typeof x !== 'object') return; if (Array.isArray(x)) return x.forEach(y => go(y, p)); if (typeof x.type !== 'string') return;
    if (x.type === 'Literal' && !x.regex && typeof x.value === 'string' && AR.test(x.value) && !(p.type === 'CallExpression' && p.callee.name === 'countAr')) say(x.value);
    if (x.type === 'TemplateElement' && AR.test(x.value.raw)) say(x.value.raw);
    for (const k in x) if (k !== 'type' && typeof x[k] === 'object') go(x[k], x); };
  go(acorn.parse(s, { ecmaVersion: 'latest', sourceType: 'module' }), {}); }
console.log('باقي', n);
