
import { sb, $, $$, esc, ic, n, money, ago, dateAr, toast, sheet, confirmBox, busy, errMsg, waLink, normPhone, copy, siteUrl, countAr, FIN_METHODS, DH, parseNum, optGroups, pricedGroup, SHIP_ST, invDue } from '../core.js?v=56';

let X; // سياق اللوحة: المتجر والصلاحيات وأدوات العرض
export const init = ctx => { X = ctx; };
const num = v => parseNum(v) ?? NaN;
const day = (d = 0) => new Date(Date.now() + 4 * 36e5 + d * 864e5).toISOString().slice(0, 10); // تاريخ الإمارات
const r2 = v => Math.round(v * 100) / 100;
export const invUrl = v => siteUrl() + 'invoice?t=' + encodeURIComponent(v.token);

export const PERMS = {
  store: [['orders', "Orders", "Confirms, prepares and delivers orders, and sees customer details", 'orders'], ['products', "Products and stock", "Adds and edits products, and records stock movements", 'box'], ['sell', "Selling and issuing invoices", "Issues an invoice and receives its payment. Sees only their own invoices", 'wallet'],
    ['finance', "Full finance", "Income, expenses, vouchers, voiding and returns", 'chart'], ['reviews', "Reviews, issues and support", "Replies to customers and to support", 'star'], ['store', "Store settings", "Store details, delivery, policies and hours", 'settings']],
  platform: [['support', "Support and reports", "Tickets, reports, reviews and comments", 'help'], ['stores', "Stores and licences", "Reviews licences, suspends and reactivates stores, and creates handover links", 'store'], ['orders', "Orders and issues", "Sees orders and decides on issues passed to the Souq team", 'orders'],
    ['finance', "Finance and accounting", "Reviews mistakes, tax numbers and returns", 'wallet'], ['content', "Blog and partners", "Topics, partner requests and the partner directory", 'edit']],
  partner: [['ship', "Delivery", "Accepts orders, assigns the driver, records delivery, and sees customer details", 'truck'], ['rates', "Prices and availability", "Changes area prices and pauses new orders", 'wallet'], ['money', "Accounts with stores", "Sees the amounts and records transfers", 'chart']]
};
const PRESETS = {
  store: [["Salesperson", ['sell']], ["Order preparer", ['orders']], ["Accountant", ['finance', 'sell']], ["Manager", ['orders', 'products', 'sell', 'finance', 'reviews', 'store']]],
  platform: [["Support agent", ['support']], ["Licence reviewer", ['stores']], ["Accountant", ['finance']], ["Content", ['content']]],
  partner: [["Delivery coordinator", ['ship']], ["Accountant", ['money']], ["Manager", ['ship', 'rates', 'money']]],
  partner_accountant: [["Assistant accountant", ['books']]], partner_supplier: [["Sales", ['quotes']], ["Manager", ['quotes', 'items']]], partner_sponsor: [["Coordinator", ['joins']], ["Manager", ['programs', 'joins']]]
};
PERMS.partner_accountant = [['books', "Store accounts", "Opens your stores’ accounts, writes notes and reviews the month", 'chart']];
PERMS.partner_supplier = [['quotes', "Quote requests", "Replies to stores with prices and follows up on requests", 'orders'], ['items', "Products", "Adds and edits your product list", 'box']];
PERMS.partner_sponsor = [['programs', "Programmes", "Adds and edits programmes", 'gift'], ['joins', "Registered stores", "Sees registered stores and replies to them", 'store']];
let PTK = '';   // نوع الشريك
const pk = s => s === 'partner' && PTK ? 'partner_' + PTK : s;
const SST = { invited: ["Invitation pending", 'b-warn'], active: ["Active", 'b-ok'], stopped: ["Suspended", 'b-bad'] };
const pName = (sc, k) => PERMS[pk(sc)].find(p => p[0] === k)?.[1] || k;
export const inviteUrl = f => siteUrl() + 'account?invite=' + f.code;

