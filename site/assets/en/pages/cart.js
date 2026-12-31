import { sb, $, $$, esc, ic, chrome, money, moneyT, cart, toast, sheet, errMsg, busy, waLink, normPhone, localPhone, thumb, initial, siteUrl, track, MODES, FULFILL, ALLERGENS, myOrders, me, myRole, licBadge, CONFIGURED, exFor, kindOf, ABU, EMIRATES, regionName, emirateOf, feeFor, openInfo, deliveryDates, etaText, slotText, dayAr, payNames, payChips, canPickup, canDeliver, dlvUnset, feeText, pubRows, optPrice, optT, optOk, dayFull, contactOf, copy, copyNow, DL } from '../core.js?v=63';
import { gmaps } from '../map.js?v=63';

chrome({ tab: 'cart', search: false });
const app = $('#app');
const ME = { region: '', ...me.get(), loc: sessionStorage.getItem('sq_loc') || '', when: '' };
const DATES = {};
let STORES = {}, LIVE = {}, CHOICE = JSON.parse(sessionStorage.getItem('sq_fulfill') || '{}');

async function load() {
  const items = cart.all();
  if (!items.length) return draw();
  const sids = [...new Set(items.map(i => i.store_id))];
  const [st, pr, role] = await Promise.all([
    pubRows('stores', sids.map(Number)),
    pubRows('products', [...new Set(items.map(i => i.id))]),
    myRole().catch(() => null)
  ]);
  STORES = Object.fromEntries((st || []).map(s => [s.id, { ...s, claimed: s.claimed ?? !!s.owner_id }]));
  LIVE = Object.fromEntries((pr || []).map(p => [p.id, p]));
  if (role?.profile) { ME.name ||= role.profile.name || ''; ME.phone ||= localPhone(role.profile.phone); }
  cart.save(items.map(i => LIVE[i.id] ? { ...i, name: LIVE[i.id].name, name_ar: LIVE[i.id].name_ar, price: optPrice(LIVE[i.id], i.opts), img: (LIVE[i.id].images || [])[0] || '' } : i));
  draw();
}

const fulfillOpts = s => [['pickup', canPickup(s)], ['delivery', canDeliver(s)]].filter(x => x[1]).map(x => x[0]);
function feeOf(s, total, f) {
  if (f !== 'delivery') return 0;
  return feeFor(s, ME.region, total);
}

function delivText(s, total) {
  if (!s.delivery_fees) return s.fee_amount != null ? feeText(feeOf(s, total, 'delivery')) : "Delivery paid by you: agree the price with the store, or send your own driver";
  if (!ME.region) return "Choose your emirate to see the price and available days";
  const fee = feeOf(s, total, 'delivery');
  return fee == null ? `No delivery to ${regionName(ME.region)}` : `${regionName(ME.region)}: ${fee ? money(fee) : "Free"}`;
}
const prepOf = list => Math.max(0, ...list.map(i => LIVE[i.id]?.prep_days || 0));
const choiceOf = (sid, s) => { const o = s ? fulfillOpts(s) : []; return o.includes(CHOICE[sid]) ? CHOICE[sid] : o[0]; };
const planOf = s => ME.region ? s?.delivery_plan?.[ME.region] || null : null;
let emFirst = true;

