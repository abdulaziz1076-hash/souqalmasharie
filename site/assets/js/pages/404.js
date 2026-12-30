import { $, chrome } from '../core.js?v=62';
// احتياط: لو قواعد Render ما انضافت، نحول الرابط النظيف للصفحة الصحيحة
{
  const P = ['market', 'store', 'product', 'cart', 'track', 'orders', 'favorites', 'account', 'login', 'signup', 'dashboard', 'admin', 'merchants', 'partners', 'blog', 'post', 'guide', 'terms', 'privacy', 'more', 'confirmed'];
  const [a, b] = location.pathname.replace(/^\/+|\/+$/g, '').split('/');
  const q = new URLSearchParams(location.search);
  if (a === 'store' && b) q.set('s', decodeURIComponent(b));
  if (a === 'product' && b) q.set('id', decodeURIComponent(b));
  if (a === 'post' && b) q.set('s', decodeURIComponent(b));
  if ((a === 'dashboard' || a === 'admin') && b) q.set('v', b);
  if (P.includes(a) && !location.pathname.endsWith('.html')) { location.replace(`/${a}.html${q.toString() ? '?' + q : ''}${location.hash}`); await new Promise(() => {}); }
}
chrome({ search: false });
$('#app').innerHTML = `<div class="wrap sec"><div class="card empty"><b style="font-size:40px" aria-hidden="true">404</b><h1>الصفحة اللي تدورها مو موجودة</h1><div class="row" style="justify-content:center;gap:8px"><a class="btn btn-p" href="/">الرئيسية</a><a class="btn btn-o" href="/market">السوق</a></div></div></div>`;
