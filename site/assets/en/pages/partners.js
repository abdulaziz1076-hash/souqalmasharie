import { sb, $, $$, esc, ic, chrome, qs, EMIRATES, errMsg, busy, toast, waLink, setTitle, CONFIGURED, myRole } from '../core.js?v=57';
import { pic, site } from './pt-ui.js?v=57';

chrome({ active: 'partners', tab: 'acct', search: false, ad: true });
setTitle("Partners");
const KINDS = {
  delivery: { t: "Courier company", i: 'truck', d: "Store orders reach you ready with the address and the amount.", l: ["Your prices for each emirate, and stores choose you with one tap", "A link for each driver, no account needed", "A clear statement of account with every store"], f: "The areas you cover, delivery types (standard, chilled, same day) and approximate prices" },
  courier: { t: "Independent courier", i: 'user', d: "Deliver with your own car? Take orders from stores in your area.", l: ["You set your own price", "You accept what suits your time", "You know how much to collect for each order"], f: "The areas you deliver to, your hours, and your car type" },
  supplier: { t: "Supplier", i: 'box', d: "Packaging, boxes, stickers or raw materials for businesses.", l: ["A list of your products with prices and minimum quantities", "Stores ask for quotes and you reply from your dashboard", "You follow every request until the store receives it"], f: "What you supply (packaging, boxes, stickers, raw materials), minimum quantity and delivery areas" },
  accountant: { t: "Independent accountant", i: 'chart', d: "Handle the accounts of several stores from one place.", l: ["Each store’s invoices, vouchers and VAT, month by month", "You download them to Excel and write notes on transactions", "You mark a month as “Reviewed” and the store sees it"], f: "Your experience, services (bookkeeping, VAT returns), licence number if you have one, and approximate fees" },
  sponsor: { t: "Supporting organisation", i: 'gift', d: "You support home businesses with funding, training or discounts.", l: ["Your programmes reach every store in its dashboard", "Stores register with one tap, and you get an organised list of names", "Your logo with the supporters on the site"], f: "Type of support (funding, training, discount, exhibition) and who benefits from it" }
};
let kind = KINDS[qs('k')] ? qs('k') : 'delivery';
const app = $('#app');
app.innerHTML = `<section class="sec" style="background:var(--g);color:#fff"><div class="wrap col" style="gap:12px;max-width:860px"><span class="kicker" style="color:var(--gold2)">Souq Almasharie partners</span><h1 class="h1" style="color:#fff">Serve home businesses in the UAE from one dashboard</h1><p class="lead" style="color:#CFE0D6;margin:0">Delivery, supply, accounting or support. We add you to the directory, give you a dashboard, and stores deal with you directly. No fees, and the platform takes no percentage.</p>
<div class="row wrapx" style="gap:10px"><a class="btn btn-g" href="#join">Join as a partner</a><a class="btn" id="mine" href="/login?next=%2Fpartner" style="border:1.5px solid rgba(255,255,255,.4);color:#fff">I have a dashboard, log in</a></div></div></section>
<div class="wrap col" style="padding-block:22px;gap:22px">
<section class="g sm-1 md-2 lg-3" style="gap:12px" aria-label="Partner types">${Object.entries(KINDS).map(([k, v]) => `<article class="card pad col" style="gap:10px"><div class="row" style="gap:12px"><span class="ring" style="width:46px;height:46px;background:#EAF2EE">${ic(v.i, 22)}</span><h2 class="h3">${v.t}</h2></div><p class="small muted" style="margin:0;line-height:1.8">${v.d}</p><ul class="pt-ul">${v.l.map(x => `<li>${ic('check', 15)}<span>${x}</span></li>`).join('')}</ul><a class="btn btn-l btn-sm" href="#join" data-pk="${k}" style="margin-top:auto">Join</a></article>`).join('')}
<article class="card pad col" style="gap:10px;background:var(--licb);border-color:#EBDDB8"><h2 class="h3">Do you have a store?</h2><p class="small" style="margin:0;line-height:1.9;color:#5A430A">All partners are inside your store dashboard under “Partners”: send orders for delivery, ask suppliers for prices, and link your accountant.</p><a class="btn btn-p btn-sm" href="/merchants" id="stL" style="margin-top:auto">Open your store</a></article></section>
<section id="spB" hidden></section>
<section id="join" class="g lg-2" style="gap:16px;align-items:start;scroll-margin-top:90px">
<div class="card pad col" style="gap:14px"><h2 class="h3">How do you join?</h2><ol class="pt-how"><li>You send your details from here.</li><li>The Souq team reviews them and contacts you on WhatsApp.</li><li>You get a link to your dashboard, log in with your account, and it’s linked.</li><li>You complete your prices and details, and stores can see you.</li></ol><div class="note n-info small">The agreement and payment are directly between you and the store. The platform doesn’t receive any amount.</div></div>
<form class="card pad col" id="pf" novalidate style="gap:12px"><h2 class="h3">Your details</h2>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">You are</legend><div class="g sm-2" style="gap:8px">${Object.entries(KINDS).map(([k, v]) => `<label class="choice"><input type="radio" name="jk" value="${k}" ${k === kind ? 'checked' : ''}><span class="row" style="gap:6px">${ic(v.i, 18, 'style="color:var(--g)"')}<b style="font-size:13.5px">${v.t}</b></span></label>`).join('')}</div></fieldset>
<div class="field"><label class="label" for="org">Name (company, organisation or your name)</label><input class="input" id="org" maxlength="120" required></div>
<div class="field"><label class="label" for="cn">Contact person’s name</label><input class="input" id="cn" maxlength="80" autocomplete="name"></div>
<div class="field"><label class="label" for="em2">Emirate</label><select class="select" id="em2"><option value="">All emirates</option>${EMIRATES.map(e => `<option>${e}</option>`).join('')}</select></div>
<div class="g sm-1 md-2" style="gap:10px"><div class="field"><label class="label" for="ph">Mobile (WhatsApp)</label><input class="input" id="ph" inputmode="tel" dir="ltr" style="text-align:left" autocomplete="tel" placeholder="05xxxxxxxx"></div><div class="field"><label class="label" for="ml">Email</label><input class="input" id="ml" type="email" dir="ltr" style="text-align:left" autocomplete="email"></div></div>
<div class="field"><label class="label" for="dt">Details</label><textarea class="textarea" id="dt" maxlength="1500"></textarea></div>
<label class="check small"><input type="checkbox" id="ok"><span>I agree that the Souq team may contact me and show my name and number in the partner directory after review.</span></label>
<div class="err" id="er" role="alert"></div><button class="btn btn-p">Send</button></form></section></div>`;

