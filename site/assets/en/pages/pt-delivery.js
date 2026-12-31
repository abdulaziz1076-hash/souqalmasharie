
import { sb, $, $$, esc, ic, money, n, ago, dateAr, dubaiDate, dayAr, whenAr, toast, sheet, confirmBox, busy, errMsg, waLink, normPhone, localPhone, copy, siteUrl, countAr, REGIONS, regionName, slotText, parseNum, SHIP_ST } from '../core.js?v=63';
import { gmaps } from '../map.js?v=63';
import { fixSheet, reasonSheet, doneSheet, kpi, empty, emChips, safe, saveExcel } from './pt-ui.js?v=63';

let X, tab = 'new', q = '', DRV = null;
const H = (...a) => X.H(...a), CUR = () => X.CUR(), has = p => X.has(p);
const drivers = async f => { if (!DRV || f) { const { data } = await sb.rpc('driver_list'); DRV = data || []; } return DRV; };
export const views = c => {
  X = c;
  return { ship: vShip, money: vMoney, drivers: vDrivers, rates: vRates,
    steps: () => [[Object.keys(X.P.rates || {}).length > 0, "Enter your area prices", '#rates'], [X.P.takes, "Turn on accepting orders", '#rates'], [X.C.drivers > 0, "Add a driver", '#drivers']],
    alerts: () => X.C.new && has('ship') ? `<a class="lvlcard" href="#ship" style="margin-bottom:14px;background:var(--g);border-color:var(--g);color:#fff">${ic('truck', 22)}<span class="grow"><b>${countAr(X.C.new, 'طلب')} waiting for your reply</b><span class="small" style="display:block;color:#CFE0D6">An order is cancelled if you don’t reply within 12 hours</span></span>${ic('fwd', 18)}</a>` : '',
    kpis: () => kpi("Orders in progress", n(X.C.live), "Accepted or on the way", has('ship') ? '#ship' : '') + kpi("Delivered this month", n(X.C.month)) + kpi("Fees this month", money(X.C.earn), "Before settling with stores", has('money') ? '#money' : '') + kpi("Returned to the store", n(X.C.back), "This month"),
    main: async el => { const D = X.C.days || [], mx = Math.max(1, ...D.map(x => x.n)); el.innerHTML = `<div class="card pad"><div class="row between"><b class="h3">Daily deliveries</b><span class="tiny muted">Last 14 days</span></div>${D.some(x => x.n) ? `<div class="bars" role="img" aria-label="Chart of orders delivered each day">${D.map(x => `<div title="${x.d}: ${x.n}"><span class="num" style="font-size:11px">${x.n || ''}</span><i style="height:${Math.round(x.n / mx * 100)}%"></i><span>${Number(x.d.slice(8))}</span></div>`).join('')}</div>` : "<p class=\"small muted\" style=\"margin:10px 0 0\">Your first delivered order will appear here.</p>"}</div>`; },
    how: ["The store chooses you from inside its order and sees your price for the customer’s area.", "You accept the order, choose the driver, and send them its link on WhatsApp.", "The driver presses “I picked it up” and “I delivered it”, and the store and customer get the update.", "From “Accounts” you transfer to the store what you collected minus your fee, and the store confirms."] };
};

