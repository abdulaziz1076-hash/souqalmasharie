// الترجمة التلقائية للي ما كتبه المتجر بالإنجليزي. الملف auto-en.json يكتبه روبوت GitHub (.github/scripts/translate.mjs)، والموقع يقراه بس
// الشكل: { s: { رقم المتجر: { slug, name: [بصمة العربي, الإنجليزي], ..., co: { عربي: إنجليزي } } }, p: { رقم المنتج: { ..., opts: { عربي: إنجليزي } } } }
export const hashAr = s => { let h = 2166136261; for (const c of new TextEncoder().encode(String(s).replace(/\r/g, '').trim())) h = Math.imul(h ^ c, 16777619) >>> 0; return h.toString(36); };
// البصمة تتأكد إن الترجمة لنفس النص: إذا المتجر غير العربي، القديمة ما تطلع
export const autoText = (e, k, ar) => { const t = e && Object.hasOwn(e, k) && typeof ar === 'string' ? e[k] : null; return Array.isArray(t) && t[1] && t[0] === hashAr(ar) ? String(t[1]) : ''; };
export const autoWord = (e, g, w) => { const m = e && Object.hasOwn(e, g) ? e[g] : null; return m && Object.hasOwn(m, w) && typeof m[w] === 'string' ? m[w] : ''; };
// جربناها وما نجحت (null): المتجر يكتبها بنفسه. ومع كلمة: autoFail(e, 'opts', '', 'كبير')
export const autoFail = (e, k, ar, w) => { const t = e && Object.hasOwn(e, k) ? e[k] : null; return w != null ? !!t && Object.hasOwn(t, w) && t[w] === null : Array.isArray(t) && t[1] === null && typeof ar === 'string' && t[0] === hashAr(ar); };
export const loadAuto = () => fetch('/assets/auto-en.json').then(r => r.ok ? r.json() : null).then(d => d?.v === 1 ? { s: d.s || {}, p: d.p || {} } : null).catch(() => null);
