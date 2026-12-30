
import { arNew, tr, sb, $, $$, esc, ic, money, n, ago, dateAr, dubaiDate, toast, sheet, confirmBox, busy, errMsg, waLink, countAr, thumb, parseNum, storeUrl } from '../core.js?v=62';
import { gmaps } from '../map.js?v=62';
import { reasonSheet, kpi, empty, pic, tabsH, Q_ST, linesH, field, saveExcel } from './pt-ui.js?v=62';

let X, tab = 'new', L = [];
const r2 = x => Math.round(x * 100) / 100, day = k => new Date(Date.now() + 4 * 36e5 + k * 864e5).toISOString().slice(0, 10);
export const views = c => {
  X = c;
  return { quotes: vQuotes, items: vItems,
    steps: () => [[X.C.items > 0, "Add your products and prices", '#items'], [X.P.takes, "Turn on accepting orders", '#info']],
    alerts: () => X.C.new && X.has('quotes') ? `<a class="lvlcard" href="#quotes" style="margin-bottom:14px;background:var(--g);border-color:var(--g);color:#fff">${ic('orders', 22)}<span class="grow"><b>${countAr(X.C.new, 'متجر')} waiting for your price</b><span class="small" style="display:block;color:#CFE0D6">A quick reply helps the store choose you</span></span>${ic('fwd', 18)}</a>` : '',
    kpis: () => kpi("Quotes waiting for the store", n(X.C.offered), "You sent them and they haven’t replied", X.has('quotes') ? '#quotes' : '') + kpi("Orders to prepare", n(X.C.live), "The store accepted them", X.has('quotes') ? '#quotes' : '') + kpi("Sales this month", money(X.C.month), "Accepted quotes") + kpi("Stores you’ve dealt with", n(X.C.stores)),
    main: async el => { if (!X.has('quotes')) return; const { data } = await sb.rpc('partner_quotes', { p_tab: 'live' }); el.innerHTML = `<div class="card pad"><b class="h3">Orders to prepare now</b>${data?.length ? data.slice(0, 6).map(q => `<a class="pt-row" href="#quotes">${pic(q.logo, 'store', 38, 10)}<span class="grow"><b class="small">${esc(q.store_name)}</b><br><span class="tiny muted">${countAr(q.lines.length, 'صنف')} · ${Q_ST[q.status][0]}</span></span><b class="num small">${money(q.total)}</b></a>`).join('') : "<p class=\"small muted\" style=\"margin:8px 0 0\">No orders in progress.</p>"}</div>`; },
    how: ["You add your products with prices and minimum quantities, and stores see them.", "A store chooses items and quantities and asks for a quote.", "You reply with the price, delivery and preparation time, and they accept or not.", "You deliver it, and they press “I received it”. Payment is directly between you."] };
};

