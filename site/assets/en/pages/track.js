import { optT, sb, $, $$, esc, ic, chrome, qs, money, toast, sheet, errMsg, busy, waLink, normPhone, myOrders, me, ORDER_STATUS, FULFILL, CASE_KINDS, whenAr, dayAr, ago, stars, trackUrl, copy, confirmBox, setTitle, CONFIGURED, PUSH, RET_STATUS, myRole, planText, slotText, returnText, payNames, payChips, feeText, refsSheet, contactOf } from '../core.js?v=63';
import { gmaps } from '../map.js?v=63';

chrome({ tab: 'orders', search: false });
const app = $('#app');
let token = qs('t'), O = null, timer, KEY = null;   // KEY: مفتاح العميل من جهازه. الرابط نفسه للمشاهدة
const ref = () => KEY || token;

function lookup(msg = '') {
  setTitle("Track your order");
  const m = me.get();
  app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:22px"><div class="card pad col" style="gap:14px;padding:20px">
<div><h1 class="h2">Track your order</h1><p class="small muted" style="margin:4px 0 0">Enter the order number and the mobile you ordered with.</p></div>
${msg ? `<div class="note n-bad small">${esc(msg)}</div>` : ''}
<form class="col" id="lf" novalidate>
<div class="field"><label class="label" for="on">Order number</label><input class="input" id="on" placeholder="SQ-1024" dir="ltr" style="text-align:left" required></div>
<div class="field"><label class="label" for="op">Mobile</label><input class="input" id="op" inputmode="tel" dir="ltr" style="text-align:left" placeholder="05xxxxxxxx" value="${esc(m.phone)}" required></div>
<button class="btn btn-p">View order</button></form>
<a href="/orders" class="small" style="text-align:center">My orders on this device</a></div></div>`;
  $('#lf').onsubmit = async e => {
    e.preventDefault();
    if (!$('#on').value.trim() || normPhone($('#op').value).length < 9) return toast("Enter the order number and the mobile", true);
    const b = e.submitter; busy(b, true);
    const { data, error } = await sb.rpc('find_order', { p_number: $('#on').value, p_phone: normPhone($('#op').value) });
    busy(b, false);
    if (error || !data) return toast(errMsg(error || 'order_not_found'), true);
    token = data; history.replaceState(null, '', '/track?t=' + encodeURIComponent(token)); load();
  };
}

async function load(quiet = false) {
  if (!quiet) app.innerHTML = `<div class="wrap" style="max-width:720px;padding-top:18px"><div class="sk" style="height:110px;margin-bottom:12px"></div><div class="sk" style="height:300px"></div></div>`;
  const { data, error } = await (KEY = myOrders.key(token), sb.rpc('track_order', { p_token: ref() }));
  if (error) return lookup(errMsg(error));
  O = data; O.can_act ??= true;

  if (!O.can_act) { const k = myOrders.key(token, O.number); if (k) { KEY = k; const r2 = await sb.rpc('track_order', { p_token: k }); if (r2.data) O = { ...r2.data, can_act: r2.data.can_act ?? true }; } }

  if (O.can_act && O.token && O.token !== token) { if (!KEY) KEY = token; token = O.token; history.replaceState(null, '', '/track?t=' + encodeURIComponent(token)); }
  myOrders.add({ token, ...(KEY ? { key: KEY } : {}), number: O.number, store_name: O.store.name, at: O.created_at, status: O.status });
  setTitle("Order " + O.number);
  LOGGED = !!(await sb.auth.getSession().catch(() => null))?.data?.session;
  render(); pushRow();
  clearTimeout(timer);
  if (['new', 'confirmed', 'preparing', 'ready', 'out'].includes(O.status) || O.case?.status === 'open') timer = setTimeout(() => load(true), 60000);
}

function stages() {
  const pick = O.fulfillment === 'pickup';
  const list = [
    ['new', "New order", O.status === 'new' && O.proposal_status === 'pending' ? "Waiting for your reply to the change" : `Reached the store ${ago(O.created_at)}`],
    ['confirmed', "Confirmed", O.due_at ? `Time: ${whenAr(O.due_at)}` : "The store confirms and sets the time"],
    ['preparing', "Preparing", "The store is preparing your order"],
    ['ready', pick ? "Ready for pickup" : "Ready", pick ? "You can collect it from the location below" : "We’re getting it out for delivery"],
    ...(pick ? [] : [['out', "On the way", O.delivery_info?.m === 'co' ? `With ${O.delivery_info.co || "Courier company"}` : "Your order is on its way to you"]]),
    ['delivered', "Delivered", O.delivered_at ? whenAr(O.delivered_at) : "Check that everything is right"]
  ];
  const order = list.map(x => x[0]);
  const bad = ['cancelled', 'declined', 'expired', 'no_show'].includes(O.status);
  const reached = O.status === 'out' && pick ? order.indexOf('ready') : order.indexOf(O.status);
  const lastOk = bad ? (O.status === 'no_show' ? order.indexOf('ready') : O.confirmed_at ? order.indexOf('confirmed') : 0) : reached;
  const rows = list.map(([k, t, d], i) => {
    const cls = i < lastOk || (i === lastOk && (O.status === 'delivered' || bad)) ? 'done' : i === lastOk ? 'now' : 'next';
    return `<li class="${cls}"><span class="dot">${cls === 'done' ? ic('check', 14) : ''}</span><div><b>${t}</b><span>${esc(d)}</span></div></li>`;
  });
  if (bad) rows.splice(lastOk + 1, rows.length, `<li class="bad"><span class="dot">${ic('x', 14)}</span><div><b style="color:var(--bad)">${ORDER_STATUS[O.status][0]}</b><span>${esc(O.reason || '')}</span></div></li>`);
  return `<ol class="journey">${rows.join('')}</ol>`;
}

function nudgeMsg() {
  const lines = (O.items || []).map(i => `- ${i.name_ar || i.name}${i.opt ? ' (' + i.opt + ')' : ''} × ${i.qty}`).join('\n');
  return `Hello, I have a new order in your store on Souq Almasharie\nOrder number: ${O.number}\n${lines}\nTotal: ${money(Number(O.subtotal) + Number(O.fee || 0))}\n\nOrder details in your dashboard: ${location.origin}/dashboard/orders`;
}

async function pushRow() {
  const el = $('#pushT'); if (!el) return;
  const st = await PUSH.state();
  if (st === 'soon' || st === 'none' || st === 'old') return;
  el.innerHTML = `<div class="card pad row between wrapx" style="gap:8px">${st === 'on' ? `<span class="small">${ic('bell', 16)} You’ll get a notification if your order changes</span>`
    : st === 'install' ? `<span class="small muted" style="line-height:1.8">${ic('bell', 16)} Want a notification when your order changes? On iPhone: Share button › Add to Home Screen, open the site from the new icon, then go back to your order from “My orders”.</span>`
    : st === 'blocked' ? `<span class="small muted">${ic('bell', 16)} Notifications are blocked in your browser settings</span>`
    : `<span class="small">${ic('bell', 16)} Want a notification when your order changes?</span><button class="btn btn-l btn-sm" id="pOnT">Notify me</button>`}</div>`;
  const b = $('#pOnT'); if (b) b.onclick = async () => { busy(b, true); try { await PUSH.on(ref()); toast("You’ll get notifications ✓"); } catch (e) { toast(PUSH.say(e), true); } pushRow(); };
}

let LOGGED = false;
function render() {
  const st = ORDER_STATUS[O.status];
  const bad = ['cancelled', 'declined', 'expired', 'no_show'].includes(O.status);
  const total = Number(O.subtotal) + Number(O.fee || 0);
  const pend = O.proposal_status === 'pending' && O.proposal;
  const ask = `Hello, about my order ${O.number} from Souq Almasharie`;
  const head = bad ? 'bad' : O.status === 'delivered' ? 'ok' : '';
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px">
<div class="statusband ${head}">
  <span class="small" style="color:#CFE0D6">Order ${esc(O.number)} · ${esc(O.store.name)}</span>
  <h1 style="font-size:22px;margin:0;color:inherit">${st[0]}</h1>
  <span class="small" style="color:#E3EEE8;line-height:1.7">${O.status === 'new' ? (!pend && O.opens_at && new Date(O.opens_at) > Date.now() ? `The store is closed now and opens ${whenAr(O.opens_at)}. It replies after that, and the 24-hour limit starts from opening time.` : pend ? "The store suggested a change and is waiting for your reply. Reply below so your order can continue." : "Waiting for the store to confirm. If it doesn’t reply within 24 hours, the order is cancelled automatically.") : O.due_at && !bad && O.status !== 'delivered' ? "Agreed time: " + whenAr(O.due_at) : O.status === 'delivered' ? "We hope you liked your order" : esc(O.reason || '')}${O.earliest_date && O.status === 'new' ? `<br>Earliest possible date: ${dayAr(O.earliest_date)}` : ''}</span>
</div>

${pend ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">${ic('alert', 18)} The store suggests a change</b><p style="margin:0;line-height:1.8">${esc(O.proposal.note)}</p>${O.proposal.total != null ? `<div class="kv"><span>Products after the change</span><b class="num">${money(O.proposal.total)}</b></div>${O.fulfillment === 'delivery' ? `<div class="kv"><span>Delivery</span><span class="num">${feeText(O.fee)}</span></div>` : ''}<div class="kv tot"><span>New total</span><b class="num">${money(Number(O.proposal.total) + Number(O.fee || 0))}${O.fee == null && O.fulfillment === 'delivery' ? " + delivery" : ''}</b></div>` : ''}
${O.can_act ? "<div class=\"g sm-2\" style=\"gap:8px\"><button class=\"btn btn-p\" id=\"pAcc\">I agree to the change</button><button class=\"btn btn-l\" id=\"pRej\">I don’t agree, keep my order as it is</button></div>" : O.store.whatsapp ? `<a class="btn btn-wa" href="${waLink(O.store.whatsapp, `Hello, I agree to the change on my order ${O.number}${O.proposal.total != null ? `, and the new total is AED ${Number(O.proposal.total) + Number(O.fee || 0)}` : ''}.`)}" target="_blank" rel="noopener">${ic('wa', 18)} I agree, tell the store on WhatsApp</a>` : ''}
${O.can_cancel && O.can_act ? "<button class=\"link small\" id=\"pCan\" style=\"align-self:center;color:var(--bad)\">I want to cancel the whole order</button>" : ''}</div>` : ''}
${!O.can_act && !bad ? `<div class="note n-info small">${ic('lock', 14)} This link is view-only. To agree, change or cancel, open it from the device you ordered from, or <a href="/login?next=${encodeURIComponent('/track?t=' + token)}"><b>Log in to your account</b></a> if you ordered while logged in.</div>` : ''}
${O.proposal_status === 'accepted' && O.proposal?.by === 'store' && !bad ? `<div class="note n-info small">${ic('check', 14)} The store recorded that you agreed to the change${O.proposal.total != null ? ` (total ${money(O.proposal.total)})` : ''}. If you didn’t, contact them or open an issue.</div>` : ''}
${O.proposal_status === 'rejected' && ['new', 'confirmed', 'preparing'].includes(O.status) ? `<div class="note n-info small">${ic('alert', 14)} You rejected the change, and your order stays as you placed it. ${O.status === 'new' ? "The store will confirm or decline it." : "The store is completing it for you."}</div>` : ''}