const TABS = [['new', "New"], ['live', "In progress"], ['done', "Closed"]];
const when = h => h.delivery_date ? `${dayAr(h.delivery_date)}${slotText(h.info) ? ' · ' + slotText(h.info) : ''}` : h.due_at ? whenAr(h.due_at) : "Price on request";
const drvUrl = h => siteUrl() + 'driver?k=' + h.key;
let LIST = [];
async function vShip() {
  const { data, error } = await sb.rpc('partner_ships', { p_tab: tab }); if (error) throw error;
  if (CUR() !== 'ship') return;
  LIST = data; const off = !X.P.takes || !Object.keys(X.P.rates || {}).length;
  $('#view').innerHTML = `${H("Delivery", X.C.month ? `You delivered ${countAr(X.C.month, 'طلب')} this month` : "Store orders reach you here")}
${!X.P.is_active ? "<div class=\"note n-bad\" style=\"margin-bottom:14px\"><b>Your account was suspended by the Souq team.</b> You won’t receive new orders. Message us on WhatsApp.</div>" : off ? `<div class="note n-warn" style="margin-bottom:14px"><b>Stores can’t see you yet.</b> ${has('rates') ? "<a href=\"#rates\"><b>Enter your prices and turn on accepting</b></a>" : "The company owner needs to enter the prices and turn on accepting"}.</div>` : ''}
<div class="tabs" role="tablist" style="max-width:460px;margin-bottom:14px">${TABS.map(([k, l]) => `<button role="tab" data-t="${k}" aria-selected="${k === tab}">${l}${k === 'new' && X.C.new ? ` (${X.C.new})` : k === 'live' && X.C.live ? ` (${X.C.live})` : ''}</button>`).join('')}</div>
${LIST.length > 3 || tab === 'done' && LIST.length ? `<div class="row" style="gap:8px;margin-bottom:12px"><label class="sr" for="fs">Search</label><input class="input" id="fs" type="search" placeholder="Search by order number, store or driver" value="${esc(q)}">${tab === 'done' ? `<button class="btn btn-l" id="xl">${ic('download', 17)} Excel</button>` : ''}</div>` : ''}
<div class="col" id="lst" style="gap:12px">${LIST.length ? LIST.map(card).join('') : `<div class="card empty"><b>${{ new: "No new orders", live: "No orders in progress", done: "No finished orders" }[tab]}</b>${tab === 'new' ? "As soon as a store sends you an order, it appears here." : ''}</div>`}</div>`;
  const fs = $('#fs'); if (fs) fs.oninput = () => { q = fs.value.trim(); const s = q.toLowerCase(); $$('#lst > article').forEach((a, i) => { const h = LIST[i]; a.hidden = !!s && ![h.number, h.store.name, h.driver, h.customer?.name, regionName(h.region)].some(x => String(x || '').toLowerCase().includes(s)); }); }; if (fs && q) fs.oninput();
  const xl = $('#xl'); if (xl) xl.onclick = () => saveExcel("Delivery " + X.P.name, [["Delivery", [["Order", "Status", "Store", "Area", "The driver", "Collection", "Fee", "Date", "Reason"], ...LIST.map(h => [h.number, SHIP_ST[h.status][0], h.store.name, regionName(h.region), h.driver || '', h.collected ?? '', h.status === 'returned' ? h.return_fee : h.price, dubaiDate(h.closed_at || h.sent_at), h.reason || ''])]]]);
  $$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; vShip(); });
  $$('[data-a]').forEach(b => b.onclick = () => act(LIST.find(h => h.id === b.dataset.h), b.dataset.a, b));
}
function card(h) {
  const [l, c] = h.status === 'sent' ? ["Waiting for your reply", 'b-gold'] : SHIP_ST[h.status], s = h.store, cu = h.customer;
  const B = (a, t, k = 'btn-l') => `<button class="btn ${k}" data-a="${a}" data-h="${h.id}">${t}</button>`;
  const pick = s.lat ? gmaps(s.lat, s.lng) : '';
  const acts = { sent: `<div class="g sm-2" style="gap:8px">${B('accept', ic('check', 18) + " Accept the order", 'btn-p')}${B('reject', "Decline", 'btn-bad')}</div>`,
    accepted: `${h.pending ? "<div class=\"note n-warn small\">The store changed the order and is waiting for the customer to agree. Don’t pick it up yet, and the amount may change.</div>" : ''}${h.driver ? '' : B('driver', ic('user', 18) + " Assign driver", 'btn-p btn-block')}<div class="g sm-2" style="gap:8px">${h.pending ? '' : B('picked', "We picked it up from the store", h.driver ? 'btn-p' : 'btn-l')}${B('reject', "Decline", 'btn-bad')}</div>`,
    picked: `<div class="g sm-2" style="gap:8px">${B('delivered', ic('check', 18) + " Delivered", 'btn-p')}${B('failed', "Not delivered", 'btn-bad')}</div>`,
    failed: `<div class="g sm-2" style="gap:8px">${B('picked', "We’ll try again", 'btn-p')}${B('returned', "We returned it to the store")}</div>` }[h.status] || (h.can_fix ? B('fix', ic('edit', 16) + " Wrong amount? Correct it", 'btn-l btn-block') : '');
  return `<article class="card ocard"><div class="oh"><b class="num" style="font-size:16px">${esc(h.number)}</b><span class="badge ${c}">${l}</span>${h.status === 'accepted' && !['ready', 'out'].includes(h.order_status) ? "<span class=\"badge b-warn\">The store is preparing it</span>" : h.status === 'accepted' ? "<span class=\"badge b-ok\">Ready for pickup</span>" : ''}<span class="grow"></span><span class="small muted">${ago(h.closed_at || h.sent_at)}</span></div>
<div class="ob">
<div class="kv"><span>${ic('store', 15)} From</span><span><b>${esc(s.name)}</b> · ${esc([s.area, s.emirate].filter(Boolean).join(", "))}</span></div>
<div class="kv"><span>${ic('pin', 15)} To</span><span><b>${esc(regionName(h.region))}</b>${cu?.area ? ' · ' + esc(cu.area) : ''}</span></div>
${['delivered', 'returned', 'rejected', 'cancelled'].includes(h.status) ? '' : `<div class="kv"><span>${ic('clock', 15)} Time</span><span>${esc(when(h))}</span></div>`}
<div class="kv"><span>${ic('box', 15)} Items</span><span>${h.items.map(i => `${esc(i.name)} × ${i.qty}`).join(", ")}</span></div>
<div class="kv"><span>${ic('wallet', 15)} The driver collects</span><b class="num">${h.collected != null ? money(h.collected) : h.collect > 0 ? money(h.collect) : "Nothing"}</b></div>
<div class="kv"><span>Delivery fee</span><b class="num">${money(h.price)}</b></div>
${cu && !['delivered', 'returned'].includes(h.status) ? `<div class="kv"><span>${ic('user', 15)} Customer</span><span>${esc(cu.name || '')} · <a href="tel:+${esc(cu.phone)}" dir="ltr">${esc(localPhone(cu.phone))}</a></span></div>` : ''}
${h.note ? `<div class="note n-info small">${ic('edit', 13)} ${esc(h.note)}</div>` : ''}${h.reason ? `<div class="note ${h.status === 'failed' ? 'n-warn' : 'n-bad'} small">${esc(h.reason)}</div>` : ''}
${fixLog(h)}${h.driver && !['rejected', 'cancelled'].includes(h.status) ? `<div class="card row" style="padding:10px 12px;gap:10px;box-shadow:none;background:var(--cream)">${ic('truck', 18)}<span class="grow small">Driver: <b>${esc(h.driver)}</b></span>${h.key ? `<button class="link small" data-a="driver" data-h="${h.id}">Change</button><button class="btn btn-wa btn-sm" data-a="wa" data-h="${h.id}">${ic('wa', 15)} Send link</button>` : ''}</div>` : ''}
${acts}
${cu && ['accepted', 'picked', 'failed'].includes(h.status) ? `<div class="row wrapx" style="gap:14px">${pick ? `<a class="small" href="${esc(pick)}" target="_blank" rel="noopener">${ic('pin', 14)} Store location</a>` : ''}${safe(cu.location) ? `<a class="small" href="${esc(cu.location)}" target="_blank" rel="noopener">${ic('pin', 14)} Customer location</a>` : ''}${s.phone ? `<a class="small" href="${waLink(s.phone, `Hello, about the delivery of order ${h.number}`)}" target="_blank" rel="noopener">${ic('wa', 14)} Contact the store</a>` : ''}</div>` : ''}
</div></article>`;
}
const fixLog = h => (h.fixes || []).map(x => `<span class="tiny muted">The amount was corrected from ${money(x.from || 0)} to ${money(x.to)} · ${esc(x.by || '')} · ${dateAr(x.at)} · ${esc(x.why)}</span>`).join('');
const fix = (h, after) => fixSheet(h, async (v, t) => { const { error } = await sb.rpc('ship_fix', { p_id: h.id, p_amount: v, p_reason: t }); if (error) return errMsg(error); toast("Amount corrected, and the store was notified"); await X.reload(); after(); });
async function run(h, a, p = {}) {
  const { error } = await sb.rpc('ship_act', { p_id: h.id, p_action: a, p });
  if (error) { if (/bad_transition|not_allowed/.test(error.message)) { $$('.ovl').forEach(x => x.remove()); document.body.style.overflow = ''; vShip(); } toast(errMsg(error), true); return false; }
  await X.reload();
  return true;
}
const drvMsg = h => `${h.driver}, you have delivery ${h.number} from ${h.store.name} to ${regionName(h.region)}.\nDetails and location are here. Press after each step:\n${drvUrl(h)}`;
async function act(h, a, btn) {
  if (!h) return;
  if (a === 'fix') return fix(h, vShip);
  if (a === 'wa') return open(waLink(h.driver_phone, drvMsg(h)), '_blank', 'noopener');
  if (a === 'accept') { busy(btn, true); const ok = await run(h, 'accept'); busy(btn, false); if (ok) { toast("You accepted the order, and the store was notified"); tab = 'live'; vShip(); } return; }
  if (a === 'picked') { if (!await confirmBox(h.status === 'failed' ? "Trying again? The customer gets a notification that the order is on the way." : "Did you pick up the order from the store? The customer gets a notification that it’s on the way.", "Yes")) return; busy(btn, true); const ok = await run(h, 'picked'); busy(btn, false); if (ok) vShip(); return; }
  if (a === 'driver') {
    const last = (await drivers(true)).filter(d => d.on).map(d => ({ n: d.name, p: d.phone, live: d.live }));
    const s = sheet("The driver", `<form class="col" id="df" style="gap:12px" novalidate>${last.length ? `<div class="row wrapx" style="gap:6px">${last.map((d, i) => `<button type="button" class="chip" data-d="${i}">${esc(d.n)}${d.live ? ` <span class="tiny muted">Has ${d.live}</span>` : ''}</button>`).join('')}</div>` : ''}
<div class="field"><label class="label" for="dn">Their name</label><input class="input" id="dn" maxlength="60" value="${esc(h.driver || '')}"></div><div class="field"><label class="label" for="dp">Their mobile (WhatsApp)</label><input class="input" id="dp" inputmode="tel" dir="ltr" style="text-align:left" placeholder="05xxxxxxxx" value="${esc(localPhone(h.driver_phone))}"><span class="hint">We prepare a link for them with the location, the amount and the delivery buttons, no account needed. If you change the driver, the old link stops.</span></div><div class="err" id="de" role="alert"></div><button class="btn btn-p">Save and prepare the link</button></form>`);
    $$('[data-d]', s.body).forEach(b => b.onclick = () => { const d = last[+b.dataset.d]; $('#dn', s.body).value = d.n; $('#dp', s.body).value = localPhone(d.p); });
    $('#df', s.body).onsubmit = async e => {
      e.preventDefault(); const nm = $('#dn', s.body).value.trim(), ph = normPhone($('#dp', s.body).value);
      if (nm.length < 2) return $('#de', s.body).textContent = "Enter the driver’s name"; if (!/^\d{11,15}$/.test(ph)) return $('#de', s.body).textContent = "Enter a valid mobile, e.g. 0501234567";
      busy(e.submitter, true); const ok = await run(h, 'driver', { name: nm, phone: ph }); busy(e.submitter, false); if (!ok) return;
if (!DRV.some(d => d.phone === ph)) sb.rpc('driver_save', { p_id: null, p_name: nm, p_phone: ph }).then(() => { });
      s.close(); await vShip(); const x = LIST.find(y => y.id === h.id); if (!x?.key) return;
      const z = sheet("The driver’s link is ready", `<div class="col" style="gap:12px"><p class="small" style="margin:0;line-height:1.9">Send it to <b>${esc(nm)}</b>. It shows the store and customer locations and the amount. They press “I picked it up” and “I delivered it”, and everyone gets the update.</p><a class="btn btn-wa" href="${waLink(ph, drvMsg(x))}" target="_blank" rel="noopener">${ic('wa', 18)} Send it on WhatsApp</a><button class="btn btn-l" id="cpd">${ic('copy', 16)} Copy link</button></div>`);
      $('#cpd', z.body).onclick = () => copy(drvUrl(x), "Link copied");
    };
    return;
  }
  if (a === 'delivered') return doneSheet(h, async amt => { const ok = await run(h, 'delivered', { amount: amt }); if (ok) { toast("Delivery recorded"); vShip(); } return ok; });
  const R = { reject: ["Decline the order", ["No driver available", "The area is too far", "The time doesn’t suit us"], "Declined", "The store sees the reason and chooses another company."], failed: ["Order not delivered", ["The customer isn’t answering", "Wrong address", "The customer asked for another time", "The customer refused to receive it"], "Recorded", "It reaches the store right away. Then you can try again or return the order."], returned: ["Return the order to the store", ["The customer refused to receive it", "We couldn’t reach the customer"], "Return recorded", h.return_fee > 0 ? `A return fee of ${h.return_fee} AED is charged to the store.` : ''] }[a];
  reasonSheet(R, h.reason, async t => { const ok = await run(h, a, { text: t }); if (ok) { toast(R[2]); vShip(); } return ok; });
}