export async function staffView(scope, H, storeName, kind = '') { PTK = kind === 'delivery' ? '' : kind;
  const el = $('#view');
  let q = sb.from('staff').select('id,name,email,perms,status,code,joined_at,created_at,stopped_at').eq('scope', scope).order('id', { ascending: false });
  if (scope === 'store') q = q.eq('store_id', X.S.id);
  const [{ data, error }, { data: log }] = await Promise.all([q, scope === 'store' ? sb.from('store_log').select('who,action,ref,at').eq('store_id', X.S.id).order('id', { ascending: false }).limit(40) : { data: [] }]);
  if (error) throw error;
  const on = data.filter(f => f.status !== 'stopped'), off = data.filter(f => f.status === 'stopped');
  const again = () => staffView(scope, H, storeName, kind);
  el.innerHTML = `${H("Staff", "You have full access. For each staff member, you choose what they see and do, and you can deactivate them any time", `<button class="btn btn-p" id="stN">${ic('plus', 18)} New staff member</button>`)}
<div class="col" style="gap:10px">${on.length ? on.map(f => `<article class="card pad col" style="gap:8px"><div class="row between wrapx" style="gap:6px"><span class="col" style="gap:2px;min-width:0"><b>${esc(f.name)}</b><span class="tiny muted" dir="ltr" style="text-align:left;word-break:break-all">${esc(f.email)}</span></span><span class="badge ${SST[f.status][1]}">${SST[f.status][0]}</span></div>
<div class="row wrapx" style="gap:6px">${f.perms.map(p => `<span class="badge b-new">${pName(scope, p)}</span>`).join('')}</div>
${f.status === 'invited' ? `<div class="note n-gold small">Send them the invitation link. They must log in with the same email shown above.</div>` : ''}
<div class="row wrapx" style="gap:8px">${f.status === 'invited' ? `<a class="btn btn-wa btn-sm" href="https://wa.me/?text=${encodeURIComponent(`Hello ${f.name}, this is your invitation to work at ${storeName} on Souq Almasharie. Open the link and log in with your email ${f.email}:\n${inviteUrl(f)}`)}" target="_blank" rel="noopener">${ic('wa', 15)} Send invitation</a><button class="btn btn-l btn-sm" data-cl="${f.id}">${ic('copy', 15)} Copy link</button>` : ''}<button class="btn btn-l btn-sm" data-se="${f.id}">${ic('edit', 15)} Permissions</button><button class="btn btn-bad btn-sm" data-ss="${f.id}">${f.status === 'invited' ? "Cancel invitation" : "Deactivate"}</button></div></article>`).join('')
    : `<div class="card empty"><b>You have no staff yet</b> Add a staff member with their name and email, choose their permissions, and send them the invitation link.</div>`}</div>
${off.length ? `<details class="card pad" style="margin-top:12px"><summary class="small"><b>Deactivated (${off.length})</b></summary><div class="col" style="gap:6px;margin-top:8px">${off.map(f => `<div class="row between small"><span>${esc(f.name)}</span><span class="tiny muted">${f.stopped_at ? ago(f.stopped_at) : ''}</span></div>`).join('')}</div></details>` : ''}
${scope === 'store' ? `<h2 class="h3" style="margin:20px 0 8px">Staff activity log</h2><div class="card pad col" style="gap:0">${(log || []).length ? log.map(l => `<div class="row between small" style="gap:10px;padding:9px 0;border-top:1px solid var(--line)"><span style="min-width:0"><b>${esc(l.who || '')}</b> ${esc(l.action)}${l.ref ? ` · <span class="muted">${esc(l.ref)}</span>` : ''}</span><span class="tiny muted" style="flex:none">${ago(l.at)}</span></div>`).join('') : "<span class=\"small muted\">Everything a staff member does appears here with their name and the time.</span>"}</div>` : ''}`;
  const get = id => data.find(f => f.id == id);
  $('#stN').onclick = () => staffSheet(scope, null, again);
  $$('[data-se]').forEach(b => b.onclick = () => staffSheet(scope, get(b.dataset.se), again));
  $$('[data-cl]').forEach(b => b.onclick = () => copy(inviteUrl(get(b.dataset.cl)), "Invitation link copied"));
  $$('[data-ss]').forEach(b => b.onclick = async () => {
    const f = get(b.dataset.ss);
    if (!await confirmBox(f.status === 'invited' ? `Cancel ${f.name}’s invitation? The link won’t work after that.` : `Deactivate ${f.name}? They lose access to the dashboard right away, and their activity log stays with you.`, f.status === 'invited' ? "Cancel invitation" : "Deactivate", true)) return;
    const { error } = await sb.rpc('staff_stop', { p_id: f.id }); if (error) return toast(errMsg(error), true);
    toast(f.status === 'invited' ? "Invitation cancelled" : "Deactivated"); again();
  });
}
function staffSheet(scope, f, done) {
  const s = sheet(f ? "Permissions for " + f.name : "New staff member", `<form class="col" id="stf" style="gap:14px" novalidate>
<div class="field"><label class="label" for="sn">Their name</label><input class="input" id="sn" maxlength="60" value="${esc(f?.name || '')}"></div>
${f ? '' : `<div class="field"><label class="label" for="se">Their email</label><input class="input" id="se" type="email" inputmode="email" dir="ltr" maxlength="120" placeholder="name@email.com"><span class="hint">They log in with their own account and password. Never give anyone your password.</span></div>`}
<div class="field"><span class="label">Their role</span><div class="row wrapx" style="gap:6px">${PRESETS[pk(scope)].map(([l], i) => `<button type="button" class="chip" data-pr="${i}">${l}</button>`).join('')}</div></div>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">What can they do?</legend><div class="col" style="gap:8px">${PERMS[pk(scope)].map(([k, l, d, i]) => `<label class="choice" style="align-items:center"><input type="checkbox" name="pm" value="${k}" ${f?.perms.includes(k) ? 'checked' : ''}><span style="color:var(--g)">${ic(i, 20)}</span><span class="grow col" style="gap:2px"><b style="font-size:14px">${l}</b><span class="tiny muted">${d}</span></span></label>`).join('')}</div></fieldset>
<div class="note n-info small">${scope === 'store' ? "Only you can: add staff, and manage the licence, tax number, store WhatsApp number and store deletion." : scope === 'partner' ? (PTK ? '' : "A driver doesn’t need an account. You just send them the order link. ") + "Only you can: add staff and edit the partner details." : "Only you can manage: staff, backups, the log, account deletion and store plans."}</div>
<div class="err" id="sterr"></div><button class="btn btn-p btn-block">${f ? "Save permissions" : "Add and prepare invitation"}</button></form>`);
  $$('[data-pr]', s.body).forEach(b => b.onclick = () => { const p = PRESETS[pk(scope)][b.dataset.pr][1]; $$('[name=pm]', s.body).forEach(c => c.checked = p.includes(c.value)); });
  $('#stf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter || $('#stf .btn-p', s.body); busy(b, true);
    const { error } = await sb.rpc('staff_save', { p_id: f?.id || null, p_scope: scope, p_name: $('#sn', s.body).value.trim(), p_email: f ? null : $('#se', s.body).value.trim(), p_perms: $$('[name=pm]:checked', s.body).map(c => c.value) });
    busy(b, false); if (error) return $('#sterr', s.body).textContent = errMsg(error);
    s.close(); toast(f ? "Permissions saved" : "Ready. Send them the invitation"); done();
  };
}

