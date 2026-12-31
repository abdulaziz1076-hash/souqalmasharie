import { sb, $, $$, esc, ic, md, copy, money, n, ago, dateAr, toast, sheet, confirmBox, busy, errMsg, waLink, siteUrl, storeUrl, trackUrl, debounce, brand, logout, myRole, stars, EMIRATES, ORDER_STATUS, LEVELS, CASE_KINDS, setTitle, CONFIGURED, countAr, viewRouter, pushCard, deliveryGroups, regionsText, planText, feeText, refsSheet, SHIP_ST, partnerUrl, langBtn, dubaiDate } from '../core.js?v=63';
import { TICKET_KINDS } from '../support.js?v=63';
import { uploadImage } from '../image.js?v=63';

const app = $('#app');
const TABS = [['home', "Overview", 'chart'], ['stores', "Stores", 'store'], ['licenses', "Licences", 'shield'], ['orders', "Orders", 'orders'], ['cases', "Issues", 'alert'], ['finance', "Finance", 'wallet'], ['reviews', "Reviews", 'star'], ['partners', "Partners", 'users'], ['blog', "Blog", 'edit'], ['tickets', "Tickets", 'help'], ['reports', "Reports", 'flag'], ['team', "Staff", 'users'], ['log', "Log and backups", 'lock'], ['deletions', "Account deletion", 'trash']];
const STATUS = { active: ["Visible", 'b-ok'], disabled: ["Hidden by owner", 'b-warn'], suspended: ["Suspended", 'b-bad'], expired: ["Trial ended", 'b-bad'], deleted: ["Deleted", 'b-bad'] };

const NEEDP = { stores: 'stores', licenses: 'stores', orders: 'orders', cases: 'orders', finance: 'finance', reviews: 'support', partners: 'content', blog: 'content', tickets: 'support', reports: 'support', team: 'owner', log: 'owner', deletions: 'owner' };
let AP = null;
const allow = v => !AP || !NEEDP[v] || AP.includes(NEEDP[v]);
let CUR = () => 'home';
let OV = {};

async function boot() {
  setTitle("Admin");
  if (!CONFIGURED) { app.innerHTML = "<div class=\"wrap sec\"><div class=\"note n-warn\">The site isn’t connected to a database.</div></div>"; return; }
  const { data: { session } } = await sb.auth.getSession();
  if (!session) { location.replace('/login?next=/admin'); return; }
  const { data: me } = await sb.from('admin_users').select('*').eq('user_id', session.user.id).maybeSingle();
  if (!me) { app.innerHTML = `<div class="wrap sec" style="max-width:560px"><div class="card empty"><b>This page is for admins only</b> Your account (${esc(session.user.email)}) doesn’t have admin access.<div style="margin-top:12px"><a class="btn btn-p" href="/dashboard">My store dashboard</a></div></div></div>`; return; }
  AP = me.perms || null;
  document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand("Admin")}<span class="grow"></span>${langBtn()}<button class="acct" id="lo">${ic('logout', 16)}<span>Log out</span></button></div></div></header>`);
  $('#lo').onclick = () => logout();
  if (!await mfaGate()) return;
  app.innerHTML = `<div class="wrap dash"><nav class="dnav">${TABS.filter(t => allow(t[0])).map(([k, l, i]) => `<a href="#${k}" data-nav="${k}">${ic(i, 19)}<span>${l}</span><span class="dot" data-b="${k}"></span></a>`).join('')}</nav>
  <div><nav class="scroll-x lt-lg" style="margin-bottom:14px">${TABS.filter(t => allow(t[0])).map(([k, l]) => `<a class="chip" href="#${k}" data-nav="${k}">${l} <span class="cnt" style="position:static" data-b="${k}"></span></a>`).join('')}</nav><section id="view"></section></div></div>`;
  CUR = viewRouter('admin', V, route); await badges(); route();
}
async function badges() {
  const { data } = await sb.rpc('admin_overview'); OV = data || {};
  const m = { licenses: OV.licenses_pending, tickets: OV.tickets_open, reports: OV.reports_new, partners: (OV.partners_new || 0) + (OV.programs_review || 0), cases: OV.cases_escalated, deletions: OV.deletions };
  $$('[data-b]').forEach(e => e.textContent = m[e.dataset.b] || '');
}
function route() {
  $$('.ovl').forEach(o => o.remove()); document.body.style.overflow = '';
  const v = CUR();
  $$('[data-nav]').forEach(a => a.classList.toggle('on', a.dataset.nav === v));
  $('#view').innerHTML = '<div class="sk" style="height:200px"></div>';
  if (!allow(v)) { $('#view').innerHTML = "<div class=\"card empty\"><b>You don’t have access to this section</b> The platform owner grants permissions.</div>"; return; }
  V[v]().catch(e => $('#view').innerHTML = `<div class="card empty"><b>Something went wrong</b>${esc(errMsg(e))}</div>`);
}
const H = (t, s = '') => `<div style="margin-bottom:14px"><h1 class="h2">${t}</h1>${s ? `<p class="small muted" style="margin:2px 0 0">${s}</p>` : ''}</div>`;

async function vHome() {
  await badges();
  const c = (v, l, h, warn) => !allow(h.slice(1)) ? '' : `<a class="card kpi" href="${h}" style="text-decoration:none;${warn && v ? 'border-color:#E9C98F;background:#FFFBF2' : ''}"><span>${l}</span><b class="num">${n(v)}</b></a>`;
  const { data: P } = AP ? { data: null } : await sb.rpc('admin_platform_stats');
  if (CUR() !== 'home') return;
  const k = (v, l, sub) => `<div class="card kpi"><span>${l}</span><b class="num">${n(v)}</b>${sub ? `<span class="tiny muted">${sub}</span>` : ''}</div>`;
  const plat = P ? `<h2 class="h3" style="margin:4px 0 10px">Who uses the platform</h2><div class="g sm-2 lg-4" style="gap:12px;margin-bottom:18px">
${k(P.customers, "Registered customers", `${countAr(P.accounts_7d, 'حساب')} added this week`)}${k(P.guest_buyers, "Customers who ordered without an account", "By mobile number")}${k(P.buyers_repeat, "Returning customers", `out of ${countAr(P.buyers, 'عميل')}`)}${k(P.visitors_7d, "Store visitors", "Last 7 days")}
${k(P.merchants, "Owners with accounts", `${countAr(P.stores_unclaimed, 'متجر')} without an owner`)}${k(P.merchants_active, "Active owners", "Had an order in the last 30 days")}${k(P.products, "Products on sale")}${k(P.partners, "Partners in the directory")}
${k(P.orders_7d, "Orders this week", `${countAr(P.orders_30d, 'طلب')} in the last 30 days`)}${k(P.delivered_30d, "Delivered orders", "Last 30 days")}${k(P.sales_30d, "Sales (AED)", "Delivered, last 30 days")}${k(P.expired_30d, "Orders that expired with no reply", "Last 30 days")}</div>
<h2 class="h3" style="margin:4px 0 10px">Waiting for you</h2>` : '';
  $('#view').innerHTML = `${H("Overview")}<div id="pushBox" hidden style="margin-bottom:16px"></div><div id="mfaBox" hidden style="margin-bottom:16px"></div>${plat}
<div class="g sm-2 lg-4" style="gap:12px">
${c(OV.stores_active, "Visible stores", '#stores')}${c(OV.stores_trial, "In trial", '#stores')}${c(OV.stores_total, "All stores", '#stores')}
${c(OV.licenses_pending, "Licences to review", '#licenses', 1)}${c(OV.tickets_open, "Tickets waiting for a reply", '#tickets', 1)}${c(OV.reports_new, "New reports", '#reports', 1)}${c(OV.partners_new, "New partner requests", '#partners', 1)}${OV.programs_review ? c(OV.programs_review, "Support programmes waiting for approval", '#partners', 1) : ''}
${c(OV.cases_escalated, "Issues passed to the Souq team", '#cases', 1)}${c(OV.deletions, "Account deletion requests", '#deletions', 1)}${c(OV.stores_unclaimed, "Stores without an owner", '#stores', 1)}${c(OV.partners_active, "Partners in the directory", '#partners')}
${c(OV.orders_7d, "Orders, last 7 days", '#orders')}${c(OV.delivered_7d, "Delivered, last 7 days", '#orders')}${c(OV.views_7d, "Store visits, last 7 days", '#stores')}${c(OV.cases_open, "Open issues", '#cases')}
</div>
<div class="note n-info small" style="margin-top:14px" ${allow('stores') ? '' : 'hidden'}>Stores without an owner (moved from the first version) are under <a href="#stores">Stores</a> marked “No owner”. Open the store, press “Handover link” and send it to its owner.</div>`;
  pushCard($('#pushBox'), { title: "Admin notifications on your phone", why: "You get a notification for tickets, reports, licences and order issues" });
  mfaCard(); cleanRefs();
}

async function cleanRefs() {
  const { data } = await sb.rpc('refs_old'); if (!data?.length) return;
  await sb.storage.from('refs').remove(data).catch(() => null);
  await sb.rpc('refs_done', { p_paths: data });
}

let sf = { q: '', st: '' };
async function vStores() {
  $('#view').innerHTML = `${H("Stores")}
<div class="row wrapx" style="gap:8px;margin-bottom:12px"><div class="hsearch card grow" style="min-width:200px;border-color:var(--line2)">${ic('search', 18)}<label class="sr" for="aq">Search</label><input id="aq" placeholder="Store name or link" value="${esc(sf.q)}"></div>
<label class="sr" for="ast">Status</label><select class="select" id="ast" style="width:auto;min-height:44px"><option value="">All statuses</option><option value="noowner">No owner</option><option value="trial">In trial</option>${Object.entries(STATUS).map(([k, [l]]) => `<option value="${k}">${l}</option>`).join('')}</select></div>
<div id="slist" class="col" style="gap:8px"></div>`;
  $('#ast').value = sf.st;
  const load = async () => {
    let q = sb.from('stores').select('*').order('created_at', { ascending: false }).limit(200);
    const t = sf.q.replace(/[,()*%]/g, ' ').trim(); if (t) q = q.or(`name.ilike.*${t}*,slug.ilike.*${t}*`);
    if (sf.st === 'noowner') q = q.is('owner_id', null); else if (sf.st === 'trial') q = q.is('approved_at', null).eq('status', 'active'); else if (sf.st) q = q.eq('status', sf.st);
    const { data, error } = await q; if (error) throw error;
    window.__st = data;
    $('#slist').innerHTML = data.length ? data.map(s => `<button class="card row" data-s="${s.id}" style="padding:10px 12px;gap:12px;text-align:left;cursor:pointer;width:100%">
