import { sb, $, $$, esc, ic, qs, money, errMsg, setTitle, localPhone, storeUrl, share, CONFIGURED, payNames, invDue, DL } from '../core.js?v=58';

const app = $('#app');
const token = qs('t'), demo = qs('demo');
const SIZES = { 58: ["58 roll", 58], 80: ["80 roll", 80], a5: ['A5', 148], a4: ['A4', 210] };
const dOnly = d => new Date(String(d).length === 10 ? d + 'T12:00:00' : d).toLocaleDateString(DL, { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'Asia/Dubai' });
const r2 = v => Math.round(v * 100) / 100;
let V, size;

async function load() {
  if (demo) {
    let d = {}; try { d = JSON.parse(sessionStorage.getItem('sq_inv_demo') || '{}'); } catch { }
    V = { number: 125, issued_at: new Date().toISOString(), items: [{ name: "First product", qty: 2, price: 45 }, { name: "Second product with a slightly longer name", opt: "Size: Large", qty: 1, price: 110 }], subtotal: 200, discount: 10, fee: 20, total: 210, paid: 210, methods: ["Cash"], status: 'issued', source: 'manual', channel: "Instagram", customer_name: "Sara Ali", tax_mode: 'none', returns: [], credit_notes: [], ...d };
    document.body.classList.add('inv-demo'); size = V.prefs?.size; return draw();
  }
  if (!CONFIGURED || !token) { app.innerHTML = "<div class=\"wrap sec\"><div class=\"card empty\"><b>The link is incomplete</b> Open the invoice from your order page or from the link the store sent you.</div></div>"; return; }
  const { data, error } = await sb.rpc('invoice_by_token', { p_token: token });
  if (error) { app.innerHTML = `<div class="wrap sec"><div class="card empty"><b>We couldn’t open the invoice</b>${esc(errMsg(error))}<div style="margin-top:12px"><a class="btn btn-l" href="/track?t=${encodeURIComponent(token)}">Open order</a></div></div></div>`; return; }
  V = data; let last = null; try { last = localStorage.getItem('sq_inv_size'); } catch { }
  size = SIZES[last] ? last : V.prefs?.size;
  await draw();
}