function delivBox(sid, s, list, noArea) {
  const x = emFirst ? '' : sid; emFirst = false;
  const plan = noArea ? null : planOf(s), days = plan?.m === 'self' ? deliveryDates(s, ME.region, prepOf(list)) : [];
  if (DATES[sid] && !days.some(d => d.iso === DATES[sid])) delete DATES[sid];
  return `<div class="col" style="gap:12px;border:1px solid var(--line);border-radius:14px;padding:12px;background:var(--cream)">
<div class="g ${emirateOf(ME.region) === "Abu Dhabi" ? 'sm-2' : ''}" style="gap:10px"><div class="field"><label class="label" for="cem${x}">Emirate <span style="color:var(--bad)">*</span></label><select class="select" id="cem${x}" data-em><option value="">Choose your emirate</option>${EMIRATES.map(e => `<option ${e === emirateOf(ME.region) ? 'selected' : ''}>${e}</option>`).join('')}</select></div>
${emirateOf(ME.region) === "Abu Dhabi" ? `<div class="field"><label class="label" for="csub${x}">Where in Abu Dhabi?</label><select class="input" id="csub${x}" data-sub>${ABU.map(r => `<option value="${r}" ${r === ME.region ? 'selected' : ''}>${regionName(r)}</option>`).join('')}</select></div>` : ''}</div>
${noArea && ME.region ? `<div class="note n-warn small">${ic('truck', 14)} The store doesn’t deliver to ${esc(regionName(ME.region))}${canPickup(s) ? ". Choose “Pickup”" : ''}.</div>` : ''}
${days.length ? `<fieldset style="border:0;padding:0;margin:0"><legend class="label">Choose the delivery day <span style="color:var(--bad)">*</span></legend><div class="days">${days.map(d => `<label><input type="radio" name="d${sid}" value="${d.iso}" ${DATES[sid] === d.iso ? 'checked' : ''}><b>${d.day}</b><span>${d.date}</span></label>`).join('')}</div>${slotText(plan) ? `<span class="hint" style="display:block;margin-top:6px">${ic('clock', 13)} Time: ${slotText(plan)}</span>` : ''}</fieldset>` : ''}
${plan?.m === 'co' ? `<div class="small">${ic('truck', 14)} Reaches you ${esc(etaText(plan))} via ${esc(plan.co || "Courier company")}, once the order is prepared.</div>` : ''}
</div>`;
}

function draw() {
  const items = cart.all();
  if (!items.length) {
    app.innerHTML = `<div class="wrap sec"><div class="card empty"><span style="display:inline-flex;color:var(--gold);margin-bottom:8px">${ic('cart', 40)}</span><h1>Your cart is empty</h1>Browse the market and add what you like.<div class="row" style="justify-content:center;gap:8px;margin-top:16px"><a class="btn btn-p" href="/market">Go to the market</a>${myOrders.all().length ? "<a class=\"btn btn-l\" href=\"/orders\">My orders</a>" : ''}</div></div></div>`;
    return;
  }
  const groups = {};
  items.forEach(i => (groups[i.store_id] ||= []).push(i));

  const KN = { care: "a care product", perfume: "perfume", spices: "herbs or spices" }, sens = [...new Set(items.map(i => { const c = LIVE[i.id]?.category || STORES[i.store_id]?.category; return kindOf(c) === 'food' ? "food" : KN[c] || ((LIVE[i.id]?.allergens || []).length ? "a product with allergens" : ''); }).filter(Boolean))];
  emFirst = true;
  const fs = Object.entries(groups).map(([sid, list]) => ({ s: STORES[sid], f: choiceOf(sid, STORES[sid]), list }));
  const anyDel = fs.some(g => g.f === 'delivery');

  const anyWhen = fs.some(g => g.s && (g.f === 'pickup' || (g.f === 'delivery' && ME.region && !planOf(g.s))));
  app.innerHTML = `<div class="wrap" style="padding-top:18px">
<h1 class="h2" style="margin-bottom:4px">Cart</h1>
<p class="small muted" style="margin:0 0 14px">Each store gets its own order, confirms it and sets the time. You pay the store directly.</p>
${sens.length ? `<div class="note n-warn small row" style="gap:10px;align-items:flex-start;margin-bottom:14px">${ic('alert', 18)}<span>Your cart has ${sens.join(" and ")}. Check the ingredients and allergens on each product page before you send, and write any allergy in the notes.</span></div>` : ''}
<div class="g side-l" style="gap:16px">
<div class="col" style="gap:14px" id="groups">${Object.entries(groups).map(([sid, list]) => group(+sid, list)).join('')}</div>
<aside class="col" style="gap:14px">
  <div class="card pad col" style="gap:12px">
  <h2 class="h3">Your details</h2>
  <div class="field"><label class="label" for="cname">Name <span style="color:var(--bad)">*</span></label><input class="input" id="cname" value="${esc(ME.name)}" autocomplete="name" maxlength="60" required></div>
  <div class="field"><label class="label" for="cwa">Mobile number (WhatsApp) <span style="color:var(--bad)">*</span></label><input class="input" id="cwa" value="${esc(ME.phone)}" inputmode="tel" autocomplete="tel" placeholder="05xxxxxxxx" dir="ltr" style="text-align:left" required><span class="hint">The store contacts you on it, and you can use it to track your order without an account.</span></div>
  ${anyDel ? `<div class="field"><label class="label" for="carea">Delivery address <span style="color:var(--bad)">*</span> <span class="small muted">(area and street)</span></label><input class="input" id="carea" value="${esc(ME.area)}" maxlength="80" placeholder="E.g. Khalifa City A, Street 12, Villa 8"></div>
  <div class="field"><span class="label">Your location on the map <span class="small muted">(replaces the address)</span></span><div id="locBox">${locView()}</div></div>` : ''}
  ${anyWhen ? `<div class="field"><label class="label" for="cwhen">Time that suits you <span class="small muted">(optional)</span></label><input class="input" id="cwhen" maxlength="80" placeholder="E.g. tomorrow after 4 pm"><span class="hint">The store confirms the time or suggests another.</span></div>` : ''}
  <p class="tiny muted" style="margin:0">${ic('lock', 12)} Your details go only to the store you order from. They’re saved on your device so you don’t type them every time.</p>
  </div>
  ${Object.entries(groups).map(([sid, list]) => sendCard(+sid, list)).join('')}
</aside></div></div>`;
  bind();
}

