import { sb, $, $$, esc, ic, chrome, ago, myRole, logout, fav, me, normPhone, localPhone, toast, sheet, busy, errMsg, confirmBox, waLink, SUPPORT_WHATSAPP, ORDER_STATUS, LEVELS, prodCard, storeCard, bindAdds, loadCats, withRating, STORE_PUBLIC, skel, setTitle, CONFIGURED, countAr, pushCard, siteUrl, pubRows } from '../core.js?v=63';
import { supportList, newTicket } from '../support.js?v=63';

chrome({ tab: 'acct', search: false });
setTitle("My account");
const app = $('#app');
const L = (i, t, h, ext = false, color = '') => `<a href="${h}"${ext ? ' target="_blank" rel="noopener"' : ''}${color ? ` style="color:${color}"` : ''}>${ic(i)}<span class="grow">${t}</span>${ic('fwd', 16)}</a>`;
const general = `<div class="card" style="padding:4px 16px"><div class="menu-list">
${L('heart', "Favourites", '/favorites')}${L('orders', "My orders", '/orders')}${L('help', "How to order", '/guide?to=order')}${L('users', "Join as a partner", '/partners?to=join')}
${L('store', "Have a business? Open your store", '/merchants')}<a href="#feedback" data-feedback>${ic('help')}<span class="grow">Complaint or suggestion</span>${ic('fwd', 16)}</a>${L('wa', "Contact us", waLink(SUPPORT_WHATSAPP, "Hello, I have a question about Souq Almasharie"), true)}${L('shield', "Terms", '/terms')}${L('lock', "Privacy", '/privacy')}</div></div>`;