${O.nudge && O.store.whatsapp ? `<div class="card pad col" style="gap:8px;border:2px solid var(--gold)"><b class="h3">${ic('alert', 18)} The store hasn’t seen your order yet</b><p class="small muted" style="margin:0;line-height:1.8">Send them the order on WhatsApp so they notice it. The message is ready, just press send.</p><a class="btn btn-wa" href="${waLink(O.store.whatsapp, nudgeMsg())}" target="_blank" rel="noopener">${ic('wa', 18)} Send the order to the store</a></div>` : ''}
${!bad && O.status !== 'delivered' ? '<div id="pushT"></div>' : ''}

<div class="card pad">${stages()}</div>
${O.fulfillment === 'delivery' && !bad && O.status !== 'delivered' && (O.delivery_date || O.delivery_info?.m === 'co' || O.tracking_no || O.ship) ? `<div class="card pad col" style="gap:6px"><b class="h3">${ic('truck', 18)} Delivery</b>${O.delivery_date ? `<span>${O.status === 'new' ? "The day you chose" : "Delivery day"}: <b>${dayAr(O.delivery_date)}</b>${slotText(O.delivery_info) ? ` · ${slotText(O.delivery_info)}` : ''}</span>` : ''}${O.delivery_info?.m === 'co' ? `<span>${esc(O.delivery_info.a ? planText(O.delivery_info) : "Via " + O.delivery_info.co)}</span>` : ''}${O.tracking_no ? `<span class="row wrapx" style="gap:8px">Tracking number: <b class="num" dir="ltr">${esc(O.tracking_no)}</b><button class="btn btn-l btn-sm" id="cpTr">${ic('copy', 14)} Copy</button></span>` : ''}${O.ship?.phone ? `<span class="row wrapx" style="gap:8px"><span>Driver: <b>${esc(O.ship.driver || O.ship.co)}</b></span><a class="btn btn-l btn-sm" href="tel:+${esc(O.ship.phone)}">${ic('phone', 14)} Call them</a></span>` : ''}</div>` : ''}