<span style="width:44px;height:44px;border-radius:50%;background:var(--g);color:var(--gold);overflow:hidden;flex:none;display:flex;align-items:center;justify-content:center;font-weight:800">${s.logo_url ? `<img src="${esc(s.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : esc(s.name[0])}</span>
<span class="grow col" style="gap:2px;min-width:0"><b class="clamp1">${esc(s.name)}</b><span class="tiny muted">${esc(s.emirate)} · ${countAr(s.orders_done, 'طلب')} completed · ${ago(s.created_at)}</span></span>
<span class="col" style="gap:4px;align-items:flex-end">${s.owner_id ? '' : "<span class=\"badge b-warn\">No owner</span>"}<span class="badge ${STATUS[s.status][1]}">${STATUS[s.status][0]}</span>${s.is_featured ? "<span class=\"badge b-feat\">Featured</span>" : ''}${s.license_status === 'approved' ? "<span class=\"badge b-lic\">Licensed</span>" : !s.approved_at && s.status === 'active' ? `<span class="badge b-new">Trial: ${countAr(Math.max(0, Math.ceil((new Date(s.trial_ends_at) - Date.now()) / 864e5)), 'يوم')}</span>` : ''}</span></button>`).join('') : "<div class=\"card empty\"><b>No results</b></div>";
    $$('[data-s]').forEach(b => b.onclick = () => storeSheet(window.__st.find(x => x.id == b.dataset.s), load));
  };
  $('#aq').oninput = debounce(e => { sf.q = e.target.value; load(); }, 350);
  $('#ast').onchange = e => { sf.st = e.target.value; load(); };
  await load();
}
function storeSheet(s, reload) {
  const sh = sheet(s.name, `<div class="col" style="gap:14px">
<div id="prof">${'<div class="card" style="height:120px"></div>'}</div>
<div class="row wrapx" style="gap:8px"><a class="btn btn-l btn-sm" href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${ic('eye', 16)} Store page</a>${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp)}" target="_blank" rel="noopener">${ic('wa', 16)} Store WhatsApp</a>` : ''}</div>
${s.owner_id ? '' : `<div class="card pad col" style="gap:8px;background:var(--licb);border-color:#EBDDB8"><b>This store has no owner account</b><span class="small">Create a handover link and send it to the store owner. They sign up with it and take over the store with all its products.</span><div id="claimBox"><button class="btn btn-p btn-sm" id="mkClaim">${ic('lock', 16)} Create handover link</button></div></div>`}
<div class="g sm-2" style="gap:10px">
<div class="field"><label class="label" for="xs">Status</label><select class="select" id="xs">${Object.entries(STATUS).map(([k, [l]]) => `<option value="${k}" ${k === s.status ? 'selected' : ''}>${l}</option>`).join('')}</select></div>

<div class="field" style="justify-content:flex-end"><label class="switch" style="min-height:48px"><input type="checkbox" id="xf" ${s.is_featured ? 'checked' : ''}><span class="tr"></span><span>Featured store</span></label></div></div>
<div class="field"><label class="label" for="xr">Reason for the status (the owner sees it)</label><input class="input" id="xr" value="${esc(s.status_reason || '')}" maxlength="200"></div>
${!s.approved_at ? `<div class="row between small"><span>Trial ends: <b>${dateAr(s.trial_ends_at)}</b></span><button class="btn btn-l btn-sm" id="ext">+7 days</button></div>` : `<span class="small muted">Approved ${dateAr(s.approved_at)}</span>`}
<div class="row wrapx small muted" style="gap:12px"><span>Level: <b>${LEVELS[s.level][0]}</b></span><span>Completed: ${n(s.orders_done)}</span><span>Declined: ${n(s.orders_declined)}</span><span>Rating: ${s.rating_count ? (s.rating_sum / s.rating_count).toFixed(1) + ' (' + s.rating_count + ')' : '—'}</span>${s.license_expires ? `<span>Licence expires: ${dateAr(s.license_expires)}</span>` : ''}</div>
<button class="btn btn-p" id="xsave">Save</button></div>`);
  storeProfile(s.id, $('#prof', sh.body));
  const mk = $('#mkClaim', sh.body);
  if (mk) mk.onclick = async () => {
    busy(mk, true); const { data: code, error } = await sb.rpc('admin_claim_code', { p_store: s.id }); busy(mk, false);
    if (error) return toast(errMsg(error), true);
    const link = siteUrl() + 'signup?claim=' + code;
    const msg = `Hello,
This is the Souq Almasharie team 🌿

We’re happy to tell you that your store “${s.name}” is ready on the new version of the site, with all its products.

To take over the store, open the link, enter your email and choose a password:
${link}

After you log in, please complete these details so customers can order easily: WhatsApp number, payment methods, delivery areas and product ingredients.

Please note this is a beta version and we’re still developing it, so you may see updates or things that need improving. Your opinion matters to us. Send any note or difficulty here and we’ll follow it up with you.

Thank you for your trust, and we wish you every success.`;
    $('#claimBox', sh.body).innerHTML = `<div class="col" style="gap:8px"><div class="card small" dir="ltr" style="padding:8px 10px;word-break:break-all;text-align:left">${esc(link)}</div><div class="row wrapx" style="gap:8px">${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, msg)}" target="_blank" rel="noopener">${ic('wa', 16)} Send it to the store owner</a>` : ''}<button class="btn btn-l btn-sm" id="cpm">${ic('copy', 16)} Copy message with link</button><button class="btn btn-l btn-sm" id="cpc">${ic('copy', 16)} Copy link only</button></div><span class="tiny muted">The link works once. If you create a new one, the old one stops working.</span></div>`;
    $('#cpc', sh.body).onclick = () => copy(link, "Link copied");
    $('#cpm', sh.body).onclick = () => copy(msg, "Message copied");
  };
  const ext = $('#ext', sh.body);
  if (ext) ext.onclick = async () => { const d = new Date(Math.max(Date.now(), new Date(s.trial_ends_at))); d.setDate(d.getDate() + 7); const { error } = await sb.from('stores').update({ trial_ends_at: d.toISOString(), status: s.status === 'expired' ? 'active' : s.status }).eq('id', s.id); if (error) return toast(errMsg(error), true); toast("Trial extended"); sh.close(); reload(); };
  $('#xsave', sh.body).onclick = async e => {
    busy(e.target, true);
    const { error } = await sb.from('stores').update({ status: $('#xs', sh.body).value, is_featured: $('#xf', sh.body).checked, status_reason: $('#xr', sh.body).value.trim() || null }).eq('id', s.id);
    busy(e.target, false); if (error) return toast(errMsg(error), true);
    toast("Saved"); sh.close(); reload(); badges();
  };
}

async function vLicenses() {
  const { data } = await sb.from('license_requests').select('*').order('created_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(r => r.store_id))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name,slug,emirate').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  $('#view').innerHTML = `${H("Licences", "Check the file and make sure it’s a valid licence in the business owner’s name")}
<div class="col" style="gap:8px">${data.length ? data.map(r => `<div class="card pad row wrapx" style="gap:10px"><div class="grow"><b>${esc(sm[r.store_id]?.name || '#' + r.store_id)}</b><div class="tiny muted">${esc(sm[r.store_id]?.emirate || '')} · ${ago(r.created_at)}${r.note ? ' · ' + esc(r.note) : ''}</div></div>
<span class="badge ${{ pending: 'b-new', approved: 'b-ok', rejected: 'b-bad' }[r.status]}">${{ pending: "Pending", approved: "Approved", rejected: "Rejected" }[r.status]}</span>
<button class="btn btn-l btn-sm" data-view="${esc(r.file_path)}">${ic('eye', 16)} File</button>
${r.status === 'pending' ? `<button class="btn btn-p btn-sm" data-ap="${r.id}">Approve</button><button class="btn btn-bad btn-sm" data-rj="${r.id}">Reject</button>` : ''}</div>`).join('') : "<div class=\"card empty\"><b>No licences</b></div>"}</div>`;
  $$('[data-view]').forEach(b => b.onclick = async () => { const { data: u, error } = await sb.storage.from('licenses').createSignedUrl(b.dataset.view, 600); if (error) return toast(errMsg(error), true); open(u.signedUrl, '_blank', 'noopener'); });
  $$('[data-ap]').forEach(b => b.onclick = async () => { if (!await confirmBox("Approve the licence? The store gets the Licensed badge and stays visible permanently.", "Approve")) return; const { error } = await sb.rpc('review_license', { p_request: +b.dataset.ap, p_approve: true }); if (error) return toast(errMsg(error), true); toast("Approved"); badges(); vLicenses(); });
  $$('[data-rj]').forEach(b => b.onclick = () => {
    const s = sheet("Reason for rejection", `<form class="col" id="rf"><label class="sr" for="rn">Reason</label><textarea class="textarea" id="rn" required placeholder="E.g. the licence has expired, or the photo isn’t clear"></textarea><button class="btn btn-bad">Reject</button></form>`);
    $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const { error } = await sb.rpc('review_license', { p_request: +b.dataset.rj, p_approve: false, p_note: $('#rn', s.body).value.trim() }); if (error) return toast(errMsg(error), true); s.close(); toast("Rejected"); badges(); vLicenses(); };
  });
}

