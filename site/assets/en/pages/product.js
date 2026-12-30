import { sb, $, $$, esc, ic, chrome, qs, money, img, thumb, initial, tint, cart, toast, sheet, share, track, waLink, visitor, errMsg, busy, storeUrl, setTitle, prodCard, bindAdds, favBtn, bindFavs, licBadge, levelBadge, stars, ALLERGENS, dayAr, optGroups, optLabel, optT, orderVia, exFor, kindOf, CONFIGURED, pathParam, returnText, payText, isOffer, deliveryHtml, pageData, dlvHead, optPrice, priceFrom, priceHtml, pricedGroup, dayFull, contactOf } from '../core.js?v=62';

chrome({ active: 'market', tab: 'market', search: false });
const app = $('#app');

let pv = ''; try { const v = JSON.parse(sessionStorage.getItem('sq_pv') || 'null'); if (v && v.id === (pathParam('product') || qs('id'))) pv = v.t; } catch { }
app.innerHTML = `<div class="wrap g prod-layout" style="padding-top:16px;gap:16px"><div class="gallery${pv ? '' : ' sk'}">${pv ? `<img src="${esc(pv)}" alt="" decoding="sync">` : ''}</div><div class="col"><div class="sk" style="height:40px"></div><div class="sk" style="height:120px"></div><div class="sk" style="height:200px"></div></div></div>`;
const id = pathParam('product') || qs('id');
let P, S, qty = 1, picks = null, shown = 0;

if (CONFIGURED) init();
async function init() {
  if (!/^[0-9a-f-]{36}$/i.test(id || '')) return gone();
  const pg = await pageData('product_page', { p_id: id });
  if (!pg) return gone();
  const { p, s, more, revs } = pg;
  P = p; S = s;
  setTitle(P.name === S.name ? P.name : `${P.name} by ${S.name}`);
  richData();
  const md = document.querySelector('meta[name=description]'); if (md) md.content = (P.description || `${P.name} by ${S.name}`).slice(0, 160);
  render();
  track(S.id, 'product_view', P.id);
  const others = (more || []).filter(x => x.id !== P.id).slice(0, 8);
  if (others.length) {
    $('#more').innerHTML = `<div class="row between" style="margin-bottom:10px"><h2 class="h2">From the same store</h2><a href="${storeUrl(S.slug)}" class="small" style="font-weight:800">All products</a></div><div class="g sm-2 md-4">${others.map(x => prodCard(x, { showStore: false })).join('')}</div>`;
    bindAdds($('#more'), others);
  }
  const mine = (revs || []).filter(r => (r.product_ids || []).includes(P.id));
  const list = mine.length ? mine : (revs || []).slice(0, 5);
  $('#revs').innerHTML = `<div class="row between"><h2 class="h3">Reviews</h2><span class="tiny muted">From completed orders only</span></div>
${list.length ? `${!mine.length ? "<span class=\"tiny muted\">Store reviews:</span>" : ''}<div>${list.map(r => `<div class="review"><div class="row between"><b class="small">${esc(r.author || "Customer")}</b>${stars(r.rating)}</div>${r.comment ? `<p class="small" style="margin:0;line-height:1.8">${esc(r.comment)}</p>` : ''}${r.reply ? `<div class="rp"><b class="tiny" style="color:var(--g)">Store reply:</b> ${esc(r.reply)}</div>` : ''}</div>`).join('')}</div>`
      : "<p class=\"small muted\" style=\"margin:0\">No reviews yet. The first review comes from the first completed order.</p>"}`;
}