export const INV_ST = v => v.status === 'void' ? ["Void", 'b-bad'] : v.status === 'error' ? ["With the Souq team", 'b-warn'] : invDue(v) <= 0.009 ? ["Paid", 'b-ok'] : v.paid > 0 ? ["Partly paid", 'b-gold'] : v.due_date && v.due_date < day() ? ["Overdue", 'b-bad'] : ["Unpaid", 'b-warn'];
let invF = '';
export async function finInv(box) {
  const full = X.has('finance');
  const [{ data, error }, { data: CN }] = await Promise.all([sb.rpc('store_invoices', { p_filter: invF || null, p_limit: 100, ...inSup() }), full ? sb.from('credit_notes').select('*').eq('store_id', X.S.id).order('number', { ascending: false }).limit(100) : { data: [] }]);
  if (error) throw error;
  if (!box.isConnected) return;
  const F = [['', "All"], ['site', "From the site"], ['manual', "Outside the site"], ['due', "Unpaid"]];
  box.innerHTML = `<div class="row between wrapx" style="gap:8px;margin-bottom:10px"><div class="scroll-x" style="min-width:0;max-width:100%">${(full ? F : F.filter(x => x[0] !== 'site' && x[0] !== 'manual')).map(([k, l]) => `<button class="chip ${k === invF ? 'on' : ''}" data-if="${k}">${l}</button>`).join('')}</div>${full ? `<button class="btn btn-l btn-sm" id="invCsv">${ic('download', 15)} Export to Excel for the accountant</button>` : ''}</div>
${(CN || []).length ? `<details class="card pad" style="margin-bottom:10px"><summary class="small"><b>Credit notes (${CN.length})</b> · issued when you refund an amount or void a tax invoice</summary><div class="col" style="gap:6px;margin-top:8px">${CN.map(c => `<div class="row between small" style="border-top:1px dashed var(--line);padding-top:6px"><span>Credit note <span class="num">${c.number}</span> · invoice <span class="num">${c.invoice_number}</span> · ${dateAr(c.issued_at)}<br><span class="tiny muted">${esc(c.reason || '')}</span></span><b class="num">${money(-c.amount)}</b></div>`).join('')}</div></details>` : ''}
<div class="col" style="gap:10px">${data.length ? data.map(v => { const [st, sc] = INV_ST(v), due = invDue(v), open = v.status === 'issued'; return `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${v.tax_mode === 'none' ? "Invoice" : "Tax invoice"} <span class="num">${v.number}</span></b><span class="badge ${sc}">${st}</span></div>
<div class="row between small" style="gap:10px"><span class="muted" style="min-width:0">${dateAr(v.issued_at)} · ${esc(v.customer_name || "Customer")}<br>${v.source === 'site' ? `From the site${v.order_number ? ' · ' + esc(v.order_number) : ''}` : esc(v.channel)}${v.by_name ? ' · ' + esc(v.by_name) : ''}</span><span class="col" style="align-items:flex-end;flex:none;gap:2px"><b class="num">${money(v.total)}</b>${open && due > 0 && v.paid > 0 ? `<span class="tiny" style="color:var(--bad)">${money(due)} due</span>` : ''}${v.tax_mode !== 'none' ? `<span class="tiny muted">VAT ${money(v.vat_amount)}</span>` : ''}</span></div>
${v.status === 'error' ? `<span class="small" style="color:#8A6510">${ic('alert', 13)} ${esc(v.error_reason || '')}</span>` : ''}${v.resolution ? `<span class="tiny muted">${v.status === 'void' && v.source === 'manual' ? "Reason for voiding" : "Admin"}: ${esc(v.resolution)}</span>` : ''}
<div class="row wrapx" style="gap:8px">${v.token ? `<a class="btn btn-l btn-sm" href="/invoice?t=${encodeURIComponent(v.token)}" target="_blank" rel="noopener">${ic('eye', 15)} View and print</a>` : ''}${open && due > 0 ? `<button class="btn btn-p btn-sm" data-pay="${v.id}">I received the amount</button>${v.customer_whatsapp ? `<a class="btn btn-wa btn-sm" href="${remind(v, due)}" target="_blank" rel="noopener">${ic('wa', 15)} Remind</a>` : ''}` : ''}
${full && open ? `${v.source === 'site' && Number(v.delivery_fee) > 0 && v.order_number && !v.courier_paid ? `<button class="btn btn-ghost btn-sm" data-dc="${v.id}">I paid a courier</button>` : ''}${v.source === 'manual' ? `<button class="btn btn-ghost btn-sm" data-vo="${v.id}">Void</button>` : `<button class="btn btn-ghost btn-sm" data-ei="${v.id}">Has a mistake</button>`}` : ''}</div></article>`; }).join('')
    : `<div class="card empty"><b>No invoices here</b> Site order invoices are created by themselves on delivery. If you sold on WhatsApp or in the shop, press “Invoice without order”.</div>`}</div>`;
  const get = id => data.find(v => v.id == id);
  $$('[data-if]', box).forEach(b => b.onclick = () => { invF = b.dataset.if; finInv(box); });
  $$('[data-pay]', box).forEach(b => b.onclick = () => paySheet(get(b.dataset.pay)));
  $$('[data-vo]', box).forEach(b => b.onclick = () => voidSheet(get(b.dataset.vo)));
  $$('[data-ei]', box).forEach(b => b.onclick = () => X.errSheet('invoice', get(b.dataset.ei), "Invoice"));
  $$('[data-dc]', box).forEach(b => b.onclick = () => { const v = get(b.dataset.dc); X.voucherSheet('payment', { order: v.order_number, amount: v.delivery_fee, cat: "Delivery" }); });
  const cx = $('#invCsv', box); if (cx) cx.onclick = async () => {
    busy(cx, true); const { data: all } = await sb.rpc('store_invoices', { p_limit: 500, ...inSup() }); busy(cx, false);
    const D = { none: "Non-tax invoice", simplified: "Simplified tax invoice", full: "Tax invoice" };
    const rows = [["Document", "Number", "Date", "Point of sale", "Order", "Customer", "Amount before VAT", "VAT", "Total", "Paid", "Balance due", "Status", "Invoice reference"]]
      .concat((all || []).map(v => [D[v.tax_mode], v.number, String(v.issued_at).slice(0, 10), v.source === 'site' ? "From the site" : v.channel, v.order_number || '', v.customer_name, (v.total - v.vat_amount).toFixed(2), Number(v.vat_amount).toFixed(2), v.total, v.paid, v.status === 'issued' ? invDue(v) : 0, INV_ST(v)[0], '']))
      .concat((CN || []).map(c => ["Credit note", c.number, String(c.issued_at).slice(0, 10), '', '', '', (-(c.amount - c.vat_amount)).toFixed(2), (-c.vat_amount).toFixed(2), -c.amount, '', '', c.reason || '', c.invoice_number]));
    const csv = '\ufeff' + rows.map(r => r.map(x => { x = String(x ?? ''); if (/^[=+@\-]/.test(x) && isNaN(x)) x = "'" + x; return `"${x.replace(/"/g, '""')}"`; }).join(',')).join('\n');
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' })); a.download = `invoices-${X.S.slug}.csv`; a.click();
  };
}
const remind = (v, due) => waLink(v.customer_whatsapp, `Hello${v.customer_name ? ' ' + v.customer_name : ''}, a reminder about the balance of invoice ${v.number} from ${X.S.name}: AED ${due}.${v.due_date ? ` Payment is due ${dateAr(v.due_date)}.` : ''}\nInvoice: ${invUrl(v)}\nThank you`);

export async function recvBox(el) {
  const { data } = await sb.rpc('store_receivables', inSup());
  if (!el || !el.isConnected) return;
  if (!data?.length) { el.innerHTML = ''; return; }
  const t = day(), late = data.filter(r => r.due_date && r.due_date < t);
  const sum = L => L.reduce((a, r) => a + Number(r.due), 0);
  el.innerHTML = `<div class="card pad col" style="gap:8px"><div class="row between"><b class="h3">Money customers owe you</b><b class="num">${money(sum(data))}</b></div>${late.length ? `<span class="small" style="color:var(--bad)">${ic('alert', 14)} of it overdue ${money(sum(late))} (${countAr(late.length, 'فاتورة')})</span>` : ''}
${data.slice(0, 30).map(r => `<div class="row between wrapx" style="gap:8px;padding:8px 0;border-top:1px dashed var(--line)"><span class="small" style="min-width:0">Invoice ${r.number} · ${esc(r.customer_name || "Customer")}<br><span class="tiny ${r.due_date && r.due_date < t ? '' : 'muted'}" ${r.due_date && r.due_date < t ? 'style="color:var(--bad)"' : ''}>${esc(r.order_number || r.channel || '')} · ${r.due_date ? (r.due_date < t ? "Overdue since " : "Due ") + dateAr(r.due_date) : ago(r.issued_at)} · paid ${money(r.paid)} of ${money(r.total)}</span></span><span class="row" style="gap:6px"><b class="num">${money(r.due)}</b><button class="btn btn-l btn-sm" data-rp="${r.invoice_id}">Received</button>${r.customer_whatsapp ? `<a class="btn btn-ghost btn-sm" aria-label="Remind them on WhatsApp" href="${remind(r, r.due)}" target="_blank" rel="noopener">${ic('wa', 15)}</a>` : ''}</span></div>`).join('')}</div>`;
  $$('[data-rp]', el).forEach(b => b.onclick = () => { const r = data.find(x => x.invoice_id == b.dataset.rp); paySheet({ ...r, id: r.invoice_id }); });
}

