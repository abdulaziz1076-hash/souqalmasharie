import { $, chrome } from '../core.js?v=24';
chrome({ search: false });
$('#app').innerHTML = `<div class="wrap sec"><div class="card empty"><b style="font-size:40px">404</b><p>الصفحة اللي تدورها مو موجودة.</p><div class="row" style="justify-content:center;gap:8px"><a class="btn btn-p" href="index.html">الرئيسية</a><a class="btn btn-o" href="market.html">السوق</a></div></div></div>`;