${O.pickup_location ? `<div class="card pad col" style="gap:8px"><b class="h3">${ic('pin', 18)} Pickup location</b>${O.pickup_location.note ? `<span class="small muted">${esc(O.pickup_location.note)}</span>` : ''}<a class="btn btn-o btn-sm" href="${gmaps(O.pickup_location.lat, O.pickup_location.lng)}" target="_blank" rel="noopener">Open in Maps</a></div>` : ''}

<div class="g sm-2" style="gap:8px">
  ${(C => C ? `<a class="btn ${C.k === 'wa' ? 'btn-wa' : 'btn-o'}" href="${esc(C.h)}" target="_blank" rel="noopener" ${C.a}>${ic(C.i, 18)} Contact the store${C.k === 'wa' ? '' : ' ' + C.on}</a>` : '')(contactOf(O.store, ask))}
  ${O.can_act && O.status === 'new' && O.proposal_status !== 'pending' && !(O.proposal_status === 'accepted' && O.proposal?.total != null) ? `<button class="btn btn-l" id="editO">${ic('edit', 18)} Edit your order</button>` : ''}
  ${O.can_cancel && O.can_act ? "<button class=\"btn btn-l\" id=\"cancel\">Cancel request</button>" : ''}
  ${O.can_case ? `<button class="btn btn-l" id="caseBtn">${ic('flag', 18)} I have a problem</button>` : ''}
  ${O.can_return && O.can_act ? `<button class="btn btn-l" id="retBtn">${ic('back', 18)} I want to return</button>` : ''}
  ${O.has_invoice ? `<a class="btn btn-l" href="/invoice?t=${encodeURIComponent(token)}" target="_blank" rel="noopener">${ic('download', 18)} Invoice</a>` : ''}
  <button class="btn btn-l" id="cpLink">${ic('link', 18)} Copy link</button>