const REFS = {};
const refsOf = sid => REFS[sid] ||= (() => { try { return JSON.parse(sessionStorage.getItem('sq_ref_' + sid) || '[]'); } catch { return []; } })();
const refsSave = sid => { try { if (refsOf(sid).length) sessionStorage.setItem('sq_ref_' + sid, JSON.stringify(refsOf(sid))); else sessionStorage.removeItem('sq_ref_' + sid); } catch { } };
const refsView = sid => refsOf(sid).map((u, i) => `<div class="t"><img src="${u}" alt="Photo ${i + 1}"><button type="button" data-refx="${i}" aria-label="Remove photo ${i + 1}">×</button></div>`).join('') + (refsOf(sid).length < 3 ? `<button type="button" class="t add" data-refa>${ic('image', 22)}<span>Add photo</span></button>` : '');
function bindRefs(sid) {
  const box = $(`[data-refs="${sid}"]`), inp = $(`[data-reff="${sid}"]`); if (!box) return;
  const draw1 = () => { box.innerHTML = refsView(sid); bindRefs(sid); };
  const a = $('[data-refa]', box); if (a) a.onclick = () => inp.click();
  $$('[data-refx]', box).forEach(b => b.onclick = () => { refsOf(sid).splice(+b.dataset.refx, 1); refsSave(sid); draw1(); });
  inp.onchange = async e => {
    const L = [...e.target.files]; e.target.value = ''; if (!L.length) return;
    if (L.length + refsOf(sid).length > 3) toast("The limit is 3 photos per order", true);
    if (a) { a.disabled = true; $('span', a).textContent = "Preparing…"; }
    const { compress } = await import('../image.js?v=63');
    for (const file of L.slice(0, 3 - refsOf(sid).length)) {
      try { const { full } = await compress(file, { max: 1400, thumb: 0, limit: 450e3 }); refsOf(sid).push(await new Promise((ok, no) => { const r = new FileReader(); r.onload = () => ok(r.result); r.onerror = no; r.readAsDataURL(full); })); }
      catch (er) { toast(errMsg(er), true); }
    }
    refsSave(sid); draw1();
  };
}
async function refsUp(sid) {
  const L = refsOf(sid); if (!L.length) return [];
  const { data, error } = await sb.rpc('ref_ticket', { p_store: sid, p_n: L.length }); if (error) throw error;
  await Promise.all(L.map(async (u, i) => { const b = await (await fetch(u)).blob(); const { error: e } = await sb.storage.from('refs').upload(data[i], b, { contentType: b.type, upsert: false }); if (e) throw e; }));
  return data;
}

function locView() {
  return ME.loc ? `<div class="row card" style="padding:10px;gap:8px">${ic('pin', 18, 'style="color:var(--ok)"')}<span class="small grow">Your location was added</span><a class="small" href="${esc(ME.loc)}" target="_blank" rel="noopener">View</a><button class="link small" id="locX">Remove</button></div>`
    : `<button class="btn btn-l btn-block" id="locBtn" type="button">${ic('locate', 18)} Send my current location</button>`;
}

