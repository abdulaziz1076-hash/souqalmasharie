import { sb, $, $$, esc, ic, chrome, money, img, initial, tint, cart, toast, sheet, share, track, waLink, qs, catName, loadCats, MODES, visitor, errMsg, busy, storeUrl, setTitle, prodCard, bindAdds, favBtn, bindFavs, licBadge, levelBadge, stars, productUrl, CONFIGURED, countAr, pathParam, openInfo, DAYS_AR, timeAr, returnText, payText, payNames, deliveryHtml, pageData, skelCards, dlvHead, matchAr, dayFull, contactOf, orderVia, localPhone, DL } from '../core.js?v=62';
import { showMap, gmaps } from '../map.js?v=62';

chrome({ active: 'market', tab: 'market', search: false });
const app = $('#app');
app.innerHTML = `<div class="sk" style="height:200px;border-radius:0"></div><div class="wrap" style="padding-top:16px"><div class="sk" style="height:90px;margin-bottom:14px"></div><div class="g sm-2 md-3 lg-4">${skelCards(4)}</div></div>`;

let S, LOC = null, PRODUCTS = [], REVIEWS = [], section = '', term = '';
const slug = pathParam('store') || qs('s'), id = qs('id');
if (qs('p')) location.replace(productUrl(qs('p')));
else if (CONFIGURED) init();

async function init() {
  const [pg] = await Promise.all([pageData('store_page', slug ? { p_slug: slug } : { p_id: Number(id) || 0 }), loadCats()]);
  if (!pg) {
    app.innerHTML = `<div class="wrap sec"><div class="card empty"><b>The store isn’t available</b> The link may be wrong, or the store is paused right now.<div style="margin-top:14px"><a class="btn btn-p" href="/market">Back to the market</a></div></div></div>`;
    setTitle("The store isn’t available"); return;
  }
  if (slug && pg.s.slug && pg.s.slug !== slug) { // رابط قديم: نحدثه للجديد
    history.replaceState(null, '', storeUrl(pg.s.slug).replace(location.origin, '') + (qs('lang') === 'en' ? '?lang=en' : ''));
    for (const l of $$('link[rel=canonical],link[rel=alternate][hreflang]')) l.href = l.href.replace(/\/store\/[^/?]+/, '/store/' + encodeURIComponent(pg.s.slug));
  }
  S = pg.s; PRODUCTS = pg.products || []; LOC = pg.loc || null; REVIEWS = pg.revs || [];
  const cat = catName(S.category), em = S.emirate;
  setTitle(cat && em ? `${S.name} | ${cat} in ${em}` : cat || em ? `${S.name} | ${cat || em}` : S.name);
  const md = document.querySelector('meta[name=description]'); if (md) md.content = (S.tagline || S.about || `${S.name} on Souq Almasharie`).slice(0, 160);
  render();
  track(S.id, 'view');
}