function richData() {
  if (P.price == null || !(Number(P.price) > 0)) return;
  const u = new URL('product/' + P.id, 'https://souqalmasharie.onrender.com/'); if (qs('lang') === 'en') u.search = '?lang=en';
  const e = document.createElement('script'); e.type = 'application/ld+json';
  e.textContent = JSON.stringify({
    '@context': 'https://schema.org', '@type': 'Product', name: P.name,
    ...(P.images?.length ? { image: P.images.map(x => new URL(x, 'https://souqalmasharie.onrender.com/').href) } : {}),
    ...(P.description ? { description: P.description } : {}),
    offers: { '@type': 'Offer', url: u.href, price: Number(P.price), priceCurrency: 'AED', availability: 'https://schema.org/' + (!P.is_available || P.stock === 0 ? 'OutOfStock' : 'InStock'), seller: { '@type': 'Organization', name: S.name } }
  });
  document.head.append(e);
}
function gone() {
  setTitle("This product isn’t available");
  app.innerHTML = `<div class="wrap sec"><div class="card empty"><b>This product isn’t available</b> It may have been deleted, or the store is paused right now.<div style="margin-top:14px"><a class="btn btn-p" href="/market">Back to the market</a></div></div></div>`;
}

const ingAr = () => P.ing_ar ? `<span class="tiny" style="display:block;margin-top:6px;opacity:.8" data-auto>Automatic translation</span><span dir="rtl" lang="ar" style="display:block;white-space:pre-line">${esc(P.ing_ar)}</span>` : '';
const cur = () => optPrice(P, picks);
const chosen = () => { const i = pricedGroup(P); return i < 0 || !!picks?.[i]; };
const curHtml = () => P.price == null ? "Ask for the price" : chosen() ? money(cur()) : priceHtml(P);
const totHtml = () => P.price == null ? '' : chosen() ? money(cur() * qty) : priceHtml(P);
function render() {
  const imgs = P.images?.length ? P.images : [];
  const off = P.old_price && P.price && P.old_price > P.price ? Math.round((1 - P.price / P.old_price) * 100) : 0;
  const pk = kindOf(P.category || S.category), food = pk === 'food' || pk === 'care', ingL = exFor(P.category || S.category).ingL;
  const closed = S.mode === 'closed';
  const soldOut = !P.is_available || P.stock === 0;
  const canBuy = !closed && !soldOut;
  const ready = P.prep_days > 0 ? new Date(Date.now() + P.prep_days * 864e5) : null;
  const groups = optGroups(P);
  if (!picks) picks = groups.map(g => g.v.length === 1 ? g.v[0] : null);
  const rating = S.rating_count ? Math.round(S.rating_sum / S.rating_count * 10) / 10 : null;
  const policy = [
    [...dlvHead(S), deliveryHtml(S)],
    ['clock', "Preparation", P.prep_days > 0 ? `Needs ${P.prep_days} ${P.prep_days === 1 ? "day" : "days"}. Earliest date ${dayAr(ready)}` : S.prep_time ? S.prep_time : "The store sets the time when it confirms your order"],
    ['wallet', "Payment methods", payText(S)],
    ['ban', "Cancellation", S.policy_cancel || "You can cancel before the store confirms. After confirmation, only by agreement with the store."],
         ['box', "Returns", returnText(S)]
  ];
  app.innerHTML = `<div class="wrap" style="padding-top:12px">
<nav class="small muted" aria-label="Path" style="margin-bottom:10px"><a href="/market">Market</a> / <a href="${storeUrl(S.slug)}">${esc(S.name)}</a></nav>
<div class="g prod-layout" style="gap:18px">
<div>
  <div class="gallery">${imgs.length ? `<img id="gimg" src="${esc(imgs[0])}" alt="${esc(P.name)}" fetchpriority="high" style="background:center/cover no-repeat url(&quot;${esc(thumb(imgs[0]))}&quot;)">` : `<span class="ph" style="background:${tint(S.id)};font-size:60px">${initial(P.name)}</span>`}
    <div style="position:absolute;top:10px;right:10px;display:flex;gap:8px"><button class="ibtn" id="shareP" aria-label="Share" style="border:0;background:rgba(255,255,255,.94)">${ic('share', 18)}</button></div>
    ${favBtn('product', P.id, P.name).replace('class="favb', 'style="top:10px;right:62px;width:44px;height:44px;border-radius:12px" class="favb')}
    ${imgs.length > 1 ? `<span style="position:absolute;bottom:10px;left:10px;background:rgba(15,61,46,.85);color:#fff;font-size:12px;font-weight:700;border-radius:12px;padding:2px 10px" id="gcount">1 / ${imgs.length}</span>` : ''}
  </div>
  ${imgs.length > 1 ? `<div class="thumbrow scroll-x">${imgs.map((u, k) => `<button data-g="${k}" class="${k ? '' : 'on'}" aria-label="Photo ${k + 1}"><img src="${esc(thumb(u))}" alt="" loading="lazy" onerror="this.onerror=null;this.src='${esc(u)}'"></button>`).join('')}</div>` : ''}
</div>
<div class="col" style="gap:14px">
  <div class="col" style="gap:8px">
    <div class="row wrapx" style="gap:6px">${isOffer(P) ? `<span class="badge b-gold">${ic('gift', 12)} Offer</span>` : ''}${P.section && !/^((ال)?عرو?ض|offers?)$/i.test(P.section.trim()) ? `<span class="badge b-new">${esc(P.section_t || P.section)}</span>` : ''}${soldOut ? "<span class=\"badge b-bad\">Not available</span>" : P.prep_days > 0 ? `<span class="badge b-gold">${ic('clock', 12)} Pre-order</span>` : closed ? "<span class=\"badge b-bad\">The store is closed for now</span>" : dayFull(S) ? "<span class=\"badge b-warn\">Full for today</span>" : "<span class=\"badge b-ok\">Available today</span>"}${P.stock != null && P.stock > 0 && P.stock <= 5 ? `<span class="badge b-warn">Only ${P.stock} left</span>` : ''}</div>
    <h1 class="h1" style="font-size:26px">${esc(P.name)}</h1>
    <div class="row" style="gap:8px;align-items:baseline"><span class="price" style="font-size:24px" data-price aria-live="polite">${curHtml()}</span>${off ? `<span class="oldp" style="font-size:15px">${money(P.old_price)}</span><span class="badge b-gold">${off}% off</span>` : ''}</div>
    ${P.description ? `<p style="margin:0;white-space:pre-line;line-height:1.9;color:var(--ink2)">${esc(P.description)}</p>` : ''}
  </div>

  ${groups.map((g, gi) => `<div class="col" style="gap:8px" data-grp="${gi}"><b class="h3" style="font-size:15px">${esc(optT(P, g.n))} <span class="small muted" style="font-weight:400">(choose one)</span></b><div class="optrow" role="group" aria-label="${esc(optT(P, g.n))}">${g.v.map(o => `<button class="opt" data-gi="${gi}" data-opt="${esc(o)}" aria-pressed="${o === picks[gi]}">${esc(optT(P, o))}${g.p ? `<span class="num" style="display:block;font-size:12.5px;font-weight:400">${money(g.p[o])}</span>` : ''}</button>`).join('')}</div></div>`).join('')}

  ${food || P.allergens?.length ? `<div class="note" style="background:#FFF7E6;border:1px solid #F1DEB0;color:#5C4A1E;display:flex;flex-direction:column;gap:8px">
    <b class="row" style="gap:8px;color:#7A4F00">${ic('alert', 18)} ${ingL} and allergens</b>
    <span style="white-space:pre-line">${P.ingredients ? esc(P.ingredients) + ingAr() : `The store hasn’t written the ${ingL} yet. Ask before you order if you have an allergy.`}</span>
    ${P.allergens?.length ? `<div class="row wrapx" style="gap:6px"><span class="small">Contains:</span>${P.allergens.map(a => `<span class="alg">${ALLERGENS[a] || esc(a)}</span>`).join('')}</div>` : ''}
  </div>` : ''}
  ${!food && !P.allergens?.length && P.ingredients ? `<div class="card pad col" style="gap:6px"><b class="small">${ingL}</b><span class="small" style="white-space:pre-line">${esc(P.ingredients)}${ingAr()}</span></div>` : ''}

  ${canBuy && dayFull(S) ? `<div class="note n-warn small">${ic('clock', 14)} This store’s orders are full for today. Add it to your cart and send your order tomorrow${S.delivery_plan ? ", or choose another delivery day" : ''}.</div>` : ''}
  ${canBuy ? `<div class="row md-up" style="gap:10px"><div class="qty"><button data-q="1" aria-label="More">${ic('plus', 18)}</button><b class="num" data-qv aria-live="polite">1</b><button data-q="-1" aria-label="Less">${ic('minus', 18)}</button></div><button class="btn btn-p grow" data-buy>${ic('cart', 18)} Add to cart</button></div>${orderVia(S)}`
      : `<div class="note ${closed ? 'n-bad' : 'n-warn'}">${closed ? S.no_wa ? "This store isn’t taking orders yet. Save it to your favourites and check back soon." : "The store is closed for now and isn’t taking orders." : "This product isn’t available right now."}</div>`}
  <div class="field"><label class="label" for="pnote">Note for the store <span class="small muted">(optional)</span></label><input class="input" id="pnote" maxlength="120" placeholder="${esc(exFor(P.category || S.category).note)}"></div>

  <a class="card row" href="${storeUrl(S.slug)}" style="padding:12px;gap:12px;text-decoration:none;color:var(--ink)">
    <span style="width:52px;height:52px;border-radius:50%;overflow:hidden;background:var(--g);color:var(--gold);display:flex;align-items:center;justify-content:center;font-weight:800;flex:none;border:1px solid var(--line)">${S.logo_url ? `<img src="${esc(S.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : initial(S.name)}</span>
    <span class="grow col" style="gap:4px"><b>${esc(S.name)}</b><span class="row wrapx" style="gap:4px">${licBadge(S.license_status === 'approved')}${levelBadge(S.level)}<span class="badge b-new">${esc(S.emirate)}</span>${rating ? `<span class="badge b-gold">${ic('star', 12, 'fill="currentColor"')} ${rating}</span>` : ''}</span></span>${ic('fwd', 18)}</a>

  <div class="card" style="padding:4px 14px"><h2 class="h3" style="padding-top:12px">Store policy</h2>${policy.map(([i, t, d]) => `<div class="row" style="gap:10px;align-items:flex-start;padding:12px 0;border-top:1px solid #EFEBE4"><span style="color:var(--g);margin-top:2px">${ic(i, 18)}</span><div class="col" style="gap:2px"><b style="font-size:13.5px">${t}</b><div class="small muted" style="line-height:1.7">${d && d.html ? d.html : esc(d)}</div></div></div>`).join('')}</div>
  ${S.deposit_note ? `<div class="note n-info small">${ic('lock', 14)} ${esc(S.deposit_note)}</div>` : ''}

  <div class="card pad col" style="gap:8px" id="revs"><div class="sk" style="height:60px"></div></div>
  <div class="row wrapx" style="gap:14px">${(C => C ? `<a class="small" href="${esc(C.h)}" target="_blank" rel="noopener" data-c ${C.a}>${ic(C.i, 14)} Ask the store about the product${C.k === 'wa' ? '' : ' ' + C.on}</a>` : '')(contactOf(S, `Hello, I have a question about “${P.name_ar || P.name}” on Souq Almasharie`))}<button class="link small" id="rep" style="color:var(--mute)">${ic('flag', 13)} Report this product</button></div>
</div></div>
<section class="sec" id="more"></section>
</div>
${canBuy ? `<div class="sticky-buy sm-only"><div class="qty"><button data-q="1" aria-label="More">${ic('plus', 18)}</button><b class="num" data-qv>1</b><button data-q="-1" aria-label="Less">${ic('minus', 18)}</button></div><button class="btn btn-p grow" data-buy>Add to cart${P.price != null ? ' · <span data-tot>' + totHtml() + '</span>' : ''}</button></div>` : ''}`;

  $$('[data-g]').forEach(b => b.onclick = () => showImg(+b.dataset.g));
  const g = $('.gallery'); let x0 = null;
  g.addEventListener('touchstart', e => x0 = e.touches[0].clientX, { passive: true });
  g.addEventListener('touchend', e => { if (x0 == null || imgs.length < 2) return; const dx = e.changedTouches[0].clientX - x0; if (Math.abs(dx) > 40) showImg((shown + (dx < 0 ? -1 : 1) + imgs.length) % imgs.length); x0 = null; });
  $$('[data-opt]').forEach(b => b.onclick = () => { const gi = +b.dataset.gi; picks[gi] = b.dataset.opt; $$(`[data-gi="${gi}"]`).forEach(x => x.setAttribute('aria-pressed', x === b)); $$('[data-price]').forEach(e => e.innerHTML = curHtml()); $$('[data-tot]').forEach(e => e.innerHTML = totHtml()); });
  $$('[data-q]').forEach(b => b.onclick = () => {
    const max = P.stock != null ? Math.max(1, P.stock) : 50;
    qty = Math.max(1, Math.min(max, qty + +b.dataset.q));
    $$('[data-qv]').forEach(e => e.textContent = qty);
    $$('[data-tot]').forEach(e => e.innerHTML = totHtml());
  });
  $$('[data-buy]').forEach(b => b.onclick = () => {
    const miss = picks.findIndex(v => !v);
    if (miss > -1) { toast("Choose " + optT(P, groups[miss].n) + " first", true); $(`[data-grp="${miss}"]`)?.scrollIntoView({ block: 'center' }); return; }
    const opt = groups.length ? optLabel(groups, picks) : null;
    const note = $('#pnote').value.trim();
    cart.add({ id: P.id, name: P.name, price: cur(), images: P.images }, S, qty, opt, groups.length ? [...picks] : null);
    if (note) { const k = 'sq_note_' + S.id; const prev = sessionStorage.getItem(k) || ''; sessionStorage.setItem(k, (prev ? prev + '\n' : '') + `${P.name_ar || P.name}: ${note}`); }
    const s = sheet("Added to cart", `<div class="col" style="gap:12px"><div class="row" style="gap:10px">${imgs[0] ? `<img src="${esc(thumb(imgs[0]))}" alt="" style="width:56px;height:56px;border-radius:10px;object-fit:cover">` : ''}<div class="col" style="gap:2px"><b>${esc(P.name)}${opt ? ` (${esc(optT(P, opt))})` : ''}</b><span class="small muted">Quantity: ${qty}</span></div></div><div class="g sm-2" style="gap:8px"><a class="btn btn-p" href="/cart?to=s${S.id}">Complete order</a><button class="btn btn-l" data-close>Continue shopping</button></div></div>`);
    qty = 1; $$('[data-qv]').forEach(e => e.textContent = 1); $$('[data-tot]').forEach(e => e.innerHTML = totHtml());
  });
  $('#shareP').onclick = () => { track(S.id, 'share'); share(P.name, location.href, `${P.name} by ${S.name}`); };
  const c = $('[data-c]'); if (c) c.onclick = () => track(S.id, 'contact');
  $('#rep').onclick = report;
  bindFavs(app);
  function showImg(k) { shown = k; const G = $('#gimg'); G.style.backgroundImage = `url("${thumb(imgs[k])}")`; G.src = imgs[k]; $$('[data-g]').forEach((b, j) => b.classList.toggle('on', j === k)); const gc = $('#gcount'); if (gc) gc.textContent = `${k + 1} / ${imgs.length}`; }
}

function report() {
  const s = sheet("Report the product", `<form class="col" id="rf">
<p class="small muted" style="margin:0">Reports go only to the Souq team, and we don’t share your details with the store.</p>
<div class="field"><label class="label" for="rr">Reason</label><select class="select" id="rr"><option value="wrong_info">Wrong information or photos</option><option value="quality">Quality problem</option><option value="unlicensed">I suspect it isn’t licensed</option><option value="other">Something else</option></select></div>
<div class="field"><label class="label" for="rd">Details</label><textarea class="textarea" id="rd" maxlength="1000" required></textarea></div>
<div class="field"><label class="label" for="rc">Your number or email (optional)</label><input class="input" id="rc" maxlength="80"></div>
<button class="btn btn-p">Send report</button></form>`);
  $('#rf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('submit_report', { p_store: S.id, p_reason: $('#rr', s.body).value, p_details: `[Product: ${P.name}] ` + $('#rd', s.body).value, p_contact: $('#rc', s.body).value, p_visitor: visitor() });
    busy(b, false); if (error) return toast(errMsg(error), true);
    s.close(); toast("We received your report, thank you");
  };
}
