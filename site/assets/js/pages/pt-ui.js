// أجزاء مشتركة بين لوحات الشركاء ولوحة المتجر
import { $, $$, esc, ic, sheet, confirmBox, busy, parseNum, toast, money, EMIRATES } from '../core.js?v=60';

export const KINDS = { delivery: ['شركة توصيل', 'truck'], courier: ['مندوب مستقل', 'truck'], accountant: ['محاسب مستقل', 'chart'], supplier: ['مورد', 'box'], sponsor: ['شريك داعم', 'gift'] };
export const Q_ST = { asked: ['ينتظر السعر', 'b-gold'], offered: ['وصل العرض', 'b-new'], accepted: ['يتجهز', 'b-new'], sent: ['في الطريق', 'b-ok'], done: ['تم الاستلام', 'b-ok'], rejected: ['المورد اعتذر', 'b-bad'], declined: ['ما ناسب المتجر', 'b-bad'], cancelled: ['ملغي', 'b-bad'], expired: ['انتهت مدته', 'b-bad'] };
export const J_ST = { new: ['جديد', 'b-gold'], contacted: ['تم التواصل', 'b-new'], accepted: ['مقبول', 'b-ok'], rejected: ['ما انقبل', 'b-bad'] };
export const PROG = { grant: ['دعم أو تمويل', 'bank'], training: ['تدريب واستشارة', 'users'], discount: ['خصم للمتاجر', 'gift'], event: ['معرض أو فعالية', 'flag'], service: ['خدمة مجانية', 'spark'] };
export const G_ST = { review: ['عند الإدارة', 'b-gold'], live: ['ظاهر للمتاجر', 'b-ok'], rejected: ['يحتاج تعديل', 'b-bad'], closed: ['مغلق', 'b-new'] };
export const SUP_CATS = ['تغليف', 'مواد خام', 'أدوات ومعدات', 'أخرى'];

export const pic = (url, icon, size = 48, r = 14) => `<span class="pt-pic" style="width:${size}px;height:${size}px;border-radius:${r}px">${url ? `<img src="${esc(url)}" alt="" loading="lazy">` : ic(icon, Math.round(size * .46))}</span>`;
export const stars = p => p.stars_n ? `<span class="pt-stars">${ic('star', 13)} <b class="num">${(p.stars_sum / p.stars_n).toFixed(1)}</b> <span class="muted">(${p.stars_n})</span></span>` : '';
export const empty = (t, d = '', a = '') => `<div class="card empty"><b>${t}</b>${d}${a ? `<div style="margin-top:14px">${a}</div>` : ''}</div>`;
export const kpi = (l, v, s = '', h = '') => `<${h ? `a href="${h}"` : 'div'} class="card kpi pt-kpi"><span>${l}</span><b class="num">${v}</b>${s ? `<span class="tiny muted">${s}</span>` : ''}</${h ? 'a' : 'div'}>`;
// العدد رمادي، والذهبي للي يحتاج رد. والتبويب المختار يكون ظاهر على الجوال
const tabSee = () => $$('.pt-tabs').forEach(p => { const b = $('.on', p); if (b) p.scrollLeft += b.getBoundingClientRect().left + b.offsetWidth / 2 - p.getBoundingClientRect().left - p.clientWidth / 2; });
export const tabsH = (L, on, attr = 't') => (setTimeout(tabSee), `<div class="scroll-x pt-tabs" role="tablist">${L.map(([k, l, c, hot]) => `<button class="chip${k === on ? ' on' : ''}" role="tab" aria-selected="${k === on}" data-${attr}="${k}">${l}${c ? `<b class="pt-n${hot ? '' : ' q'}">${c}</b>` : ''}</button>`).join('')}</div>`);
export const emChips = (sel = []) => `<div class="row wrapx" style="gap:8px">${EMIRATES.map(e => `<label class="chip" style="cursor:pointer"><input type="checkbox" data-e value="${e}" ${sel.includes(e) ? 'checked' : ''} style="accent-color:var(--g)"> ${e}</label>`).join('')}</div>`;
export const field = (id, l, v = '', a = '', hint = '') => `<div class="field"><label class="label" for="${id}">${l}</label><input class="input" id="${id}" value="${esc(v ?? '')}" ${a}>${hint ? `<span class="hint">${hint}</span>` : ''}</div>`;
export const safe = u => /^https:\/\//.test(u || '') ? u : '';
export const site = u => !u ? '' : /^https?:\/\//.test(u) ? u : 'https://' + u;
export const lineTotal = l => l.price == null ? null : Math.round(l.price * l.qty * 100) / 100;

