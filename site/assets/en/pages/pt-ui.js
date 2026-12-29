
import { tr, $, $$, esc, ic, sheet, confirmBox, busy, parseNum, toast, money, EMIRATES } from '../core.js?v=56';

export const KINDS = { delivery: ["Courier company", 'truck'], courier: ["Independent courier", 'truck'], accountant: ["Independent accountant", 'chart'], supplier: ["Supplier", 'box'], sponsor: ["Supporting partner", 'gift'] };
export const Q_ST = { asked: ["Waiting for a price", 'b-gold'], offered: ["Quote received", 'b-new'], accepted: ["Being prepared", 'b-new'], sent: ["On the way", 'b-ok'], done: ["Receipt confirmed", 'b-ok'], rejected: ["Declined by supplier", 'b-bad'], declined: ["Didn’t suit the store", 'b-bad'], cancelled: ["Cancelled", 'b-bad'], expired: ["Expired", 'b-bad'] };
export const J_ST = { new: ["New", 'b-gold'], contacted: ["Contacted", 'b-new'], accepted: ["Accepted", 'b-ok'], rejected: ["Not accepted", 'b-bad'] };
export const PROG = { grant: ["Support or funding", 'bank'], training: ["Training and advice", 'users'], discount: ["Discount for stores", 'gift'], event: ["Exhibition or event", 'flag'], service: ["Free service", 'spark'] };
export const G_ST = { review: ["With the Souq team", 'b-gold'], live: ["Visible to stores", 'b-ok'], rejected: ["Needs changes", 'b-bad'], closed: ["Closed", 'b-new'] };
export const SUP_CATS = ["Packaging", "Raw materials", "Tools and equipment", "Other"];

export const pic = (url, icon, size = 48, r = 14) => `<span class="pt-pic" style="width:${size}px;height:${size}px;border-radius:${r}px">${url ? `<img src="${esc(url)}" alt="" loading="lazy">` : ic(icon, Math.round(size * .46))}</span>`;
export const stars = p => p.stars_n ? `<span class="pt-stars">${ic('star', 13)} <b class="num">${(p.stars_sum / p.stars_n).toFixed(1)}</b> <span class="muted">(${p.stars_n})</span></span>` : '';
export const empty = (t, d = '', a = '') => `<div class="card empty"><b>${t}</b>${d}${a ? `<div style="margin-top:14px">${a}</div>` : ''}</div>`;
export const kpi = (l, v, s = '', h = '') => `<${h ? `a href="${h}"` : 'div'} class="card kpi pt-kpi"><span>${l}</span><b class="num">${v}</b>${s ? `<span class="tiny muted">${s}</span>` : ''}</${h ? 'a' : 'div'}>`;

const tabSee = () => $$('.pt-tabs').forEach(p => { const b = $('.on', p); if (b) p.scrollLeft += b.getBoundingClientRect().left + b.offsetWidth / 2 - p.getBoundingClientRect().left - p.clientWidth / 2; });
export const tabsH = (L, on, attr = 't') => (setTimeout(tabSee), `<div class="scroll-x pt-tabs" role="tablist">${L.map(([k, l, c, hot]) => `<button class="chip${k === on ? ' on' : ''}" role="tab" aria-selected="${k === on}" data-${attr}="${k}">${l}${c ? `<b class="pt-n${hot ? '' : ' q'}">${c}</b>` : ''}</button>`).join('')}</div>`);
export const emChips = (sel = []) => `<div class="row wrapx" style="gap:8px">${EMIRATES.map(e => `<label class="chip" style="cursor:pointer"><input type="checkbox" data-e value="${e}" ${sel.includes(e) ? 'checked' : ''} style="accent-color:var(--g)"> ${e}</label>`).join('')}</div>`;
export const field = (id, l, v = '', a = '', hint = '') => `<div class="field"><label class="label" for="${id}">${l}</label><input class="input" id="${id}" value="${esc(v ?? '')}" ${a}>${hint ? `<span class="hint">${hint}</span>` : ''}</div>`;
export const safe = u => /^https:\/\//.test(u || '') ? u : '';
export const site = u => !u ? '' : /^https?:\/\//.test(u) ? u : 'https://' + u;
export const lineTotal = l => l.price == null ? null : Math.round(l.price * l.qty * 100) / 100;