</div>
${O.status === 'delivered' && O.return_policy ? `<p class="tiny muted" style="margin:-4px 0 0">${O.return_policy.ok ? `Store policy: returns within ${O.return_policy.days} ${O.return_policy.days > 2 ? "days" : "day"} of receiving, and a refund within ${O.return_policy.refund_days} ${O.return_policy.refund_days > 2 ? "days" : "day"}${O.return_policy.terms ? '. ' + esc(O.return_policy.terms) : ''}.` : "This store doesn’t accept returns. If the product has a fault, open “I have a problem”."}</p>` : ''}
${O.return ? (() => { const r = O.return, st = RET_STATUS[r.status]; const late = ['accepted', 'received'].includes(r.status) && r.accepted_at && (Date.now() - new Date(r.accepted_at)) / 864e5 > (O.return_policy?.refund_days || 3); return `<div class="card pad col" style="gap:8px"><div class="row between"><b class="h3">Return request</b><span class="badge ${st[1]}">${st[0]}</span></div>
<span class="small">${r.items.map(i => `${esc(i.name)} × ${i.qty}`).join(", ")} · <b class="num">${money(r.amount)}</b></span>
${r.status === 'requested' ? "<span class=\"small muted\">Waiting for the store’s reply. You’ll get a notification.</span>" : ''}${r.status === 'accepted' ? "<span class=\"small\">The store accepted. Return the product to them, then they refund you.</span>" : ''}${r.reject_reason ? `<div class="note n-bad small">Reason for rejection: ${esc(r.reject_reason)}</div>` : ''}
<div class="row wrapx" style="gap:8px">${r.status === 'refunded' ? "<button class=\"btn btn-p btn-sm\" id=\"retOk\">I received the amount</button>" : ''}${r.status === 'rejected' || late ? "<button class=\"btn btn-l btn-sm\" id=\"retEsc\">Pass it to the Souq team</button>" : ''}</div></div>`; })() : ''}
${!O.can_case && !O.case && !bad && O.status !== 'delivered' ? "<p class=\"tiny muted\" style=\"margin:-4px 0 0\">The “I have a problem” button appears for 48 hours after delivery, or if the time has passed and the order hasn’t arrived.</p>" : ''}