const KV = (l, v, ltr) => v == null || v === '' ? '' : `<div class="kv small"><span class="muted">${l}</span><b ${ltr ? 'dir="ltr"' : ''} style="text-align:left;word-break:break-word">${v}</b></div>`;
const box = (t, body, open = true) => body.trim() ? `<details class="card" ${open ? 'open' : ''} style="padding:10px 12px"><summary style="cursor:pointer;font-weight:800">${t}</summary><div class="col" style="gap:4px;margin-top:8px">${body}</div></details>` : '';
const when = d => d ? `${dateAr(d)} (${ago(d)})` : '';
const yes = v => v ? "Yes" : "No";
async function storeProfile(id, el) {
  const { data: r, error } = await sb.rpc('admin_store_info', { p_store: id });
  if (error) { el.innerHTML = `<div class="note n-warn small">We couldn’t load the store file: ${esc(errMsg(error))}</div>`; return; }
  const s = r.store, o = r.owner || null, os = r.orders.by_status || {};
  const st = Object.entries(os).map(([k, c]) => `${ORDER_STATUS[k]?.[0] || k}: ${c}`).join(' · ');
  const soc = [['instagram', 'https://instagram.com/'], ['tiktok', 'https://tiktok.com/@'], ['snapchat', 'https://snapchat.com/add/']].filter(([k]) => s[k]).map(([k, u]) => `<a href="${u}${encodeURIComponent(s[k])}" target="_blank" rel="noopener" dir="ltr">${esc(k)}: ${esc(s[k])}</a>`).join('<br>');
  el.innerHTML = `<div class="col" style="gap:8px">
<div class="row wrapx" style="gap:6px">${r.cases_open ? `<span class="badge b-bad">${countAr(r.cases_open, 'مشكلة')} open</span>` : ''}${r.reports_new ? `<span class="badge b-bad">${countAr(r.reports_new, 'بلاغ')} new</span>` : ''}${r.tickets_open ? `<span class="badge b-warn">${countAr(r.tickets_open, 'تذكرة')} waiting</span>` : ''}${r.products.no_image || r.products.no_price ? "<span class=\"badge b-warn\">Incomplete products</span>" : ''}<span class="badge b-new">${countAr(r.orders.total, 'طلب')}</span><span class="badge b-new">${countAr(r.products.total, 'منتج')}</span></div>
${box("👤 Store owner", o ? `${KV("Email", `<a href="mailto:${esc(o.email)}">${esc(o.email)}</a>`, 1)}${KV("Name", esc(o.name || ''))}${KV("Their mobile", esc(o.phone || ''), 1)}${KV("Account number (ID)", `<span style="font-size:11px">${esc(o.id)}</span>`, 1)}${KV("Registered", when(o.joined))}${KV("Last login", when(o.last_login))}${KV("Email activated", yes(o.confirmed))}
<button type="button" class="btn btn-l btn-sm" id="cpo" style="align-self:flex-start;margin-top:4px">${ic('copy', 14)} Copy account number</button>` : "<span class=\"small muted\">No owner account (moved store). Create a handover link for them below.</span>")}
${box("🏪 Store details", `${KV("Store number", s.id)}${KV("Link", `<a href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${esc(s.slug)}</a>`, 1)}${KV("Category", esc(s.category))}${KV("Emirate / area", esc([s.emirate, s.area].filter(Boolean).join(' · ')))}${KV("Order WhatsApp", s.whatsapp ? `<a href="${waLink(s.whatsapp)}" target="_blank" rel="noopener">${esc(s.whatsapp)}</a>` : '', 1)}${KV("Mobile", esc(s.phone || ''), 1)}${KV("Store email", esc(s.public_email || ''), 1)}${KV("Website", s.website ? `<a href="${esc(/^https?:/.test(s.website) ? s.website : 'https://' + s.website)}" target="_blank" rel="noopener">${esc(s.website)}</a>` : '', 1)}${KV("Social", soc)}${KV("Short description", esc(s.tagline || ''))}${KV("About the store", s.about ? `<span style="white-space:pre-line;font-weight:400">${esc(s.about)}</span>` : '')}${KV("Created", when(s.created_at))}${KV("Last edited", when(s.updated_at))}`)}
${box("🚚 Operations and delivery", `${KV("Status", s.mode === 'closed' ? "Closed for now" : "Taking orders")}${KV("Closed until", s.closed_until ? dateAr(s.closed_until) : '')}${KV("Notice for customers", esc(s.notice || ''))}${KV("Delivers", yes(s.delivers))}${KV("Delivery prices and times", deliveryGroups(s).map(g => `${g.fee ? money(g.fee) : "Free"}: ${esc(regionsText(g.regions))}${g.plan ? ` (${esc(planText(g.plan))})` : ''}`).join('<br>') || (s.fee_amount != null ? money(s.fee_amount) : ''))}${KV("Free over", s.free_over != null ? money(s.free_over) : '')}${KV("Pickup", yes(s.pickup))}${KV("Minimum order", s.min_order != null ? money(s.min_order) : '')}${KV("Preparation time", esc(s.prep_time || ''))}${KV("Delivery note", esc(s.delivery_note || ''))}${KV("Pickup location", r.location ? `<a href="https://maps.google.com/?q=${r.location.lat},${r.location.lng}" target="_blank" rel="noopener">On the map</a>${r.location.note ? ' · ' + esc(r.location.note) : ''}` : '')}${KV("Cancellation policy", esc(s.policy_cancel || ''))}${KV("Returns", esc(s.policy_return || ''))}${KV("Deposit", esc(s.deposit_note || ''))}`, false)}
${box("📄 Licence", `${KV("Status", esc(s.license_status || "Not uploaded"))}${KV("Expires", s.license_expires ? dateAr(s.license_expires) : '')}${KV("Last request", r.license ? `${esc(r.license.status)} · ${ago(r.license.at)}` : '')}${KV("Note", esc(s.license_note || r.license?.note || ''))}`, false)}
${box("📊 Numbers", `${KV("Orders", `${n(r.orders.total)}${st ? `<br><span style="font-weight:400">${esc(st)}</span>` : ''}`)}${KV("Sales (delivered)", money(r.orders.sales))}${KV("Different customers", n(r.orders.customers))}${KV("Last request", when(r.orders.last))}${KV("Confirmation speed", s.confirms_total ? Math.round(s.confirms_fast / s.confirms_total * 100) + "% within an hour" : '')}${KV("Products", `${n(r.products.total)} (${n(r.products.available)} available${r.products.no_image ? ` · ${r.products.no_image} without a photo` : ''}${r.products.no_price ? ` · ${r.products.no_price} without a price` : ''})`)}${KV("Reviews", `${n(r.reviews)}${s.rating_count ? ` · ${(s.rating_sum / s.rating_count).toFixed(1)} stars` : ''}`)}${KV("Issues", `${n(r.cases)} (${n(r.cases_open)} open)`)}${KV("Reports", `${n(r.reports)} (${n(r.reports_new)} new)`)}${KV("Tickets", `${n(r.tickets)} (${n(r.tickets_open)} waiting)`)}${KV("Blocked numbers", n(r.blocks))}`, false)}
</div>`;
  const cp = $('#cpo', el); if (cp) cp.onclick = () => copy(o.id, "Account number copied");

  const ok = s.support_until && new Date(s.support_until) > new Date();
  const { data: ps } = await sb.from('products').select('id,name,price,is_available,blocked_reason').eq('store_id', id).order('sort');
  el.insertAdjacentHTML('beforeend', `<div class="col" style="gap:8px;margin-top:8px">
${box("🛠️ Support access", ok ? `<div class="note n-ok small">The store owner allows support until ${dateAr(s.support_until)} (${ago(s.support_until).replace("ago", "left")})</div><a class="btn btn-p btn-sm" href="/dashboard?store=${s.id}" target="_blank" rel="noopener" style="align-self:flex-start">${ic('edit', 14)} Open the store dashboard and edit</a>`
  : `<span class="small muted">You can’t edit the store’s content unless its owner allows support from their dashboard (Support › Support access). You can hide a product that breaks the rules below without permission.</span><a class="btn btn-l btn-sm" href="/dashboard?store=${s.id}" target="_blank" rel="noopener" style="align-self:flex-start">${ic('eye', 14)} View their dashboard (read only)</a>`, false)}
${box(`📦 Products (${(ps || []).length})`, (ps || []).map(p => `<div class="row between wrapx" style="gap:6px;padding:4px 0;border-bottom:1px solid #EFEBE4"><span class="small grow">${esc(p.name)} ${p.blocked_reason ? `<span class="badge b-bad">Hidden: ${esc(p.blocked_reason)}</span>` : p.is_available ? '' : "<span class=\"badge b-new\">Not available</span>"}</span>
${p.blocked_reason ? `<button type="button" class="btn btn-l btn-sm" data-ub="${p.id}">Unhide</button>` : `<button type="button" class="btn btn-l btn-sm" data-bk="${p.id}">${ic('ban', 14)} Hide</button>`}</div>`).join('') || "<span class=\"small muted\">No products</span>", false)}</div>`);
  $$('[data-bk]', el).forEach(b => b.onclick = () => {
    const sh = sheet("Hide a product that breaks the rules", `<form class="col" id="bkf" style="gap:10px"><p class="small muted" style="margin:0">The product disappears from the market. The owner sees the reason and can’t bring it back themselves.</p><label class="label" for="bkr">Reason (the owner sees it)</label><input class="input" id="bkr" maxlength="200" required placeholder="E.g. the photo isn’t of this product"><button class="btn btn-bad">Hide product</button></form>`);
    $('#bkf', sh.body).onsubmit = async e => { e.preventDefault(); const r = $('#bkr', sh.body).value.trim(); if (r.length < 3) return toast("Enter the reason", true);
      const { error } = await sb.rpc('admin_block_product', { p_id: b.dataset.bk, p_reason: r }); if (error) return toast(errMsg(error), true); sh.close(); toast("Product hidden"); storeProfile(id, el); };
  });
  $$('[data-ub]', el).forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_block_product', { p_id: b.dataset.ub, p_reason: null }); if (error) return toast(errMsg(error), true); toast("Unhidden. The owner can make it available again from their dashboard"); storeProfile(id, el); });
}
async function customerProfile(el, { user = null, phone = null } = {}) {
  const { data: r, error } = await sb.rpc('admin_customer_info', { p_user: user, p_phone: phone });
  if (error) { el.innerHTML = `<div class="note n-warn small">${esc(errMsg(error))}</div>`; return; }
  const a = r.account, p = r.profile || {}, os = r.orders.by_status || {};
  el.innerHTML = box("👤 Customer", `${a ? `${KV("Email", `<a href="mailto:${esc(a.email)}">${esc(a.email)}</a>`, 1)}${KV("Account number", `<span style="font-size:11px">${esc(a.id)}</span>`, 1)}${KV("Registered", when(a.joined))}${KV("Last login", when(a.last_login))}` : KV("Account", "Order without an account (guest)")}
${KV("Name", esc(p.name || ''))}${KV("Mobile", r.phone ? `<a href="${waLink(r.phone)}" target="_blank" rel="noopener">${esc(r.phone)}</a>` : '', 1)}${KV("Level and points", p.level ? `${esc(LEVELS[p.level]?.[0] || p.level)} · ${countAr(p.points, 'نقطة')}` : '')}
${KV("Their orders", `${countAr(r.orders.total, 'طلب')} of ${countAr(r.orders.stores, 'متجر')}${Object.keys(os).length ? `<br><span style="font-weight:400">${esc(Object.entries(os).map(([k, c]) => `${ORDER_STATUS[k]?.[0] || k}: ${c}`).join(' · '))}</span>` : ''}`)}
${KV("Not collected", os.no_show ? `<span style="color:var(--bad)">${countAr(os.no_show, 'مرة')}</span>` : '')}${r.noshows_now ? KV("Block", `${r.noshow_stop ? "<span class=\"badge b-bad\">Paused across the whole market</span> " : ''}<button class="link small" id="nsClr">Clear the “not collected” records</button>`) : ''}${KV("Blocked by", r.blocked_by ? `${countAr(r.blocked_by, 'متجر')}` : '')}${KV("Issues opened", r.cases || '')}${KV("Tickets", r.tickets || '')}${KV("Has a store", r.store ? esc(r.store.name) : '')}
${r.recent.length ? `<div class="col" style="gap:4px;margin-top:6px;border-top:1px solid #EFEBE4;padding-top:6px"><b class="tiny">Their latest orders</b>${r.recent.map(x => `<div class="row between tiny"><span>${esc(x.number)} · ${esc(x.store)}</span><span>${ORDER_STATUS[x.status]?.[0] || x.status} · ${x.total > 0 ? money(x.total) : '—'} · ${ago(x.at)}</span></div>`).join('')}</div>` : ''}
${a ? `<button type="button" class="btn btn-l btn-sm" id="cpc" style="align-self:flex-start;margin-top:4px">${ic('copy', 14)} Copy account number</button>` : ''}`);
  const nc = $('#nsClr', el); if (nc) nc.onclick = async () => {
    if (!await confirmBox("Clear the “not collected” records for this number? They’ll be able to order again. The orders themselves don’t change.", "Clear them")) return;
    const { error } = await sb.rpc('admin_clear_noshows', { p_phone: r.phone }); toast(error ? errMsg(error) : "Cleared. They can order now", !!error); if (!error) customerProfile(el, { user, phone });
  };
  const cp = $('#cpc', el); if (cp) cp.onclick = () => copy(a.id, "Account number copied");
}
function orderSheet(o, sm) {
  const total = Number(o.subtotal) + Number(o.delivery_fee || 0);
  const sh = sheet(`Order ${o.number}`, `<div class="col" style="gap:10px">
<div class="row wrapx" style="gap:6px"><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span>${o.proposal_status ? `<span class="badge b-gold">Change: ${({ pending: "Waiting for the customer", accepted: o.proposal?.by === "store" ? "Agreed on WhatsApp (recorded by the store)" : "The customer agreed", rejected: "The customer rejected it" })[o.proposal_status] || ""}</span>` : ''}<a class="btn btn-l btn-sm" href="${trackUrl(o.token)}" target="_blank" rel="noopener">Tracking page</a><button class="btn btn-l btn-sm" id="ost">Store file: ${esc(sm[o.store_id] || '')}</button></div>
${box("🧾 Order", `${o.items.map(i => KV(`${esc(i.name)}${i.opt ? ` (${esc(i.opt)})` : ''} × ${i.qty}`, i.price != null ? money(i.price * i.qty) : "Price on request")).join('')}${KV("Delivery", o.fulfillment === 'delivery' ? feeText(o.delivery_fee) : o.fulfillment === 'pickup' ? "Pickup" : "Customer’s own courier")}${KV("Total", money(total))}${KV("Area", esc(o.customer_area || ''))}${KV('Location', esc(o.customer_location || ''))}${KV("Prefers", esc(o.preferred_time || ''))}${KV("Customer note", esc(o.customer_note || ''))}${(o.refs || []).length ? KV("Customer photos", `<button class="link small" id="oRefs">View them (${o.refs.length})</button>`) : ''}${KV("Delivery or pickup time", o.due_at ? dateAr(o.due_at) : '')}${KV("Reason for cancelling/declining", esc(o.decline_reason || ''))}${KV("Received", when(o.created_at))}${KV("Confirmed", when(o.confirmed_at))}${KV("Delivered", when(o.delivered_at))}`)}
<div id="oShip"></div><div id="cprof"><div class="card" style="height:90px"></div></div></div>`);
  if (o.fulfillment === 'delivery') (async () => {
    const { data: hs } = await sb.from('shipments').select('*').eq('order_id', o.id).order('sent_at', { ascending: false }); if (!hs?.length) return;
    const { data: ps } = await sb.from('partners').select('id,name').in('id', [...new Set(hs.map(h => h.partner_id))]);
    $('#oShip', sh.body).innerHTML = box("🚚 Courier company", hs.map(h => KV(`${esc((ps || []).find(x => x.id === h.partner_id)?.name || '')} · ${SHIP_ST[h.status][0]}`, `Fee ${money(h.price)} · ${h.collected != null ? "collected " + money(h.collected) : "to collect " + money(h.collect)}${h.driver_name ? ' · ' + esc(h.driver_name) : ''}${h.reason ? '<br>' + esc(h.reason) : ''}`)).join(''));
  })();
  const rf = $('#oRefs', sh.body); if (rf) rf.onclick = () => refsSheet(o.refs);
  customerProfile($('#cprof', sh.body), { user: o.customer_user, phone: o.customer_whatsapp });
  $('#ost', sh.body).onclick = async () => { const { data: st } = await sb.from('stores').select('*').eq('id', o.store_id).maybeSingle(); if (st) { sh.close(); storeSheet(st, () => {}); } };
}