async function boot() {
  app.innerHTML = `<div class="wrap" style="max-width:720px;padding-top:18px">${skel(3, 120)}</div>`;
  const r = CONFIGURED ? await myRole(true).catch(() => null) : null;
  if (!r) return guest();
  const code = new URLSearchParams(location.search).get('invite');
  const pc = (new URLSearchParams(location.search).get('partner') || '').replace(/[^a-f0-9]/g, ''), pn = pc && !r.partner ? (await sb.rpc('partner_claim', { p_code: pc, p_ok: false })).data : null;
  const inv = (r.invites || []).find(i => i.code === code) || r.invites?.[0];
  let prof = r.profile;
  if (!prof) { const { data } = await sb.rpc('ensure_profile', { p_name: me.get().name || null, p_phone: me.get().phone ? normPhone(me.get().phone) : null }); prof = data || { name: me.get().name || '', points: 0, orders_done: 0, level: 'new' }; }
  await fav.sync(r.uid).catch(() => {});
  const lv = prof.level || 'new';
  const next = lv === 'new' ? ["Trusted", 3] : lv === 'trusted' ? ["Star", 15] : null;
  const pct = next ? Math.min(100, Math.round(prof.orders_done / next[1] * 100)) : 100;
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px"><h1 class="sr">My account</h1>
${pn ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">${esc(pn)} dashboard</b><span class="small muted">This is the link to your dashboard on Souq Almasharie. It gets linked to your account, and you can add your staff from it later.</span><span class="small">You’re logged in as <b dir="ltr">${esc(r.email || '')}</b></span><button class="btn btn-p" id="pcOk">Link it to my account and open it</button></div>` : pc && !r.partner ? "<div class=\"note n-warn\">The partner dashboard link isn’t valid or was already used. Ask the Souq Almasharie team for a new one.</div>" : ''}
${inv ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">Work invitation: ${inv.scope !== 'platform' ? esc(inv.store || "Store") : "the Souq Almasharie team"}</b><span class="small muted">If you accept, a work dashboard opens with the permissions its owner chose for you.</span><button class="btn btn-p" id="invOk">Accept invitation</button></div>` : code && !r.store && !r.admin ? `<div class="note n-warn">The invitation is for another email or was cancelled. You’re logged in as <b dir="ltr">${esc(r.email || '')}</b>. Log out, then log in with the email that received it.</div>` : ''}
${!r.store && !r.admin ? '<div id="pushBox" hidden></div>' : ''}
${r.admin ? `<a class="lvlcard" href="/admin">${ic('shield', 22)}<span class="grow"><b>Admin dashboard</b><span class="small" style="display:block">You’re an admin at Souq Almasharie</span></span>${ic('fwd', 18)}</a>` : ''}
${r.partner ? `<a class="lvlcard" href="/partner" style="background:#EAF2EE;border-color:#CFE3D7;color:var(--g)">${ic({ accountant: 'chart', supplier: 'box', sponsor: 'gift' }[r.partner.kind] || 'truck', 22)}<span class="grow"><b>Partner dashboard: ${esc(r.partner.name)}</b><span class="small" style="display:block">${{ accountant: "Your stores and their accounts", supplier: "Your products and quote requests", sponsor: "Your programmes and registered stores" }[r.partner.kind] || "Delivery orders, prices and accounts"}</span></span>${ic('fwd', 18)}</a>` : ''}
${r.store ? `<a class="lvlcard" href="/dashboard" style="background:#EAF2EE;border-color:#CFE3D7;color:var(--g)">${ic('store', 22)}<span class="grow"><b>${r.staff ? "Work dashboard" : "My store dashboard"}: ${esc(r.store.name)}</b><span class="small" style="display:block">Orders, products and settings</span></span>${ic('fwd', 18)}</a>` : ''}
<div class="card pad col" style="gap:12px">
  <div class="row" style="gap:12px"><span class="ring" style="width:54px;height:54px;background:#EAF2EE">${ic('user', 26)}</span>
  <div class="grow col" style="gap:4px"><b style="font-size:17px">${esc(prof.name || "No name")}</b><span class="tiny muted" dir="ltr" style="text-align:left">${esc(r.email || '')}</span></div><span class="badge ${LEVELS[lv][1]}">${LEVELS[lv][0]}</span></div>
  <div class="col" style="gap:6px"><div class="row between small"><b>${countAr(prof.points, 'نقطة')} · ${countAr(prof.orders_done, 'طلب')} completed</b>${next ? `<span class="muted">${countAr(Math.max(0, next[1] - prof.orders_done), 'طلب')} to reach “${next[0]}”</span>` : "<span class=\"muted\">Top level</span>"}</div>
  <div class="bar"><span style="width:${pct}%"></span></div>
  <span class="tiny muted" style="line-height:1.7">You earn 10 points for every completed order, and 5 more if you leave a review. Stores see your level with your order, which helps them trust you, especially with large orders.</span></div>
</div>

<section class="col" style="gap:10px"><div class="row between"><h2 class="h3">Favourites</h2><a href="/favorites" class="small">All</a></div>
<div class="tabs" role="tablist"><button role="tab" aria-selected="true" data-t="product">Products (${fav.all('product').length})</button><button role="tab" aria-selected="false" data-t="store">Stores (${fav.all('store').length})</button></div>
<div class="g sm-2 md-3" id="favs"></div></section>

<section class="card" style="padding:12px 16px 4px"><div class="row between"><h2 class="h3">My latest orders</h2><a href="/orders" class="small">All</a></div><div id="ords" class="menu-list">${skel(2, 50)}</div></section>

<section class="card" style="padding:4px 16px"><div class="menu-list">
<button id="edit">${ic('edit')}<span class="grow">My name and mobile</span>${ic('fwd', 16)}</button>
<button id="sec">${ic('lock')}<span class="grow">Email and password</span>${ic('fwd', 16)}</button>
<button id="sup">${ic('help')}<span class="grow">Support (my tickets)</span>${ic('fwd', 16)}</button>
${general.match(/<div class="menu-list">([\s\S]*)<\/div><\/div>$/)[1].replace(r.store ? /<a href="\/merchants">[\s\S]*?<\/a>/ : /$^/, '')}
<button id="del" style="color:var(--bad)">${ic('trash')}<span class="grow">${r.store && !r.staff ? "Delete my account and store" : "Delete my account and data"}</span>${ic('fwd', 16)}</button>
<button id="out">${ic('logout')}<span class="grow">Log out</span></button></div></section>
</div>`;
  const po = $('#pcOk'); if (po) po.onclick = async () => { busy(po, true); const { data, error } = await sb.rpc('partner_claim', { p_code: pc, p_ok: true }); if (error || !data) { busy(po, false); return toast(error ? errMsg(error) : "This link was already used", true); } sessionStorage.removeItem('sq_role'); location.replace('/partner'); };
  const io = $('#invOk'); if (io) io.onclick = async () => {
    busy(io, true); const { data, error } = await sb.rpc('staff_accept', { p_code: inv.code });
    if (error) { busy(io, false); return toast(errMsg(error), true); }
    sessionStorage.removeItem('sq_role'); location.replace({ platform: '/admin', partner: '/partner' }[data.scope] || '/dashboard');
  };
  pushCard($('#pushBox'), { title: "Order notifications on your phone", why: "You get a notification when the store accepts your order, prepares it, or replies to an issue", test: true });

  const favTab = async k => {
    $$('[data-t]').forEach(b => b.setAttribute('aria-selected', b.dataset.t === k));
    const ids = fav.all(k);
    if (!ids.length) { $('#favs').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>No favourite ${k === 'product' ? "products" : "stores"}</b> Tap the heart on any ${k === 'product' ? "product" : "Store"} to find it again quickly.</div>`; return; }
    $('#favs').innerHTML = skel(2, 200);
    if (k === 'product') {
      const ps = await pubRows('products', ids.slice(0, 12));
      const sids = [...new Set((ps || []).map(p => p.store_id))];
      const ss = await pubRows('stores', sids);
      const list = (ps || []).map(p => ({ ...p, img: p.images?.[0], available: p.is_available, store: (ss || []).find(s => s.id === p.store_id) })).filter(p => p.store);
      $('#favs').innerHTML = list.map(p => prodCard(p)).join('') || "<div class=\"card empty\" style=\"grid-column:1/-1\"><b>Your favourite products are no longer available</b></div>";
      bindAdds($('#favs'), list);
    } else {
      await loadCats();
      const data = await pubRows('stores', ids.map(Number).filter(Boolean));
      $('#favs').innerHTML = (data || []).map(s => storeCard(withRating(s))).join('') || "<div class=\"card empty\" style=\"grid-column:1/-1\"><b>Your favourite stores are no longer available</b></div>";
    }
  };
  $$('[data-t]').forEach(b => b.onclick = () => favTab(b.dataset.t));
  favTab('product');

  sb.rpc('my_orders').then(({ data }) => {
    const list = (data || []).slice(0, 3);
    $('#ords').innerHTML = list.length ? list.map(o => `<a href="/track?t=${encodeURIComponent(o.token)}"><span class="grow col" style="gap:2px"><b class="small">${esc(o.number)} · ${esc(o.store_name)}</b><span class="tiny muted">${ago(o.created_at)}</span></span><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span></a>`).join('') : "<p class=\"small muted\" style=\"padding:8px 0;margin:0\">No orders on your account yet.</p>";
  });

  $('#out').onclick = () => logout();
  $('#sec').onclick = () => securitySheet(r.email || '');
  $('#edit').onclick = () => {
    const s = sheet("My details", `<form class="col" id="pf"><div class="field"><label class="label" for="pn">Name</label><input class="input" id="pn" maxlength="60" value="${esc(prof.name || '')}"></div>
<div class="field"><label class="label" for="pp">Mobile</label><input class="input" id="pp" inputmode="tel" dir="ltr" style="text-align:left" value="${esc(localPhone(prof.phone))}" placeholder="05xxxxxxxx"><span class="hint">Filled in automatically in the cart.</span></div><button class="btn btn-p">Save</button></form>`);
    $('#pf', s.body).onsubmit = async e => {
      e.preventDefault(); const b = e.submitter; busy(b, true);
      const name = $('#pn', s.body).value.trim(), phone = normPhone($('#pp', s.body).value);
      const { error } = await sb.rpc('ensure_profile', { p_name: name || null, p_phone: phone || null }); busy(b, false);
      if (error) return toast(errMsg(error), true);
      me.set('name', name); me.set('phone', localPhone(phone)); sessionStorage.removeItem('sq_role'); s.close(); toast("Saved"); boot();
    };
  };
  $('#sup').onclick = () => {
    const s = sheet("Support", `<div class="col" style="gap:12px"><button class="btn btn-p" id="nt">${ic('plus', 18)} New ticket</button><div id="tl"></div></div>`);
    const go = () => supportList($('#tl', s.body), { uid: r.uid, storeId: r.store?.id });
    $('#nt', s.body).onclick = () => newTicket({ onDone: go });
    go();
  };
  $('#del').onclick = async () => {
    if (r.admin) return toast("An admin account can’t be deleted here.", true);
    if (r.store) {
      if (!await confirmBox(`Your account is linked to the store “${r.store.name}”. We’ll send a deletion request to support. They delete the account and the store, and confirm in the ticket.`, "Send deletion request", true)) return;
      const { error } = await sb.rpc('open_ticket', { p_subject: "Request to delete account and store", p_body: `I want to permanently delete my account and my store “${r.store.name}”.`, p_kind: 'delete' });
      if (error) return toast(errMsg(error), true);
      return toast("Support got your request. Follow it from “Support”");
    }
    if (!await confirmBox("We’ll permanently delete your account: name, mobile, points and favourites. Your past orders stay with the stores, not linked to your account. You can’t get the account back. Are you sure?", "Permanently delete my account", true)) return;
    const { error } = await sb.rpc('delete_my_data'); if (error) return toast(errMsg(error), true);
    ['sq_name', 'sq_me', 'sq_area', 'sq_fav_v3'].forEach(k => localStorage.removeItem(k));
    toast("Your account was deleted"); setTimeout(() => logout(), 900);
  };
}

