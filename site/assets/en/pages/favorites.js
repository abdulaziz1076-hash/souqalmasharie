import { $, $$, ic, chrome, fav, favItems, myRole, prodCard, storeCard, bindAdds, skel, CONFIGURED } from '../core.js?v=62';

chrome({ tab: 'fav', search: false });
const app = $('#app');
let tab = new URLSearchParams(location.search).get('t') === 'stores' ? 'store' : 'product';
app.innerHTML = `<div class="wrap col" style="padding-top:18px;gap:12px"><h1 class="h2">Favourites</h1>
<div class="tabs" role="tablist" style="max-width:420px"><button role="tab" data-t="product">Products</button><button role="tab" data-t="store">Stores</button></div>
<div class="g sm-2 md-3 lg-4" id="g"></div><div id="hint"></div></div>`;

async function draw() {
  $$('[data-t]').forEach(b => { b.setAttribute('aria-selected', b.dataset.t === tab); b.textContent = (b.dataset.t === 'product' ? "Products" : "Stores") + ` (${fav.all(b.dataset.t).length})`; });
  const ids = fav.all(tab);
  const empty = `<div class="card empty" style="grid-column:1/-1"><span style="display:inline-flex;color:#B23B3B;margin-bottom:8px">${ic('heart', 40)}</span><b>You have no favourite ${tab === 'product' ? "products" : "stores"}</b> Tap the heart on any ${tab === 'product' ? "product" : "Store"} to find it again quickly.<div style="margin-top:16px"><a class="btn btn-p" href="/market">browse the market</a></div></div>`;
  if (!ids.length || !CONFIGURED) { $('#g').innerHTML = empty; return; }
  $('#g').innerHTML = skel(Math.min(ids.length, 4));
  const list = await favItems(tab);
  $('#g').innerHTML = list.length ? list.map(x => tab === 'product' ? prodCard(x) : storeCard(x)).join('') : empty;
  if (tab === 'product') bindAdds($('#g'), list);
  $$('[data-fav]', $('#g')).forEach(b => b.addEventListener('click', () => setTimeout(draw, 50)));
}
$$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; history.replaceState(null, '', tab === 'store' ? '/favorites?t=stores' : '/favorites'); draw(); });
const r = CONFIGURED ? await myRole().catch(() => null) : null;
if (r) await fav.sync(r.uid);
else $('#hint').innerHTML = `<div class="note n-info small">${ic('user', 15)} Your favourites are saved on this device. <a href="/login?next=/favorites"><b>Log in</b></a> to have them on any device.</div>`;
draw();