async function vOrders() {
  const { data } = await sb.from('orders').select('*').order('created_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(o => o.store_id))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s.name]));
  $('#view').innerHTML = `${H("Orders", "Last 100 orders on the platform")}
<div class="card tscroll" tabindex="0" role="region" aria-label="Table that scrolls sideways"><table class="tbl wide"><thead><tr><th>Number</th><th>Store</th><th>Products</th><th>Total</th><th>Status</th><th>Time</th><th></th></tr></thead><tbody>
${data.length ? data.map(o => `<tr><td class="num">${esc(o.number)}</td><td>${esc(sm[o.store_id] || '')}</td><td class="small">${o.items.map(i => `${i.qty}× ${esc(i.name)}`).join(", ")}</td><td class="num">${o.subtotal > 0 ? money(Number(o.subtotal) + Number(o.delivery_fee || 0)) : '—'}</td><td><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span></td><td class="small muted nowrap">${ago(o.created_at)}</td><td><button class="btn btn-l btn-sm" data-o="${o.id}">File</button></td></tr>`).join('') : "<tr><td colspan=\"7\" class=\"muted\" style=\"text-align:center\">No orders yet</td></tr>"}
</tbody></table></div>`;
  $$('[data-o]').forEach(b => b.onclick = () => orderSheet(data.find(o => o.id === b.dataset.o), sm));
}

async function vTickets() {
  const { data } = await sb.from('tickets').select('*').order('updated_at', { ascending: false }).limit(100);
  const ids = [...new Set(data.map(t => t.store_id).filter(Boolean))];
  const { data: st } = ids.length ? await sb.from('stores').select('id,name').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s.name]));
  const L = { open: ["Waiting for your reply", 'b-warn'], answered: ["You replied", 'b-new'], closed: ["Closed", 'b-ok'] };
  $('#view').innerHTML = `${H("Tickets", "From customers and store owners")}<div class="col" style="gap:8px">${data.length ? data.map(t => `<button class="card pad row" data-t="${t.id}" style="gap:10px;text-align:left;cursor:pointer;width:100%"><span class="grow col" style="gap:3px"><b>${t.kind === 'delete' ? "<span class=\"badge b-bad\">Account deletion</span> " : ''}${esc(t.subject)}</b><span class="tiny muted">#${t.id} · ${esc(TICKET_KINDS[t.kind] || '')} · ${t.store_id ? "Owner: " + esc(sm[t.store_id] || '') : "Customer"}${t.user_email ? ' · <span dir="ltr">' + esc(t.user_email) + '</span>' : ''} · ${ago(t.updated_at)}</span></span><span class="badge ${L[t.status][1]}">${L[t.status][0]}</span></button>`).join('') : "<div class=\"card empty\"><b>No tickets</b></div>"}</div>`;
  $$('[data-t]').forEach(b => b.onclick = async () => {
    const t = data.find(x => x.id == b.dataset.t);
    const [{ data: m }, { data: u, error: ue }] = await Promise.all([
      sb.from('ticket_messages').select('*').eq('ticket_id', t.id).order('created_at'),
      sb.rpc('admin_ticket_info', { p_ticket: t.id })]);
    const who = ue || !u ? `<div class="note n-warn small">We couldn’t load the account details: ${esc(errMsg(ue))}</div>` : `<div class="card pad col" style="gap:6px;background:var(--cream)">
<div class="row between"><b class="small">Ticket owner</b>${u.exists ? '' : "<span class=\"badge b-bad\">Account deleted</span>"}</div>
<div class="kv small"><span>Email</span><b dir="ltr">${esc(u.email || '—')}</b></div>
${u.name ? `<div class="kv small"><span>Name</span><b>${esc(u.name)}</b></div>` : ''}${u.phone ? `<div class="kv small"><span>Mobile</span><b dir="ltr">${esc(u.phone)}</b></div>` : ''}
<div class="kv small"><span>Store</span><b>${u.store ? `<a href="/store/${encodeURIComponent(u.store.slug)}" target="_blank" rel="noopener">${esc(u.store.name)}</a>${u.store.status === 'deleted' ? " (deleted)" : ''}` : "No store"}</b></div>
<div class="kv small"><span>Orders on their account</span><b>${u.orders}</b></div>${u.joined ? `<div class="kv small"><span>Registered</span><b>${ago(u.joined)}</b></div>` : ''}
<div class="row wrapx" style="gap:6px;margin-top:4px"><button type="button" class="btn btn-l btn-sm" id="cpu">${ic('copy', 14)} Copy account number</button>${u.exists ? `<button type="button" class="btn btn-bad btn-sm" id="delu">${ic('trash', 14)} Permanently delete account${u.store ? " and store" : ''}</button>` : ''}</div></div>`;
    const s = sheet(t.subject, `<div class="col" style="gap:12px">${who}<div class="col" style="gap:8px">${m.map(x => x.sender === 'system' ? `<div class="tiny muted" style="text-align:center">${esc(x.body)}</div>` : `<div style="max-width:85%;align-self:${x.sender === 'admin' ? 'flex-start' : 'flex-end'};background:${x.sender === 'admin' ? 'var(--okb)' : 'var(--cream)'};border-radius:14px;padding:10px 12px"><div class="tiny" style="font-weight:800;color:var(--g)">${x.sender === 'admin' ? "Support" : "Ticket owner"}</div><div style="white-space:pre-line;font-size:14px">${esc(x.body)}</div><div class="tiny muted">${ago(x.created_at)}</div></div>`).join('')}</div>
${t.status !== 'closed' ? `<form class="col" id="rf"><label class="sr" for="rb">Reply</label><textarea class="textarea" id="rb" maxlength="2000" placeholder="Write your reply"></textarea><div class="row" style="gap:8px"><button class="btn btn-p grow">Send</button><button type="button" class="btn btn-l" id="rc">Reply and close</button></div></form>` : "<div class=\"note n-ok small\">Closed</div>"}</div>`);
    const cpu = $('#cpu', s.body); if (cpu) cpu.onclick = () => copy(u.user_id, "Account number copied");
    const delu = $('#delu', s.body); if (delu) delu.onclick = async () => {
      if (!await confirmBox(`We’ll permanently delete ${u.email || ''}’s account${u.store ? ` and hide the store “${u.store.name}”` : ''} and erase their personal data. Orders stay, not linked to the account. This can’t be undone. Are you sure?`, "Delete permanently", true)) return;
      busy(delu, true); const { error } = await sb.rpc('admin_delete_user', { p_user: u.user_id }); busy(delu, false);
      if (error) return toast(errMsg(error), true);
      await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: "حذفنا حسابك وبياناتك نهائياً. شكراً لك.", p_close: true });
      s.close(); toast("Account deleted and ticket closed"); badges(); vTickets();
    };
    const f = $('#rf', s.body); if (!f) return;
    const send = async close => { const body = $('#rb', s.body).value.trim(); if (!body && !close) return; const { error } = await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: body || null, p_close: close }); if (error) return toast(errMsg(error), true); s.close(); toast("Sent"); badges(); vTickets(); };
    f.onsubmit = e => { e.preventDefault(); send(false); };
    $('#rc', s.body).onclick = () => send(true);
  });
}

let RF = 'new';
async function vReports() {
  let q = sb.from('reports').select('*').order('created_at', { ascending: false }).limit(150);
  if (RF === 'new') q = q.eq('status', 'new'); else if (RF === 'suggestion') q = q.eq('reason', 'suggestion'); else if (RF === 'general') q = q.is('store_id', null);
  const { data, error } = await q; if (error) throw error;
  const ids = [...new Set(data.map(r => r.store_id).filter(Boolean))];
  const { data: st } = ids.length ? await sb.from('stores').select('*').in('id', ids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  const R = { quality: "Quality problem", no_reply: "Doesn’t reply to orders", wrong_info: "Wrong information or photos", unlicensed: "May not be licensed", other: "Complaint", suggestion: "Suggestion" };
  const S = { new: ["New", 'b-warn'], reviewed: ["Reviewed", 'b-new'], closed: ["Closed", 'b-ok'] };
  const kind = r => r.reason === 'suggestion' ? ["Suggestion", 'b-feat'] : !r.store_id ? ["General complaint", 'b-gold'] : /^\[(منتج|Product):/.test(r.details || '') ? ["Product report", 'b-bad'] : ["Store report", 'b-bad'];
  const contact = c => { if (!c) return ''; const ph = c.replace(/\D/g, ''); return /@/.test(c) ? `<span dir="ltr">${esc(c)}</span>` : ph.length >= 9 ? `<a href="${waLink(ph.startsWith('05') ? '971' + ph.slice(1) : ph)}" target="_blank" rel="noopener" dir="ltr">${ic('wa', 14)} ${esc(c)}</a>` : esc(c); };
  $('#view').innerHTML = `${H("Reports, complaints and suggestions", "Everything visitors and customers send about stores, products and the site")}
<div class="scroll-x" style="margin-bottom:12px">${[['new', "New"], ['all', "All"], ['general', "General complaints"], ['suggestion', "Suggestions"]].map(([k, l]) => `<button class="chip${RF === k ? ' on' : ''}" data-rf="${k}">${l}</button>`).join('')}</div>
<div class="col" style="gap:10px">${data.length ? data.map(r => { const s = sm[r.store_id], [kl, kc] = kind(r); return `<div class="card pad col" style="gap:8px">
<div class="row between wrapx" style="gap:6px"><span class="row wrapx" style="gap:6px"><span class="badge ${kc}">${kl}</span>${r.store_id ? `<b>${R[r.reason] || ''}</b>` : ''}</span><span class="row" style="gap:6px"><span class="badge ${S[r.status][1]}">${S[r.status][0]}</span><span class="tiny muted">${ago(r.created_at)}</span></span></div>
${s ? `<div class="row wrapx small" style="gap:8px">Store: <b>${esc(s.name)}</b><button class="btn btn-l btn-sm" data-sp="${s.id}">${ic('store', 14)} Store file</button>${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, `Hello, this is the Souq Almasharie team about your store “${s.name}”. We received a report: ${(r.details || '').slice(0, 200)}`)}" target="_blank" rel="noopener">${ic('wa', 14)} Contact owner</a>` : ''}</div>` : ''}
<p style="margin:0;white-space:pre-line;line-height:1.8">${esc(r.details || '—')}</p>
${r.contact ? `<span class="small">Sender: ${contact(r.contact)}</span>` : "<span class=\"tiny muted\">The sender didn’t leave a number or email</span>"}
<div class="field" style="margin:0"><label class="sr" for="rn${r.id}">Admin note</label><input class="input" id="rn${r.id}" data-rn="${r.id}" maxlength="300" value="${esc(r.admin_note || '')}" placeholder="Your note: what did you do? (only you see it)"></div>
<div class="row wrapx" style="gap:8px">${r.status !== 'reviewed' ? `<button class="btn btn-l btn-sm" data-rs="${r.id}" data-v="reviewed">Reviewed</button>` : ''}${r.status !== 'closed' ? `<button class="btn btn-p btn-sm" data-rs="${r.id}" data-v="closed">${ic('check', 14)} Solved, close it</button>` : `<button class="btn btn-l btn-sm" data-rs="${r.id}" data-v="new">Mark as new again</button>`}</div></div>`; }).join('') : `<div class="card empty"><b>${RF === 'new' ? "No new reports" : "Nothing here"}</b> Reports come from store and product pages. Complaints and suggestions come from the “Complaint or suggestion” link at the bottom of every page.</div>`}</div>`;
  $$('[data-rf]').forEach(b => b.onclick = () => { RF = b.dataset.rf; vReports(); });
  $$('[data-sp]').forEach(b => b.onclick = () => storeSheet(sm[b.dataset.sp], () => {}));
  $$('[data-rs]').forEach(b => b.onclick = async () => {
    const id = b.dataset.rs, note = $(`#rn${id}`).value.trim() || null;
    const { error } = await sb.from('reports').update({ status: b.dataset.v, admin_note: note }).eq('id', id); if (error) return toast(errMsg(error), true);
    toast("Saved"); badges(); vReports();
  });
  $$('[data-rn]').forEach(i => i.onchange = async () => { const { error } = await sb.from('reports').update({ admin_note: i.value.trim() || null }).eq('id', i.dataset.rn); if (error) toast(errMsg(error), true); });
}