function render() {
  const lic = S.license_status === 'approved';
  const mode = MODES[S.mode] || MODES.open;
  const rating = S.rating_count ? Math.round(S.rating_sum / S.rating_count * 10) / 10 : null;
  const sections = [...new Set(PRODUCTS.map(p => p.section).filter(Boolean))];
  const socials = [
    S.instagram && ['insta', "Instagram", 'https://instagram.com/' + S.instagram.replace(/^@/, '')],
    S.tiktok && ['share', "TikTok", 'https://www.tiktok.com/@' + S.tiktok.replace(/^@/, '')],
    S.snapchat && ['share', "Snapchat", 'https://www.snapchat.com/add/' + S.snapchat.replace(/^@/, '')],
    !S.whatsapp && S.phone && ['phone', localPhone(S.phone), 'tel:' + S.phone],
    S.website && ['globe', "Website", /^https?:/.test(S.website) ? S.website : 'https://' + S.website],
    S.public_email && ['mail', S.public_email, 'mailto:' + S.public_email]
  ].filter(Boolean);
  const oi = openInfo(S.hours);
  const info = [
    [ic('pin', 16), [S.area, S.emirate].filter(Boolean).join(", ")],
    oi && [ic('clock', 16), oi.label],
    S.prep_time && [ic('clock', 16), "Preparation: " + S.prep_time],
    S.min_order && [ic('cart', 16), "Minimum order: " + money(S.min_order)],
    payNames(S).length && [ic('wallet', 16), "Payment: " + payNames(S).join(", ")],
    S.vat_status === 'ok' && [ic('shield', 16), "VAT-registered · prices include 5% VAT"],
  ].filter(Boolean);

  app.innerHTML = `
<div style="background:${tint(S.id)}"><div style="aspect-ratio:16/6;max-height:320px;width:100%;overflow:hidden">${S.cover_url ? img(S.cover_url, '', { sizes: '100vw', eager: true, full: true, cls: 'cvimg' }) : ''}</div></div>
<div class="wrap" style="margin-top:-40px;position:relative">
  <div class="card pad col" style="gap:12px;box-shadow:var(--sh)">
    <div class="row" style="align-items:flex-start;gap:14px">
      <span style="width:78px;height:78px;border-radius:50%;border:4px solid #fff;background:var(--g);color:var(--gold);font-size:30px;font-weight:800;display:flex;align-items:center;justify-content:center;overflow:hidden;flex:none;margin-top:-36px;box-shadow:0 4px 12px rgba(0,0,0,.1)">${S.logo_url ? `<img src="${esc(S.logo_url)}" alt="${esc(S.name)} logo" style="width:100%;height:100%;object-fit:cover">` : initial(S.name)}</span>
      <div class="grow col" style="gap:6px">
        <h1 class="h2" style="line-height:1.35">${esc(S.name)}</h1>
        <div class="row wrapx" style="gap:6px">${licBadge(lic)}${levelBadge(S.level)}${rating ? `<span class="badge b-gold">${ic('star', 12, 'fill="currentColor"')} ${rating} (${S.rating_count})</span>` : ''}${S.is_featured ? "<span class=\"badge b-feat\">Featured</span>" : ''}${dayFull(S) && S.mode !== 'closed' ? "<span class=\"badge b-warn\">Full for today</span>" : `<span class="badge ${mode[1]}">${mode[0]}</span>`}<span class="small muted">${esc(catName(S.category))}</span></div>
      </div>
    </div>
    ${S.tagline ? `<p class="lead" style="margin:0">${esc(S.tagline)}</p>` : ''}
    ${S.notice || S.mode !== 'open' ? `<div class="note ${S.mode === 'closed' ? 'n-bad' : 'n-warn'}">${S.no_wa ? "This store isn’t taking orders yet. You can browse its products and save it to your favourites." : S.mode === 'closed' ? `The store is closed for now${S.closed_until ? " and opens again on " + new Date(S.closed_until).toLocaleDateString(DL, { day: 'numeric', month: 'long' }) : ''}. You can browse, but orders are paused.` : S.mode === 'busy' ? "The store has a lot of orders right now, so preparation may take longer." : ''}${S.notice ? `<div>${esc(S.notice)}</div>` : ''}</div>` : ''}
    <div class="row wrapx small muted" style="gap:6px 16px">${info.map(([i, t]) => `<span class="row" style="gap:5px">${i}${esc(t)}</span>`).join('')}${S.orders_done ? `<span class="row" style="gap:5px">${ic('check', 16)}${countAr(S.orders_done, 'طلب')} completed</span>` : ''}</div>
    ${orderVia(S)}
    <div class="row wrapx st-act" style="gap:8px">
      ${(C => C ? `<a class="btn ${C.k === 'wa' ? 'btn-wa' : 'btn-o'} grow" style="min-width:130px" href="${esc(C.h)}" target="_blank" rel="noopener" data-contact ${C.a}>${ic(C.i)} Ask the store${C.k === 'wa' ? '' : ' ' + C.on}</a>` : '')(contactOf(S, `Hello, I saw your store “${S.name}” on Souq Almasharie`))}
      <button class="btn btn-l" id="shareBtn" aria-label="Share">${ic('share', 18)}<span>Share</span></button>
      <span style="position:relative;width:48px;height:48px">${favBtn('store', S.id, S.name).replace('class="favb', 'style="top:0;right:0;width:48px;height:48px;border-radius:12px;border:1px solid var(--line2)" class="favb')}</span>
    </div>
  </div>
</div>

<div class="wrap g side-l" style="padding-top:18px;gap:18px">
  <section class="col" style="gap:12px" aria-labelledby="ph">
    <div class="row between"><h2 class="h2" id="ph">Products <span class="small muted">(${PRODUCTS.length})</span></h2></div>
    ${PRODUCTS.length > 8 ? `<div class="hsearch card" style="border-color:var(--line2)">${ic('search', 18)}<label class="sr" for="ps">Search the store</label><input id="ps" placeholder="Search the store’s products"></div>` : ''}
    ${sections.length > 1 ? `<div class="scroll-x" id="secs"><button class="chip on" data-sec="">All</button>${sections.map(s => `<button class="chip" data-sec="${esc(s)}">${esc(PRODUCTS.find(p => p.section === s && p.section_t)?.section_t || s)}</button>`).join('')}</div>` : ''}
    <div class="g sm-2 md-3" id="prods"></div>
  </section>
  <aside class="col" style="gap:14px">
    <div class="card pad col" style="gap:8px" id="policy"><h2 class="h3">Store policy</h2>
      ${[[...dlvHead(S), deliveryHtml(S)],
         ['wallet', "Payment methods", payText(S)],
         ['ban', "Cancellation", S.policy_cancel || "You can cancel before the store confirms. After confirmation, only by agreement with the store."],
         ['box', "Returns", returnText(S)],
         S.hours && ['clock', "Working hours", DAYS_AR.map((d, i) => `${d}: ${S.hours[i] ? timeAr(S.hours[i][0]) + " to " + timeAr(S.hours[i][1]) : "Closed"}`).join('\n')],
         S.deposit_note && ['lock', "Deposit", S.deposit_note]].filter(Boolean).map(([i, t, d]) => `<div class="row" style="gap:10px;align-items:flex-start;padding-top:8px;border-top:1px solid #F0EBE2"><span style="color:var(--g);margin-top:2px">${ic(i, 17)}</span><div class="col" style="gap:2px"><b style="font-size:13.5px">${t}</b><div class="small muted" style="line-height:1.7;white-space:pre-line">${d && d.html ? d.html : esc(d)}</div></div></div>`).join('')}
    </div>
    <div class="card pad col" style="gap:6px"><div class="row between"><h2 class="h3">Reviews</h2>${rating ? `<span class="row small" style="gap:6px">${stars(rating)} <b>${rating}</b></span>` : ''}</div>
      ${REVIEWS.length ? REVIEWS.slice(0, 6).map(r => `<div class="review"><div class="row between"><b class="small">${esc(r.author || "Customer")}</b>${stars(r.rating, 13)}</div>${r.comment ? `<p class="small" style="margin:0;line-height:1.8">${esc(r.comment)}</p>` : ''}${r.reply ? `<div class="rp"><b class="tiny" style="color:var(--g)">Store reply:</b> ${esc(r.reply)}</div>` : ''}</div>`).join('') : "<p class=\"small muted\" style=\"margin:0\">No reviews yet. Reviews come only from completed orders.</p>"}</div>
    ${S.about ? `<div class="card pad col" style="gap:8px"><h2 class="h3">About the store</h2><p style="margin:0;white-space:pre-line;font-size:14.5px;line-height:1.9;color:var(--ink2)">${esc(S.about)}</p></div>` : ''}
    ${LOC ? `<div class="card pad col" style="gap:10px"><h2 class="h3">Location</h2><div class="mapbox" id="map" role="img" aria-label="Store location on the map"></div>${LOC.note ? `<span class="small muted">${esc(LOC.note)}</span>` : ''}<a class="btn btn-o btn-sm" href="${gmaps(LOC.lat, LOC.lng)}" target="_blank" rel="noopener">${ic('pin', 16)} Open in Maps</a></div>` : ''}
    ${socials.length ? `<div class="card pad col" style="gap:4px"><h2 class="h3">Store accounts</h2><div class="menu-list">${socials.map(([i, t, h]) => `<a href="${esc(h)}" target="_blank" rel="noopener">${ic(i)}<span class="grow clamp1" dir="auto">${esc(t)}</span>${ic('fwd', 16)}</a>`).join('')}</div></div>` : ''}
    <div class="small muted" style="padding:0 4px">In the market since ${new Date(S.created_at).toLocaleDateString(DL, { month: 'long', year: 'numeric' })} · <button class="link small" id="report" style="color:var(--mute)">${ic('flag', 13)} Report the store</button></div>
  </aside>
</div>
<div id="cartbar"></div>`;

  drawProducts();
  $$('[data-sec]').forEach(b => b.onclick = () => { section = b.dataset.sec; $$('[data-sec]').forEach(x => x.classList.toggle('on', x === b)); drawProducts(); });
  const ps = $('#ps'); if (ps) ps.oninput = () => { term = ps.value.trim(); drawProducts(); };
  $$('[data-contact]').forEach(a => a.addEventListener('click', () => track(S.id, 'contact')));
  $('#shareBtn').onclick = () => { track(S.id, 'share'); share(S.name, storeUrl(S.slug), S.tagline || ''); };
  bindFavs(app);
  $('#report').onclick = report;
  if (LOC) showMap($('#map'), LOC.lat, LOC.lng).catch(() => { $('#map').innerHTML = "<div class=\"empty small\">The map couldn’t load</div>"; });
  cartBar();
  window.addEventListener('storage', cartBar);
}