export async function shipMoney(el) {
  if (!el || !X.has('finance')) return;
  const { data: D, error } = await sb.rpc('store_ship_money', { p_store: X.S.id });
  if (error || !D || !el.isConnected || !(D.due.length || D.settles.length)) return;
  const wait = D.settles.filter(t => t.status === 'sent'), old = D.settles.filter(t => t.status !== 'sent'), ST = { ok: ["Confirmed", 'b-ok'], disputed: ["You disputed it", 'b-bad'] };
  el.innerHTML = `<div class="card pad col" style="gap:10px;margin-top:14px"><b class="h3">${ic('truck', 18)} Your account with courier companies</b>
${wait.map(t => `<div class="note n-gold col" style="gap:8px"><span><b>${esc(t.name)}</b> ${t.amount >= 0 ? "says it transferred to you" : "says it received from you"} <b class="num">${money(Math.abs(t.amount))}</b> (${esc(t.method)}) for ${esc(t.orders || '')}${t.note ? `<br><span class="small">${esc(t.note)}</span>` : ''}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-sok="${t.id}">${t.amount >= 0 ? "I received the amount" : "Yes, I paid it"}</button><button class="btn btn-bad btn-sm" data-sno="${t.id}">Not correct</button></div></div>`).join('')}
${D.due.map(d => `<div class="row between wrapx" style="gap:8px;border-top:1px dashed var(--line);padding-top:8px"><span class="small"><b>${esc(d.name)}</b><br><span class="tiny muted">${countAr(d.n, 'طلب')} from ${dateAr(d.since)}</span></span><span class="row" style="gap:8px"><b class="num" style="color:${d.net >= 0 ? 'var(--g)' : 'var(--bad)'}">${d.net >= 0 ? "They owe you" : "You owe them"} ${money(Math.abs(d.net))}</b>${d.whatsapp ? `<a class="btn btn-wa btn-sm" aria-label="Contact ${esc(d.name)}" href="${waLink(d.whatsapp, `Hello, this is ${X.S.name}. About the delivery account: ${d.net >= 0 ? "you owe me" : "I owe you"} AED ${Math.abs(d.net)} for ${d.n} ${+(d.n) === 1 ? 'order' : 'orders'}.`)}" target="_blank" rel="noopener">${ic('wa', 15)}</a>` : ''}</span></div>`).join('')}
${old.length ? `<details><summary class="small">Past settlements (${old.length})</summary><div class="col" style="gap:0;margin-top:6px">${old.map(t => `<div class="row between small" style="padding:7px 0;border-top:1px dashed var(--line)"><span>${esc(t.name)} · <span class="num">${money(Math.abs(t.amount))}</span><br><span class="tiny muted">${dateAr(t.at)} · ${esc(t.orders || '')}</span></span><span class="badge ${ST[t.status][1]}">${ST[t.status][0]}</span></div>`).join('')}</div></details>` : ''}
<span class="tiny muted">The amount = what the driver collected from the customer minus the delivery fee. It isn’t counted in your cash box until you confirm you received it.</span></div>`;
  const rep = async (id, ok, note, b) => { busy(b, true); const { error } = await sb.rpc('settle_reply', { p_id: +id, p_ok: ok, p_note: note }); busy(b, false); if (error) { toast(errMsg(error), true); return false; } toast(ok ? "Confirmed and added to your account" : "Your dispute was sent"); el.innerHTML = ''; shipMoney(el); return true; };
  $$('[data-sok]', el).forEach(b => b.onclick = async () => { const t = wait.find(x => x.id == b.dataset.sok); if (await confirmBox(`Confirm that ${money(Math.abs(t.amount))} ${t.amount >= 0 ? "reached you in full" : "was paid by you in full"}?`, "Yes")) rep(t.id, true, null, b); });
  $$('[data-sno]', el).forEach(b => b.onclick = () => {
    const s = sheet("What’s wrong?", `<form class="col" id="snf" style="gap:12px" novalidate><div class="field"><label class="label" for="snt">Write the reason for the company</label><input class="input" id="snt" maxlength="200" placeholder="E.g. the amount didn’t arrive, or it’s 20 AED short"></div><div class="err" id="sne" role="alert"></div><button class="btn btn-p">Send</button></form>`);
    $('#snf', s.body).onsubmit = async e => { e.preventDefault(); const v = $('#snt', s.body).value.trim(); if (v.length < 3) return $('#sne', s.body).textContent = "Enter the reason"; if (await rep(b.dataset.sno, false, v, e.submitter)) s.close(); };
  });
}