const codeForm = b => `<form id="mf" class="col" style="gap:10px"><label class="label" for="mc" style="margin:0">Code from the app (6 digits)</label><input class="input num" id="mc" inputmode="numeric" autocomplete="one-time-code" maxlength="6" dir="ltr" style="text-align:center;font-size:22px;letter-spacing:6px" required><div class="err" id="me" role="alert"></div><button class="btn btn-p">${b}</button></form>`;
function bindCode(root, factorId, done) {
  $('#mf', root).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.auth.mfa.challengeAndVerify({ factorId, code: $('#mc', root).value.trim() });
    busy(b, false);
    if (error) return $('#me', root).textContent = errMsg(error);
    sessionStorage.removeItem('sq_role'); done();
  };
}
async function mfaGate() {
  const r = await myRole(true);
  if (!r?.mfa_required || r.aal === 'aal2') return true;
  const { data: f } = await sb.auth.mfa.listFactors();
  const v = (f?.totp || []).find(x => x.status === 'verified');
  if (!v) return true;
  app.innerHTML = `<div class="wrap" style="max-width:480px;padding-block:24px"><div class="card col" style="gap:14px;padding:22px"><div class="row" style="gap:10px">${ic('shield', 26, 'style="color:var(--g)"')}<h1 class="h2">Verification code</h1></div>
<p class="small muted" style="margin:0">Open the authenticator app on your phone (such as Google Authenticator) and enter its code for Souq Almasharie.</p>${codeForm("Verify")}
<button class="link small" id="mOut" style="align-self:center">Log out and use another account</button></div></div>`;
  $('#mc').focus(); $('#mOut').onclick = () => logout('/login');
  return new Promise(ok => bindCode(app, v.id, () => ok(true)));
}
async function mfaCard() {
  const box = $('#mfaBox'); if (!box) return;
  const { data: f, error } = await sb.auth.mfa.listFactors(); if (error || !$('#mfaBox')) return;
  const v = (f.totp || []).find(x => x.status === 'verified');
  box.hidden = false;
  box.innerHTML = `<div class="card pad col" style="gap:6px"><b class="h3">${ic('shield', 18)} Verification code at login</b>${v
    ? `<div class="row wrapx" style="gap:8px"><span class="badge b-ok">${ic('check', 12)} On for your account</span><button class="btn btn-l btn-sm" id="mOff">Turn it off</button></div>`
    : `<p class="small muted" style="margin:0;line-height:1.8">Even if someone knows your password, they can’t open the admin area without a code from your phone. Optional, and only for your account.</p><button class="btn btn-l btn-sm" id="mOn" style="align-self:flex-start;margin-top:4px">Turn it on</button>`}</div>`;
  const on = $('#mOn', box); if (on) on.onclick = async () => {
    busy(on, true);
    for (const x of (f.all || []).filter(x => x.status === 'unverified')) await sb.auth.mfa.unenroll({ factorId: x.id });
    const { data, error } = await sb.auth.mfa.enroll({ factorType: 'totp', friendlyName: "Souq Almasharie " + Date.now().toString(36) });
    busy(on, false); if (error) return toast(errMsg(error), true);
    const s = sheet("Verification code at login", `<div class="col" style="gap:12px"><ol class="small" style="margin:0;padding-inline-start:20px;line-height:2"><li>Install Google Authenticator or Microsoft Authenticator on your phone.</li><li>Press + in the app and scan this square.</li><li>Enter the number it shows below.</li></ol>
<img src="${esc(data.totp.qr_code)}" alt="QR code for the authenticator app" style="width:190px;height:190px;margin:auto;background:#fff;border-radius:12px;padding:8px;border:1px solid var(--line)">
<details class="small"><summary>On the same phone? Enter the key by hand in the app</summary><div class="card num" dir="ltr" style="padding:8px;margin-top:6px;word-break:break-all;text-align:left">${esc(data.totp.secret)}</div></details>
<div class="note n-warn small">Don’t delete the app from your phone. If you lose the phone, the platform owner can remove the code from Supabase.</div>${codeForm("Turn on the code")}</div>`);
    bindCode(s.body, data.id, async () => { s.close(); await myRole(true); toast("Turned on. From now on, login asks for the code ✓"); mfaCard(); });
  };
  const off = $('#mOff', box); if (off) off.onclick = async () => {
    if (!await confirmBox("Turn off the verification code? Admin login will need only the password.", "Turn it off", true)) return;
    busy(off, true); const { error } = await sb.auth.mfa.unenroll({ factorId: v.id }); busy(off, false);
    if (error) return toast(errMsg(error), true);
    await sb.auth.refreshSession(); await myRole(true); toast("Verification code turned off"); mfaCard();
  };
}

let caseF = 'escalated';
async function vCases() {
  let q = sb.from('order_cases').select('*').order('updated_at', { ascending: false }).limit(150);
  if (caseF === 'escalated') q = q.eq('status', 'escalated'); else if (caseF === 'open') q = q.in('status', ['open', 'replied']); else if (caseF === 'closed') q = q.in('status', ['resolved', 'closed']);
  const { data, error } = await q; if (error) throw error;
  const oids = data.map(c => c.order_id), sids = [...new Set(data.map(c => c.store_id))];
  const [{ data: ords }, { data: sts }] = await Promise.all([
    oids.length ? sb.from('orders').select('id,number,token,customer_name,customer_whatsapp,subtotal,status').in('id', oids) : { data: [] },
    sids.length ? sb.from('stores').select('id,name,slug,whatsapp').in('id', sids) : { data: [] }]);
  const om = Object.fromEntries(ords.map(o => [o.id, o])), sm = Object.fromEntries(sts.map(s => [s.id, s]));
  const CS = { open: ["Waiting for the owner", 'b-warn'], replied: ["Owner replied", 'b-new'], escalated: ["With the Souq team", 'b-bad'], resolved: ["Solved", 'b-ok'], closed: ["Closed", 'b-ok'] };
  $('#view').innerHTML = `${H("Order issues", "Issues passed to the Souq team come first. Payment happens outside the platform, so our role is to hear both sides, recommend, and suspend stores with repeated problems")}
<div class="tabs" role="tablist" aria-label="Issue status" style="max-width:520px;margin-bottom:12px">${[['escalated', "With the Souq team"], ['open', "Open"], ['closed', "Closed"], ['all', "All"]].map(([k, l]) => `<button role="tab" data-cf="${k}" aria-selected="${k === caseF}">${l}</button>`).join('')}</div>
<div class="col" style="gap:10px">${data.length ? data.map(c => { const o = om[c.order_id] || {}, s = sm[c.store_id] || {}; return `<article class="card ocard"><div class="oh"><b>${esc(o.number || '')}</b><span class="badge ${CS[c.status][1]}">${CS[c.status][0]}</span><span class="grow"></span><span class="tiny muted">${ago(c.created_at)}</span></div>
<div class="ob"><span class="small"><b>${CASE_KINDS[c.kind]}</b> · Store: <a href="${storeUrl(s.slug)}" target="_blank" rel="noopener">${esc(s.name || '')}</a> · Customer: ${esc(o.customer_name || '')}</span>
<p class="small" style="margin:0;white-space:pre-line"><b>Customer:</b> ${esc(c.details)}</p>
${c.merchant_reply ? `<p class="small" style="margin:0;white-space:pre-line"><b>Owner:</b> ${esc(c.merchant_reply)}</p>` : "<span class=\"small err\">The owner hasn’t replied</span>"}
${c.admin_note ? `<div class="note n-gold small"><b>Admin note:</b> ${esc(c.admin_note)}</div>` : ''}${c.outcome ? `<div class="note n-ok small"><b>Outcome:</b> ${esc(c.outcome)}</div>` : ''}
<div class="row wrapx" style="gap:8px"><a class="btn btn-l btn-sm" href="${trackUrl(o.token)}" target="_blank" rel="noopener">${ic('eye', 16)} Order</a>${o.customer_whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(o.customer_whatsapp, `Hello, this is the Souq Almasharie team about the issue on your order ${o.number}`)}" target="_blank" rel="noopener">${ic('wa', 16)} Customer</a>` : ''}${s.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(s.whatsapp, `Hello, this is the Souq Almasharie team about the issue on order ${o.number}`)}" target="_blank" rel="noopener">${ic('wa', 16)} Owner</a>` : ''}<button class="btn btn-p btn-sm" data-dec="${c.id}">Souq team decision</button></div></div></article>`; }).join('') : "<div class=\"card empty\"><b>No issues here</b></div>"}</div>`;
  $$('[data-cf]').forEach(b => b.onclick = () => { caseF = b.dataset.cf; vCases(); });
  $$('[data-dec]').forEach(b => b.onclick = () => {
    const c = data.find(x => x.id == b.dataset.dec);
    const s = sheet("Souq team decision", `<form class="col" id="df"><div class="field"><label class="label" for="ds">Status</label><select class="select" id="ds">${[['escalated', "With the Souq team (following up)"], ['resolved', "Solved"], ['closed', "Closed without a solution"]].map(([k, l]) => `<option value="${k}" ${k === c.status ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="dn">Internal note</label><textarea class="textarea" id="dn" maxlength="1000">${esc(c.admin_note || '')}</textarea></div>
<div class="field"><label class="label" for="do">Outcome (the customer and the owner see it)</label><input class="input" id="do" maxlength="300" value="${esc(c.outcome || '')}" placeholder="E.g. the store made the customer a new order"></div>
<button class="btn btn-p">Save</button></form>`);
    $('#df', s.body).onsubmit = async e => { e.preventDefault(); const { error } = await sb.rpc('admin_case', { p_case: c.id, p_status: $('#ds', s.body).value, p_note: $('#dn', s.body).value, p_outcome: $('#do', s.body).value }); if (error) return toast(errMsg(error), true); s.close(); toast("Saved"); badges(); vCases(); };
  });
}

async function vReviews() {
  const { data, error } = await sb.from('reviews').select('*').order('created_at', { ascending: false }).limit(150); if (error) throw error;
  const sids = [...new Set(data.map(r => r.store_id))];
  const { data: st } = sids.length ? await sb.from('stores').select('id,name,slug').in('id', sids) : { data: [] };
  const sm = Object.fromEntries(st.map(s => [s.id, s]));
  $('#view').innerHTML = `${H("Reviews", "Every review comes from a completed order. Only hide abusive ones or ones that break the rules, and they won’t count in the store’s rating")}
<div class="card pad">${data.length ? data.map(r => `<div class="review"><div class="row between wrapx"><span class="small"><b>${esc(r.author || "Customer")}</b> about <a href="${storeUrl(sm[r.store_id]?.slug)}" target="_blank" rel="noopener">${esc(sm[r.store_id]?.name || '')}</a> ${r.hidden ? "<span class=\"badge b-bad\">Hidden</span>" : ''}</span><span class="row" style="gap:6px">${stars(r.rating, 13)}<span class="tiny muted">${ago(r.created_at)}</span></span></div>
${r.comment ? `<p class="small" style="margin:0">${esc(r.comment)}</p>` : ''}${r.reply ? `<div class="rp"><b class="tiny">Store reply:</b> ${esc(r.reply)}</div>` : ''}
<button class="link small" data-hide="${r.id}" data-h="${r.hidden ? 0 : 1}" style="align-self:flex-start">${r.hidden ? "Show it" : "Hide it"}</button></div>`).join('') : "<p class=\"small muted\" style=\"margin:0\">No reviews yet.</p>"}</div>`;
  $$('[data-hide]').forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_hide_review', { p_review: +b.dataset.hide, p_hidden: b.dataset.h === '1' }); if (error) return toast(errMsg(error), true); toast("Saved"); vReviews(); });
}