${O.case ? `<div class="card pad col" style="gap:10px;border-color:#E9C98F"><div class="row between"><b class="h3">Issue: ${CASE_KINDS[O.case.kind]}</b><span class="badge ${O.case.status === 'resolved' || O.case.status === 'closed' ? 'b-ok' : O.case.status === 'escalated' ? 'b-bad' : 'b-gold'}">${{ open: "Waiting for the store’s reply", replied: "Store’s reply", escalated: "With the Souq team", resolved: "Solved", closed: "Closed" }[O.case.status]}</span></div>
<p class="small" style="margin:0;white-space:pre-line">${esc(O.case.details)}</p>
${O.case.merchant_reply ? `<div class="note n-info small"><b>Store reply:</b> ${esc(O.case.merchant_reply)}</div>` : ''}
${O.case.outcome ? `<div class="note n-ok small"><b>Outcome:</b> ${esc(O.case.outcome)}</div>` : ''}
${['open', 'replied'].includes(O.case.status) ? `<div class="row wrapx" style="gap:8px">${O.can_act ? "<button class=\"btn btn-p btn-sm\" id=\"cRes\">Solved, thank you</button>" : ''}${O.case.can_escalate ? "<button class=\"btn btn-l btn-sm\" id=\"cEsc\">Not solved, pass it to the Souq team</button>" : "<span class=\"tiny muted\">You can pass it to the Souq team after the store replies, or after 48 hours.</span>"}</div>` : ''}
<span class="tiny muted">You pay the store directly, so any refund comes from the store. The Souq team follows up and recommends, and we suspend stores with repeated problems.</span></div>` : ''}

${O.can_review && O.can_act && !LOGGED ? `<div class="card pad col" style="gap:10px"><b class="h3">Review your order</b><p class="small muted" style="margin:0;line-height:1.8">To keep reviews from real customers, only people with an account can review. With Google it takes seconds.</p><a class="btn btn-p" href="/login?next=${encodeURIComponent('/track?t=' + token)}">Log in and review</a></div>` : ''}
${O.can_review && O.can_act && LOGGED ? `<form class="card pad col" id="rvf" style="gap:10px"><b class="h3">Review your order</b><div class="row" role="radiogroup" aria-label="Rating" style="gap:4px">${[1, 2, 3, 4, 5].map(i => `<button type="button" class="ibtn" data-r="${i}" role="radio" aria-checked="false" aria-label="${i} out of 5" style="border:0;color:#C99A12">${ic('star', 28)}</button>`).join('')}</div>
<label class="sr" for="rvc">Your comment</label><textarea class="textarea" id="rvc" maxlength="500" placeholder="What did you like? What could be better? (optional)" style="min-height:80px"></textarea>
<button class="btn btn-p">Send review</button><span class="tiny muted">Only your first name is shown.</span></form>` : ''}
${O.review ? `<div class="card pad col" style="gap:6px"><b class="h3">Your review</b>${stars(O.review.rating, 18)}${O.review.comment ? `<p class="small" style="margin:0">${esc(O.review.comment)}</p>` : ''}${O.review.reply ? `<div class="note n-info small"><b>Store reply:</b> ${esc(O.review.reply)}</div>` : ''}</div>` : ''}

