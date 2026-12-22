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
const stores = await api('stores?select=id,slug,updated_at&status=eq.active&order=id');
const live = new Set(stores.map(s => s.id));
const prods = (await api('products?select=id,store_id,updated_at&is_available=eq.true&order=created_at'))
  .filter(p => live.has(p.store_id));
const day = d => (d || new Date().toISOString()).slice(0, 10);
const esc = s => String(s).replace(/&/g, '&amp;');
const pages = ['', 'market', 'market?v=stores', 'partners', 'merchants', 'blog', 'guide', 'terms', 'privacy'];
const posts = await api('posts?select=slug,updated_at&status=eq.published').catch(() => []);
const urls = [
  ...pages.map(p => `  <url><loc>${esc(`${SITE}/${p}`)}</loc></url>`),
  ...stores.map(s => `  <url><loc>${SITE}/store/${encodeURIComponent(s.slug)}</loc><lastmod>${day(s.updated_at)}</lastmod></url>`),
  ...prods.map(p => `  <url><loc>${SITE}/product/${p.id}</loc><lastmod>${day(p.updated_at)}</lastmod></url>`),
  ...posts.map(p => `  <url><loc>${esc(`${SITE}/post/${encodeURIComponent(p.slug)}`)}</loc><lastmod>${day(p.updated_at)}</lastmod></url>`)
];
writeFileSync('site/sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`);
console.log(`sitemap: ${stores.length} stores, ${prods.length} products, ${posts.length} posts`);