const PK = { delivery: "Courier company", courier: "Independent courier", supplier: "Supplier", accountant: "Independent accountant", sponsor: "Supporting organisation" };
const PGK = { grant: "Support or funding", training: "Training and advice", discount: "Discount", event: "Exhibition or event", service: "Free service" }, PGS = { review: ["Waiting for your approval", 'b-warn'], live: ["Visible", 'b-ok'], rejected: ["Rejected", 'b-bad'], closed: ["Closed", 'b-new'] };
let pTab = 'apps';
async function vPartners() {
  const [{ data: apps }, { data: list }, { data: pg }] = await Promise.all([
    sb.from('partner_applications').select('*').order('created_at', { ascending: false }).limit(200),
    sb.from('partners').select('*').order('created_at', { ascending: false }), sb.rpc('admin_programs')]);
  const PG = pg || [], rev = PG.filter(g => g.status === 'review').length;
  $('#view').innerHTML = `${H("Partners", "Accept the request and send the partner their dashboard link. Stores see them in the “Partners” section")}
<div class="row between wrapx" style="gap:8px;margin-bottom:12px"><div class="tabs" role="tablist" style="min-width:300px"><button role="tab" data-pt="apps" aria-selected="${pTab === 'apps'}">Requests (${apps.filter(a => a.status === 'new').length})</button><button role="tab" data-pt="dir" aria-selected="${pTab === 'dir'}">Directory (${list.length})</button><button role="tab" data-pt="prog" aria-selected="${pTab === 'prog'}">Programmes${rev ? ` (${rev})` : ''}</button></div><button class="btn btn-p btn-sm" id="addPt">${ic('plus', 16)} Add partner by hand</button></div>
<div class="col" style="gap:8px">${pTab === 'apps' ? (apps.length ? apps.map(p => `<div class="card pad col" style="gap:6px"><div class="row between wrapx"><b>${esc(p.org_name)} <span class="badge b-new">${PK[p.kind]}</span></b><span class="tiny muted">${ago(p.created_at)}</span></div>
<span class="small">${esc(p.contact_name || '')}${p.emirate ? ' · ' + esc(p.emirate) : ''}</span>
<div class="row wrapx small" style="gap:12px">${p.phone ? `<a href="${waLink(p.phone)}" target="_blank" rel="noopener" dir="ltr">${esc(p.phone)}</a>` : ''}${p.email ? `<a href="mailto:${esc(p.email)}" dir="ltr">${esc(p.email)}</a>` : ''}</div>
${p.details ? `<p class="small muted" style="margin:0;white-space:pre-line">${esc(p.details)}</p>` : ''}
<div class="row wrapx" style="gap:8px"><label class="sr" for="ps${p.id}">Status</label><select class="select" id="ps${p.id}" data-p="${p.id}" style="width:auto;min-height:38px;font-size:13.5px">${[['new', "New"], ['contacted', "Contacted"], ['approved', "Accepted"], ['rejected', "Rejected"]].map(([k, l]) => `<option value="${k}" ${k === p.status ? 'selected' : ''}>${l}</option>`).join('')}</select>${p.status !== 'approved' ? `<button class="btn btn-p btn-sm" data-ap="${p.id}">${ic('check', 16)} Accept and add to directory</button>` : "<span class=\"badge b-ok\">In the directory</span>"}</div></div>`).join('') : "<div class=\"card empty\"><b>No requests</b></div>")
      : pTab === 'prog' ? (PG.length ? PG.map(g => `<article class="card pad col" style="gap:8px"><div class="row between wrapx"><b>${esc(g.title)}</b><span class="badge ${PGS[g.status][1]}">${PGS[g.status][0]}</span></div><span class="small muted">${esc(g.partner)} · ${PGK[g.kind]} · ${g.joins} joined${g.deadline ? " · Last date " + g.deadline : ''}</span><p class="small" style="margin:0;line-height:1.9;white-space:pre-line">${esc(g.about)}</p>${g.who ? `<span class="small"><b>For:</b> ${esc(g.who)}</span>` : ''}${g.code ? `<span class="small"><b>Code:</b> <span dir="ltr">${esc(g.code)}</span></span>` : ''}${g.link ? `<a class="small" href="${esc(g.link)}" target="_blank" rel="noopener nofollow" dir="ltr" style="text-align:left;overflow-wrap:anywhere">${esc(g.link)}</a>` : ''}${g.image_url ? `<img src="${esc(g.image_url)}" alt="" loading="lazy" style="max-height:140px;border-radius:12px;align-self:flex-start">` : ''}${g.admin_note ? `<div class="note n-bad small">${esc(g.admin_note)}</div>` : ''}<div class="row wrapx" style="gap:8px">${g.status !== 'live' && g.status !== 'closed' ? `<button class="btn btn-p btn-sm" data-gy="${g.id}">${ic('check', 15)} Approve, show it to stores</button>` : ''}${g.status !== 'rejected' ? `<button class="btn btn-bad btn-sm" data-gn="${g.id}">${g.status === 'review' ? "Reject with a reason" : "Stop it with a reason"}</button>` : ''}</div></article>`).join('') : "<div class=\"card empty\"><b>No programmes</b> Supporting organisations add them from their dashboard, and they appear here for your approval.</div>")
      : (list.length ? list.map(p => `<button class="card row" data-ed="${p.id}" style="padding:10px 12px;gap:12px;text-align:left;cursor:pointer;width:100%"><span style="width:44px;height:44px;border-radius:12px;background:#EAF2EE;overflow:hidden;flex:none;display:flex;align-items:center;justify-content:center;color:var(--g)">${p.logo_url ? `<img src="${esc(p.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : ic('users', 20)}</span><span class="grow col" style="gap:2px"><b>${esc(p.name)}</b><span class="tiny muted">${PK[p.kind]} · ${p.emirates?.length ? p.emirates.join(", ") : "All emirates"}</span></span>${p.stars_n ? `<span class="badge b-gold">★ ${(p.stars_sum / p.stars_n).toFixed(1)}</span>` : ''}${p.is_featured ? "<span class=\"badge b-feat\">Featured</span>" : ''}${p.takes ? "<span class=\"badge b-new\">Accepting</span>" : ''}<span class="badge ${p.is_active ? 'b-ok' : 'b-bad'}">${p.is_active ? "Visible" : "Hidden"}</span></button>`).join('') : "<div class=\"card empty\"><b>The directory is empty</b> Accept partner requests or add a partner by hand.</div>")}</div>`;
  $$('[data-pt]').forEach(b => b.onclick = () => { pTab = b.dataset.pt; vPartners(); });
  $$('[data-p]').forEach(s => s.onchange = async () => { const { error } = await sb.from('partner_applications').update({ status: s.value }).eq('id', s.dataset.p); if (error) return toast(errMsg(error), true); toast("Saved"); badges(); });
  $$('[data-ap]').forEach(b => b.onclick = async () => { busy(b, true); const { data: id, error } = await sb.rpc('admin_approve_partner', { p_app: +b.dataset.ap }); busy(b, false); if (error) return toast(errMsg(error), true); badges(); const { data: p } = await sb.from('partners').select('*').eq('id', id).single(); toast("Added to the directory. Complete their details"); partnerSheet(p); });
  $$('[data-ed]').forEach(b => b.onclick = () => partnerSheet(list.find(x => x.id == b.dataset.ed)));
  $('#addPt').onclick = () => partnerSheet(null);
  const gAct = async (id, ok, note) => { const { error } = await sb.rpc('admin_program', { p_id: +id, p_ok: ok, p_note: note }); if (error) { toast(errMsg(error), true); return false; } toast("Saved, and the partner was notified"); badges(); vPartners(); return true; };
  $$('[data-gy]').forEach(b => b.onclick = async () => { busy(b, true); await gAct(b.dataset.gy, true, null); busy(b, false); });
  $$('[data-gn]').forEach(b => b.onclick = () => { const s = sheet("Reason", "<form class=\"col\" id=\"gnf\" style=\"gap:12px\"><div class=\"field\"><label class=\"label\" for=\"gnt\">The partner sees it</label><textarea class=\"textarea\" id=\"gnt\" maxlength=\"200\" placeholder=\"E.g. state the support conditions clearly\"></textarea></div><button class=\"btn btn-p\">Send</button></form>"); $('#gnf', s.body).onsubmit = async e => { e.preventDefault(); if (await gAct(b.dataset.gn, false, $('#gnt', s.body).value.trim())) s.close(); }; });
}

async function partnerAcc(p, el) {
  const { data: d, error } = await sb.rpc('admin_partner_link', { p_id: p.id }); if (error || !el.isConnected) return;
  const url = d.code && partnerUrl(d.code), R = Object.entries(p.rates || {}), dl = ['delivery', 'courier'].includes(p.kind);
  if (d.email) { const k = $('#pk'); if (k) { k.disabled = true; k.title = "The type can’t change once the dashboard is linked"; } }
  el.innerHTML = `<div class="card pad col" style="gap:8px;margin-top:14px"><b class="h3">${ic({ supplier: 'box', accountant: 'chart', sponsor: 'gift' }[p.kind] || 'truck', 18)} Partner dashboard</b>${d.email ? `<span class="small">Linked to <b dir="ltr">${esc(d.email)}</b></span><span class="small muted">${p.kind === 'sponsor' ? "Their programmes are under the “Programmes” tab" : p.takes ? "Accepting stores now" : "Not accepting now"}${!dl ? (p.price_from ? ` · from AED ${p.price_from}` : '') : ' · ' + (R.length ? R.map(([k, v]) => `${esc(k)} ${v}`).join(", ") : "Hasn’t set prices")}</span><button type="button" class="btn btn-bad btn-sm" id="paU" style="align-self:flex-start">Unlink</button>`
    : `<span class="small muted">Send them the link. When they open it and log in, the dashboard is linked to them. It works once.</span><div class="row wrapx" style="gap:8px">${p.whatsapp ? `<a class="btn btn-wa btn-sm" href="${waLink(p.whatsapp, `Hello, this is the ${p.name} dashboard on Souq Almasharie. Open the link, log in to your account and complete your details so stores can see you:\n${url}`)}" target="_blank" rel="noopener">${ic('wa', 15)} Send link</a>` : ''}<button type="button" class="btn btn-l btn-sm" id="paC">${ic('copy', 15)} Copy link</button></div>`}</div>`;
  const c = $('#paC', el); if (c) c.onclick = () => copy(url, "Link copied");
  const u = $('#paU', el); if (u) u.onclick = async () => { if (!await confirmBox(`Unlink ${p.name}? They won’t be able to open their dashboard, stores’ requests to them stop, and an accountant won’t see their stores. The history stays.`, "Unlink", true)) return; const { error } = await sb.rpc('admin_partner_unlink', { p_id: p.id }); toast(error ? errMsg(error) : "Unlinked", !!error); if (!error) partnerAcc({ ...p, takes: false }, el); };
}
function partnerSheet(p) {
  let logo = p?.logo_url || '';
  const s = sheet(p ? p.name : "New partner", `<form class="col" id="ptf" novalidate>
<div class="row" style="gap:12px"><span id="lg" style="width:64px;height:64px;border-radius:14px;background:#EAF2EE;overflow:hidden;display:flex;align-items:center;justify-content:center;color:var(--g)">${logo ? `<img src="${esc(logo)}" alt="" style="width:100%;height:100%;object-fit:cover">` : ic('image', 22)}</span><label class="btn btn-l btn-sm" for="lgf">Logo</label><input type="file" id="lgf" accept="image/*" class="sr"></div>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="pn">Name</label><input class="input" id="pn" maxlength="120" value="${esc(p?.name || '')}" required></div>
<div class="field"><label class="label" for="pk">Type</label><select class="select" id="pk">${Object.entries(PK).map(([k, l]) => `<option value="${k}" ${k === p?.kind ? 'selected' : ''}>${l}</option>`).join('')}</select></div></div>
<div class="field"><label class="label" for="psv">Services in short</label><input class="input" id="psv" maxlength="300" value="${esc(p?.services || '')}" placeholder="E.g. same-day delivery, chilled"></div>
<div class="field"><label class="label" for="pa">About</label><textarea class="textarea" id="pa" maxlength="600">${esc(p?.about || '')}</textarea></div>
<div class="field"><span class="label">Emirates (empty = all emirates)</span><div class="row wrapx" style="gap:8px">${EMIRATES.map(e => `<label class="chip" style="cursor:pointer"><input type="checkbox" data-pe value="${e}" ${p?.emirates?.includes(e) ? 'checked' : ''} style="accent-color:var(--g)"> ${e}</label>`).join('')}</div></div>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="pw">WhatsApp</label><input class="input" id="pw" dir="ltr" value="${esc(p?.whatsapp || '')}" placeholder="9715xxxxxxxx"></div>
<div class="field"><label class="label" for="pph">Phone</label><input class="input" id="pph" dir="ltr" value="${esc(p?.phone || '')}"></div>
<div class="field"><label class="label" for="pws">Website</label><input class="input" id="pws" dir="ltr" value="${esc(p?.website || '')}"></div>
<div class="field"><label class="label" for="pig">Instagram</label><input class="input" id="pig" dir="ltr" value="${esc(p?.instagram || '')}"></div></div>
<label class="switch"><input type="checkbox" id="pac" ${!p || p.is_active ? 'checked' : ''}><span class="tr"></span><span>Visible in the directory</span></label>
<label class="switch"><input type="checkbox" id="pft" ${p?.is_featured ? 'checked' : ''}><span class="tr"></span><span>Featured partner (shown first)</span></label>
<div class="err" id="pe" role="alert"></div><button class="btn btn-p">Save</button></form><div id="ptA"></div>`);
  if (p) partnerAcc(p, $('#ptA', s.body));
  $('#lgf', s.body).onchange = async e => { const f = e.target.files[0]; if (!f) return; try { logo = await uploadImage('partners', f, { folder: 'l', max: 400, thumb: 0, square: true }); $('#lg', s.body).innerHTML = `<img src="${esc(logo)}" alt="" style="width:100%;height:100%;object-fit:cover">`; } catch (er) { toast(errMsg(er), true); } };
  $('#ptf', s.body).onsubmit = async e => {
    e.preventDefault();
    const wa = $('#pw', s.body).value.replace(/[^0-9]/g, '').replace(/^05/, '9715');
    const row = { name: $('#pn', s.body).value.trim(), kind: $('#pk', s.body).value, services: $('#psv', s.body).value.trim() || null, about: $('#pa', s.body).value.trim() || null,
      emirates: $$('[data-pe]:checked', s.body).map(c => c.value), whatsapp: wa || null, phone: $('#pph', s.body).value.trim() || null, website: $('#pws', s.body).value.trim() || null,
      instagram: $('#pig', s.body).value.trim() || null, logo_url: logo || null, is_active: $('#pac', s.body).checked, is_featured: $('#pft', s.body).checked, updated_at: new Date().toISOString() };
    if (row.name.length < 2) return $('#pe', s.body).textContent = "Enter the name";
    if (wa && !/^[0-9]{9,15}$/.test(wa)) return $('#pe', s.body).textContent = "The WhatsApp number isn’t valid";
    const b = e.submitter; busy(b, true);
    const { error } = p ? await sb.from('partners').update(row).eq('id', p.id) : await sb.from('partners').insert(row);
    busy(b, false); if (error) return $('#pe', s.body).textContent = errMsg(error);
    s.close(); toast("Saved"); pTab = 'dir'; vPartners();
  };
}

const PKIND = { article: "Guide", discussion: "Open discussion", news: "News" };
let bTab = 'posts';
async function vBlog() {
  const [{ data: posts }, { data: cms }] = await Promise.all([
    sb.from('posts').select('*').order('pinned', { ascending: false }).order('published_at', { ascending: false }),
    sb.from('post_comments').select('*').order('created_at', { ascending: false }).limit(150)]);
  const pm = Object.fromEntries(posts.map(p => [p.id, p]));
  $('#view').innerHTML = `${H("Blog", "Write guides and news, and open discussions that store owners and customers vote on")}