function calc(sid, list) {
  const s = STORES[sid];
  const name = s?.name || list[0].store_name;
  const total = list.reduce((a, i) => a + (i.price || 0) * i.qty, 0);
  const unpriced = list.some(i => i.price == null);
  const gone = list.filter(i => !LIVE[i.id] || !LIVE[i.id].is_available || !optOk(LIVE[i.id], i) || LIVE[i.id].stock === 0 || (LIVE[i.id].stock != null && LIVE[i.id].stock < i.qty));
  const closed = !s || s.mode === 'closed' || s.status !== 'active';
  const below = s?.min_order && !unpriced && total < s.min_order;
  const opts = s ? fulfillOpts(s) : [];
  const f = choiceOf(sid, s);
  const fee = s && f ? feeOf(s, total, f) : 0;
  const noArea = f === 'delivery' && s?.delivery_fees && (!ME.region || fee == null);

  const full = !!s?.claimed && dayFull(s) && !(f === 'delivery' && planOf(s)?.m === 'self' && deliveryDates(s, ME.region, prepOf(list)).length);
  return { s, name, total, unpriced, gone, closed, below, opts, f, fee, noArea, full };
}

function group(sid, list) {
  const { s, name, total, gone, opts, f, fee } = calc(sid, list);
  const prep = prepOf(list);
  const algs = [...new Set(list.flatMap(i => LIVE[i.id]?.allergens || []))];
  const note = sessionStorage.getItem('sq_note_' + sid) || '';
  return `<section class="card" id="s${sid}" aria-label="Order from ${esc(name)}" data-sid="${sid}">
<div class="row between pad" style="border-bottom:1px solid var(--line);padding-block:12px"><a href="/store/${encodeURIComponent(s?.slug || list[0].store_slug)}" class="row" style="text-decoration:none;color:var(--ink);gap:8px">${ic('store', 18, 'style="color:var(--g)"')}<strong>${esc(name)}</strong></a><span class="row" style="gap:4px">${licBadge(s?.license_status === 'approved')}${s ? `<span class="badge ${MODES[s.mode][1]}">${{ open: 'Open', busy: 'Busy', closed: 'Closed' }[s.mode]}</span>` : "<span class=\"badge b-bad\">Not available</span>"}</span></div>
<div class="col" style="gap:0">${list.map(i => {
    const lp = LIVE[i.id]; const bad = gone.includes(i);
    return `<div class="row pad" style="gap:12px;border-bottom:1px solid #F3EEE6;padding-block:12px">
<a href="/product/${i.id}" style="width:60px;height:60px;border-radius:10px;overflow:hidden;background:var(--sand);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:#7A6A44;text-decoration:none">${i.img ? `<img src="${esc(thumb(i.img))}" alt="" loading="lazy" style="width:100%;height:100%;object-fit:cover" onerror="this.onerror=null;this.src='${esc(i.img)}'">` : initial(i.name)}</a>
<div class="grow col" style="gap:3px"><strong class="clamp2" style="font-size:14px">${esc(i.name)}</strong>${i.opt ? `<span class="small" style="color:var(--ink2)">${esc(optT(LIVE[i.id], i.opt))}</span>` : ''}
<span class="small ${bad ? 'err' : 'muted'}">${bad ? (lp && lp.stock != null && lp.stock > 0 ? `Only ${lp.stock} available` : "Not available right now") : i.price != null ? money(i.price) : "Price on request"}</span></div>
<div class="qty"><button data-q="${esc(i.key)}" data-d="1" aria-label="More">${ic('plus', 16)}</button><b class="num">${i.qty}</b><button data-q="${esc(i.key)}" data-d="-1" aria-label="${i.qty > 1 ? "Less" : "Delete"}">${ic(i.qty > 1 ? 'minus' : 'trash', 16)}</button></div></div>`;
  }).join('')}</div>
<div class="pad col" style="gap:12px">
${algs.length ? `<div class="row wrapx" style="gap:6px"><span class="small">Contains:</span>${algs.map(a => `<span class="alg">${ALLERGENS[a] || esc(a)}</span>`).join('')}</div>` : ''}
${prep ? `<div class="note n-gold small">${ic('clock', 14)} Some products need ${prep} ${prep === 1 ? "day" : "days"} to prepare, so the earliest date is ${new Date(Date.now() + prep * 864e5).toLocaleDateString(DL, { weekday: 'long', day: 'numeric', month: 'long' })}.</div>` : ''}
${opts.length ? `<fieldset style="border:0;padding:0;margin:0" class="col"><legend class="label">Pickup or delivery</legend><div class="col" style="gap:8px">${opts.map(k => {
    const d = { delivery: delivText(s, total), pickup: s.pickup_note || "Free. You get the location after the store confirms" }[k];
    return `<label class="choice"><input type="radio" name="f${sid}" value="${k}" ${k === f ? 'checked' : ''}><span class="grow col" style="gap:2px"><b style="font-size:14px">${FULFILL[k]}</b><span class="small muted">${esc(d)}</span></span></label>`;
  }).join('')}</div></fieldset>${f === 'delivery' ? delivBox(sid, s, list, s.delivery_fees && ME.region && fee == null) : ''}` : s ? "<div class=\"note n-warn small\">The store hasn’t set this up yet. Ask them on WhatsApp.</div>" : ''}
<div class="field"><label class="label" for="n${sid}">Notes for the store</label><textarea class="textarea" id="n${sid}" maxlength="300" style="min-height:70px" placeholder="${esc(exFor(list.map(i => LIVE[i.id]?.category).find(Boolean) || s?.category).cart)}">${esc(note)}</textarea></div>
${s?.claimed && s.ref_ok ? `<div class="field"><span class="label">A photo that explains your order <span class="small muted">(optional, up to 3)</span></span><div class="thumbs" data-refs="${sid}">${refsView(sid)}</div><input type="file" accept="image/*" multiple hidden data-reff="${sid}"><span class="hint">For example, the design you want. Only the store and the Souq team see it, and it’s deleted 60 days after the order ends.</span></div>` : ''}
</div></section>`;
}