<div class="card pad col" style="gap:4px"><b class="h3" style="margin-bottom:6px">Order summary</b>
${O.items.map(i => `<div class="kv"><span>${esc(i.name)}${i.opt ? ` (${esc(optT(i, i.opt))})` : ''} × ${i.qty}</span><span class="num">${i.price != null ? money(i.price * i.qty) : "Price on request"}</span></div>`).join('')}
<div class="kv"><span>${FULFILL[O.fulfillment]}</span><span class="num">${O.fulfillment === 'delivery' ? feeText(O.fee) : ''}</span></div>
<div class="kv tot"><span>Total</span><span class="num">${money(total)}${O.fee == null && O.fulfillment === 'delivery' ? " + delivery" : ''}</span></div>
${O.refs_n ? `<div class="kv"><span>Photos you attached</span><span>${(O.refs || []).length ? `<button class="link small" id="refs">View them (${O.refs_n})</button>` : O.refs_n}</span></div>` : ''}
${O.proposal_status === 'accepted' ? "<span class=\"tiny muted\">The total after the change you agreed to.</span>" : ''}
<span class="tiny muted row" style="gap:4px">${ic('lock', 12)} The price was fixed when you ordered, ${ago(O.created_at)}.</span>
${bad ? '' : `<div class="col" style="gap:6px;border-top:1px solid #EFEBE4;padding-top:10px;margin-top:6px"><b class="small">The store’s payment methods</b>${payChips(O.store)}<span class="small muted" style="line-height:1.8">${payNames(O.store).length ? `${O.store.pay_note ? esc(O.store.pay_note) + '. ' : ''}You pay the store directly, not on the site.` : "The store hasn’t set them yet, so ask before you pay."}</span></div>`}</div>
<details class="card pad"><summary class="h3" style="cursor:pointer">Store policy</summary>${O.store.policy_cancel ? `<p class="small" style="margin:8px 0 0"><b>Cancellation:</b> ${esc(O.store.policy_cancel)}</p>` : ''}<p class="small" style="margin:6px 0 0"><b>Returns:</b> ${esc(returnText({ policy_return: O.store.policy_return, return_ok: O.return_policy?.ok, return_days: O.return_policy?.days, refund_days: O.return_policy?.refund_days, return_terms: O.return_policy?.terms }))}</p></details>
<a href="/store/${encodeURIComponent(O.store.slug)}" class="small" style="text-align:center">Order again from ${esc(O.store.name)}</a>
</div>`;

  const act = async (fn, args, ok) => { const { error } = await sb.rpc(fn, { p_token: ref(), ...args }); if (error) return toast(errMsg(error), true); toast(ok); load(true); };
  if ($('#refs')) $('#refs').onclick = () => refsSheet(O.refs);
  if ($('#cpTr')) $('#cpTr').onclick = () => copy(O.tracking_no, "Tracking number copied");
  $('#cpLink').onclick = () => copy(trackUrl(token), "Order link copied");
  const rb = $('#retBtn'); if (rb) rb.onclick = async () => {
    const R = await myRole().catch(() => null);
    if (!R) { if (await confirmBox("Returns need an account so we can follow up with you. Create an account or log in now? Your order gets linked to your account by itself.", "Log in or create account")) location.href = '/login?next=' + encodeURIComponent('/track?t=' + token); return; }
    const s = sheet("Return request", `<form class="col" style="gap:12px" id="rf"><p class="small muted" style="margin:0">Choose what you want to return and how many. The amount is calculated from the agreed price, and is never more than what you paid.</p>${O.items.map((i, k) => `<div class="row between" style="gap:8px"><span class="small grow">${esc(i.name)}${i.opt ? ' (' + esc(optT(i, i.opt)) + ')' : ''}${(p => p != null ? ' · ' + money(Math.round(p * 100) / 100) : '')(O.units?.[k] ?? i.price)}</span><select class="input" data-rq="${k}" style="width:84px">${Array.from({ length: (i.qty || 1) + 1 }, (_, n) => `<option value="${n}">${n}</option>`).join('')}</select></div>`).join('')}
