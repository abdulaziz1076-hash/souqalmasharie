import { sb, $, esc, ic, chrome, money, ago, myOrders, myRole, ORDER_STATUS, OPEN_STATUSES, skel, CONFIGURED } from '../core.js?v=60';

chrome({ tab: 'orders', search: false });
const app = $('#app');
app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px">
<div class="row between wrapx" style="gap:8px"><h1 class="h2">My orders</h1><a class="btn btn-l btn-sm" href="/track">${ic('search', 16)} Find an order</a></div>
<div id="list" class="col" style="gap:10px">${skel(3, 76)}</div>
<div id="hint"></div></div>`;

(async () => {
  if (!CONFIGURED) return;
  const role = await myRole().catch(() => null);
  let rows = [];
  if (role) { const { data } = await sb.rpc('my_orders'); rows = (data || []).map(o => ({ ...o, mine: true })); }
  const local = myOrders.all().filter(o => !rows.some(r => r.token === o.token || r.number === o.number)).slice(0, 15);
  const live = await Promise.all(local.map(o => sb.rpc('track_order', { p_token: o.key || o.token }).then(r => r.data ? { token: o.token, number: r.data.number, status: r.data.status, subtotal: r.data.subtotal, fee: r.data.fee, created_at: r.data.created_at, store_name: r.data.store.name } : null, () => null)));
  local.forEach((o, i) => { if (!live[i]) myOrders.remove(o.token); });
  rows = rows.concat(live.filter(Boolean)).sort((a, b) => new Date(b.created_at) - new Date(a.created_at));
  const open = rows.filter(r => OPEN_STATUSES.includes(r.status));
  const done = rows.filter(r => !OPEN_STATUSES.includes(r.status));
  const row = o => `<a class="card row" href="/track?t=${encodeURIComponent(o.token)}" style="padding:12px 14px;gap:12px;text-decoration:none;color:var(--ink)">
<span class="ring" style="width:44px;height:44px;background:var(--licb);flex:none">${ic('orders', 20)}</span>
<span class="grow col" style="gap:2px;min-width:0"><b class="clamp1">${esc(o.number)} · ${esc(o.store_name)}</b><span class="tiny muted">${ago(o.created_at)}${Number(o.subtotal) ? ' · ' + money(Number(o.subtotal) + Number(o.fee || 0)) : " · price on request"}</span></span>
<span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span>${ic('fwd', 16)}</a>`;
  $('#list').innerHTML = rows.length ? `${open.length ? `<h2 class="h3">In progress (${open.length})</h2>${open.map(row).join('')}` : ''}${done.length ? `<h2 class="h3" style="margin-top:8px">Past</h2>${done.map(row).join('')}` : ''}`
    : `<div class="card empty"><span style="display:inline-flex;color:var(--gold);margin-bottom:8px">${ic('orders', 40)}</span><b>No orders yet</b> As soon as you send an order, you’ll find it here and can follow it step by step.<div style="margin-top:14px"><a class="btn btn-p" href="/market">browse the market</a></div></div>`;
  $('#hint').innerHTML = role ? '' : `<div class="note n-info small">${ic('user', 15)} These orders are saved on this device. <a href="/login?next=/orders"><b>Log in</b></a> to see your orders on any device and collect points.</div>`;
})();