function sendCard(sid, list) {
  const { s, name, total, unpriced, gone, closed, below, opts, f, fee, noArea, full } = calc(sid, list), oi = s ? openInfo(s.hours) : null;
  return `<section class="card pad col" style="gap:12px" id="o${sid}" aria-label="Send order from ${esc(name)}"><h2 class="h3">${Object.keys(STORES).length > 1 ? `Order from ${esc(name)}` : "Total"}</h2>
<div class="col" style="gap:4px">
  <div class="kv"><span>Products</span><span class="num">${!total && unpriced ? "Price on request" : money(total) + (unpriced ? " + items priced on request" : '')}</span></div>
  ${f === 'delivery' ? `<div class="kv"><span>Delivery</span><span class="num">${noArea ? '—' : feeText(fee)}</span></div>` : ''}
  <div class="kv tot"><span>Total</span><span class="num">${!total && unpriced ? "Set by the store" : money(total + (fee || 0)) + (fee == null && f === 'delivery' && !noArea ? " + delivery" : '')}</span></div>
</div>
${oi && !oi.open && !closed ? `<div class="note n-gold small">${ic('clock', 14)} The store is ${esc(oi.label)}. You can send your order now and the store replies when it opens. The 24-hour limit starts from opening time.</div>` : ''}
${full && !closed ? `<div class="note n-warn small">${ic('clock', 14)} <b>This store’s orders are full for today.</b> Your cart is saved, and you can send your order tomorrow${f === 'pickup' && s.delivery_plan ? ", or choose delivery on another day" : ''}.</div>` : ''}
${below ? `<div class="note n-warn small">This store’s minimum order is ${money(s.min_order)}</div>` : ''}
${closed ? `<div class="note n-bad small">${s ? s.no_wa ? "This store isn’t taking orders yet. Your cart is saved, so check back soon." : "The store is closed for now and isn’t taking orders." : "The store isn’t available right now."}</div>`
      : `${payNames(s).length ? `<div class="note n-info small col" style="gap:6px"><b>The store’s payment methods</b>${payChips(s)}<span>${s.pay_note ? esc(s.pay_note) + '. ' : ''}You pay the store directly after it confirms your order.</span></div>` : `<div class="note n-info small">The store hasn’t set its payment methods yet. Ask before you pay.</div>`}<label class="check small"><input type="checkbox" data-agree="${sid}"><span>I’ve read the <a href="/store/${encodeURIComponent(s.slug)}?to=policy" target="_blank" rel="noopener">store policy</a> and understand that I pay the store directly and the price is fixed when I order.</span></label>
${s.claimed ? '' : `<div class="note n-gold small">${ic('wa', 14)} This store takes orders ${contactOf(s) && !s.whatsapp ? contactOf(s).on + ". We copy the full order message for you, and you paste it to them." : "on WhatsApp. We prepare the full order message, and you press send."}</div>`}
${!s.claimed && !contactOf(s) ? "<div class=\"note n-warn small\">The store hasn’t started taking orders yet. Save it to your favourites and check back soon.</div>" : `<button class="btn ${s.claimed ? 'btn-p' : 'btn-wa'} btn-block" data-send="${sid}" ${gone.length || below || full || !opts.length || (noArea && ME.region) ? 'disabled' : ''} style="min-height:54px;font-size:16px">${s.claimed ? `Send order to ${esc(name)}` : `${ic(contactOf(s).i, 20)} Send order ${contactOf(s).on}`}</button>`}
${gone.length ? "<span class=\"tiny err\" style=\"text-align:center\">A product isn’t available. Remove it or lower the quantity to send.</span>" : ''}`}
</section>`;
}

