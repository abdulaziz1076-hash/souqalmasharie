import { $, ic, chrome } from '../core.js?v=55';

chrome({ active: 'guide', tab: 'acct', search: false, ad: true });
$('#app').innerHTML = `<div class="wrap col" style="padding-block:18px;gap:16px;max-width:820px">
<h1 class="h2">Guide</h1>
<nav class="scroll-x" aria-label="Guide sections"><a class="chip" href="#order">How to order</a><a class="chip" href="#license">Licence guide</a><a class="chip" href="#about">About us</a></nav>

<section id="order" class="card pad col" style="gap:12px;scroll-margin-top:90px">
<h2 class="h3">How do you order from Souq Almasharie?</h2>
<div class="steps">
<div class="step"><div><b>Browse the market and add to your cart</b><div class="small muted">Search by product name, or choose a category and an emirate. If a product comes in sizes, choose the size to see its price. You can order from more than one store, and each store gets its own order.</div></div></div>
<div class="step"><div><b>Choose pickup or delivery, and enter your name and mobile</b><div class="small muted">For delivery, you choose your emirate, then write your address or send your location, and you see the price and available days. If the store hasn’t set a delivery price, agree one with them or send your own driver. In cake and design stores you can attach a photo that explains your order. You don’t need an account.</div></div></div>
<div class="step"><div><b>The store confirms and sets the time</b><div class="small muted">Most home businesses prepare to order, so the store confirms first. If it doesn’t reply within 24 hours, the order is cancelled automatically.</div></div></div>
<div class="step"><div><b>Follow your order step by step</b><div class="small muted">From the order link or “My orders”: Confirmed, Preparing, Ready, On the way, Delivered.</div></div></div>
<div class="step"><div><b>Leave a review, or open an issue if something goes wrong</b><div class="small muted">Only completed orders can be reviewed. You have 48 hours after receiving your order to open an issue. The store replies, and if it isn’t solved, you can pass it to the Souq team.</div></div></div>
</div>
<div class="note n-gold small"><b>Some stores still take orders on WhatsApp or their other accounts.</b> We tell you this in the cart and prepare the message for you to send. That order is between you and the store, and you won’t find it in “My orders”.</div>
<div class="note n-info small">The price is fixed when you send the order. Any change from the store needs your approval, and if you don’t agree, your order stays as it was. You pay the business owner directly in the way they accept (cash, transfer or other), and we take no commission on your order.</div>
</section>

<section id="license" class="card pad col" style="gap:12px;scroll-margin-top:90px">
<h2 class="h3">Home business licence guide</h2>
<p style="margin:0;line-height:1.9;color:var(--ink2)">Most emirates in the UAE have special licences for working from home. Conditions and fees differ by emirate and type of activity. Well-known examples:</p>
<ul style="margin:0;padding-inline-start:20px;line-height:2;color:var(--ink2)">
<li><b>Abu Dhabi:</b> “Tajer Abu Dhabi” licence from the Department of Economic Development.</li>
<li><b>Dubai:</b> Home business licences and the “Intelaq” programme from the Department of Economy and Tourism.</li>
<li><b>Sharjah:</b> “Eitimad” licence for home businesses from the Economic Development Department.</li>
<li><b>Other emirates:</b> Home licences from the local economic departments.</li>
</ul>
<div class="note n-gold small"><b>For home food:</b> Besides the licence, you usually need food safety approval from the municipality (such as Dubai Municipality with the Intelaq licence, and a Sharjah Municipality inspection with the Eitimad licence). On Souq Almasharie, food products must list their ingredients and allergens.</div>
<div class="note n-warn small">Conditions change, so always check the official website of your emirate’s economic department before you apply. This guide is for information only.</div>
<h3 class="h3" style="margin-top:4px">Why upload your licence to Souq Almasharie?</h3>
<ul style="margin:0;padding-inline-start:20px;line-height:2;color:var(--ink2)">
<li>Your store gets the ${ic('shield', 14)} badge <b>Licensed</b>, and customers trust it more.</li>
<li>A new store is visible for a 7-day trial. Once the licence is approved, it stays visible permanently.</li>
<li>You enter the licence expiry date, we remind you a month before, and the badge is removed automatically if it expires.</li>
<li>The licence is kept in a private place that only the Souq team can see.</li>
</ul>
<div class="row wrapx" style="gap:8px"><a class="btn btn-p" href="/dashboard/license">Upload your licence from your dashboard</a><a class="btn btn-l" href="/post/home-business-licenses-uae">Full guide for every emirate</a></div>
</section>

<section id="about" class="card pad col" style="gap:10px;scroll-margin-top:90px">
<h2 class="h3">About us</h2>
<p style="margin:0;line-height:1.9;color:var(--ink2)">Souq Almasharie is an Emirati platform that brings home businesses together in one place. Customers find what they want from productive families near them, and business owners get a tidy page and clear orders with no commission. Stores also have partners: couriers, suppliers, accountants and organisations that support home businesses.</p>
</section>
</div>`;