let QR;
async function qr(text, px) {
  try {
    if (!QR) { await new Promise((ok, no) => { const s = document.createElement('script'); s.src = '/assets/vendor/qrcode.js'; s.onload = ok; s.onerror = no; document.head.appendChild(s); }); QR = window.qrcode; }
    const q = QR(0, 'M'); q.addData(text); q.make(); const c = q.getModuleCount(); let p = '';
    for (let y = 0; y < c; y++) for (let x = 0; x < c; x++) if (q.isDark(y, x)) p += `M${x} ${y}h1v1h-1z`;
    return `<svg width="${px}" height="${px}" viewBox="-1 -1 ${c + 2} ${c + 2}" shape-rendering="crispEdges" role="img" aria-label="Code that opens the store"><path fill="#fff" d="M-1-1h${c + 2}v${c + 2}h-${c + 2}z"/><path d="${p}"/></svg>`;
  } catch { return ''; }
}
async function draw() {
  if (!SIZES[size]) size = 'a4';
  const v = V, s = v.store || {}, p = v.prefs || {}, roll = size === '58' || size === '80';
  const tax = v.tax_mode && v.tax_mode !== 'none', full = v.tax_mode === 'full', rate = Number(v.vat_rate || 0);
  const color = /^#[0-9a-f]{6}$/i.test(p.color || '') ? p.color : '#0F3D2E';
  const [r, g, b] = [1, 3, 5].map(i => parseInt(color.slice(i, i + 2), 16)), ink = (r * 299 + g * 587 + b * 114) / 1000 > 150 ? '#1b1b1b' : '#fff';
  const name = full ? "فاتورة ضريبية" : tax ? "فاتورة ضريبية مبسطة" : "فاتورة", en = full ? 'Tax Invoice' : tax ? 'Simplified Tax Invoice' : 'Invoice';
  const sumR = k => (v.returns || []).reduce((a, x) => a + Number(x[k] ?? x.amount ?? 0), 0), refunded = sumR('amount'), back = sumR('value'), due = invDue(v);
  const state = v.status === 'void' ? ["ملغاة / Void", '#A32020'] : v.status === 'error' ? ["قيد المراجعة / Under review", '#8A6510'] : due <= 0.009 ? ["مدفوعة / Paid", '#1D6B43'] : v.paid > 0 ? ["مدفوعة جزئياً / Partly paid", '#8A6510'] : ["غير مدفوعة / Unpaid", '#A32020'];
  const seller = tax ? (v.seller_name || s.name) : s.name, url = s.slug ? storeUrl(s.slug) : '';
  const contact = [s.whatsapp && localPhone(s.whatsapp), s.instagram && '@' + String(s.instagram).replace(/^@/, '')].filter(Boolean);
  const m = x => money(x), code = url && p.qr !== false ? await qr(url, roll ? (size === '58' ? 96 : 116) : 84) : '';
  const priced = i => i.price != null, line = i => i.price * i.qty;
  setTitle(`${en} ${v.number} · ${s.name || ''}`);
  const sums = [["المنتجات / Products", m(v.subtotal)], Number(v.discount) ? ["الخصم / Discount", m(-v.discount)] : 0, Number(v.fee) ? ["التوصيل / Delivery", m(v.fee)] : 0,
    tax ? ["المجموع بدون الضريبة / Total before VAT", m(v.total - v.vat_amount)] : 0, tax ? [`VAT ${rate}%`, m(v.vat_amount)] : 0].filter(Boolean);
  const after = [back ? ["قيمة المرتجع / Value of return", m(-back)] : 0, v.status === 'void' ? 0 : ["المدفوع / Paid" + (v.methods?.length ? ` (${v.methods.map(esc).join(", ")})` : ''), m(v.paid || 0)], refunded ? ["رجع للعميل / Refunded to customer", m(-refunded)] : 0, v.status !== 'void' && due > 0.009 ? ["الباقي على العميل / Customer owes", m(due), 1] : 0, v.status !== 'void' && due > 0.009 && payNames(s).length ? ["طرق الدفع / Payment methods", payNames(s).join(", ")] : 0, v.status !== 'void' && due > 0.009 && v.due_date ? ["موعد السداد / Payment due date", dOnly(v.due_date)] : 0].filter(Boolean);
  const meta = [["رقم الفاتورة / Invoice number", v.number], ["تاريخ الإصدار / Issue date", dOnly(v.issued_at)], v.supply_date && v.supply_date !== new Date(new Date(v.issued_at).getTime() + 4 * 36e5).toISOString().slice(0, 10) ? ["Sale date", dOnly(v.supply_date)] : 0,
    v.order_number ? ["رقم الطلب / Order number", v.order_number] : 0, v.source === 'manual' ? ["نقطة البيع / Point of sale", v.channel] : 0].filter(Boolean);
  const cust = v.customer_name || "عميل نقدي / Cash customer";
  const cn = v.credit_notes || [];
  const foot = `${tax ? `Prices include ${rate}% VAT. ` : ''}${v.source === 'manual' ? "A sale made directly with the store, outside the site." : "You pay the store directly."}${tax ? '' : " This is a non-tax invoice."}`;
  const plat = `<span class="i-plat">Issued by Souq Almasharie</span>`;
  const rollHtml = () => `<div class="i-c">${s.logo_url ? `<img class="i-logo" src="${esc(s.logo_url)}" alt="">` : ''}<b class="i-store">${esc(seller || '')}</b>${tax ? `<span>${esc(v.seller_address || '')}</span><span>TRN: <b>${esc(v.trn || '')}</b></span>` : s.emirate ? `<span>${esc(s.emirate)}</span>` : ''}${contact.length ? `<span dir="ltr">${contact.map(esc).join(' · ')}</span>` : ''}</div>
<div class="i-hr"></div><div class="i-c"><b class="i-t">${name}</b>${tax ? `<span dir="ltr">${en}</span>` : ''}${v.status === 'void' ? "<b class=\"i-void\">*** VOID ***</b>" : ''}</div>
<div class="i-kv">${meta.map(([a, c]) => `<div><span>${a}</span><b>${esc(c)}</b></div>`).join('')}<div><span>العميل / Customer</span><b>${esc(cust)}</b></div>${full ? `<div><span>Customer TRN</span><b>${esc(v.customer_trn)}</b></div><div><span>Title</span><b>${esc(v.customer_address || '')}</b></div>` : ''}</div>
<div class="i-hr"></div>${v.items.map((i, k) => `<div class="i-it"><b>${k + 1}. ${esc(i.name)}</b>${i.opt ? `<span>${esc(i.opt)}</span>` : ''}<div><span>${i.qty} × ${priced(i) ? m(i.price) : "Price on request"}</span><b>${priced(i) ? m(line(i)) : '—'}</b></div></div>`).join('')}
<div class="i-hr"></div><div class="i-kv">${sums.map(([a, c]) => `<div><span>${a}</span><b>${c}</b></div>`).join('')}</div><div class="i-tot"><span>الإجمالي / Total</span><b>${m(v.total)}</b></div><div class="i-kv">${after.map(([a, c, h]) => `<div ${h ? 'class="h"' : ''}><span>${a}</span><b>${c}</b></div>`).join('')}</div>
${cn.map(c => `<div class="i-kv"><div><span>Credit note ${c.number}</span><b>${m(-c.amount)}</b></div></div>`).join('')}
${v.note ? `<div class="i-hr"></div><div class="i-c"><span>${esc(v.note)}</span></div>` : ''}<div class="i-hr"></div><div class="i-c">${p.note ? `<b>${esc(p.note)}</b>` : ''}${code}${code ? "<span>امسح وافتح متجرنا / Scan to open our store</span>" : ''}<span class="i-sm">${foot}</span>${plat}</div>`;
  const pageHtml = () => `<div class="i-band"></div>
<div class="i-in"><header class="i-h"><div class="i-id">${s.logo_url ? `<img class="i-logo" src="${esc(s.logo_url)}" alt="">` : `<span class="i-logo i-ini">${esc((s.name || "?")[0])}</span>`}<div><b class="i-store">${esc(seller || '')}</b>${tax ? `<span>${esc(v.seller_address || '')}</span><span>Tax registration number (TRN): <b>${esc(v.trn || '')}</b></span>` : `<span>${esc([s.area, s.emirate].filter(Boolean).join(", "))}</span>`}${contact.length ? `<span dir="ltr">${contact.map(esc).join('  ·  ')}</span>` : ''}</div></div>
<div class="i-ttl"><b>${name}</b><span dir="ltr">${en}</span><i style="color:${state[1]};border-color:${state[1]}">${state[0]}</i></div></header>
<div class="i-meta"><div class="i-box"><small>فاتورة إلى / Invoice to</small><b>${esc(cust)}</b>${full ? `<span>${esc(v.customer_address || '')}</span><span>TRN: ${esc(v.customer_trn)}</span>` : ''}</div><div class="i-box i-kv">${meta.map(([a, c]) => `<div><span>${a}</span><b>${esc(c)}</b></div>`).join('')}</div></div>
<table class="i-tb"><thead><tr><th class="i-n">#</th><th>الصنف / Item</th><th>الكمية / Quantity</th><th>السعر / Price</th>${full ? "<th>بدون الضريبة / Before VAT</th><th>الضريبة / VAT</th>" : ''}<th>المجموع / Total</th></tr></thead><tbody>${v.items.map((i, k) => `<tr><td class="i-n">${k + 1}</td><td>${esc(i.name)}${i.opt ? `<small>${esc(i.opt)}</small>` : ''}</td><td>${i.qty}</td><td>${priced(i) ? m(i.price) : "Price on request"}</td>${full ? `<td>${m(r2(line(i) * 100 / (100 + rate)))}</td><td>${m(r2(line(i) * rate / (100 + rate)))}</td>` : ''}<td>${priced(i) ? m(line(i)) : '—'}</td></tr>`).join('')}</tbody></table>
<div class="i-end"><div class="i-note">${v.note ? `<div><small>ملاحظة / Note</small><span>${esc(v.note)}</span></div>` : ''}${cn.length ? `<div><small>${tax ? "إشعارات دائنة ضريبية / Tax credit notes" : "إشعارات دائنة / Credit notes"}</small>${cn.map(c => `<span>No. ${c.number} · ${dOnly(c.at)} · ${esc(c.reason || '')} · <b>${m(-c.amount)}</b>${tax ? ` (VAT ${m(c.vat)})` : ''}</span>`).join('')}</div>` : ''}</div>
<div class="i-sum"><div class="i-kv">${sums.map(([a, c]) => `<div><span>${a}</span><b>${c}</b></div>`).join('')}</div><div class="i-tot"><span>الإجمالي / Total</span><b>${m(v.total)}</b></div><div class="i-kv">${after.map(([a, c, h]) => `<div ${h ? 'class="h"' : ''}><span>${a}</span><b>${c}</b></div>`).join('')}</div></div></div>
<footer class="i-f">${code}<div>${p.note ? `<b>${esc(p.note)}</b>` : ''}<span class="i-sm">${foot} No signature needed.</span></div>${plat}</footer></div>`;
  app.innerHTML = `<style id="pg"></style><style>.inv{--c:${color};--ci:${ink}}</style>
<div class="noprint"><div class="row wrapx between" style="gap:8px"><div class="tabs i-sz" role="tablist" aria-label="Print size">${Object.entries(SIZES).map(([k, [l]]) => `<button data-z="${k}" aria-selected="${k === String(size)}">${l}</button>`).join('')}</div><div class="row" style="gap:8px">${v.order_token ? `<a class="btn btn-l btn-sm" href="/track?t=${encodeURIComponent(v.order_token)}">${ic('back', 15)} Order</a>` : ''}<button class="btn btn-l btn-sm" id="sh">${ic('share', 15)} Share</button><button class="btn btn-p btn-sm" id="pr">${ic('download', 15)} Print or PDF</button></div></div></div>
<article dir="rtl" lang="ar" class="inv ${roll ? 'roll r' + size : 'page ' + size}">${roll ? rollHtml() : pageHtml()}</article>`;
  page();
  $$('[data-z]').forEach(x => x.onclick = () => { size = x.dataset.z; try { localStorage.setItem('sq_inv_size', size); } catch { } draw(); });
  $('#pr').onclick = async () => { await Promise.all($$('.inv img').map(i => i.complete ? 0 : new Promise(ok => { i.onload = i.onerror = ok; }))); page(); print(); };
  $('#sh').onclick = () => share(`${en} ${v.number}`, location.href.split('#')[0], `${en} from ${s.name}`);
}

function page() {
  const el = $('.inv'), mm = SIZES[size][1], roll = el.classList.contains('roll');
  const h = roll ? Math.ceil(el.offsetHeight / (96 / 25.4)) + 6 : 0;
  $('#pg').textContent = `@page{size:${roll ? `${mm}mm ${Math.max(h, 60)}mm` : size === 'a5' ? 'A5' : 'A4'};margin:0}`;
}
load();