async function securitySheet(email) {
  const { data: { user } } = await sb.auth.getUser();
  const google = !(user?.identities || []).some(i => i.provider === 'email') && (user?.app_metadata?.providers || [user?.app_metadata?.provider]).includes('google') && !(user?.app_metadata?.providers || []).includes('email');
  if (google) return sheet("Email and password", `<p class="lead" style="margin:0;line-height:1.9">You log in with Google (<b dir="ltr">${esc(email)}</b>), so the password and email are changed in Google itself.</p>`);
  const pw = (id, l, ac) => `<div class="field"><label class="label" for="${id}">${l}</label><input class="input" id="${id}" type="password" autocomplete="${ac}" required></div>`;
  const s = sheet("Email and password", `<div class="col" style="gap:14px"><div class="tabs" role="tablist"><button type="button" role="tab" data-k="pw" aria-selected="true">Password</button><button type="button" role="tab" data-k="em" aria-selected="false">Email</button></div>
<form class="col" id="scf" novalidate></form></div>`);
  const cur = async v => { const { error } = await sb.auth.signInWithPassword({ email, password: v }); return error ? (/invalid/i.test(error.message) ? "The current password is wrong" : errMsg(error)) : ''; };
  let k = 'pw';
  const draw = () => {
    $$('[data-k]', s.body).forEach(b => b.setAttribute('aria-selected', b.dataset.k === k));
    $('#scf', s.body).innerHTML = (k === 'pw' ? pw('sc0', "Current password", 'current-password') + pw('sc1', "New password (8 characters or more)", 'new-password')
      : `<p class="small muted" style="margin:0">Your current email: <b dir="ltr">${esc(email)}</b></p><div class="field"><label class="label" for="sc2">New email</label><input class="input" id="sc2" type="email" autocomplete="email" dir="ltr" style="text-align:left" required></div>` + pw('sc0', "Current password", 'current-password'))
      + `<div class="err" id="sce" role="alert"></div><button class="btn btn-p">${k === 'pw' ? "Change password" : "Send confirmation message"}</button><a class="link small" href="/login?reset=1" id="scfg" style="align-self:center">Forgot your current password?</a>`;
    $('#scfg', s.body).onclick = async e => { e.preventDefault(); const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: siteUrl() + 'login?reset=1' }); toast(error ? errMsg(error) : "We emailed you a link to change your password", !!error); };
  };
  draw();
  $$('[data-k]', s.body).forEach(b => b.onclick = () => { k = b.dataset.k; draw(); });
  $('#scf', s.body).onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#sce', s.body).textContent = m; }, b = e.submitter; er('');
    const old = $('#sc0', s.body).value, np = $('#sc1', s.body)?.value, ne = $('#sc2', s.body)?.value.trim();
    if (k === 'em' && !/^\S+@\S+\.\S+$/.test(ne)) return er("Enter a valid email"); if (k === 'em' && ne.toLowerCase() === email.toLowerCase()) return er("This is already your email");
    if (!old) return er("Enter your current password"); if (k === 'pw' && np.length < 8) return er("The new password must be 8 characters or more"); if (k === 'pw' && np === old) return er("The new one is the same as the current one. Choose a different one");
    busy(b, true); const bad = await cur(old); if (bad) { busy(b, false); return er(bad); }
    const { error } = k === 'pw' ? await sb.auth.updateUser({ password: np }) : await sb.auth.updateUser({ email: ne }, { emailRedirectTo: siteUrl() + 'confirmed?chg=1' });
    busy(b, false); if (error) return er(errMsg(error));
    if (k === 'pw') { s.close(); return toast("Password changed"); }
    s.close(); sheet("One step left: confirm", `<div class="col" style="gap:10px;text-align:center;align-items:center"><span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span><p class="lead" style="margin:0;line-height:1.9">We sent a message to <b dir="ltr">${esc(ne)}</b>, and a second message may reach your old email. Confirm from every message you receive.<br>Until you confirm, you keep logging in with your current email. If the message is in spam, move it to your inbox first.</p></div>`);
  };
}