function bind() {
  $$('[data-q]').forEach(b => b.onclick = () => { const i = cart.all().find(x => x.key === b.dataset.q); cart.setQty(b.dataset.q, i.qty + +b.dataset.d); draw(); });
  $$('input[type=radio][name^=f]').forEach(r => r.onchange = () => { CHOICE[r.name.slice(1)] = r.value; sessionStorage.setItem('sq_fulfill', JSON.stringify(CHOICE)); draw(); });
  $$('textarea[id^=n]').forEach(t => t.oninput = () => sessionStorage.setItem('sq_note_' + t.id.slice(1), t.value));
  $('#cname').oninput = e => me.set('name', ME.name = e.target.value.trim());
  $('#cwa').oninput = e => me.set('phone', ME.phone = e.target.value.trim());
  if ($('#carea')) $('#carea').oninput = e => me.set('area', ME.area = e.target.value.trim());
  $$('[data-em],[data-sub]').forEach(x => x.onchange = e => { me.set('region', ME.region = e.target.value); draw(); });
  $$('.days input').forEach(x => x.onchange = () => { DATES[x.name.slice(1)] = x.value; });
  if ($('#cwhen')) { $('#cwhen').value = ME.when; $('#cwhen').oninput = e => ME.when = e.target.value.trim(); }
  bindLoc();
  $$('[data-refs]').forEach(b => bindRefs(+b.dataset.refs));
  $$('[data-send]').forEach(b => b.onclick = () => send(+b.dataset.send, b));

}
function bindLoc() {
  const lb = $('#locBtn'), lx = $('#locX');
  if (lx) lx.onclick = () => { ME.loc = ''; sessionStorage.removeItem('sq_loc'); $('#locBox').innerHTML = locView(); bindLoc(); };
  if (lb) lb.onclick = () => {
    if (!navigator.geolocation) return toast("Your device doesn’t support location", true);
    busy(lb, true, "Finding your location…");
    navigator.geolocation.getCurrentPosition(p => {
      ME.loc = gmaps(p.coords.latitude, p.coords.longitude); sessionStorage.setItem('sq_loc', ME.loc);
      $('#locBox').innerHTML = locView(); bindLoc(); toast("Your location was added");
    }, () => { busy(lb, false); toast("We couldn’t find your location. Make sure you allowed it in the browser", true); }, { enableHighAccuracy: true, timeout: 15000 });
  };
}