<div class="row between wrapx" style="gap:8px;margin-bottom:12px"><div class="tabs" role="tablist" style="min-width:300px"><button role="tab" data-bt="posts" aria-selected="${bTab === 'posts'}">Topics (${posts.length})</button><button role="tab" data-bt="cm" aria-selected="${bTab === 'cm'}">Comments (${cms.length})</button></div><button class="btn btn-p btn-sm" id="np">${ic('plus', 16)} New topic</button></div>
<div class="col" style="gap:8px">${bTab === 'posts' ? posts.map(p => `<button class="card row" data-pe="${p.id}" style="padding:10px 12px;gap:10px;text-align:left;cursor:pointer;width:100%"><span class="grow col" style="gap:2px"><b class="clamp1">${esc(p.title)}</b><span class="tiny muted">${PKIND[p.kind]} · ${n(p.views)} ${+(n(p.views)) === 1 ? 'view' : 'views'} · ${n(p.comments_count)} ${+(n(p.comments_count)) === 1 ? 'comment' : 'comments'}${p.kind === 'discussion' ? ` · ${n(p.votes_up)} in favour / ${n(p.votes_down)} against` : ''}</span></span>${p.pinned ? "<span class=\"badge b-feat\">Pinned</span>" : ''}<span class="badge ${p.status === 'published' ? 'b-ok' : 'b-warn'}">${p.status === 'published' ? "Published" : "Draft"}</span></button>`).join('')
      : cms.length ? cms.map(c => `<div class="card pad col" style="gap:4px"><div class="row between wrapx"><span class="small"><b>${esc(c.author)}</b> on <a href="/post/${encodeURIComponent(pm[c.post_id]?.slug || '')}" target="_blank" rel="noopener">${esc(pm[c.post_id]?.title || '')}</a> ${c.hidden ? "<span class=\"badge b-bad\">Hidden</span>" : ''}</span><span class="tiny muted">${ago(c.created_at)}</span></div><p class="small" style="margin:0;white-space:pre-line">${esc(c.body)}</p><button class="link small" data-hc="${c.id}" data-h="${c.hidden ? 0 : 1}" style="align-self:flex-start">${c.hidden ? "Show it" : "Hide it"}</button></div>`).join('') : "<div class=\"card empty\"><b>No comments</b></div>"}</div>`;
  $$('[data-bt]').forEach(b => b.onclick = () => { bTab = b.dataset.bt; vBlog(); });
  const EN = !!posts[0] && 'title_en' in posts[0]; $('#np').onclick = () => postSheet(null, EN);
  $$('[data-pe]').forEach(b => b.onclick = () => postSheet(posts.find(p => p.id == b.dataset.pe), EN));
  $$('[data-hc]').forEach(b => b.onclick = async () => { const { error } = await sb.rpc('admin_hide_comment', { p_comment: +b.dataset.hc, p_hidden: b.dataset.h === '1' }); if (error) return toast(errMsg(error), true); toast("Saved"); vBlog(); });
}
function postSheet(p, EN = false) {
  const s = sheet(p ? "Edit topic" : "New topic", `<form class="col" id="bf" novalidate>
<div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="bk">Type</label><select class="select" id="bk">${Object.entries(PKIND).map(([k, l]) => `<option value="${k}" ${k === (p?.kind || 'article') ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="bs">Status</label><select class="select" id="bs"><option value="published" ${p?.status !== 'draft' ? 'selected' : ''}>Published</option><option value="draft" ${p?.status === 'draft' ? 'selected' : ''}>Draft</option></select></div></div>
<div class="field"><label class="label" for="bt">Title</label><input class="input" id="bt" maxlength="160" value="${esc(p?.title || '')}" required></div>
<div class="field"><label class="label" for="bsl">Link (in English)</label><input class="input" id="bsl" dir="ltr" maxlength="80" value="${esc(p?.slug || '')}" placeholder="E.g. how-to-price-products"><span class="hint">Lowercase English letters, numbers and hyphens.</span></div>
<div class="field"><label class="label" for="be">Short summary</label><input class="input" id="be" maxlength="300" value="${esc(p?.excerpt || '')}"></div>
<div class="field"><label class="label" for="bb">Text</label><textarea class="textarea" id="bb" style="min-height:260px;font-size:14px" maxlength="60000">${esc(p?.body || '')}</textarea>
<span class="hint">## Heading · ### Subheading · - bullet · **bold** · [text](https://link) · empty line between paragraphs · tables: | column | column |</span></div>
${EN ? `<details class="card pad" ${p?.title_en ? 'open' : ''}><summary class="small" style="cursor:pointer"><b>In English</b> <span class="muted">(optional)</span></summary><div class="col" style="gap:10px;margin-top:10px"><div class="field"><label class="label" for="btE">Title in English</label><input class="input" id="btE" dir="ltr" lang="en" maxlength="160" value="${esc(p?.title_en || '')}"></div><div class="field"><label class="label" for="beE">Summary in English</label><input class="input" id="beE" dir="ltr" lang="en" maxlength="300" value="${esc(p?.excerpt_en || '')}"></div><div class="field"><label class="label" for="bbE">Text in English</label><textarea class="textarea" id="bbE" dir="ltr" lang="en" style="min-height:200px;font-size:14px" maxlength="60000">${esc(p?.body_en || '')}</textarea></div><span class="hint">If you leave these empty, the Arabic text is shown in the English version.</span></div></details>` : ''}
<details><summary class="small" style="cursor:pointer;font-weight:800">Preview</summary><div class="card pad prose" id="bpv" style="margin-top:8px"></div></details>
<label class="switch"><input type="checkbox" id="bp" ${p?.pinned ? 'checked' : ''}><span class="tr"></span><span>Pinned at the top of the blog</span></label>
<label class="switch"><input type="checkbox" id="bc" ${p?.allow_comments !== false ? 'checked' : ''}><span class="tr"></span><span>Comments open</span></label>
<div class="err" id="ber" role="alert"></div>
<div class="row" style="gap:8px"><button class="btn btn-p grow">Save</button>${p ? `<a class="btn btn-l" href="/post/${encodeURIComponent(p.slug)}" target="_blank" rel="noopener">${ic('eye', 18)}</a><button type="button" class="btn btn-bad" id="bdel" aria-label="Delete">${ic('trash', 18)}</button>` : ''}</div></form>`, { wide: true });
  const pv = () => $('#bpv', s.body).innerHTML = md($('#bb', s.body).value);
  $('#bb', s.body).oninput = pv; pv();
  $('#bt', s.body).oninput = e => { if (!p && !$('#bsl', s.body).dataset.t) $('#bsl', s.body).value = 'post-' + Date.now().toString(36); };
  $('#bsl', s.body).oninput = e => e.target.dataset.t = '1';
  $('#bf', s.body).onsubmit = async e => {
    e.preventDefault();
    const row = { kind: $('#bk', s.body).value, status: $('#bs', s.body).value, title: $('#bt', s.body).value.trim(), slug: $('#bsl', s.body).value.trim().toLowerCase(),
      excerpt: $('#be', s.body).value.trim() || null, body: $('#bb', s.body).value, pinned: $('#bp', s.body).checked, allow_comments: $('#bc', s.body).checked, updated_at: new Date().toISOString(),
      ...(EN ? { title_en: $('#btE', s.body).value.trim() || null, excerpt_en: $('#beE', s.body).value.trim() || null, body_en: $('#bbE', s.body).value.trim() || null } : {}) };
    if (row.title.length < 3) return $('#ber', s.body).textContent = "Enter the title";
    if (!/^[a-z0-9][a-z0-9-]{2,79}$/.test(row.slug)) return $('#ber', s.body).textContent = "The link needs lowercase English letters, numbers and hyphens (3 characters or more)";
    if (row.status === 'published' && !p?.published_at) row.published_at = new Date().toISOString();
    const b = e.submitter; busy(b, true);
    const { error } = p ? await sb.from('posts').update(row).eq('id', p.id) : await sb.from('posts').insert(row);
    busy(b, false); if (error) return $('#ber', s.body).textContent = /posts_slug_key/.test(error.message) ? "This link is taken. Choose another" : errMsg(error);
    s.close(); toast("Saved"); bTab = 'posts'; vBlog();
  };
  const d = $('#bdel', s.body); if (d) d.onclick = async () => { if (!await confirmBox("Delete the topic and all its comments?", "Delete", true)) return; const { error } = await sb.from('posts').delete().eq('id', p.id); if (error) return toast(errMsg(error), true); s.close(); toast("Deleted"); vBlog(); };
}

async function vLog() {
  const { data, error } = await sb.from('admin_log').select('*').order('created_at', { ascending: false }).limit(200); if (error) throw error;
  const A = { 'stores.update': "Store edited", 'stores.delete': "Store deleted", 'products.update': "Product edited", 'products.delete': "Product deleted", 'license_requests.update': "Licence reviewed", 'store_claims.insert': "Handover link", 'store_claims.update': "Handover link", 'order_cases.update': "Issue decision", 'reviews.update': "Review hidden/shown", 'posts.insert': "New topic", 'posts.update': "Topic edited", 'posts.delete': "Topic deleted", 'partners.insert': "Partner added", 'partners.update': "Partner edited", 'partner_applications.update': "Partner request", 'reports.update': "Report" };
  $('#view').innerHTML = `${H("Log and backups", "Every change an admin makes is recorded here automatically and can’t be deleted")}
<section class="card pad col" id="bk" style="gap:10px;margin-bottom:16px"></section>
<div class="card tscroll" tabindex="0" role="region" aria-label="Table that scrolls sideways"><table class="tbl wide"><thead><tr><th>Time</th><th>Action</th><th>No.</th><th>Change</th></tr></thead><tbody>
${data.length ? data.map(l => `<tr><td class="small muted nowrap">${ago(l.created_at)}</td><td>${A[l.action] || esc(l.action)}</td><td class="num small">${esc(l.target || '')}</td><td class="small" dir="ltr" style="text-align:left;max-width:380px;word-break:break-word">${esc(JSON.stringify(l.details || {})).slice(0, 220)}</td></tr>`).join('') : "<tr><td colspan=\"4\" class=\"muted\" style=\"text-align:center\">Nothing recorded yet</td></tr>"}
</tbody></table></div>`;
  backups();
}