// تصحيح مبلغ السايق بعد التسليم
export function fixSheet(h, done) {
  const s = sheet('تصحيح مبلغ ' + h.number, `<form class="col" id="fxf" style="gap:12px" novalidate><div class="note n-info small">مسجل الحين <b class="num">${money(h.collected || 0)}</b>. التصحيح ينحفظ في السجل، ويوصل المتجر تنبيه.</div><div class="field"><label class="label" for="fxa">كم حصّل السايق فعلاً؟ (درهم)</label><input class="input" id="fxa" inputmode="decimal"></div><div class="field"><label class="label" for="fxr">وش سبب التصحيح؟</label><input class="input" id="fxr" maxlength="200" placeholder="مثال: السايق كتب الرقم غلط"></div><div class="err" id="fxe" role="alert"></div><button class="btn btn-p">صحّح المبلغ</button></form>`);
  $('#fxf', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#fxe', s.body), v = parseNum($('#fxa', s.body).value), t = $('#fxr', s.body).value.trim(); if (!(v >= 0)) return er.textContent = 'اكتب المبلغ رقم'; if (t.length < 3) return er.textContent = 'اكتب السبب';
    busy(e.submitter, true); const m = await done(v, t); busy(e.submitter, false); if (m) er.textContent = m; else s.close();
  };
}
export function reasonSheet([title, opts, , hint], val, done) {
  const s = sheet(title, `<form class="col" id="rf" style="gap:12px" novalidate><div class="row wrapx" style="gap:6px">${opts.map(o => `<button type="button" class="chip" data-o>${o}</button>`).join('')}</div><div class="field"><label class="label" for="rt">السبب</label><input class="input" id="rt" maxlength="200" value="${esc(val || '')}">${hint ? `<span class="hint">${hint}</span>` : ''}</div><div class="err" id="re" role="alert"></div><button class="btn btn-p">أكد</button></form>`);
  $$('[data-o]', s.body).forEach(b => b.onclick = () => $('#rt', s.body).value = b.textContent);
  $('#rf', s.body).onsubmit = async e => { e.preventDefault(); const t = $('#rt', s.body).value.trim(); if (t.length < 3) return $('#re', s.body).textContent = 'اكتب السبب أو اختر واحد'; busy(e.submitter, true); const ok = await done(t); busy(e.submitter, false); if (ok) s.close(); };
}
export function doneSheet(h, done) {
  const s = sheet('تسلّم الطلب', `<form class="col" id="xf" style="gap:12px" novalidate><div class="field"><label class="label" for="xa">كم حصّل السايق من العميل؟ (درهم)</label><input class="input" id="xa" inputmode="decimal" value="${h.collect}"><span class="hint">${h.collect > 0 ? `المطلوب ${h.collect} درهم. إذا استلم أقل أو أكثر، اكتب المبلغ الصحيح.` : 'المتجر كتب إنه ما فيه تحصيل. إذا ما استلم شي، خله صفر.'}</span></div><div class="err" id="xe" role="alert"></div><button class="btn btn-p">أكد التسليم</button></form>`);
  $('#xf', s.body).onsubmit = async e => {
    e.preventDefault(); const v = parseNum($('#xa', s.body).value) ?? 0; if (!(v >= 0)) return $('#xe', s.body).textContent = 'اكتب المبلغ رقم';
    if (Math.abs(v - h.collect) > 0.009 && !await confirmBox(`المطلوب ${h.collect} درهم وأنت كاتب ${v}. متأكد؟`, 'نعم، هذا الصحيح')) return;
    busy(e.submitter, true); const ok = await done(v); busy(e.submitter, false); if (ok) s.close();
  };
}

// تنزيل Excel. إذا ما تحمّل البرنامج، ينزل أول جدول CSV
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
  toast('نزل الملف');
}

// بنود طلب السعر
export const linesH = (q, price = true) => `<div class="pt-lines">${q.lines.map(l => `<div><span class="grow">${esc(l.name)}<br><span class="tiny muted">${esc(String(l.qty))} ${esc(l.unit)}${price && l.price != null ? ` × ${money(l.price)}` : ''}</span></span>${price && q.total != null ? `<b class="num">${l.price == null ? '<span class="tiny muted">ما يتوفر</span>' : money(lineTotal(l))}</b>` : ''}</div>`).join('')}${q.total != null ? `${Number(q.delivery_fee) ? `<div><span class="grow">التوصيل</span><b class="num">${money(q.delivery_fee)}</b></div>` : ''}<div class="tot"><span class="grow">الإجمالي</span><b class="num">${money(q.total)}</b></div>` : ''}</div>`;