function waText(s, lines, { f, note, when, date, refs = 0, number = '', subtotal, fee, priced }) {
  return [`Hello ${s.name},`, number ? "You have a new order from Souq Almasharie" : "I’d like to order from your store on Souq Almasharie:", !!number && `Order number: ${number}`, '',
    ...lines.map(l => `• ${l.qty} × ${l.name_ar || l.name}${l.opt ? ` (${l.opt})` : ''}${l.price != null ? ` - ${moneyT(l.price)}` : ''}`), '',
    `Products total: ${!subtotal && !priced ? "Price on request" : moneyT(subtotal) + (priced ? '' : " + items priced on request")}`,
    `Pickup or delivery: ${FULFILL[f]}`, f === 'delivery' && `Delivery fee: ${fee == null ? "paid by me, we’ll agree on it" : fee > 0 ? moneyT(fee) : "Free"}`,
    !!payNames(s).length && `Your payment methods: ${payNames(s).join(", ")}`, `Name: ${ME.name}`, !number && `Mobile: ${localPhone(normPhone(ME.phone))}`,
    f === 'delivery' && `Address: ${[regionName(ME.region || ''), ME.area].filter(Boolean).join(", ")}`, !!date && `Delivery day: ${dayAr(date)}`, !!when && `Preferred time: ${when}`, !!note && `Notes: ${note}`, refs > 0 && "A photo explaining the order is attached. You’ll find it in the store dashboard",
    f === 'delivery' && !!ME.loc && `My location: ${ME.loc}`, '', number ? `Confirm the order and set the time from the store dashboard:\n${siteUrl()}dashboard/orders` : "Is it available? And when will it be ready?"].filter(x => x === '' || x).join('\n');
}

function viaWa(s, sid, list, f, x) {
  const sub = list.reduce((a, i) => a + (i.price || 0) * i.qty, 0);
  const txt = waText(s, list, { ...x, f, subtotal: sub, fee: f === 'delivery' ? feeOf(s, sub, f) : 0, priced: !list.some(i => i.price == null) }), C = contactOf(s, txt), url = C.h, wa = !!s.whatsapp;
  if (!wa) copyNow(txt);
  track(sid, 'contact'); if (wa) window.open(url, '_blank', 'noopener');
  const sh = sheet(wa ? "Continue on WhatsApp" : "Send your order " + C.on, `<div class="col" style="gap:14px;text-align:center"><p class="lead" style="margin:0">${wa ? "We opened WhatsApp for you with the order message ready. <b>Press send</b> and the store replies to you there." : C.k === 'phone' ? "Call the store and give them your order. The details are copied for you." : "We copied the order message for you. <b>Paste it in a message to the store</b> and they’ll reply to you there."}</p>
<a class="btn ${wa ? 'btn-wa' : 'btn-o'} btn-block" href="${esc(url)}" target="_blank" rel="noopener">${ic(C.i)} ${wa ? "Didn’t open? Open it here" : C.k === 'phone' ? "Call the store" : "Contact the store " + C.on}</a>${wa ? '' : `<button class="btn btn-l btn-block" id="cpT" type="button">${ic('copy', 16)} Copy message</button>`}<button class="btn btn-p btn-block" id="waOk" type="button">I sent it, empty the cart</button></div>`);
  if ($('#cpT', sh.body)) $('#cpT', sh.body).onclick = () => copy(txt, "Order message copied");
  $('#waOk', sh.body).onclick = () => { cart.clearStore(sid); sessionStorage.removeItem('sq_note_' + sid); sh.close(); load(); };
}

