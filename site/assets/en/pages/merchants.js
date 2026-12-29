import { $, sb, esc, ic, chrome, initial, CONFIGURED } from '../core.js?v=54';

chrome({ active: 'merchants', tab: 'acct', search: false, ad: true });
const app = $('#app');
app.innerHTML = `
<section class="sec" style="background:var(--g);color:#fff"><div class="wrap g split" style="gap:26px">
  <div class="col" style="gap:14px">
    <span class="kicker" style="color:var(--gold2)">For home business owners in the UAE</span>
    <h1 class="h1" style="color:#fff">Your store is ready in 5 minutes, and orders arrive clear and organised</h1>
    <p class="lead" style="color:#CFE0D6">Instead of sending product photos and prices to every customer, give them your store link. They choose and send you a full order with a reference number. No commission on your sales.</p>
    <div class="row wrapx"><a class="btn btn-g" href="/signup" id="cta1" style="min-height:54px;font-size:16px;min-width:210px">Open your store for free</a><a class="btn" href="#how" style="border:1.5px solid rgba(255,255,255,.4);color:#fff;min-height:54px">How do I start?</a></div>
    <span class="small" style="color:var(--gold2);font-weight:800">Completely free with every feature, and no commission on your sales.</span>
  </div>
  <div class="card pad col" style="gap:12px;color:var(--ink)">
    <strong class="h3">Try it: enter your business name and see your store</strong>
    <label class="sr" for="pv">Your business name</label><input class="input" id="pv" placeholder="E.g. Um Salem Sweets" maxlength="60">
    <div class="card" style="overflow:hidden;border-color:var(--line2)">
      <div style="height:84px;background:linear-gradient(135deg,#E9F2EC,#F4EBD9)"></div>
      <div style="padding:0 14px 14px;margin-top:-28px" class="col">
        <span id="pvAv" style="width:56px;height:56px;border-radius:50%;border:3px solid #fff;background:var(--g);color:var(--gold);display:flex;align-items:center;justify-content:center;font-weight:800;font-size:22px">Y</span>
        <b id="pvName" style="font-size:17px;color:var(--g)">Your business name</b>
        <div class="row" style="gap:6px"><span class="badge b-lic">${ic('shield', 13)} Licensed business</span><span class="badge b-ok">Open</span></div>
        <div class="tiny muted" dir="ltr" style="text-align:left" id="pvUrl">souq.../store/…</div>
        <div class="btn btn-wa btn-sm" style="pointer-events:none">${ic('wa', 16)} WhatsApp</div>
      </div>
    </div>
    <button class="btn btn-p" id="cta2">Reserve this store →</button>
  </div>
</div></section>

<section class="sec"><div class="wrap col" style="gap:16px">
  <h2 class="h2">Everything your business needs, in one place</h2>
  <div class="g sm-1 md-2 lg-3" style="gap:12px">
  ${[['store', "A store page in your name", "Your logo, photos and products in sections, and one link to put in your bio."],
     ['orders', "An order journey that suits working from home", "Every order arrives with a number like SQ-1024. You confirm it and set its time because you prepare to order, and the customer follows every step without asking you."],
     ['chart', "Know who visits you", "How many people saw your store, how many contacted you, and your most viewed products."],
     ['qr', "QR ready to print", "Put it on boxes and cards, and anyone who scans it goes straight to your store."],
     ['truck', "Delivery your way", "Pickup, or delivery by you or by a company. Each area has its own price and days, and the customer chooses from your days."],
     ['hand', "Partners inside your dashboard", "A courier company with one tap from the order, supplier prices, an accountant to review your accounts, and support programmes for home businesses."],
     ['star', "Licensed badge and levels", "Upload your licence and get the verified badge. The more orders you complete, the higher your level goes, from New to Trusted to Star."]]
    .map(([i, t, d]) => `<div class="card pad row" style="align-items:flex-start;gap:12px"><span class="ring" style="width:46px;height:46px;background:var(--licb);flex:none">${ic(i, 22)}</span><div><strong class="h3">${t}</strong><p class="small muted" style="margin:4px 0 0;line-height:1.8">${d}</p></div></div>`).join('')}
  </div>
</div></section>

<section class="sec" style="background:#fff;border-block:1px solid var(--line)"><div class="wrap col" style="gap:14px">
  <h2 class="h2">Why isn’t WhatsApp enough?</h2>
  <div class="tscroll card"><table class="tbl">
    <thead><tr><th></th><th>WhatsApp only</th><th>Your store with us</th></tr></thead>
    <tbody>
    ${[["Showing products and prices", "You send photos to every customer", "One link with everything"],
       ["Orders", "Scattered messages get lost", "A full order with a number, a time and tracking"],
       ["New customers", "Only people you know", "People searching the market"],
       ["Customer trust", "They ask: licensed? Reliable?", "Licensed badge and verified reviews"],
       ["Know your performance", "You can’t tell", "Visits, contacts and products"]]
      .map(r => `<tr><th scope="row" style="background:none">${r[0]}</th><td class="muted">${r[1]}</td><td><span class="row" style="gap:6px;color:var(--ok);font-weight:700">${ic('check', 16)}${r[2]}</span></td></tr>`).join('')}
    </tbody></table></div>
  <p class="small muted" style="margin:0">You can still chat with customers on WhatsApp like you’re used to, but the order is organised and saved.</p>
</div></section>

<section class="sec"><div class="wrap g lg-2" style="gap:16px">
  <div class="card pad col" style="gap:12px;scroll-margin-top:90px" id="how"><h2 class="h3">How do you start?</h2>
    <div class="steps">
      <div class="step"><div><b>Sign up with Google or your email</b><div class="small muted">With Google you’re in right away. With email, we send you a message to confirm your account. If you don’t see it, look in your Junk folder.</div></div></div>
      <div class="step"><div><b>Enter your business name and mobile number</b><div class="small muted">Your store is ready immediately.</div></div></div>
      <div class="step"><div><b>Add your products and photos</b><div class="small muted">Photos are compressed automatically and look clear and light.</div></div></div>
      <div class="step"><div><b>Upload your licence</b><div class="small muted">You have a 7-day trial, and after approval your store stays visible permanently.</div></div></div>
    </div></div>
  <div class="card pad col" style="gap:4px"><h2 class="h3" style="margin-bottom:6px">Frequently asked questions</h2>
    ${[["Is there a commission on sales?", "No. The sale is directly between you and the customer, and we take no percentage."],
       ["Do I need a licence?", "You can open your store and try it for 7 days. To stay visible, you need to upload a valid home business licence from your emirate."],
       ["How do I get paid?", "You agree with the customer on the payment method that suits you: transfer, cash on receipt or another."],
       ["How much does it cost?", "The market is completely free right now, with every feature and no product limit. We’ll discuss any future decision about plans with you in <a href=\"/post/discussion-plans\">Blog</a> first."],
       ["Who delivers the orders?", "You decide: pickup, delivering yourself, or sending the order to a courier company from the Partners section, where you see its price first."]]
      .map(([q, a]) => `<details style="border-bottom:1px solid #F0EBE2;padding:10px 0"><summary style="cursor:pointer;font-weight:800;color:var(--g)">${q}</summary><p class="small" style="margin:8px 0 0;line-height:1.9;color:var(--ink2)">${a}</p></details>`).join('')}
  </div>
</div></section>

<section class="wrap" id="spB" hidden style="padding-bottom:22px"></section>
<section style="padding-bottom:28px"><div class="wrap"><div class="card pad row wrapx between" style="gap:12px;background:var(--licb);border-color:#EBDDB8">
  <div><strong class="h3">Ready to start?</strong><div class="small" style="color:#5A430A">Signing up is free and doesn’t need a card.</div></div>
  <a class="btn btn-p" href="/signup">Open your store now</a></div></div></section>`;

const pv = $('#pv');
pv.oninput = () => {
  const v = pv.value.trim();
  $('#pvName').textContent = v || "Your business name";
  $('#pvAv').innerHTML = v ? initial(v) : "Y";
  $('#pvUrl').textContent = location.host + '/store/…';
};
$('#cta2').onclick = () => { location.href = '/signup' + (pv.value.trim() ? '?name=' + encodeURIComponent(pv.value.trim()) : ''); };
if (CONFIGURED) sb.rpc('sponsors_public').then(({ data }) => { if (data?.length) { $('#spB').hidden = false; $('#spB').innerHTML = `<h2 class="h3" style="margin-bottom:10px">Supporting home businesses with us</h2><div class="pt-sp">${data.map(s => `<div class="card"><span class="pt-pic" style="width:44px;height:44px;border-radius:12px">${s.logo ? `<img src="${esc(s.logo)}" alt="" loading="lazy">` : ic('gift', 20)}</span><b class="small">${esc(s.name)}</b></div>`).join('')}</div>`; } });
