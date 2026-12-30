
import { sb, $, esc, ic, money, qs, toast, busy, errMsg, waLink, localPhone, brand, setTitle, CONFIGURED, dayAr, whenAr, regionName, slotText, confirmBox, langBtn } from '../core.js?v=58';
import { gmaps } from '../map.js?v=58';
import { doneSheet, reasonSheet } from './pt-ui.js?v=58';

const app = $('#app'), K = qs('k') || '';
setTitle("Order delivery");
document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand("Delivery")}<span class="grow"></span>${langBtn()}</div></div></header>`);
const box = h => app.innerHTML = `<div class="wrap col" style="max-width:520px;padding-block:16px;gap:14px">${h}</div>`;
const end = (t, d) => box(`<div class="card empty"><h1 class="h3">${t}</h1>${d}</div>`);
async function load() {
  if (!K) return end("The link is incomplete", "Ask the courier company to send you the full link.");
  const { data: h, error } = await sb.rpc('driver_page', { p_key: K });
  if (error) { box(`<div class="card empty"><h1 class="h3">We couldn’t open the order</h1>${esc(errMsg(error))}<div style="margin-top:14px"><button class="btn btn-p" id="ag">Try again</button></div></div>`); $('#ag').onclick = load; return; }
  if (!h) return end("This link no longer works", "The order may have been cancelled or given to another driver. Contact the courier company.");
  if (h.status === 'delivered') return end("Delivered ✓", `Thank you ${esc(h.driver || '')}. Order ${esc(h.number)} is closed.`);
  if (!h.customer) return end("This order is closed", "There’s nothing more for you to do.");
  draw(h);
}
const place = (t, i, name, lines, map, phone, msg) => `<section class="card pad col" style="gap:8px"><span class="small muted row" style="gap:6px">${ic(i, 16)} ${t}</span><b style="font-size:18px">${esc(name || '')}</b>${lines.filter(Boolean).map(l => `<span class="small">${esc(l)}</span>`).join('')}
<div class="g sm-2" style="gap:8px;margin-top:4px">${map ? `<a class="btn btn-l" href="${esc(map)}" target="_blank" rel="noopener">${ic('pin', 18)} Location</a>` : ''}${phone ? `<a class="btn btn-l" href="tel:+${esc(phone)}">${ic('phone', 18)} Call</a><a class="btn btn-wa"${map ? ' style="grid-column:1/-1"' : ''} href="${waLink(phone, msg)}" target="_blank" rel="noopener">${ic('wa', 18)} WhatsApp</a>` : ''}</div></section>`;
function draw(h) {
  const s = h.store, c = h.customer, going = h.status === 'picked', loc = /^https:\/\//.test(c.location || '') ? c.location : '';
  const A = place("Pick up from", 'store', s.name, [[s.area, s.emirate].filter(Boolean).join(", "), s.loc_note], s.lat ? gmaps(s.lat, s.lng) : '', s.phone, `Hello, I’m ${h.driver || "The driver"} from ${h.co}, coming to pick up order ${h.number}`);
  const Bx = place("Deliver to", 'pin', c.name, [[regionName(h.region), c.area].filter(Boolean).join(", "), localPhone(c.phone)], loc, c.phone, `Hello, I’m ${h.driver || "The driver"} from ${h.co}, I have your order ${h.number}`);
  box(`<div class="card pad col" style="gap:6px;background:var(--g);color:#fff"><span class="small" style="color:#CFE0D6">${esc(h.co)} · Order ${esc(h.number)}</span><h1 class="h2" style="color:#fff">${going ? "On the way to the customer" : h.status === 'failed' ? "Not delivered yet" : "Go and pick up from the store"}</h1><span class="small" style="color:#CFE0D6">Time: ${esc(h.delivery_date ? dayAr(h.delivery_date) + (slotText(h.info) ? ' · ' + slotText(h.info) : '') : h.due_at ? whenAr(h.due_at) : "As soon as possible")}</span></div>
<div class="card pad row between"><span>Collect from the customer</span><b class="num" style="font-size:22px;color:var(--g)">${h.collect > 0 ? money(h.collect) : "Nothing"}</b></div>
${h.reason && h.status === 'failed' ? `<div class="note n-warn small">${esc(h.reason)}</div>` : ''}${h.note ? `<div class="note n-info small">Store note: ${esc(h.note)}</div>` : ''}
${going ? Bx + A : A + Bx}
<section class="card pad col" style="gap:4px"><b class="small">Items</b>${h.items.map(i => `<span class="small">${i.qty} × ${esc(i.name)}${i.opt ? ` (${esc(i.opt)})` : ''}</span>`).join('')}</section>
${h.pending && !going ? "<div class=\"note n-warn\">The store changed the order and is waiting for the customer to agree. Don’t pick it up yet.</div>" : ''}<div class="col" style="gap:8px;position:sticky;bottom:0;background:var(--bg,#F8F5F0);padding-block:10px">${going ? `<button class="btn btn-p btn-block" id="dl" style="min-height:56px;font-size:17px">${ic('check', 20)} I delivered it</button><button class="btn btn-bad btn-block" id="fl">I couldn’t deliver it</button>` : h.pending ? "<button class=\"btn btn-l btn-block\" id=\"rl\" style=\"min-height:56px\">Refresh page</button>" : `<button class="btn btn-p btn-block" id="pk" style="min-height:56px;font-size:17px">${h.status === 'failed' ? "I’m going to them again" : "I picked it up from the store"}</button>`}</div>`);
  const run = async (a, p = {}) => { const { error } = await sb.rpc('driver_act', { p_key: K, p_action: a, p }); if (error) { toast(errMsg(error), true); load(); return false; } toast("Recorded"); await load(); scrollTo(0, 0); return true; };
  if ($('#rl')) $('#rl').onclick = load;
  if ($('#pk')) $('#pk').onclick = async e => { if (!await confirmBox(h.status === 'failed' ? "Going to the customer now?" : "Do you have the order now? The customer gets a notification that you’re on the way.", "Yes")) return; busy(e.target, true); await run('picked'); };
  if ($('#dl')) $('#dl').onclick = () => doneSheet(h, amt => run('delivered', { amount: amt }));
  if ($('#fl')) $('#fl').onclick = () => reasonSheet(["Order not delivered", ["The customer isn’t answering", "Wrong address", "The customer asked for another time", "The customer refused to receive it"], '', "The company and the store see this."], '', t => run('failed', { text: t }));
}
if (CONFIGURED) load();