async function vDrivers() {
  const L = await drivers(true); if (CUR() !== 'drivers') return;
  $('#view').innerHTML = `${H("Drivers", "Performance over the last 30 days. Drivers don’t need an account, they work from the order link", `<button class="btn btn-p" id="dN">${ic('plus', 18)} New driver</button>`)}
<div class="g sm-1 md-2" style="gap:12px">${L.length ? L.map(d => `<article class="card pad col" style="gap:10px${d.on ? '' : ';opacity:.65'}"><div class="row between"><span class="col" style="gap:2px"><b>${esc(d.name)}</b><a class="small" href="tel:+${esc(d.phone)}" dir="ltr" style="text-align:left">${esc(localPhone(d.phone))}</a></span><span class="badge ${d.on ? d.live ? 'b-ok' : 'b-new' : 'b-bad'}">${d.on ? d.live ? `Has ${d.live}` : "Available" : "Suspended"}</span></div>
<div class="pt-mini"><span><b class="num">${n(d.done)}</b> delivered</span><span><b class="num">${n(d.back)}</b> returned</span><span><b class="num">${money(d.cash)}</b> collected</span></div>
<div class="row wrapx" style="gap:8px"><a class="btn btn-wa btn-sm" href="${waLink(d.phone)}" target="_blank" rel="noopener">${ic('wa', 15)} WhatsApp</a><button class="btn btn-l btn-sm" data-de="${d.id}">${ic('edit', 15)} Edit</button></div></article>`).join('') : `<div style="grid-column:1/-1">${empty("You have no drivers", "Add them once, and choose from them for each order.")}</div>`}</div>`;
  const ed = d => {
    const s = sheet(d ? "Edit driver" : "New driver", `<form class="col" id="dv" style="gap:12px" novalidate><div class="field"><label class="label" for="vn">Their name</label><input class="input" id="vn" maxlength="60" value="${esc(d?.name || '')}"></div><div class="field"><label class="label" for="vp">Their mobile (WhatsApp)</label><input class="input" id="vp" inputmode="tel" dir="ltr" style="text-align:left" placeholder="05xxxxxxxx" value="${esc(localPhone(d?.phone))}"></div>${d ? `<label class="switch"><input type="checkbox" id="vo" ${d.on ? 'checked' : ''}><span class="tr"></span><span>Works with us</span></label>` : ''}<div class="err" id="ve" role="alert"></div><button class="btn btn-p">Save</button></form>`);
    $('#dv', s.body).onsubmit = async e => {
      e.preventDefault(); const nm = $('#vn', s.body).value.trim(), ph = normPhone($('#vp', s.body).value), er = $('#ve', s.body); if (nm.length < 2) return er.textContent = "Enter the driver’s name"; if (!/^\d{11,15}$/.test(ph)) return er.textContent = "Enter a valid mobile, e.g. 0501234567";
      busy(e.submitter, true); const { error } = await sb.rpc('driver_save', { p_id: d?.id || null, p_name: nm, p_phone: ph, p_on: $('#vo', s.body)?.checked ?? true }); busy(e.submitter, false); if (error) return er.textContent = errMsg(error); s.close(); toast("Saved"); X.reload(); vDrivers();
    };
  };
  $('#dN').onclick = () => ed(null); $$('[data-de]').forEach(b => b.onclick = () => ed(L.find(d => d.id == b.dataset.de)));
}