export function fixSheet(h, done) {
  const s = sheet("Correct the amount " + h.number, `<form class="col" id="fxf" style="gap:12px" novalidate><div class="note n-info small">Recorded now <b class="num">${money(h.collected || 0)}</b>. The correction is saved in the log, and the store gets a notification.</div><div class="field"><label class="label" for="fxa">How much did the driver actually collect? (AED)</label><input class="input" id="fxa" inputmode="decimal"></div><div class="field"><label class="label" for="fxr">What’s the reason for the correction?</label><input class="input" id="fxr" maxlength="200" placeholder="E.g. the driver typed the wrong number"></div><div class="err" id="fxe" role="alert"></div><button class="btn btn-p">Correct the amount</button></form>`);
  $('#fxf', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#fxe', s.body), v = parseNum($('#fxa', s.body).value), t = $('#fxr', s.body).value.trim(); if (!(v >= 0)) return er.textContent = "Enter the amount as a number"; if (t.length < 3) return er.textContent = "Enter the reason";
    busy(e.submitter, true); const m = await done(v, t); busy(e.submitter, false); if (m) er.textContent = m; else s.close();
  };
}
export function reasonSheet([title, opts, , hint], val, done) {
  const s = sheet(title, `<form class="col" id="rf" style="gap:12px" novalidate><div class="row wrapx" style="gap:6px">${opts.map(o => `<button type="button" class="chip" data-o>${o}</button>`).join('')}</div><div class="field"><label class="label" for="rt">Reason</label><input class="input" id="rt" maxlength="200" value="${esc(val || '')}">${hint ? `<span class="hint">${hint}</span>` : ''}</div><div class="err" id="re" role="alert"></div><button class="btn btn-p">Confirm</button></form>`);
  $$('[data-o]', s.body).forEach(b => b.onclick = () => $('#rt', s.body).value = b.textContent);
  $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const t = $('#rt', s.body).value.trim(); if (t.length < 3) return $('#re', s.body).textContent = "Write the reason or choose one"; busy(e.submitter, true); const ok = await done(t); busy(e.submitter, false); if (ok) s.close(); };
}
export function doneSheet(h, done) {
  const s = sheet("Order delivered", `<form class="col" id="xf" style="gap:12px" novalidate><div class="field"><label class="label" for="xa">How much did the driver collect from the customer? (AED)</label><input class="input" id="xa" inputmode="decimal" value="${h.collect}"><span class="hint">${h.collect > 0 ? `The amount due is ${h.collect} AED. If they received less or more, enter the correct amount.` : "The store wrote that there’s nothing to collect. If nothing was received, leave it at zero."}</span></div><div class="err" id="xe" role="alert"></div><button class="btn btn-p">Confirm delivery</button></form>`);
  $('#xf', s.body).onsubmit = async e => {
    e.preventDefault(); const v = parseNum($('#xa', s.body).value) ?? 0; if (!(v >= 0)) return $('#xe', s.body).textContent = "Enter the amount as a number";
    if (Math.abs(v - h.collect) > 0.009 && !await confirmBox(`The amount due is ${h.collect} AED and you entered ${v}. Are you sure?`, "Yes, this is correct")) return;
    busy(e.submitter, true); const ok = await done(v); busy(e.submitter, false); if (ok) s.close();
  };
}

export async function saveExcel(name, sheets) {
  const file = name.replace(/[\\/:*?"<>|]/g, ' ').trim();
  try {
    if (!window.XLSX) await new Promise((res, rej) => { const sc = document.createElement('script'); sc.src = 'https://cdn.jsdelivr.net/npm/xlsx@0.18.5/dist/xlsx.full.min.js'; sc.onload = res; sc.onerror = rej; document.head.appendChild(sc); });
    const X = window.XLSX, wb = X.utils.book_new(); wb.Workbook = { Views: [{ RTL: true }] };
    for (const [n, rows] of sheets) { const ws = X.utils.aoa_to_sheet(rows); ws['!cols'] = (rows[0] || []).map((_, i) => ({ wch: Math.min(40, Math.max(10, ...rows.slice(0, 200).map(r => String(r[i] ?? '').length + 2))) })); X.utils.book_append_sheet(wb, ws, n.slice(0, 31)); }
    X.writeFile(wb, file + '.xlsx');
  } catch (_) {
    const q = v => `"${String(v ?? '').replace(/^([=+\-@])(?=\D)/, "'$1").replace(/"/g, '""')}"`;
    const csv = '\ufeff' + sheets.map(([n, rows]) => [[n], ...rows].map(r => r.map(q).join(',')).join('\n')).join('\n\n');
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' })); a.download = file + '.csv'; a.click();
  }
  toast("File downloaded");
}

export const linesH = (q, price = true) => `<div class="pt-lines">${q.lines.map(l => `<div><span class="grow">${esc(l.name)}<br><span class="tiny muted">${esc(String(l.qty))} ${esc(tr(l.unit))}${price && l.price != null ? ` × ${money(l.price)}` : ''}</span></span>${price && q.total != null ? `<b class="num">${l.price == null ? "<span class=\"tiny muted\">not available</span>" : money(lineTotal(l))}</b>` : ''}</div>`).join('')}${q.total != null ? `${Number(q.delivery_fee) ? `<div><span class="grow">Delivery</span><b class="num">${money(q.delivery_fee)}</b></div>` : ''}<div class="tot"><span class="grow">Total</span><b class="num">${money(q.total)}</b></div>` : ''}</div>`;