<div class="field"><label class="label" for="rr">Reason</label><input class="input" id="rr" maxlength="300" required placeholder="E.g. the size didn’t fit"></div><div class="err" id="re"></div><button class="btn btn-p btn-block">Send return request</button></form>`);
    $('#rf', s.body).onsubmit = async e => {
      e.preventDefault();
      const qty = O.items.map((_, k) => +$(`[data-rq="${k}"]`, s.body).value);
      if (!qty.some(x => x > 0)) return $('#re', s.body).textContent = "Choose at least one product";
      const b = e.submitter; busy(b, true);
      const { error } = await sb.rpc('request_return', { p_token: ref(), p_qty: qty, p_reason: $('#rr', s.body).value.trim() });
      busy(b, false);
      if (error) return $('#re', s.body).textContent = errMsg(error);
      s.close(); toast("Your return request reached the store"); load(true);
    };
  };
  const ro = $('#retOk'); if (ro) ro.onclick = async () => { const { error } = await sb.rpc('return_action', { p_id: O.return.id, p_action: 'confirm' }); toast(error ? errMsg(error) : "Thank you, the return is complete", !!error); load(true); };
  const re = $('#retEsc'); if (re) re.onclick = async () => { const note = prompt("What’s the problem? (the Souq team sees it)"); if (!note) return; const { error } = await sb.rpc('return_action', { p_id: O.return.id, p_action: 'escalate', p_note: note }); toast(error ? errMsg(error) : "It reached the Souq team", !!error); load(true); };
  const pa = $('#pAcc'); if (pa) pa.onclick = () => act('respond_proposal', { p_accept: true }, "You agreed to the change");
  const pr = $('#pRej'); if (pr) pr.onclick = async () => { if (await confirmBox("We’ll tell the store that you want the order as you placed it, without changes. They then confirm it or decline.", "OK, send")) act('respond_proposal', { p_accept: false }, "Your reply reached the store"); };
  const eo = $('#editO'); if (eo) eo.onclick = () => {
    const q = O.items.map(i => i.qty);
    const s = sheet("Edit your order", `<div class="col" style="gap:12px"><p class="small muted" style="margin:0">You can edit before the store confirms. To add a new product, make another order.</p>