const TABS = () => [['new', "New", X.C.new, 1], ['wait', "Waiting for the store", X.C.offered], ['live', "In progress", X.C.live], ['done', "Closed"]];
async function vQuotes() {
  const { data, error } = await sb.rpc('partner_quotes', { p_tab: tab }); if (error) throw error; if (X.CUR() !== 'quotes') return; L = data;
  $('#view').innerHTML = `${X.H("Quote requests", "Stores ask, and you reply with a price", tab === 'done' && L.length ? `<button class="btn btn-l" id="xl">${ic('download', 17)} Excel</button>` : '')}
${!X.P.takes ? `<div class="note n-warn" style="margin-bottom:14px"><b>Accepting is paused.</b> ${X.OWN ? "<a href=\"#info\"><b>Turn it on from your details</b></a>" : "The account owner needs to turn it on"}.</div>` : ''}${tabsH(TABS(), tab)}
<div class="col" style="gap:12px">${L.length ? L.map(card).join('') : empty({ new: "No new orders", wait: "No quotes waiting for a reply", live: "No orders in progress", done: "No finished orders" }[tab], tab === 'new' ? "As soon as a store asks you for a price, it appears here." : '')}</div>`;
  $$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; vQuotes(); });
  $$('[data-a]').forEach(b => b.onclick = () => act(L.find(q => q.id == b.dataset.q), b.dataset.a, b));
  const xl = $('#xl'); if (xl) xl.onclick = () => saveExcel("orders " + X.P.name, [["Orders", [["Number", "Store", "Emirate", "Status", "Items", "Delivery", "Total", "Date", "Reason"], ...L.map(q => [q.id, q.store_name, q.emirate || '', Q_ST[q.status][0], q.lines.map(l => `${l.name} × ${l.qty}`).join(", "), +q.delivery_fee, q.total ?? '', dubaiDate(q.asked_at), q.reason || ''])]]]);
}
function card(q) {
  const [l, c] = q.status === 'asked' ? ["Waiting for your price", 'b-gold'] : q.status === 'offered' ? ["With the store", 'b-new'] : Q_ST[q.status], B = (a, t, k = 'btn-l') => `<button class="btn ${k}" data-a="${a}" data-q="${q.id}">${t}</button>`;
  return `<article class="card ocard"><div class="oh">${pic(q.logo, 'store', 34, 10)}<span class="grow" style="min-width:0"><b class="clamp1">${esc(q.store_name || "Store")}</b><span class="tiny muted">No. ${q.id} · ${ago(q.asked_at)}</span></span><span class="badge ${c}">${l}</span></div><div class="ob">
<div class="kv"><span>${ic('pin', 15)} Location</span><span>${esc([q.area, q.emirate].filter(Boolean).join(", ") || "Not set")}</span></div>${linesH(q)}
${q.note ? `<div class="note n-info small">${esc(q.note)}</div>` : ''}${q.status !== 'asked' && q.days != null ? `<span class="small muted">Preparation ${q.days ? countAr(q.days, 'يوم') : "same day"}${q.status === 'offered' ? ` · quote valid until ${dateAr(q.valid_until)}` : ''}</span>` : ''}${q.reason ? `<div class="note n-bad small">${esc(q.reason)}</div>` : ''}
${{ asked: `<div class="g sm-2" style="gap:8px">${B('offer', ic('wallet', 17) + " Reply with a price", 'btn-p')}${B('reject', "Decline", 'btn-bad')}</div>`, offered: `<div class="g sm-2" style="gap:8px">${B('offer', ic('edit', 16) + " Edit quote")}${B('reject', "Withdraw quote", 'btn-bad')}</div>`, accepted: `<div class="g sm-2" style="gap:8px">${B('sent', ic('truck', 17) + " It’s on its way", 'btn-p')}${B('cancel', "I can’t complete it", 'btn-bad')}</div>`, sent: `<span class="small muted">Waiting for the store to press “I received it”.</span>${B('cancel', "It didn’t happen, cancel the order", 'btn-l btn-sm')}` }[q.status] || ''}
<div class="row wrapx" style="gap:14px">${q.whatsapp ? `<a class="small" href="${waLink(q.whatsapp, `Hello, I’m from ${X.P.name}, about quote request number ${q.id} on Souq Almasharie`)}" target="_blank" rel="noopener">${ic('wa', 14)} Contact the store</a>` : ''}${q.slug ? `<a class="small" href="${storeUrl(q.slug)}" target="_blank" rel="noopener">${ic('store', 14)} View store</a>` : ''}${q.lat ? `<a class="small" href="${esc(gmaps(q.lat, q.lng))}" target="_blank" rel="noopener">${ic('pin', 14)} Location</a>` : ''}</div></div></article>`;
}
async function act(q, a, btn) {
  if (a === 'offer') return offer(q);
  const run = async (p = {}) => { const { error } = await sb.rpc('quote_act', { p_id: q.id, p_action: a, p }); if (error) { toast(errMsg(error), true); if (/bad_transition/.test(error.message)) vQuotes(); return false; } toast("Saved, and the store was notified"); await X.reload(); vQuotes(); return true; };
  if (a === 'sent') { if (!await confirmBox("Is the order on its way to the store?", "Yes")) return; busy(btn, true); await run(); return busy(btn, false); }
  reasonSheet(a === 'reject' ? ["Decline the order", ["The quantity is below the minimum", "We don’t deliver to this area", "We’ve run out of this item"], '', "The store sees the reason."] : ["Cancel request", q.status === 'sent' ? ["The store didn’t receive it", "The order was returned to us"] : ["The item ran out", "Our supply is late"], '', "The store accepted the quote, so contact them first."], '', t => run({ text: t }));
}
function offer(q) {
  const s = sheet("Quote for " + q.store_name, `<form class="col" id="of" style="gap:14px" novalidate><div class="col" style="gap:0">${q.lines.map((l, i) => `<div class="pt-off"><label class="grow small" for="p${i}"><b>${esc(l.name)}</b><br><span class="tiny muted">${esc(String(l.qty))} ${esc(tr(l.unit))}</span></label><span class="col" style="gap:2px"><input class="input num" id="p${i}" data-p="${i}" inputmode="decimal" value="${l.price ?? l.list ?? ''}" placeholder="Price of ${esc(tr(l.unit))}"><span class="tiny muted" data-s="${i}"></span></span></div>`).join('')}</div><span class="hint" style="margin-top:-6px">Price per unit. Leave items you don’t have empty.</span>
<div class="g sm-2" style="gap:10px">${field('of1', "Delivery (AED)", Number(q.delivery_fee) || '', "inputmode=\"decimal\" placeholder=\"0 = free\"")}${field('of2', "Preparation time (days)", q.days ?? '', "inputmode=\"numeric\" placeholder=\"E.g. 2\"")}</div>${field('of3', "Quote valid until", q.valid_until || day(7), `type="date" min="${day(0)}" max="${day(90)}"`)}
<div class="field"><label class="label" for="of4">Note (optional)</label><textarea class="textarea" id="of4" maxlength="500" style="min-height:70px">${esc(q.reply || '')}</textarea></div><div class="kv tot"><span>Total</span><b class="num" id="ot"></b></div><div class="err" id="oe" role="alert"></div><button class="btn btn-p">Send quote to the store</button></form>`);
  const val = x => { const t = $(x, s.body).value.trim(); return t ? parseNum(t) : null; };
  const calc = () => { let t = val('#of1') || 0; q.lines.forEach((l, i) => { const p = val('#p' + i), z = p >= 0 && p != null ? r2(p * l.qty) : null; $(`[data-s="${i}"]`, s.body).textContent = z == null ? '' : z + " AED"; t += z || 0; }); $('#ot', s.body).innerHTML = money(r2(t)); }; calc(); $('#of', s.body).oninput = calc;
  $('#of', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#oe', s.body), P = q.lines.map((_, i) => val('#p' + i)), f = val('#of1') ?? 0, d = val('#of2');
    if (P.some(p => p != null && !(p >= 0)) || !(f >= 0)) return er.textContent = "Prices must be numbers"; if (!P.some(p => p != null)) return er.textContent = "Enter a price for at least one item"; if (!Number.isInteger(d) || d < 0) return er.textContent = "Enter the preparation time in days (0 = same day)";
    busy(e.submitter, true); const { error } = await sb.rpc('quote_offer', { p_id: q.id, p_prices: P, p_fee: f, p_days: d, p_valid: $('#of3', s.body).value || null, p_text: $('#of4', s.body).value.trim() || null }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast("The quote reached the store"); await X.reload(); vQuotes();
  };
}

async function vItems() {
  const { data, error } = await sb.rpc('item_list'); if (error) throw error; if (X.CUR() !== 'items') return;
  $('#view').innerHTML = `${X.H("My products", data.length ? `${countAr(data.filter(i => i.is_active).length, 'منتج')} visible to stores` : "Stores choose from these when they ask for a price", `<button class="btn btn-p" id="iN">${ic('plus', 18)} New product</button>`)}
<div class="g sm-2 md-3 lg-3" style="gap:12px">${data.length ? data.map(i => `<button class="card pt-item" data-i="${i.id}" ${i.is_active ? '' : 'style="opacity:.6"'}><span class="im">${i.image_url ? `<img src="${esc(thumb(i.image_url))}" alt="" loading="lazy">` : ic('box', 30)}</span><span class="col" style="gap:3px;padding:10px 12px;text-align:left">${i.section ? `<span class="tiny muted">${esc(i.section)}</span>` : ''}<b class="small clamp2">${esc(i.name)}</b><span class="small"><b class="num" style="color:var(--g)">${i.price != null ? money(i.price) : "Price on request"}</b>${i.price != null ? ` <span class="tiny muted">/ ${esc(tr(i.unit))}</span>` : ''}</span><span class="tiny muted">Minimum quantity ${n(i.min_qty)} ${esc(tr(i.unit))}${i.is_active ? '' : " · hidden"}</span></span></button>`).join('') : `<div style="grid-column:1/-1">${empty("You haven’t added any products", "Add products that home businesses need: boxes, bags, stickers, raw materials.")}</div>`}</div>`;
  $('#iN').onclick = () => edit(null, data); $$('[data-i]').forEach(b => b.onclick = () => edit(data.find(i => i.id == b.dataset.i), data));
}
function edit(i, all) {
  let img = i?.image_url || '', up = null; const secs = [...new Set(all.map(x => x.section).filter(Boolean))];
  const s = sheet(i ? i.name : "New product", `<form class="col" id="if" style="gap:12px" novalidate><div class="row" style="gap:12px"><span id="ip">${pic(img, 'image', 84, 16)}</span><div class="col" style="gap:6px"><label class="btn btn-l btn-sm" for="ii">${img ? "Change photo" : "Add photo"}</label><input type="file" id="ii" accept="image/*" class="sr"></div></div>
${field('i1', "Name", i?.name, "maxlength=\"80\" placeholder=\"E.g. 20 cm cake box\"")}${field('i2', "Section (optional)", i?.section, `maxlength="40" list="isl" placeholder="E.g. boxes"`)}<datalist id="isl">${secs.map(x => `<option value="${esc(x)}">`).join('')}</datalist>
<div class="g sm-2" style="gap:10px">${field('i3', "Price (AED)", i?.price ?? '', "inputmode=\"decimal\" placeholder=\"Empty = price on request\"")}${field('i4', "Unit", i?.unit || "piece", "maxlength=\"20\" placeholder=\"piece, carton, kilo\"")}</div>${field('i5', "Minimum quantity", i?.min_qty ?? 1, 'inputmode="numeric" style="max-width:180px"')}
<div class="field"><label class="label" for="i6">Description (optional)</label><textarea class="textarea" id="i6" maxlength="300">${esc(i?.descr || '')}</textarea></div><label class="switch"><input type="checkbox" id="i7" ${!i || i.is_active ? 'checked' : ''}><span class="tr"></span><span>Visible to stores</span></label>
<div class="err" id="ie" role="alert"></div><button class="btn btn-p">Save</button>${i ? "<button type=\"button\" class=\"btn btn-bad\" id=\"ix\">Delete product</button>" : ''}</form>`);
  $('#ii', s.body).onchange = e => { const f = e.target.files[0]; if (!f) return; const lb = $('label[for=ii]', s.body); lb.textContent = "Uploading the photo…"; up = (async () => { try { const { uploadImage } = await import('../image.js?v=62'); img = await uploadImage('pt' + X.P.id, f, { folder: 'i', max: 900, thumb: 480 }); $('#ip', s.body).innerHTML = pic(img, 'image', 84, 16); lb.textContent = "Change photo"; } catch (er) { lb.textContent = "Add photo"; toast(errMsg(er), true); } })(); };
  $('#if', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#ie', s.body), v = x => $(x, s.body).value.trim(), pr = v('#i3') ? parseNum(v('#i3')) : null, mq = v('#i5') ? parseNum(v('#i5')) : 1;
    if (v('#i1').length < 2) return er.textContent = "Enter the product name"; if (pr != null && !(pr >= 0)) return er.textContent = "The price must be a number"; if (!Number.isInteger(mq) || mq < 1) return er.textContent = "The minimum quantity must be a valid number";
    busy(e.submitter, true); if (up) await up; const { error } = await sb.rpc('item_save', { p: { id: i?.id || null, name: v('#i1'), section: v('#i2'), price: pr, unit: arNew(v('#i4'), i?.unit), min_qty: mq, descr: v('#i6'), image_url: img || null, is_active: $('#i7', s.body).checked } }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast("Saved"); X.reload(); vItems();
  };
  const x = $('#ix', s.body); if (x) x.onclick = async () => { if (!await confirmBox(`Delete “${i.name}”? Past orders aren’t affected.`, "Delete", true)) return; const { error } = await sb.rpc('item_delete', { p_id: i.id }); if (error) return toast(errMsg(error), true); s.close(); toast("Deleted"); X.reload(); vItems(); };
}