const ph = () => { $('#dt').placeholder = KINDS[kind].f; }; ph();
$$('[name=jk]').forEach(r => r.onchange = () => { kind = r.value; ph(); });
$$('[data-pk]').forEach(a => a.addEventListener('click', () => { kind = a.dataset.pk; $(`[name=jk][value=${kind}]`).checked = true; ph(); }));
$('#pf').onsubmit = async ev => {
  ev.preventDefault(); if (!CONFIGURED) return; const v = id => $(id).value.trim();
  if (v('#org').length < 2) return $('#er').textContent = "Enter the name";
  if (!v('#ph') && !v('#ml')) return $('#er').textContent = "Enter a mobile or an email so we can contact you";
  if (!$('#ok').checked) return $('#er').textContent = "Agree to be contacted and shown in the directory";
  const b = ev.submitter; busy(b, true); $('#er').textContent = '';
  const { error } = await sb.rpc('submit_partner', { p_kind: kind, p_org: v('#org'), p_contact: v('#cn') || null, p_emirate: v('#em2') || null, p_phone: v('#ph') || null, p_email: v('#ml') || null, p_details: v('#dt') || null }); busy(b, false);
  if (error) return $('#er').textContent = errMsg(error);
  $('#pf').innerHTML = `<div class="col" style="gap:10px;align-items:center;text-align:center;padding:20px 0"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 30)}</span><b class="h3">We received your request</b><p class="small muted" style="margin:0">We’ll review it, contact you soon, and send you a link to your dashboard.</p></div>`; toast("We received your request");
};
if (CONFIGURED) {
  myRole().then(r => { if (r?.partner) { $('#mine').href = '/partner'; $('#mine').textContent = "Open my dashboard"; } if (r?.store) { $('#stL').href = '/dashboard/partners'; $('#stL').textContent = "See partners in your dashboard"; } }).catch(() => { });
  sb.rpc('sponsors_public').then(({ data }) => { if (data?.length) { $('#spB').hidden = false; $('#spB').innerHTML = `<h2 class="h2" style="margin-bottom:10px">Supporting home businesses</h2><div class="pt-sp">${data.map(s => `<${s.website ? `a href="${esc(site(s.website))}" target="_blank" rel="noopener"` : 'div'} class="card">${pic(s.logo, 'gift', 44, 12)}<b class="small">${esc(s.name)}</b></${s.website ? 'a' : 'div'}>`).join('')}</div>`; } });
}