function guest() {
  const code = (new URLSearchParams(location.search).get('invite') || '').replace(/[^a-f0-9]/g, ''), pc = (new URLSearchParams(location.search).get('partner') || '').replace(/[^a-f0-9]/g, ''), nx = encodeURIComponent('/account' + (code ? '?invite=' + code : pc ? '?partner=' + pc : ''));
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px">
${pc ? "<div class=\"note n-gold\"><b>This is a partner dashboard link.</b> Log in or create an account, then we’ll link the dashboard to it.</div>" : ''}${code ? "<div class=\"note n-gold\"><b>You have a work invitation.</b> Log in with the email that received the invitation. If you don’t have an account, create one with that same email.</div>" : ''}
<div class="card pad col" style="gap:12px;text-align:center;align-items:center;padding:22px">
  <span class="ring" style="background:#EAF2EE">${ic('user', 30)}</span>
  <h1 class="h2">Your Souq Almasharie account</h1>
  <p class="lead" style="margin:0">You can order without an account. With an account, your orders and favourites follow you to any device, and you collect points and a level that stores can see.</p>
  <div class="g sm-2" style="gap:8px;width:100%;max-width:420px"><a class="btn btn-p" href="/login?next=${nx}">Log in</a><a class="btn btn-l" href="/login?mode=signup&next=${nx}">New account</a></div>
  <span class="tiny muted">Store owners and admins log in from here too, and we take them to their dashboard.</span>
</div>
${general}</div>`;
}

boot();