async function shrunk() {
  const { data, error } = await sb.rpc('admin_backups'); if (error) return { error };
  const t = data.find(b => b.day === dubaiDate(Date.now())); if (!t) return {};
  const c = await Promise.all(['orders', 'products', 'stores'].map(x => sb.from(x).select('id', { count: 'exact', head: true })));
  const bad = c.find(x => x.error || x.count == null); if (bad) return { error: bad.error || new Error('count') };
  const L = [['orders', "Order"], ['products', "product"], ['stores', "Store"]].map(([k, w], i) => [t[k] || 0, c[i].count, w]).filter(([was, now]) => now < was);
  return L.length ? { was: L.map(([was, , w]) => countAr(was, w)).join(' · '), now: L.map(([, now, w]) => countAr(now, w)).join(' · ') } : {};
}
async function backups() {
  const box = $('#bk'); if (!box) return;
  const { data, error } = await sb.rpc('admin_backups');
  if (error) { box.innerHTML = "<b class=\"h3\">Backups</b><span class=\"small muted\">Run database update 44 to make this work.</span>"; return; }
  const last = data[0], old = !last || Date.now() - new Date(last.at) > 2 * 864e5;
  box.innerHTML = `<div class="row between wrapx" style="gap:8px"><b class="h3">Backups</b><span class="badge ${old ? 'b-bad' : 'b-ok'}">${last ? "Latest backup " + ago(last.at) : "No backup"}</span></div>
<p class="small muted" style="margin:0;line-height:1.8">A backup is made automatically every day at 3:10 am, and we keep the last 7 days. Download one to your computer every week. The file has customer data and account emails (no passwords or photo files), so keep it somewhere private and never send it to anyone.</p>
<div class="col" style="gap:0">${data.map(b => `<div class="row between wrapx" style="gap:8px;padding:9px 0;border-top:1px solid var(--line)"><span class="col" style="gap:2px"><b class="small">${dateAr(b.day)}</b><span class="tiny muted">${countAr(b.orders || 0, 'طلب')} · ${countAr(b.products || 0, 'منتج')} · ${countAr(b.stores || 0, 'متجر')}</span></span><button class="btn btn-l btn-sm" data-bk="${b.day}">${ic('download', 15)} Download</button></div>`).join('')}</div>
<button class="btn btn-o btn-sm" id="bkNow" style="align-self:flex-start">${ic('plus', 15)} Back up now</button>`;
  $('#bkNow').onclick = async e => {
    busy(e.target, true);
    const less = await shrunk(); if (less.error) { busy(e.target, false); return toast(errMsg(less.error), true); }
    if (less.was) { busy(e.target, false); if (!await confirmBox(`Today’s backup has ${less.was}, and there are now ${less.now}. If you replace it, today’s backup is lost. Download it to your device first.`, "Replace today’s backup", true)) return; busy(e.target, true); }
    const { error } = await sb.rpc('admin_backup_now'); if (error) { busy(e.target, false); return toast(errMsg(error), true); } toast("New backup saved"); backups();
  };
  $$('[data-bk]', box).forEach(b => b.onclick = async () => {
    busy(b, true); const { data: d, error } = await sb.rpc('admin_backup_get', { p_day: b.dataset.bk }); busy(b, false);
    if (error) return toast(errMsg(error), true);
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([JSON.stringify(d)], { type: 'application/json' })); a.download = `souq-backup-${b.dataset.bk}.json`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5e3);
  });
}

async function vDeletions() {
  const { data, error } = await sb.from('deletion_requests').select('*').order('created_at', { ascending: false }).limit(100); if (error) throw error;
  $('#view').innerHTML = `${H("Deleted accounts", "Customers delete their own accounts. Store owners ask through tickets, and you delete them from there")}
<div class="note n-info small" style="margin-bottom:12px">Deletion is now automatic and permanent. For old requests marked “Deleted” from the previous version: delete them in Supabase › Authentication › Users, then press the button.</div>
<div class="col" style="gap:8px">${data.length ? data.map(d => `<div class="card pad row wrapx" style="gap:10px"><span class="grow"><b dir="ltr">${esc(d.email || d.user_id)}</b><span class="tiny muted" style="display:block">${ago(d.created_at)}</span></span>${d.done ? "<span class=\"badge b-ok\">Done</span>" : `<button class="btn btn-p btn-sm" data-dn="${d.id}">Deleted</button>`}</div>`).join('') : "<div class=\"card empty\"><b>No requests</b></div>"}</div>`;
  $$('[data-dn]').forEach(b => b.onclick = async () => { const { error } = await sb.from('deletion_requests').update({ done: true }).eq('id', b.dataset.dn); if (error) return toast(errMsg(error), true); badges(); vDeletions(); });
}

async function vFinance() {
  const [{ data: I }, { data: E }, { data: R }, { data: C }] = await Promise.all([
    sb.from('invoices').select('*').eq('status', 'error').order('error_at'),
    sb.from('fin_entries').select('*').eq('status', 'error').order('error_at'),
    sb.from('returns').select('*').eq('status', 'escalated').order('updated_at'),
    sb.from('fin_counts').select('*').eq('status', 'error').order('counted_at')
  ]);
  const { data: VQ } = await sb.from('stores').select('id,name,slug,whatsapp,license_status,license_expires,vat_trn,vat_name,vat_address,vat_requested_at').eq('vat_status', 'pending').order('vat_requested_at');
  if (CUR() !== 'finance') return;
  const sids = [...new Set([...(I || []), ...(E || []), ...(R || [])].map(x => x.store_id))];
  const { data: ss } = sids.length ? await sb.from('stores').select('id,name,whatsapp').in('id', sids) : { data: [] };
  const sm = Object.fromEntries((ss || []).map(s => [s.id, s]));
  const oids = (R || []).map(r => r.order_id);
  const { data: os } = oids.length ? await sb.from('orders').select('id,number,customer_name,customer_whatsapp').in('id', oids) : { data: [] };
  const om = Object.fromEntries((os || []).map(o => [o.id, o]));
  const row = (type, x) => `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${esc(sm[x.store_id]?.name || x.store_name || '')} · ${type === 'invoice' ? "Invoice" : x.kind === 'receipt' ? "Receipt voucher" : "Payment voucher"} <span class="num">${x.number}</span></b><b class="num">${money(type === 'invoice' ? (x.error_amount ?? x.total) : x.amount)}</b></div>
<span class="small">${ic('alert', 13)} ${esc(x.error_reason || '')}</span><span class="tiny muted">${ago(x.error_at)}${x.note ? ' · ' + esc(x.note) : ''}</span>
<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-fx="${type}:${x.id}:keep">The transaction is correct</button><button class="btn btn-l btn-sm" data-fx="${type}:${x.id}:void">Void the transaction</button><button class="btn btn-ghost btn-sm" data-fv="${x.store_id}">Correction voucher</button>${sm[x.store_id]?.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(sm[x.store_id].whatsapp, "This is the Souq Almasharie accountant about a transaction with a mistake")}" target="_blank" rel="noopener">${ic('wa', 15)} Owner</a>` : ''}</div></article>`;
  $('#view').innerHTML = `${H("Finance", "You’re the accountant for now: tax numbers, transactions an owner marked as “has a mistake”, and returns passed to the Souq team")}
<h2 class="h3" style="margin:4px 0 10px">Tax numbers to review (${(VQ || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${(VQ || []).map(v => `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${esc(v.name)}</b><span class="badge ${v.license_status === 'approved' ? 'b-lic' : 'b-warn'}">${v.license_status === 'approved' ? "Licence approved" : "Licence not approved"}</span></div>
<span class="small">TRN: <b class="num">${esc(v.vat_trn)}</b> · ${esc(v.vat_name || '')}</span><span class="small muted">${esc(v.vat_address || '')} · ${ago(v.vat_requested_at)}</span>
<span class="tiny muted">Match the name and number with the tax registration certificate and the licence. You can check the number on the Federal Tax Authority website.</span>
<div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-va="${v.id}" ${v.license_status === 'approved' ? '' : 'disabled'}>Approve</button><button class="btn btn-l btn-sm" data-vr="${v.id}">Reject with a reason</button>${v.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(v.whatsapp, "This is the Souq Almasharie accountant about your tax number")}" target="_blank" rel="noopener">${ic('wa', 15)} Owner</a>` : ''}</div></article>`).join('') || "<div class=\"card empty\"><b>No requests</b></div>"}</div>
<h2 class="h3" style="margin:4px 0 10px">Transactions with a mistake (${(I || []).length + (E || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${[...(I || []).map(x => row('invoice', x)), ...(E || []).map(x => row('entry', x))].join('') || "<div class=\"card empty\"><b>No mistakes</b> No accountant visit needed this week.</div>"}</div>
<h2 class="h3" style="margin:4px 0 10px">Cash box differences (${(C || []).length})</h2>
<div class="col" style="gap:10px;margin-bottom:18px">${(C || []).map(c => `<article class="card pad col" style="gap:6px"><div class="row between"><b>${esc(c.store_name || '')}</b><span class="tiny muted">${ago(c.counted_at)}</span></div><span class="small">Counted: cash ${money(c.cash)} · account ${money(c.bank)} — expected: cash ${money(c.expected_cash)} · account ${money(c.expected_bank)}</span><span class="small">${ic('alert', 13)} ${esc(c.error_reason || '')}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-fx="count:${c.id}:keep">I reviewed it with the owner</button></div></article>`).join('') || "<div class=\"card empty\"><b>No differences</b></div>"}</div>
<h2 class="h3" style="margin:4px 0 10px">Returns with the Souq team (${(R || []).length})</h2>
<div class="col" style="gap:10px">${(R || []).map(r => { const o = om[r.order_id] || {}; return `<article class="card pad col" style="gap:6px"><div class="row between"><b>${esc(sm[r.store_id]?.name || '')} · ${esc(o.number || '')}</b><b class="num">${money(r.amount)}</b></div><span class="small">${r.items.map(i => `${esc(i.name)} × ${i.qty}`).join(", ")}</span><span class="small muted">Customer’s reason: ${esc(r.reason || '')}${r.reject_reason ? " · Rejected by the owner: " + esc(r.reject_reason) : ''}${r.admin_note ? " · Customer complaint: " + esc(r.admin_note) : ''}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-rc="${r.id}">Close it with a note</button>${o.customer_whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(o.customer_whatsapp, "About the return on " + (o.number || ''))}" target="_blank" rel="noopener">${ic('wa', 15)} Customer</a>` : ''}${sm[r.store_id]?.whatsapp ? `<a class="btn btn-ghost btn-sm" href="${waLink(sm[r.store_id].whatsapp, "About the return on " + (o.number || ''))}" target="_blank" rel="noopener">${ic('wa', 15)} Owner</a>` : ''}</div></article>`; }).join('') || "<div class=\"card empty\"><b>No returns with the Souq team</b></div>"}</div>`;
  $$('[data-fx]').forEach(b => b.onclick = async () => {
    const [type, id, act] = b.dataset.fx.split(':');
    const note = prompt(act === 'void' ? "Why void it? (the owner sees the note)" : "Note for the owner (optional)") ; if (note === null) return;
    busy(b, true); const { error } = await sb.rpc('resolve_fin_error', { p_type: type, p_id: +id, p_action: act, p_note: note });
    busy(b, false); if (error) return toast(errMsg(error), true); toast("Done"); vFinance();
  });
  $$('[data-fv]').forEach(b => b.onclick = async () => {
    const kind = confirm("Receipt voucher? (OK = receipt, Cancel = payment)") ? 'receipt' : 'payment';
    const amt = Number(prompt("Correct amount (AED)")); if (!amt || amt <= 0) return;
    const note = prompt("Description") || '';
    const { error } = await sb.rpc('admin_add_voucher', { p_store: +b.dataset.fv, p_kind: kind, p_amount: amt, p_party: null, p_category: "تصحيح محاسب", p_note: note });
    toast(error ? errMsg(error) : "Correction voucher added", !!error);
  });
  $$('[data-va]').forEach(b => b.onclick = async () => { if (!await confirmBox("Approve the tax number? From now on, the store’s invoices are simplified tax invoices at 5%.", "Approve")) return; busy(b, true); const { error } = await sb.rpc('review_vat', { p_store: +b.dataset.va, p_ok: true }); busy(b, false); if (error) return toast(errMsg(error), true); toast("Approved"); vFinance(); });
  $$('[data-vr]').forEach(b => b.onclick = async () => { const note = prompt("What’s the reason? (the owner sees it)"); if (!note) return; const { error } = await sb.rpc('review_vat', { p_store: +b.dataset.vr, p_ok: false, p_note: note }); if (error) return toast(errMsg(error), true); toast("Rejected"); vFinance(); });
  $$('[data-rc]').forEach(b => b.onclick = async () => { const note = prompt("Decision (the customer sees it)"); if (!note) return; const { error } = await sb.rpc('return_action', { p_id: +b.dataset.rc, p_action: 'close', p_note: note }); if (error) return toast(errMsg(error), true); toast("Done"); vFinance(); });
}

async function vTeam() { const m = await import('./dash-extra.js?v=63'); await m.staffView('platform', (t, s, a = '') => `<div class="row between wrapx" style="gap:10px;margin-bottom:14px"><div><h1 class="h2">${t}</h1><p class="small muted" style="margin:2px 0 0">${s}</p></div>${a}</div>`, "the Souq Almasharie team"); }
const V = { team: vTeam, finance: vFinance, home: vHome, stores: vStores, licenses: vLicenses, orders: vOrders, cases: vCases, reviews: vReviews, partners: vPartners, blog: vBlog, tickets: vTickets, reports: vReports, log: vLog, deletions: vDeletions };
boot();

const __st = document.createElement('style'); __st.textContent = '.prose{line-height:2;color:var(--ink2)}.prose h2,.prose h3{margin:14px 0 6px;color:var(--g)}.prose p{margin:0 0 10px}.prose ul{padding-inline-start:20px}'; document.head.appendChild(__st);
