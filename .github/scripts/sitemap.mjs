// يبني خريطة الموقع من قاعدة البيانات: كل المتاجر والمنتجات الظاهرة (بالمفتاح العام فقط)
import { readFileSync, writeFileSync } from 'node:fs';
const cfg = readFileSync('site/assets/js/config.js', 'utf8');
const get = k => (cfg.match(new RegExp(`${k}\\s*=\\s*['"]([^'"]+)['"]`)) || [])[1];
const URL_ = process.env.SB_URL || get('SUPABASE_URL'), KEY = process.env.SB_KEY || get('SUPABASE_ANON_KEY');
const SITE = 'https://souqalmasharie.onrender.com';
const api = async path => {
  const r = await fetch(`${URL_}/rest/v1/${path}`, { headers: { apikey: KEY, Authorization: `Bearer ${KEY}` } });
  if (!r.ok) throw new Error(`${path}: ${r.status} ${await r.text()}`);
  return r.json();
};
// الدالة العامة، وإذا القاعدة ما تحدثت للحين: الجدول
const pub = async (fn, old) => { const d = await api(`rpc/${fn}`).catch(() => null); return Array.isArray(d) ? d : api(old); };
const stores = await pub('stores_public', 'stores?select=*&status=eq.active&order=id');
if (!stores.length) throw new Error('ما رجعت ولا متجر: ما نغير شي في الخريطة');
const live = new Set(stores.map(s => s.id));
const allProds = (await pub('products_public', 'products?select=*&is_available=eq.true&order=created_at')).filter(p => p.is_available);
const prods = allProds
  .filter(p => live.has(p.store_id));
const day = d => (d || new Date().toISOString()).slice(0, 10);
const esc = s => String(s).replace(/&/g, '&amp;');
const pages = ['', 'market', 'market?v=stores', 'partners', 'merchants', 'blog', 'guide', 'terms', 'privacy'];
const posts = (await api('posts?select=slug,title,excerpt,cover_url,updated_at&status=eq.published').catch(() => [])).filter(p => /^[\p{L}\p{M}\p{N}_-]+$/u.test(p.slug));
// القسم يدخل الخريطة إذا فيه 3 منتجات أو أكثر
const cats = await api('categories?select=slug,name&order=sort').catch(() => []);
const catOf = p => p.category || stores.find(s => s.id === p.store_id)?.category;
const bigCats = cats.filter(c => prods.filter(p => catOf(p) === c.slug).length >= 3);
// كل رابط مرتين: عربي وإنجليزي
const both = (path, d) => ['', 'lang=en'].map(l => `  <url><loc>${esc(`${SITE}/${path}${l ? (path.includes('?') ? '&' : '?') + l : ''}`)}</loc>${d ? `<lastmod>${day(d)}</lastmod>` : ''}</url>`);
const urls = [
  ...pages.flatMap(p => both(p)),
  ...bigCats.flatMap(c => both(`market?cat=${c.slug}`)),
  ...stores.flatMap(s => both(`store/${encodeURIComponent(s.slug)}`, s.updated_at || new Date().toISOString())),
  ...prods.flatMap(p => both(`product/${p.id}`, p.updated_at || new Date().toISOString())),
  ...posts.flatMap(p => both(`post/${encodeURIComponent(p.slug)}`, p.updated_at || new Date().toISOString()))
];
writeFileSync('site/sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`);
console.log(`sitemap: ${stores.length} stores, ${prods.length} products, ${posts.length} posts, ${bigCats.length} categories`);

// ===== معاينة الروابط (واتساب وغيره) =====
// صفحة لكل متجر ومنتج فيها اسمه وصورته، والموقع يشتغل فيها عادي
import { rmSync, mkdirSync } from 'node:fs';
const attr = s => String(s ?? '').replace(/&/g, '&amp;').replace(/"/g, '&quot;').replace(/</g, '&lt;').replace(/\s+/g, ' ').trim();
const cut = (s, n) => { s = String(s ?? '').replace(/\s+/g, ' ').trim(); return s.length > n ? s.slice(0, n - 1) + '…' : s; };
const abs = u => !u ? `${SITE}/assets/img/icon-512.png` : /^https?:/.test(u) ? u : `${SITE}/${u.replace(/^\//, '')}`;
function page(tpl, { title, desc, img, url }) {
  const T = attr(title), D = attr(desc);
  return tpl
    .replace(/<title>[^<]*<\/title>/, `<title>${T}</title>`)
    .replace(/<meta name="description" content="[^"]*">/, `<meta name="description" content="${D}">`)
    .replace(/<meta property="og:title" content="[^"]*">/, `<meta property="og:title" content="${T}">`)
    .replace(/<meta property="og:description" content="[^"]*">/, `<meta property="og:description" content="${D}">\n<meta property="og:url" content="${attr(url)}">`)
    .replace(/<meta property="og:image" content="[^"]*">/, `<meta property="og:image" content="${attr(abs(img))}">`);
}
// ملفين لنفس الصفحة: واحد للرابط اللي آخره شرطة، وواحد باسم الرابط نفسه (name.html)
const save = (dir, html) => { mkdirSync(dir, { recursive: true }); writeFileSync(`${dir}/index.html`, html); writeFileSync(`${dir}.html`, html); };
const tplS = readFileSync('site/store.html', 'utf8'), tplP = readFileSync('site/product.html', 'utf8'), tplB = readFileSync('site/post.html', 'utf8');
const { SEO } = await import('data:text/javascript,' + encodeURIComponent(readFileSync('site/assets/js/seo.js', 'utf8'))), catName = c => cats.find(x => x.slug === c)?.name;
const full = stores;
const byId = new Map(full.map(s => [s.id, s]));
const items = prods;
rmSync('site/store', { recursive: true, force: true }); rmSync('site/product', { recursive: true, force: true }); if (posts.length) rmSync('site/post', { recursive: true, force: true });
for (const s of full) save(`site/store/${s.slug}`, page(tplS, {
  title: `${s.name}${catName(s.category) || s.emirate ? ' | ' : ''}${[catName(s.category), s.emirate].filter(Boolean).join(' في ')} · سوق المشاريع`,
  desc: cut(s.tagline || s.about || `متجر منزلي${s.emirate ? ' في ' + s.emirate : ''} على سوق المشاريع`, 160),
  img: s.cover_url || s.logo_url, url: `${SITE}/store/${encodeURIComponent(s.slug)}`
}));
for (const p of items) { const s = byId.get(p.store_id); save(`site/product/${p.id}`, page(tplP, {
  title: p.name === s.name ? `${p.name} · سوق المشاريع` : `${p.name} من ${s.name} · سوق المشاريع`,
  desc: cut([p.price ? `${(p.option_groups || []).some(g => g.p) ? 'من ' : ''}${Number(p.price)} درهم` : '', p.description || s.tagline || ''].filter(Boolean).join(' · ') || `من ${s.name} على سوق المشاريع`, 160),
  img: (p.images || [])[0] || s.cover_url || s.logo_url, url: `${SITE}/product/${p.id}`
})); }
for (const p of posts) { const o = Object.hasOwn(SEO.post, p.slug) ? SEO.post[p.slug] : [p.title, p.excerpt]; save(`site/post/${p.slug}`, page(tplB, {
  title: `${o[0]} · سوق المشاريع`, desc: cut(o[1] || p.title, 160), img: p.cover_url, url: `${SITE}/post/${encodeURIComponent(p.slug)}`
})); }
console.log(`previews: ${full.length} stores, ${items.length} products, ${posts.length} posts`);