async function vRates() {
  const R = X.P.rates || {};
  $('#view').innerHTML = `${H("Prices", "The store sees your price for the customer’s emirate and sends you the order with one tap")}
<form id="rf" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:10px"><label class="switch"><input type="checkbox" id="tk" ${X.P.takes ? 'checked' : ''}><span class="tr"></span><span>We’re accepting orders now</span></label><span class="hint">If you turn it off, you won’t receive new orders. You can still finish the ones you have.</span></div>
<fieldset class="card pad col" style="gap:10px;border:1px solid var(--line);margin:0"><legend class="sr">Where you pick up from</legend><b class="h3">Where do you pick up from?</b><span class="hint" style="margin-top:-6px">Only stores in the emirates you choose can see you. If you choose none, it means all emirates.</span>${emChips(X.P.emirates)}</fieldset>
<div class="card pad col" style="gap:10px"><b class="h3">Delivery price to</b><span class="hint" style="margin-top:-6px">In AED. Leave areas you don’t deliver to empty.</span><div class="g sm-2 md-3" style="gap:10px">${REGIONS.map((r, i) => `<div class="field" style="margin:0"><label class="label" for="r${i}">${regionName(r)}</label><input class="input" id="r${i}" data-r="${r}" inputmode="decimal" value="${R[r] ?? ''}" placeholder="Not served"></div>`).join('')}</div></div>
<div class="card pad col" style="gap:12px"><div class="field" style="margin:0"><label class="label" for="rfee">Return fee if the customer doesn’t receive it (AED)</label><input class="input" id="rfee" inputmode="decimal" value="${X.P.return_fee || ''}" placeholder="0" style="max-width:180px"><span class="hint">The store sees it before sending you the order.</span></div>
<div class="field" style="margin:0"><label class="label" for="nt">Note for stores (optional)</label><input class="input" id="nt" maxlength="200" value="${esc(X.P.ship_note || '')}" placeholder="E.g. we pick up until 6 pm, and we have chilled cars"></div></div>
<div class="err" id="er" role="alert"></div><button class="btn btn-p">Save</button></form>`;
  $('#rf').onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#er').textContent = m; $('#er').scrollIntoView({ block: 'center' }); }, rates = {}; er('');
    for (const x of $$('[data-r]')) { if (!x.value.trim()) continue; const v = parseNum(x.value); if (!(v >= 0 && v <= 2000)) { x.focus(); return er(`The price for ${regionName(x.dataset.r)} must be a number from 0 to 2000`); } rates[x.dataset.r] = v; }
    const fee = parseNum($('#rfee').value) ?? 0; if (!(fee >= 0 && fee <= 2000)) return er("The return fee must be a number");
    if ($('#tk').checked && !Object.keys(rates).length) return er("Enter a price for at least one area so you can accept orders");
    busy(e.submitter, true); const { error } = await sb.rpc('partner_save', { p: { rates, takes: $('#tk').checked, return_fee: fee, ship_note: $('#nt').value.trim(), emirates: $$('[data-e]:checked').map(c => c.value) } }); busy(e.submitter, false);
    if (error) return er(errMsg(error)); await X.reload(); toast("Saved");
  };
}