<div class="col" style="gap:8px">${O.items.map((i, k) => `<div class="row between" style="gap:8px"><span class="grow small"><b>${esc(i.name)}</b>${i.opt ? ` <span class="muted">(${esc(optT(i, i.opt))})</span>` : ''}${i.price != null ? `<br><span class="tiny muted">${money(i.price)} each</span>` : ''}</span>
<div class="qty" role="group" aria-label="Quantity of ${esc(i.name)}"><button type="button" data-m="${k}" aria-label="Less">−</button><output id="eq${k}">${i.qty}</output><button type="button" data-p="${k}" aria-label="More">+</button></div></div>`).join('')}</div>
<div class="field"><label class="label" for="en">Note for the store <span class="tiny muted" style="font-weight:400">(optional, replaces your old note)</span></label><textarea class="textarea" id="en" maxlength="300" style="min-height:70px"></textarea></div>
<div class="err" id="ee" role="alert"></div><button class="btn btn-p" id="es">Save changes</button></div>`);
    const draw = () => O.items.forEach((_, k) => { $(`#eq${k}`, s.body).textContent = q[k] || "Remove"; });
    $$('[data-m]', s.body).forEach(b => b.onclick = () => { const k = +b.dataset.m; q[k] = Math.max(0, q[k] - 1); draw(); });
    $$('[data-p]', s.body).forEach(b => b.onclick = () => { const k = +b.dataset.p; q[k] = Math.min(50, q[k] + 1); draw(); });
    $('#es', s.body).onclick = async e => {
      if (!q.some(Boolean)) return $('#ee', s.body).textContent = "At least one product must stay. If you don’t want anything, cancel the order.";
      busy(e.target, true);
      const { error } = await sb.rpc('customer_edit_order', { p_token: ref(), p_qty: q, p_note: $('#en', s.body).value.trim() || null });
      busy(e.target, false); if (error) return $('#ee', s.body).textContent = errMsg(error);
      s.close(); toast("Your change was saved and reached the store"); load();
    };
  };
  const pc = $('#pCan'); if (pc) pc.onclick = () => $('#cancel')?.click();
  const c = $('#cancel'); if (c) c.onclick = () => {
    const s = sheet("Cancel request", `<form class="col" id="cf"><div class="field"><label class="label" for="cr">Reason (optional)</label><input class="input" id="cr" maxlength="200"></div><button class="btn btn-bad">Cancel request</button></form>`);
    $('#cf', s.body).onsubmit = e => { e.preventDefault(); s.close(); act('customer_cancel', { p_reason: $('#cr', s.body).value.trim() || null }, "Order cancelled"); };
  };
  const cb = $('#caseBtn'); if (cb) cb.onclick = () => {
    const late = O.status !== 'delivered';
    const s = sheet("I have a problem with the order", `<form class="col" id="kf">
<p class="small muted" style="margin:0">The issue goes to the store first, and it has 48 hours to reply. If it isn’t solved, you can pass it to the Souq team.</p>
<div class="field"><label class="label" for="kk">Type of problem</label><select class="select" id="kk">${Object.entries(CASE_KINDS).filter(([k]) => late ? ['late', 'not_received', 'other'].includes(k) : k !== 'late').map(([k, l]) => `<option value="${k}">${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="kd">What happened?</label><textarea class="textarea" id="kd" maxlength="1000" required placeholder="Write the details clearly"></textarea><span class="hint">Have photos? Send them to the store on WhatsApp and mention them here.</span></div>
<button class="btn btn-p">Send</button></form>`);
    $('#kf', s.body).onsubmit = async e => { e.preventDefault(); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('open_case', { p_token: ref(), p_kind: $('#kk', s.body).value, p_details: $('#kd', s.body).value }); busy(b, false); if (error) return toast(errMsg(error), true); s.close(); toast("Your issue reached the store"); load(true); };
  };
  const cr = $('#cRes'); if (cr) cr.onclick = () => act('case_customer', { p_action: 'resolved' }, "Great, it’s solved");
  const ce = $('#cEsc'); if (ce) ce.onclick = () => act('case_customer', { p_action: 'escalate' }, "We passed it to the Souq team");
  const rf = $('#rvf'); if (rf) {
    let rating = 0;
    $$('[data-r]', rf).forEach(b => b.onclick = () => { rating = +b.dataset.r; $$('[data-r]', rf).forEach(x => { const on = +x.dataset.r <= rating; x.setAttribute('aria-checked', +x.dataset.r === rating); x.querySelector('svg').setAttribute('fill', on ? 'currentColor' : 'none'); }); });
    rf.onsubmit = async e => { e.preventDefault(); if (!rating) return toast("Choose the number of stars", true); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('submit_review', { p_token: ref(), p_rating: rating, p_comment: $('#rvc').value.trim() || null }); busy(b, false); if (error) return toast(errMsg(error), true); toast("Thank you for your review"); load(true); };
  }
}

if (!CONFIGURED) lookup("The site isn’t connected to a database");
else if (token) load(); else lookup();