async function send(sid, btn) {
  const phone = normPhone(ME.phone);
  if (ME.name.length < 2) { toast("Enter your name", true); $('#cname').focus(); return; }
  if (!(/^9715\d{8}$/.test(phone) || (/^\d{11,15}$/.test(phone) && !phone.startsWith('971')))) { toast("Enter a valid mobile number, e.g. 0501234567", true); $('#cwa').focus(); return; }
  const s = STORES[sid];
  const f = $(`input[name=f${sid}]:checked`)?.value;
  if (f === 'delivery' && !ME.region) { toast("Choose your emirate for delivery", true); $(`#s${sid} [data-em]`).focus(); return; }
  if (f === 'delivery' && ME.area.trim().length < 3 && !ME.loc) { toast("Enter the delivery address or send your location", true); $('#carea').focus(); return; }
  if (!$(`[data-agree="${sid}"]`).checked) { toast("Confirm that you’ve read the store policy", true); $(`[data-agree="${sid}"]`).focus(); return; }
  const list = cart.all().filter(i => i.store_id === sid);
  const note = $('#n' + sid).value.trim();
  const plan = f === 'delivery' ? planOf(s) : null, date = plan?.m === 'self' ? DATES[sid] : null;
  if (plan?.m === 'self' && !date && $(`#s${sid} .days`)) { toast("Choose the delivery day", true); $(`#s${sid} .days`).scrollIntoView({ behavior: 'smooth', block: 'center' }); return; }
  const when = f === 'pickup' || !plan ? ME.when : '';
  if (!s.claimed) return viaWa(s, sid, list, f, { note, when, date });
  busy(btn, true, "Sending your order…");
  let refs = [];
  if (s.ref_ok && refsOf(sid).length) {
    try { refs = await refsUp(sid); }
    catch (er) { busy(btn, false); toast(/too_many_tries|refs_off|store_unavailable/.test(er.message) ? errMsg(er) : "We couldn’t upload the photo, so the order wasn’t sent. Try again or remove the photo", true); return; }
  }
  const { data, error } = await sb.rpc('place_order', {
    p_store: sid, p_items: list.map(i => ({ id: i.id, qty: i.qty, opt: i.opt, opts: i.opts || null })), p_phone: phone, p_name: ME.name,
    p_area: f === 'delivery' ? ME.area || null : null, p_fulfillment: f, p_preferred: when || null, p_note: note || null, p_location: f === 'delivery' ? ME.loc || null : null, p_emirate: f === 'delivery' ? ME.region || null : null, ...(date ? { p_date: date } : {}), ...(refs.length ? { p_refs: refs } : {})
  });
  busy(btn, false);
  if (error) { toast(errMsg(error), true); if (/product_unavailable|out_of_stock|bad_delivery_date|no_delivery_area|store_unclaimed|day_full|date_full|option_required/.test(error.message)) load(); return; }
  track(sid, 'order');
  myOrders.add({ token: data.token, key: data.key, number: data.number, store_name: data.store_name });
  cart.clearStore(sid); sessionStorage.removeItem('sq_note_' + sid); REFS[sid] = []; refsSave(sid);
  const msg = waText(s, data.lines, { f, note, when, date, refs: refs.length, number: data.number, subtotal: data.subtotal, fee: data.fee, priced: data.priced });
  const C = contactOf({ ...s, whatsapp: data.store_whatsapp }, `Hello, I sent you order ${data.number} from Souq Almasharie`);
  const sh = sheet("Your order was received", `<div class="col" style="gap:14px;text-align:center">
<span style="margin:auto;width:64px;height:64px;border-radius:50%;background:var(--okb);color:var(--ok);display:flex;align-items:center;justify-content:center">${ic('check', 32)}</span>
<div><div class="muted small">Your order number</div><b style="font-size:26px;color:var(--g)" class="num">${esc(data.number)}</b></div>
<p class="lead" style="margin:0">Your order reached <b>${esc(data.store_name)}</b>. Next step: the store confirms and sets the time. You’ll see every update on your order page.</p>
${data.store_whatsapp ? `<a class="btn btn-wa btn-block" href="${esc(waLink(data.store_whatsapp, msg))}" target="_blank" rel="noopener" style="min-height:54px">${ic('wa')} Alert the store on WhatsApp</a><span class="tiny muted" style="margin-top:-6px">We recommend this: it’s the fastest way for them to see your order.</span>` : C ? `<a class="btn btn-o btn-block" href="${esc(C.h)}" target="_blank" rel="noopener" ${C.a}>${ic(C.i, 18)} Alert the store ${C.on}</a>` : ''}
<a class="btn ${data.store_whatsapp ? 'btn-l' : 'btn-p'} btn-block" href="/track?t=${encodeURIComponent(data.token)}" style="min-height:50px">${ic('orders', 18)} Track your order</a>
<span class="tiny muted">Save the tracking link. You’ll also find it in “My orders” on this device, or with the order number and your mobile.</span></div>`, { onClose: () => load() });
}

if (CONFIGURED) load(); else draw();
addEventListener('pageshow', e => { if (e.persisted) load(); });