const SET_ST = { sent: ["Waiting for the store to confirm", 'b-warn'], ok: ["Confirmed", 'b-ok'], disputed: ["Disputed by the store", 'b-bad'] };
async function vMoney() {
  const { data: D, error } = await sb.rpc('partner_money'); if (error) throw error;
  if (CUR() !== 'money') return;
  const give = D.stores.filter(s => s.net > 0).reduce((a, s) => a + Number(s.net), 0), take = D.stores.filter(s => s.net < 0).reduce((a, s) => a - Number(s.net), 0);
  $('#view').innerHTML = `${H("Account", "What the driver collected minus the delivery fee")}
<div class="g sm-2" style="gap:12px;margin-bottom:14px"><div class="card kpi"><span>You owe stores</span><b class="num">${money(give)}</b></div><div class="card kpi"><span>Stores owe you</span><b class="num">${money(take)}</b></div></div>
<div class="note n-info small" style="margin-bottom:14px">Souq Almasharie doesn’t receive any amount. Transfer to the store directly and record it here so the store confirms and the account is closed.</div>
<div class="col" style="gap:12px">${D.stores.length ? D.stores.map((s, i) => `<article class="card pad col" style="gap:8px"><div class="row between wrapx"><b>${esc(s.name)}</b><b class="num" style="color:${s.net >= 0 ? 'var(--g)' : '#8A6510'}">${s.net >= 0 ? "You owe" : "They owe you"} ${money(Math.abs(s.net))}</b></div>
<span class="small muted">${countAr(s.n, 'طلب')} · you collected ${money(s.collected)} · your fee ${money(s.charge)}</span>
<details><summary class="small">Details</summary><div class="col" style="gap:0;margin-top:6px">${s.list.map(x => `<div class="row between small" style="padding:7px 0;border-top:1px dashed var(--line)"><span>${esc(x.number)}${x.status === 'returned' ? " · returned" : ''} <span class="tiny muted">${dateAr(x.at)}</span></span><span class="row" style="gap:10px"><span class="num">${n(x.collected)} − ${n(x.charge)}</span>${x.id && x.status === 'delivered' ? `<button class="link small" data-fx="${x.id}">Correct it</button>` : ''}</span></div>${fixLog(x)}`).join('')}</div></details>
<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-x="${i}" aria-label="Download the statement for ${esc(s.name)}">${ic('download', 15)} Statement</button><button class="btn btn-p btn-sm" data-s="${s.id}">${s.net >= 0 ? "Record that you transferred it" : "Record that you received it"}</button>${s.phone ? `<a class="btn btn-wa btn-sm" href="${waLink(s.phone, `Hello, this is ${X.P.name}. Delivery account: ${s.net >= 0 ? "we owe you" : "you owe us"} AED ${Math.abs(s.net)} for ${s.n} ${+(s.n) === 1 ? 'order' : 'orders'}.`)}" target="_blank" rel="noopener">${ic('wa', 15)} Message them</a>` : ''}</div></article>`).join('') : "<div class=\"card empty\"><b>All accounts are settled</b> Once a new order is delivered, its account appears here.</div>"}</div>
${D.settles.length ? `<h2 class="h3" style="margin:20px 0 10px">Log</h2><div class="card pad col" style="gap:0">${D.settles.map(t => `<div class="col" style="gap:3px;padding:10px 0;border-top:1px solid var(--line)"><div class="row between wrapx small"><span><b>${esc(t.store || "Store")}</b> · ${t.amount >= 0 ? "You transferred" : "You received"} <b class="num">${money(Math.abs(t.amount))}</b> · ${esc(t.method)}</span><span class="badge ${SET_ST[t.status][1]}">${SET_ST[t.status][0]}</span></div><span class="tiny muted">${dateAr(t.at)} · ${countAr(t.n, 'طلب')}${t.note ? ' · ' + esc(t.note) : ''}</span>${t.reply ? `<span class="small" style="color:var(--bad)">${esc(t.reply)}</span>` : ''}</div>`).join('')}</div>` : ''}`;
  $$('[data-fx]').forEach(b => b.onclick = () => fix(D.stores.flatMap(s => s.list).find(x => x.id === b.dataset.fx), vMoney));
  $$('[data-x]').forEach(b => b.onclick = () => { const s = D.stores[+b.dataset.x]; saveExcel(`Statement ${s.name}`, [["Statement", [["Order", "Date", "Status", "driver collected", "Delivery fee", "Net"], ...s.list.map(x => [x.number, dubaiDate(x.at), SHIP_ST[x.status][0], x.collected, x.charge, x.collected - x.charge]), ["Total", '', '', s.collected, s.charge, s.net]]]]); });
  $$('[data-s]').forEach(b => b.onclick = () => {
    const st = D.stores.find(x => x.id == b.dataset.s), g = st.net >= 0;
    const s = sheet(g ? "Transfer to the store" : "Received from the store", `<form class="col" id="sf" style="gap:12px"><div class="note n-info small">${esc(st.name)}: <b class="num">${money(Math.abs(st.net))}</b> For ${countAr(st.n, 'طلب')}. ${g ? "Record it after you transfer the full amount." : "Record it after you receive the full amount."}</div><div class="field"><label class="label" for="sm">Method</label><select class="select" id="sm"><option>Bank transfer</option><option>Cash</option></select></div><div class="field"><label class="label" for="sn">Note (optional)</label><input class="input" id="sn" maxlength="120" placeholder="E.g. transfer number"></div><div class="err" id="se" role="alert"></div><button class="btn btn-p">${g ? "We transferred the amount" : "We received the amount"}</button></form>`);
    $('#sf', s.body).onsubmit = async e => { e.preventDefault(); busy(e.submitter, true); const { error } = await sb.rpc('partner_settle', { p_store: st.id, p_net: st.net, p_method: $('#sm', s.body).value, p_note: $('#sn', s.body).value.trim() || null }); busy(e.submitter, false); if (error) { $('#se', s.body).textContent = errMsg(error); return; } s.close(); toast("Recorded, and the store was notified to confirm"); vMoney(); };
  });
}