function drawProducts() {
  const list = PRODUCTS.filter(p => (!section || p.section === section) && (!term || matchAr(term, p.name, p.section, p.section_t)));
  $('#prods').innerHTML = list.length ? list.map((p, i) => prodCard(p, { showStore: false, eager: i < 2 ? 2 : i < 6 ? 1 : 0 })).join('')
    : `<div class="card empty" style="grid-column:1/-1"><b>${PRODUCTS.length ? "No results" : "Products coming soon"}</b>${PRODUCTS.length ? "Try another word" : "You can ask the store what’s available."}</div>`;
  bindAdds($('#prods'), list);
  $$('#prods [data-add]').forEach(b => b.addEventListener('click', () => setTimeout(cartBar, 0)));
}

function cartBar() {
  const items = cart.all().filter(i => i.store_id === S.id);
  const el = $('#cartbar'); if (!el) return;
  if (!items.length) { el.innerHTML = ''; return; }
  const q = items.reduce((a, i) => a + i.qty, 0), t = items.reduce((a, i) => a + (i.price || 0) * i.qty, 0);
  el.innerHTML = `<div style="position:fixed;inset-inline:12px;bottom:calc(var(--bn) + 10px + env(safe-area-inset-bottom));z-index:44;max-width:560px;margin-inline:auto" class="cbar"><a href="/cart?to=s${S.id}" class="btn btn-p btn-block" style="justify-content:space-between;box-shadow:0 8px 24px rgba(15,61,46,.3);min-height:54px"><span class="row" style="gap:8px">${ic('cart', 20)} Cart (${q})</span><span>${t ? money(t) + ' · ' : ''}Complete order</span></a></div>`;
}
const st = document.createElement('style'); st.textContent = '@media(min-width:700px){.cbar{bottom:20px!important}}.cvimg{width:100%;height:100%;object-fit:cover}';
document.head.appendChild(st);

function report() {
  const s = sheet("Report the store", `<form class="col" id="rf">
<p class="small muted" style="margin:0">Your report goes straight to the Souq Almasharie team, and we don’t share your details with the store. If the problem is about a specific order, it’s better to open an issue from the order page.</p>
<div class="field"><label class="label" for="rr">Reason</label><select class="select" id="rr" required><option value="no_reply">Doesn’t reply to orders</option><option value="quality">Quality problem</option><option value="wrong_info">Wrong information</option><option value="unlicensed">I suspect it isn’t licensed</option><option value="other">Something else</option></select></div>
<div class="field"><label class="label" for="rd">Details</label><textarea class="textarea" id="rd" maxlength="1000" required></textarea></div>
<div class="field"><label class="label" for="rc">Your number or email (optional, so we can reply)</label><input class="input" id="rc" maxlength="80"></div>
<button class="btn btn-p">Send report</button></form>`);
  $('#rf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('submit_report', { p_store: S.id, p_reason: $('#rr', s.body).value, p_details: $('#rd', s.body).value, p_contact: $('#rc', s.body).value, p_visitor: visitor() });
    busy(b, false);
    if (error) return toast(errMsg(error), true);
    s.close(); toast("We received your report, thank you");
  };
}