export async function shipTo(o, done, other) {
  const [{ data: L, error }, { data: prev }] = await Promise.all([sb.rpc('ship_offers', { p_order: o.id }), sb.rpc('order_paid', { p_order: o.id })]);
  if (error) return toast(errMsg(error), true);
  const total = Number(o.subtotal || 0) + Number(o.delivery_fee || 0), rest = Math.max(0, r2(total - Number(prev || 0)));
  if (!L.length) { const s = sheet("Courier companies", `<div class="card empty"><b>No company delivers to this area right now</b> You can send the details to a courier you know on WhatsApp.<div style="margin-top:14px"><button class="btn btn-l" id="stO">Send on WhatsApp</button></div></div>`); $('#stO', s.body).onclick = () => { s.close(); other(); }; return; }
  const s = sheet("Send to a courier company", `<form class="col" id="stp" style="gap:14px" novalidate><fieldset style="border:0;margin:0;padding:0"><legend class="label">Choose the company</legend><div class="col" style="gap:8px">${L.map((p, i) => `<label class="choice" style="align-items:center"><input type="radio" name="sp" value="${p.id}" ${i === 0 ? 'checked' : ''}><span class="grow col" style="gap:2px"><b style="font-size:14.5px">${esc(p.name)}</b><span class="tiny muted">${[p.done ? "Delivered " + countAr(p.done, 'طلب') : "New here", p.return_fee > 0 ? `Return fee ${p.return_fee} AED` : "No return fee", p.note].filter(Boolean).map(esc).join(' · ')}</span></span><b class="num">${money(p.price)}</b></label>`).join('')}</div></fieldset>
<span class="hint" style="margin-top:-6px">You pay the delivery fee, and it’s deducted from the amount the driver collects.${Number(o.delivery_fee) ? ` The customer pays you ${o.delivery_fee} AED for delivery.` : ''}</span>
<div class="field"><label class="label" for="stc">How much does the driver collect from the customer? (AED)</label><input class="input" id="stc" inputmode="decimal" value="${rest}"><span class="hint">${Number(prev) ? `The customer already paid ${prev}, and ${rest} remains.` : "Order value including delivery."} If the customer already transferred the amount, enter zero.</span></div>
<div class="field"><label class="label" for="stn">Note for the driver (optional)</label><input class="input" id="stn" maxlength="200" placeholder="E.g. it’s a cake, keep it upright"></div>
<div class="note n-info small">If the company accepts, it gets the customer’s name, mobile and address to deliver the order.</div><div class="err" id="ste" role="alert"></div><button class="btn btn-p">${ic('truck', 18)} Send order</button></form>`);
  $('#stp', s.body).onsubmit = async e => {
    e.preventDefault(); const v = parseNum($('#stc', s.body).value) ?? 0, p = L.find(x => x.id == $('[name=sp]:checked', s.body)?.value), er = $('#ste', s.body);
    if (!p) return er.textContent = "Choose the company"; if (!(v >= 0)) return er.textContent = "Enter the amount as a number";
    busy(e.submitter, true); const { error } = await sb.rpc('ship_send', { p_order: o.id, p_partner: p.id, p_collect: v, p_price: p.price, p_note: $('#stn', s.body).value.trim() || null }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast("Sent. You’ll get a notification as soon as the company replies"); done();
  };
}
export const shipStrip = (h, co) => {
  const [l, c] = SHIP_ST[h.status];
  return `<div class="card col" style="padding:10px 12px;gap:6px;box-shadow:none;background:var(--cream)"><div class="row wrapx" style="gap:8px">${ic('truck', 18)}<b class="grow small">${esc(co?.name || "Courier company")}</b><span class="badge ${c}">${l}</span></div>
<span class="tiny muted">Fee ${money(h.price)} · ${h.collected != null && h.status === 'delivered' ? "driver collected " + money(h.collected) : h.collect > 0 ? "driver collects " + money(h.collect) : "nothing to collect"}${h.driver_name ? " · Driver " + esc(h.driver_name) : ''}</span>${(h.fixes || []).map(x => `<span class="tiny muted">The company corrected the amount from ${money(x.from || 0)} to ${money(x.to)}: ${esc(x.why)}</span>`).join('')}${h.reason && ['failed', 'returned', 'rejected', 'cancelled'].includes(h.status) ? `<span class="small">${esc(h.reason)}</span>` : ''}
${['sent', 'accepted', 'picked', 'failed'].includes(h.status) ? `<div class="row wrapx" style="gap:14px">${['sent', 'accepted'].includes(h.status) ? `<button class="link small" data-shx="${h.id}">Cancel delivery request</button>` : ''}${co?.whatsapp ? `<a class="small" href="${waLink(co.whatsapp, "Hello, about the delivery")}" target="_blank" rel="noopener">${ic('wa', 14)} Contact the company</a>` : ''}${h.driver_phone && h.status !== 'sent' ? `<a class="small" href="tel:+${esc(h.driver_phone)}">${ic('phone', 14)} Driver</a>` : ''}</div>` : ''}</div>`;
};
export async function channelBox(el, a, b, label) {
  const { data } = await sb.rpc('sales_by_channel', { p_from: a, p_to: b, ...inSup() });
  if (!el || !el.isConnected || !data?.length) return;
  const mx = Math.max(...data.map(x => Number(x.total)), 1);
  el.innerHTML = `<div class="card pad col" style="gap:10px"><b class="h3">Where you sold in ${label}</b>${data.map(x => `<div class="col" style="gap:4px"><div class="row between small"><span>${esc(x.channel)} <span class="muted">· ${countAr(x.n, 'فاتورة')}</span></span><b class="num">${money(x.total)}</b></div><div class="bar"><span style="width:${Math.round(x.total / mx * 100)}%"></span></div></div>`).join('')}<span class="tiny muted">Total of issued invoices, including unpaid ones.</span></div>`;
}

function paySheet(v) {
  const due = invDue(v);
  const s = sheet("Received payment for invoice " + v.number, `<form class="col" id="pyf" style="gap:12px" novalidate><div class="row between"><span class="muted">Customer owes</span><b class="num" style="font-size:20px">${money(due)}</b></div>
<div class="field"><label class="label" for="pa">How much did you receive? (AED)</label><input class="input" id="pa" inputmode="decimal" value="${due}"></div>
<div class="field"><label class="label" for="pm2">Payment method</label><select class="select" id="pm2">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div>
<div class="err" id="pe"></div><button class="btn btn-p btn-block">Record the receipt voucher</button></form>`);
  $('#pyf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { data: left, error } = await sb.rpc('pay_invoice', { p_id: v.id, p_amount: num($('#pa', s.body).value) || 0, p_method: $('#pm2', s.body).value });
    busy(b, false); if (error) return $('#pe', s.body).textContent = errMsg(error);
    s.close(); toast(left > 0.009 ? `Receipt voucher recorded. ${money(left)} remaining` : "Receipt voucher recorded, and the invoice is paid"); X.refresh();
  };
}
function voidSheet(v) {
  const s = sheet("Void invoice " + v.number, `<form class="col" id="vof" style="gap:12px" novalidate><div class="note n-info small" style="line-height:1.8">Invoices are never deleted: this one stays in the log as “Void”, and the quantity goes back to stock. If it has a mistake, void it and issue another.</div>
<div class="field"><label class="label" for="vr">Reason</label><input class="input" id="vr" maxlength="200" placeholder="E.g. the amount is wrong"></div>
${v.paid > 0 ? `<fieldset style="border:0;margin:0;padding:0" class="col"><legend class="label">The customer was recorded as having paid ${money(v.paid)}. Where is the money?</legend>
<label class="choice"><input type="radio" name="vm" value="refund" checked><span class="col" style="gap:2px"><b>I refunded it to the customer</b><span class="tiny muted">A payment voucher is recorded for the amount</span></span></label>
<label class="choice"><input type="radio" name="vm" value="mistake"><span class="col" style="gap:2px"><b>It never came in, it was recorded by mistake</b><span class="tiny muted">The receipt voucher is voided</span></span></label></fieldset>` : ''}
<div class="err" id="vre"></div><button class="btn btn-bad btn-block">Void the invoice</button></form>`);
  $('#vof', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('void_invoice', { p_id: v.id, p_reason: $('#vr', s.body).value.trim(), p_mode: $('[name=vm]:checked', s.body)?.value || 'mistake' });
    busy(b, false); if (error) return $('#vre', s.body).textContent = errMsg(error);
    s.close(); toast("Invoice voided"); X.refresh();
  };
}

const CH = ["WhatsApp", "Instagram", "TikTok", "Shop or home", "Exhibition or market"];
const inSup = () => X.sup ? { p_store: X.S.id } : {}; // المشرف يشوف متجر غيره
export async function newInvoice() {
  if (X.sup) return void sheet("Invoice without order", `<div class="col" style="gap:12px"><p style="margin:0;line-height:1.9">You’re inside the store <b>${esc(X.S.name)}</b> from the admin dashboard. The invoice is issued in the store’s name and goes into its accounts, so its owner or staff must issue it from their own account.</p><p class="small muted" style="margin:0;line-height:1.9">They’ll find it in two places: Home › “Invoice without order”, and Finance › “Invoice without order”.</p><button class="btn btn-l" data-close>OK</button></div>`);
  const { data: PR } = await sb.from('products').select('id,name,price,stock,option_groups').eq('store_id', X.S.id).order('sort').limit(500);
  const P = PR || [], chs = [...CH, ...(X.S.inv_prefs?.channels || [])], vat = X.S.vat_status === 'ok';
  const st = { items: [], ch: '', pay: 'full', key: crypto.randomUUID(), force: false };
  try { const l = localStorage.getItem('sq_ch'); if (chs.includes(l)) st.ch = l; } catch { }
  const s = sheet("Invoice without order", `<form class="col" id="nif" style="gap:16px" novalidate>
<section class="col" style="gap:8px"><b class="label">What did you sell?</b><div class="col" id="nl" style="gap:8px"></div>
<div style="position:relative"><input class="input" id="nq" placeholder="Search your products, or type a new item" autocomplete="off" aria-label="Add item"><div class="card" id="nr" hidden style="position:absolute;inset-inline:0;top:52px;z-index:3;max-height:230px;overflow:auto;box-shadow:var(--sh)"></div></div></section>
<section class="col" style="gap:8px"><b class="label">Where did the sale happen?</b><div class="row wrapx" id="nc" style="gap:6px"></div><span class="tiny muted">Site orders get their invoice by themselves, so don’t create one here.</span></section>
<section class="col" style="gap:8px"><b class="label">Payment</b><div class="tabs" role="tablist" aria-label="Payment" id="np">${[['full', "Paid in full"], ['part', "Deposit"], ['none', "Not paid"]].map(([k, l]) => `<button type="button" role="tab" data-py="${k}" aria-selected="${k === 'full'}">${l}</button>`).join('')}</div>
<div class="g sm-2" style="gap:10px"><div class="field" id="ndW" hidden><label class="label" for="nd">How much did they pay?</label><input class="input" id="nd" inputmode="decimal"></div><div class="field" id="nmW"><label class="label" for="nm">Method</label><select class="select" id="nm">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div><div class="field" id="nuW" hidden><label class="label" for="nu">Payment due date</label><input class="input" type="date" id="nu" min="${day()}" value="${day(7)}"></div></div></section>
<section class="col" style="gap:8px"><b class="label">Customer <span class="tiny muted" id="nch" style="font-weight:400">(optional)</span></b><div class="g sm-2" style="gap:10px"><input class="input" id="nn" maxlength="60" placeholder="Name" aria-label="Customer name"><input class="input" id="nh" inputmode="tel" maxlength="20" placeholder="05xxxxxxxx" dir="ltr" style="text-align:left" aria-label="Customer mobile"></div></section>
<details><summary class="small" style="font-weight:800;cursor:pointer">Discount, delivery, note${vat ? ", and tax customer" : ''}</summary><div class="col" style="gap:10px;margin-top:10px"><div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="nx">Discount (AED)</label><input class="input" id="nx" inputmode="decimal"></div><div class="field"><label class="label" for="nf">Delivery (AED)</label><input class="input" id="nf" inputmode="decimal"></div></div>
<div class="field"><label class="label" for="nt">Sale date</label><input class="input" type="date" id="nt" value="${day()}" min="${day(-3)}" max="${day()}"><span class="hint">You can go back 3 days at most. The issue date stays today.</span></div>
<div class="field"><label class="label" for="no">Note shown on the invoice</label><input class="input" id="no" maxlength="200"></div>
${vat ? `<div class="field"><label class="label" for="nv">Customer’s TRN</label><input class="input" id="nv" inputmode="numeric" maxlength="20" dir="ltr" style="text-align:left"><span class="hint">If the customer is a VAT-registered company, they get a full tax invoice. Required above AED 10,000.</span></div><div class="field"><label class="label" for="na">Customer address</label><input class="input" id="na" maxlength="200"></div>` : ''}</div></details>
<div class="err" id="ne"></div>
<div class="inv-foot"><div class="row between" style="margin-bottom:8px"><b>Total</b><b class="num" id="ntot" style="font-size:20px;color:var(--g)">${money(0)}</b></div><button class="btn btn-p btn-block" id="nok">Issue the invoice</button></div></form>`, { wide: true });
  const B = s.body, g = q => $(q, B);
  const sub = () => st.items.reduce((a, i) => a + (num(i.price) || 0) * i.qty, 0);
  const tot = () => r2(sub() - (num(g('#nx').value) || 0) + (num(g('#nf').value) || 0));
  const total = () => { const t = tot(), p = num(g('#nd').value) || 0; g('#ntot').textContent = money(Math.max(0, t)); g('#nok').textContent = st.pay === 'full' ? "Issue it, amount received" : st.pay === 'part' ? `Issue it${p && p < t ? ` (${money(r2(t - p))} remaining)` : ''}` : "Issue it as unpaid"; };
  const list = () => {
    g('#nl').innerHTML = st.items.map((i, k) => `<div class="card" style="padding:10px;box-shadow:none"><div class="row between" style="gap:8px"><b class="small" style="min-width:0">${esc(i.name)}${i.opt ? ` <span class="badge b-new">${esc(i.opt)}</span>` : ''}${i.stock != null ? ` <span class="tiny muted">(you have ${i.stock})</span>` : ''}</b><button type="button" class="ibtn" style="width:34px;height:34px;flex:none" data-del="${k}" aria-label="Remove ${esc(i.name)}">${ic('trash', 16)}</button></div>
<div class="row" style="gap:10px;margin-top:8px"><span class="row" style="gap:0;border:1px solid var(--line2);border-radius:10px"><button type="button" class="link" style="padding:9px 13px" data-q="${k}" data-d="1" aria-label="More">${ic('plus', 15)}</button><b class="num" style="min-width:26px;text-align:center">${i.qty}</b><button type="button" class="link" style="padding:9px 13px" data-q="${k}" data-d="-1" aria-label="Less">${ic('minus', 15)}</button></span><span class="row grow" style="gap:6px;min-width:0"><input class="input" style="min-width:0" inputmode="decimal" data-px="${k}" value="${i.price ?? ''}" placeholder="Price" aria-label="Price of ${esc(i.name)}"><span class="muted">${DH}</span></span></div></div>`).join('');
    $$('[data-del]', B).forEach(b => b.onclick = () => { st.items.splice(+b.dataset.del, 1); list(); });
    $$('[data-q]', B).forEach(b => b.onclick = () => { const i = st.items[+b.dataset.q]; i.qty = Math.max(1, Math.min(i.stock ?? 1000, i.qty + +b.dataset.d)); list(); });
    $$('[data-px]', B).forEach(b => b.oninput = () => { st.items[+b.dataset.px].price = b.value; total(); });
    total();
  };
  const add = i => { const e = i.id && st.items.find(x => x.id === i.id && (x.opt || '') === (i.opt || '')); if (e) e.qty = Math.min(e.stock ?? 1000, e.qty + 1); else st.items.push({ qty: 1, ...i }); g('#nq').value = ''; g('#nr').hidden = true; list(); if (i.price == null) setTimeout(() => $$('[data-px]', B).pop()?.focus(), 20); };
  const find = () => {

    const all = P.flatMap(p => { const k = pricedGroup(p); if (k < 0) return [p]; const o = optGroups(p)[k]; return o.v.map(v => ({ ...p, opt: `${o.n}: ${v}`, price: Number(o.p[v]) })); });
    const q = g('#nq').value.trim(), L = all.filter(p => !q || p.name.includes(q)).slice(0, 12);
    g('#nr').innerHTML = L.map((p, ix) => `<button type="button" class="row between" data-ad="${ix}" ${p.stock === 0 ? 'disabled' : ''} style="width:100%;padding:11px 12px;border:0;border-bottom:1px solid var(--line);background:none;text-align:left;gap:8px;cursor:pointer;${p.stock === 0 ? 'opacity:.5' : ''}"><span class="small" style="min-width:0">${esc(p.name)}${p.opt ? ` <span class="muted">(${esc(p.opt)})</span>` : ''}</span><span class="tiny muted" style="flex:none">${p.stock === 0 ? "Out of stock" : p.price != null ? money(p.price) : "No price"}</span></button>`).join('') + (q.length > 1 ? `<button type="button" data-free style="width:100%;padding:11px 12px;border:0;background:#F2F8F4;color:var(--g);font-weight:800;text-align:left;cursor:pointer">${ic('plus', 14)} Add “${esc(q)}” as a new item</button>` : '');
    g('#nr').hidden = !g('#nr').innerHTML;
    $$('[data-ad]', B).forEach(b => b.onclick = () => { const p = L[+b.dataset.ad]; add({ id: p.id, name: p.name, price: p.price, stock: p.stock, ...(p.opt ? { opt: p.opt } : {}) }); });
    const f = g('[data-free]'); if (f) f.onclick = () => add({ name: q, price: null });
  };
  g('#nq').oninput = find; g('#nq').onfocus = find; g('#nq').onkeydown = e => { if (e.key === 'Enter') { e.preventDefault(); (g('[data-ad]:not([disabled])') || g('[data-free]'))?.click(); } };
  B.addEventListener('pointerdown', e => { if (!e.target.closest('#nr,#nq')) g('#nr').hidden = true; });
  const chips = () => {
    g('#nc').innerHTML = chs.map(c => `<button type="button" class="chip ${c === st.ch ? 'on' : ''}" data-ch="${esc(c)}">${esc(c)}</button>`).join('') + `<button type="button" class="chip" id="nca">${ic('plus', 13)} Another place</button>`;
    $$('[data-ch]', B).forEach(b => b.onclick = () => { st.ch = b.dataset.ch; chips(); });
    g('#nca').onclick = () => { g('#nca').outerHTML = `<input class="input" id="nci" maxlength="30" placeholder="Place name, then Enter" style="width:190px;min-height:38px">`; const i = g('#nci'); i.focus(); const ok = () => { const v = i.value.trim(); if (v.length > 1) { if (!chs.includes(v)) chs.push(v); st.ch = v; } chips(); }; i.onkeydown = e => { if (e.key === 'Enter') { e.preventDefault(); i.onblur = null; ok(); } }; i.onblur = ok; };
  };
  $$('[data-py]', B).forEach(b => b.onclick = () => {
    st.pay = b.dataset.py; $$('[data-py]', B).forEach(x => x.setAttribute('aria-selected', x === b));
    g('#ndW').hidden = st.pay !== 'part'; g('#nmW').hidden = st.pay === 'none'; g('#nuW').hidden = st.pay === 'full'; g('#nch').textContent = st.pay === 'full' ? "(optional)" : "(required, so you can remind them of the balance)"; total();
  });
  ['#nd', '#nx', '#nf'].forEach(q => g(q).oninput = total);
  list(); chips();
  const send = async () => {
    const er = t => { g('#ne').textContent = t; g('#ne').scrollIntoView({ block: 'center', behavior: 'smooth' }); };
    if (!st.items.length) return er("Add at least one item");
    const np = st.items.find(i => !(num(i.price) >= 0)); if (np) return er(`Enter the price of “${np.name}”`);
    if (!st.ch) return er("Choose where the sale happened");
    const paid = num(g('#nd').value); if (st.pay === 'part' && !(paid > 0 && paid < tot())) return er("Enter the deposit: more than zero and less than the total");
    const name = g('#nn').value.trim(), ph = g('#nh').value.trim();
    if (st.pay !== 'full' && (name.length < 2 || !ph)) return er("Add the customer’s name and phone, because there’s a balance due");
    er(''); const b = g('#nok'); busy(b, true);
    const { data: v, error } = await sb.rpc('create_invoice', { p_items: st.items.map(i => ({ id: i.id || null, name: i.name, qty: i.qty, price: num(i.price), ...(i.opt ? { opt: i.opt } : {}) })), p_channel: st.ch, p_pay: st.pay, p_paid: st.pay === 'part' ? paid : null, p_method: g('#nm').value, p_customer: name || null, p_phone: ph ? normPhone(ph) : null,
      p_discount: num(g('#nx').value) || 0, p_fee: num(g('#nf').value) || 0, p_note: g('#no').value.trim() || null, p_date: g('#nt').value || null, p_due: st.pay === 'full' ? null : g('#nu').value || null, p_trn: vat ? g('#nv').value.trim() || null : null, p_address: vat ? g('#na').value.trim() || null : null, p_key: st.key, p_force: st.force });
    busy(b, false);
    if (error) {
      if (/inv_dup/.test(error.message)) { if (await confirmBox("You already issued an invoice today to the same customer for the same amount. Are you sure it isn’t a duplicate?", "Not a duplicate, issue it")) { st.force = true; send(); } return; }
      return er(errMsg(error));
    }
    try { localStorage.setItem('sq_ch', st.ch); } catch { }
    if (!X.S.inv_prefs?.channels?.includes(st.ch) && !CH.includes(st.ch)) X.reload();
    s.close(); X.refresh();
    const d = sheet(`Invoice ${v.number} issued`, `<div class="col" style="gap:12px;text-align:center;align-items:center"><span class="ring" style="width:60px;height:60px;background:var(--okb);color:var(--ok)">${ic('check', 30)}</span><b class="num" style="font-size:24px">${money(v.total)}</b><span class="small muted">${st.pay === 'full' ? "and the receipt voucher was recorded" : st.pay === 'part' ? "The deposit voucher was recorded, and the balance is still due" : "Unpaid. Remind the customer from the invoice list"}</span>
<a class="btn btn-p btn-block" href="/invoice?t=${encodeURIComponent(v.token)}" target="_blank" rel="noopener">${ic('eye', 17)} View and print</a>${`<a class="btn btn-wa btn-block" href="${ph ? waLink(normPhone(ph), `Your invoice from ${X.S.name}: ${invUrl(v)}`) : 'https://wa.me/?text=' + encodeURIComponent(`Your invoice from ${X.S.name}: ${invUrl(v)}`)}" target="_blank" rel="noopener">${ic('wa', 17)} Send it to the customer</a>`}<button class="btn btn-l btn-block" id="nag">${ic('plus', 17)} Another invoice</button></div>`);
    $('#nag', d.body).onclick = () => { d.close(); newInvoice(); };
  };
  g('#nif').onsubmit = e => { e.preventDefault(); send(); };
}

export function stockSheet(p, done) {
  const R = ["New stock", "Damaged or expired", "Sample or gift", "Stock count"];
  const s = sheet("Quantity of " + p.name, `<div class="col" style="gap:14px"><div class="row between"><span class="muted">${p.stock == null ? "This product has no set quantity" : "Available now"}</span><b class="num" style="font-size:22px">${p.stock ?? '∞'}</b></div>
<form class="col" id="sf" style="gap:10px" novalidate><div class="row wrapx" style="gap:6px">${R.map((r, i) => `<button type="button" class="chip ${i ? '' : 'on'}" data-r="${r}">${r}</button>`).join('')}</div>
<div class="field"><label class="label" for="sq2" id="sl2">How many were added?</label><input class="input" id="sq2" inputmode="numeric"></div><div class="err" id="ser"></div><button class="btn btn-p btn-block">Record the movement</button></form>
<b class="h3">Latest movements</b><div class="col" id="smv" style="gap:0"><span class="small muted">One moment…</span></div></div>`);
  let r = R[0];
  $$('[data-r]', s.body).forEach(b => b.onclick = () => { r = b.dataset.r; $$('[data-r]', s.body).forEach(x => x.classList.toggle('on', x === b)); $('#sl2', s.body).textContent = r === "New stock" ? "How many were added?" : r === "Stock count" ? "How many do you actually have?" : "How many were removed?"; });
  $('#sf', s.body).onsubmit = async e => {
    e.preventDefault(); const v = num($('#sq2', s.body).value), b = e.submitter;
    if (!Number.isInteger(v) || v < 0) return $('#ser', s.body).textContent = "Enter a valid number";
    const d = r === "New stock" ? v : r === "Stock count" ? v - (p.stock || 0) : -v;
    if (!d) return $('#ser', s.body).textContent = r === "Stock count" ? "The count matches, no movement needed" : "Enter the quantity";
    busy(b, true); const { error } = await sb.rpc('adjust_stock', { p_product: p.id, p_qty: d, p_reason: r }); busy(b, false);
    if (error) return $('#ser', s.body).textContent = errMsg(error);
    s.close(); toast("Movement recorded"); done();
  };
  sb.from('stock_moves').select('qty,left_qty,reason,ref,at').eq('product_id', p.id).order('id', { ascending: false }).limit(30).then(({ data }) => {
    const el = $('#smv', s.body); if (!el) return;
    el.innerHTML = data?.length ? data.map(m => `<div class="row between small" style="padding:8px 0;border-top:1px solid var(--line);gap:8px"><span style="min-width:0">${esc(m.reason)}${m.ref ? ` · <span class="muted">${esc(m.ref)}</span>` : ''}<br><span class="tiny muted">${ago(m.at)} · now ${m.left_qty}</span></span><b class="num" dir="ltr" style="color:var(${m.qty > 0 ? '--ok' : '--bad'})">${m.qty > 0 ? '+' : '−'}${Math.abs(m.qty)}</b></div>`).join('') : "<span class=\"small muted\">No movements yet. Every sale and addition appears here.</span>";
  });
}

export const SIZES = [['58', "58 mm roll", "Small portable printer"], ['80', "80 mm roll", "Till printer"], ['a5', 'A5', "Half page"], ['a4', 'A4', "Full page"]];
const COLORS = ['#0F3D2E', '#1D4E89', '#6B2737', '#7A4E2D', '#5B3A8C', '#B3541E', '#0E7C86', '#222222'], CNAME = ["Dark green", "Blue", "Burgundy", "Brown", "Purple", "Dark orange", "Turquoise", "Black"];
export async function lookView(H) {
  const p = { size: 'a4', color: COLORS[0], note: '', site: true, ...(X.S.inv_prefs || {}) };
  $('#view').innerHTML = `${H("Invoice design", "Your invoice in your store’s style: your logo, your colour and your message. It applies to all your invoices")}
<form class="g lg-2" id="lf" style="gap:14px;align-items:start"><div class="card pad col" style="gap:16px">
<fieldset style="border:0;margin:0;padding:0"><legend class="label">Printer size</legend><div class="g sm-2" style="gap:8px">${SIZES.map(([k, l, d]) => `<label class="choice"><input type="radio" name="sz" value="${k}" ${k === p.size ? 'checked' : ''}><span class="col" style="gap:2px"><b style="font-size:14px">${l}</b><span class="tiny muted">${d}</span></span></label>`).join('')}</div><span class="hint">This is the default. You can change it when you print.</span></fieldset>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">Store colour</legend><div class="row wrapx" style="gap:10px">${COLORS.map((c, i) => `<label style="cursor:pointer" title="${CNAME[i]}"><input type="radio" name="cl" value="${c}" class="sr" aria-label="${CNAME[i]}" ${c === p.color ? 'checked' : ''}><span class="cdot" style="background:${c}"></span></label>`).join('')}<label class="row small" style="gap:6px;cursor:pointer"><input type="color" id="cc" value="${esc(p.color)}" style="width:38px;height:38px;border:0;padding:0;background:none">Another colour</label></div></fieldset>
<div class="field"><label class="label" for="ln">Message to your customer at the bottom of the invoice</label><input class="input" id="ln" maxlength="120" placeholder="E.g. thank you for your trust, see you again" value="${esc(p.note || '')}"></div>
<label class="switch"><input type="checkbox" id="lq" ${p.qr !== false ? 'checked' : ''}><span class="tr"></span><span>QR that opens your store</span></label>
<div class="err" id="oerr"></div><button class="btn btn-p">Save</button></div>
<div class="card" style="overflow:hidden;padding:0"><iframe id="lp" title="Preview invoice" style="width:100%;height:560px;border:0;display:block;background:#EDE8DF"></iframe></div></form>`;
  const val = () => ({ ...(X.S.inv_prefs || {}), size: $('[name=sz]:checked').value, color: $('#cc').value, note: $('#ln').value.trim(), qr: $('#lq').checked });
  const show = () => { try { sessionStorage.setItem('sq_inv_demo', JSON.stringify({ prefs: val(), store: { name: X.S.name, slug: X.S.slug, logo_url: X.S.logo_url, emirate: X.S.emirate, whatsapp: X.S.whatsapp, instagram: X.S.instagram, license_status: X.S.license_status } })); } catch { } $('#lp').src = '/invoice?demo=' + Date.now(); };
  $$('[name=cl]').forEach(r => r.onchange = () => { $('#cc').value = r.value; show(); });
  $('#cc').onchange = () => { $$('[name=cl]').forEach(r => r.checked = r.value.toLowerCase() === $('#cc').value.toLowerCase()); show(); };
  $$('[name=sz],#lq').forEach(r => r.onchange = show); $('#ln').onchange = show; show();
  $('#lf').onsubmit = async e => { e.preventDefault(); await X.saveStore(e.submitter, { inv_prefs: val() }, "Invoice design saved"); };
}

export function setupView(H, items, soon = '') {
  $('#view').innerHTML = `${H("Store settings", "You set it up once, and come back if something changes")}<div class="g sm-2 xs-1 md-3" style="gap:10px">${items.map(([k, l, i, d]) => `<a class="card pad row" href="#${k}" style="gap:12px;text-decoration:none;color:var(--ink);align-items:flex-start"><span class="ring" style="width:44px;height:44px;background:#EAF2EE;color:var(--g)">${ic(i, 21)}</span><span class="col" style="gap:3px;min-width:0"><b>${l}${k === 'partners' && soon ? ' ' + soon : ''}</b><span class="tiny muted" style="line-height:1.7">${d}</span></span></a>`).join('')}</div>`;
}
