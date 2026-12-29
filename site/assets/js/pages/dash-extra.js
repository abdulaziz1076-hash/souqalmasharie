// أجزاء اللوحة اللي ما تتحمل إلا وقت الحاجة: الفواتير، حركة المخزون، الموظفين، شكل الفاتورة، والإعدادات
import { sb, $, $$, esc, ic, n, money, ago, dateAr, toast, sheet, confirmBox, busy, errMsg, waLink, normPhone, copy, siteUrl, countAr, FIN_METHODS, DH, parseNum, optGroups, pricedGroup, SHIP_ST, invDue } from '../core.js?v=56';

let X; // سياق اللوحة: المتجر والصلاحيات وأدوات العرض
export const init = ctx => { X = ctx; };
const num = v => parseNum(v) ?? NaN;
const day = (d = 0) => new Date(Date.now() + 4 * 36e5 + d * 864e5).toISOString().slice(0, 10); // تاريخ الإمارات
const r2 = v => Math.round(v * 100) / 100;
export const invUrl = v => siteUrl() + 'invoice?t=' + encodeURIComponent(v.token);

// ---------- الصلاحيات ----------
export const PERMS = {
  store: [['orders', 'الطلبات', 'يأكد ويجهز ويسلم، ويشوف بيانات العميل', 'orders'], ['products', 'المنتجات والمخزون', 'يضيف ويعدل ويسجل حركة الكمية', 'box'], ['sell', 'البيع وإصدار الفواتير', 'يصدر فاتورة ويستلم مبلغها، ويشوف فواتيره بس', 'wallet'],
    ['finance', 'المالية كاملة', 'الدخل والمصاريف والسندات والإلغاء والمرتجعات', 'chart'], ['reviews', 'التقييمات والمشاكل والدعم', 'يرد على العملاء وعلى الدعم الفني', 'star'], ['store', 'إعدادات المتجر', 'بيانات المتجر والتوصيل والسياسات والمواعيد', 'settings']],
  platform: [['support', 'الدعم والبلاغات', 'التذاكر والبلاغات والتقييمات والتعليقات', 'help'], ['stores', 'المتاجر والرخص', 'مراجعة الرخص، إيقاف متجر وتشغيله، ورابط التسليم', 'store'], ['orders', 'الطلبات والمشاكل', 'يشوف الطلبات ويقرر في المشاكل المحولة', 'orders'],
    ['finance', 'المالية والمحاسبة', 'مراجعة الأخطاء والرقم الضريبي والمرتجعات', 'wallet'], ['content', 'المدونة والشركاء', 'المواضيع وطلبات الشراكة ودليل الشركاء', 'edit']],
  partner: [['ship', 'التوصيل', 'يقبل الطلبات ويحدد السايق ويسجل التسليم، ويشوف بيانات العميل', 'truck'], ['rates', 'الأسعار والاستقبال', 'يغير أسعار المناطق ويوقف الاستقبال', 'wallet'], ['money', 'الحساب مع المتاجر', 'يشوف المبالغ ويسجل التحويل', 'chart']]
};
const PRESETS = {
  store: [['بائع', ['sell']], ['مجهز طلبات', ['orders']], ['محاسب', ['finance', 'sell']], ['مدير', ['orders', 'products', 'sell', 'finance', 'reviews', 'store']]],
  platform: [['دعم فني', ['support']], ['مراجع رخص', ['stores']], ['محاسب', ['finance']], ['محتوى', ['content']]],
  partner: [['منسق توصيل', ['ship']], ['محاسب', ['money']], ['مدير', ['ship', 'rates', 'money']]],
  partner_accountant: [['محاسب مساعد', ['books']]], partner_supplier: [['مبيعات', ['quotes']], ['مدير', ['quotes', 'items']]], partner_sponsor: [['منسق', ['joins']], ['مدير', ['programs', 'joins']]]
};
PERMS.partner_accountant = [['books', 'حسابات المتاجر', 'يفتح حسابات متاجرك ويكتب الملاحظات ويراجع الشهر', 'chart']];
PERMS.partner_supplier = [['quotes', 'طلبات السعر', 'يرد على المتاجر بالأسعار ويتابع الطلبات', 'orders'], ['items', 'المنتجات', 'يضيف ويعدل قائمة منتجاتكم', 'box']];
PERMS.partner_sponsor = [['programs', 'البرامج', 'يضيف ويعدل البرامج', 'gift'], ['joins', 'المسجلين', 'يشوف المتاجر المسجلة ويرد عليها', 'store']];
let PTK = '';   // نوع الشريك
const pk = s => s === 'partner' && PTK ? 'partner_' + PTK : s;
const SST = { invited: ['ينتظر القبول', 'b-warn'], active: ['شغال', 'b-ok'], stopped: ['موقوف', 'b-bad'] };
const pName = (sc, k) => PERMS[pk(sc)].find(p => p[0] === k)?.[1] || k;
export const inviteUrl = f => siteUrl() + 'account?invite=' + f.code;

// صفحة الموظفين: نفسها للمتجر (scope=store) وللمنصة (scope=platform)
export async function staffView(scope, H, storeName, kind = '') { PTK = kind === 'delivery' ? '' : kind;
  const el = $('#view');
  let q = sb.from('staff').select('id,name,email,perms,status,code,joined_at,created_at,stopped_at').eq('scope', scope).order('id', { ascending: false });
  if (scope === 'store') q = q.eq('store_id', X.S.id);
  const [{ data, error }, { data: log }] = await Promise.all([q, scope === 'store' ? sb.from('store_log').select('who,action,ref,at').eq('store_id', X.S.id).order('id', { ascending: false }).limit(40) : { data: [] }]);
  if (error) throw error;
  const on = data.filter(f => f.status !== 'stopped'), off = data.filter(f => f.status === 'stopped');
  const again = () => staffView(scope, H, storeName, kind);
  el.innerHTML = `${H('الموظفين', 'أنت صاحب الصلاحيات كلها. تختار لكل موظف وش يشوف ووش يسوي، وتوقفه متى ما تبي', `<button class="btn btn-p" id="stN">${ic('plus', 18)} موظف جديد</button>`)}
<div class="col" style="gap:10px">${on.length ? on.map(f => `<article class="card pad col" style="gap:8px"><div class="row between wrapx" style="gap:6px"><span class="col" style="gap:2px;min-width:0"><b>${esc(f.name)}</b><span class="tiny muted" dir="ltr" style="text-align:right;word-break:break-all">${esc(f.email)}</span></span><span class="badge ${SST[f.status][1]}">${SST[f.status][0]}</span></div>
<div class="row wrapx" style="gap:6px">${f.perms.map(p => `<span class="badge b-new">${pName(scope, p)}</span>`).join('')}</div>
${f.status === 'invited' ? `<div class="note n-gold small">أرسل له رابط الدعوة. لازم يدخل بنفس الإيميل المكتوب فوق.</div>` : ''}
<div class="row wrapx" style="gap:8px">${f.status === 'invited' ? `<a class="btn btn-wa btn-sm" href="https://wa.me/?text=${encodeURIComponent(`السلام عليكم ${f.name}، هذي دعوتك للعمل في ${storeName} على سوق المشاريع. افتح الرابط وادخل بإيميلك ${f.email}:\n${inviteUrl(f)}`)}" target="_blank" rel="noopener">${ic('wa', 15)} أرسل الدعوة</a><button class="btn btn-l btn-sm" data-cl="${f.id}">${ic('copy', 15)} انسخ الرابط</button>` : ''}<button class="btn btn-l btn-sm" data-se="${f.id}">${ic('edit', 15)} الصلاحيات</button><button class="btn btn-bad btn-sm" data-ss="${f.id}">${f.status === 'invited' ? 'ألغِ الدعوة' : 'أوقفه'}</button></div></article>`).join('')
    : `<div class="card empty"><b>ما عندك موظفين</b>أضف موظف باسمه وإيميله، واختر صلاحياته، وأرسل له رابط الدعوة.</div>`}</div>
${off.length ? `<details class="card pad" style="margin-top:12px"><summary class="small"><b>الموقوفين (${off.length})</b></summary><div class="col" style="gap:6px;margin-top:8px">${off.map(f => `<div class="row between small"><span>${esc(f.name)}</span><span class="tiny muted">${f.stopped_at ? ago(f.stopped_at) : ''}</span></div>`).join('')}</div></details>` : ''}
${scope === 'store' ? `<h2 class="h3" style="margin:20px 0 8px">سجل حركة الموظفين</h2><div class="card pad col" style="gap:0">${(log || []).length ? log.map(l => `<div class="row between small" style="gap:10px;padding:9px 0;border-top:1px solid var(--line)"><span style="min-width:0"><b>${esc(l.who || '')}</b> ${esc(l.action)}${l.ref ? ` · <span class="muted">${esc(l.ref)}</span>` : ''}</span><span class="tiny muted" style="flex:none">${ago(l.at)}</span></div>`).join('') : '<span class="small muted">أي شي يسويه الموظف يطلع هني باسمه ووقته.</span>'}</div>` : ''}`;
  const get = id => data.find(f => f.id == id);
  $('#stN').onclick = () => staffSheet(scope, null, again);
  $$('[data-se]').forEach(b => b.onclick = () => staffSheet(scope, get(b.dataset.se), again));
  $$('[data-cl]').forEach(b => b.onclick = () => copy(inviteUrl(get(b.dataset.cl)), 'نسخنا رابط الدعوة'));
  $$('[data-ss]').forEach(b => b.onclick = async () => {
    const f = get(b.dataset.ss);
    if (!await confirmBox(f.status === 'invited' ? `تلغي دعوة ${f.name}؟ الرابط ما بيشتغل بعدها.` : `توقف ${f.name}؟ يطلع من اللوحة في لحظتها، وسجل حركته يبقى عندك.`, f.status === 'invited' ? 'ألغِ الدعوة' : 'أوقفه', true)) return;
    const { error } = await sb.rpc('staff_stop', { p_id: f.id }); if (error) return toast(errMsg(error), true);
    toast(f.status === 'invited' ? 'انلغت الدعوة' : 'وقفناه'); again();
  });
}
function staffSheet(scope, f, done) {
  const s = sheet(f ? 'صلاحيات ' + f.name : 'موظف جديد', `<form class="col" id="stf" style="gap:14px" novalidate>
<div class="field"><label class="label" for="sn">اسمه</label><input class="input" id="sn" maxlength="60" value="${esc(f?.name || '')}"></div>
${f ? '' : `<div class="field"><label class="label" for="se">إيميله</label><input class="input" id="se" type="email" inputmode="email" dir="ltr" maxlength="120" placeholder="name@email.com"><span class="hint">يدخل بحسابه هو وبكلمة مروره. لا تعطي أحد كلمة مرورك.</span></div>`}
<div class="field"><span class="label">وظيفته</span><div class="row wrapx" style="gap:6px">${PRESETS[pk(scope)].map(([l], i) => `<button type="button" class="chip" data-pr="${i}">${l}</button>`).join('')}</div></div>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">وش يقدر يسوي؟</legend><div class="col" style="gap:8px">${PERMS[pk(scope)].map(([k, l, d, i]) => `<label class="choice" style="align-items:center"><input type="checkbox" name="pm" value="${k}" ${f?.perms.includes(k) ? 'checked' : ''}><span style="color:var(--g)">${ic(i, 20)}</span><span class="grow col" style="gap:2px"><b style="font-size:14px">${l}</b><span class="tiny muted">${d}</span></span></label>`).join('')}</div></fieldset>
<div class="note n-info small">${scope === 'store' ? 'لك أنت بس: إضافة الموظفين، الرخصة، الرقم الضريبي، رقم واتساب المتجر، وحذف المتجر.' : scope === 'partner' ? (PTK ? '' : 'السايق ما يحتاج حساب، ترسل له رابط الطلب بس. ') + 'لك أنت بس: إضافة الموظفين وبيانات الشريك.' : 'لك أنت بس: الموظفين، النسخ الاحتياطي، السجل، حذف الحسابات، وباقات المتاجر.'}</div>
<div class="err" id="sterr"></div><button class="btn btn-p btn-block">${f ? 'احفظ الصلاحيات' : 'أضف وجهّز الدعوة'}</button></form>`);
  $$('[data-pr]', s.body).forEach(b => b.onclick = () => { const p = PRESETS[pk(scope)][b.dataset.pr][1]; $$('[name=pm]', s.body).forEach(c => c.checked = p.includes(c.value)); });
  $('#stf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter || $('#stf .btn-p', s.body); busy(b, true);
    const { error } = await sb.rpc('staff_save', { p_id: f?.id || null, p_scope: scope, p_name: $('#sn', s.body).value.trim(), p_email: f ? null : $('#se', s.body).value.trim(), p_perms: $$('[name=pm]:checked', s.body).map(c => c.value) });
    busy(b, false); if (error) return $('#sterr', s.body).textContent = errMsg(error);
    s.close(); toast(f ? 'انحفظت الصلاحيات' : 'جاهز. أرسل له الدعوة'); done();
  };
}

// ---------- قائمة الفواتير ----------
export const INV_ST = v => v.status === 'void' ? ['ملغاة', 'b-bad'] : v.status === 'error' ? ['عند الإدارة', 'b-warn'] : invDue(v) <= 0.009 ? ['مدفوعة', 'b-ok'] : v.paid > 0 ? ['مدفوعة جزئياً', 'b-gold'] : v.due_date && v.due_date < day() ? ['متأخرة', 'b-bad'] : ['غير مدفوعة', 'b-warn'];
let invF = '';
export async function finInv(box) {
  const full = X.has('finance');
  const [{ data, error }, { data: CN }] = await Promise.all([sb.rpc('store_invoices', { p_filter: invF || null, p_limit: 100, ...inSup() }), full ? sb.from('credit_notes').select('*').eq('store_id', X.S.id).order('number', { ascending: false }).limit(100) : { data: [] }]);
  if (error) throw error;
  if (!box.isConnected) return;
  const F = [['', 'الكل'], ['site', 'من الموقع'], ['manual', 'خارج الموقع'], ['due', 'ما اندفعت']];
  box.innerHTML = `<div class="row between wrapx" style="gap:8px;margin-bottom:10px"><div class="scroll-x" style="min-width:0;max-width:100%">${(full ? F : F.filter(x => x[0] !== 'site' && x[0] !== 'manual')).map(([k, l]) => `<button class="chip ${k === invF ? 'on' : ''}" data-if="${k}">${l}</button>`).join('')}</div>${full ? `<button class="btn btn-l btn-sm" id="invCsv">${ic('download', 15)} تصدير Excel للمحاسب</button>` : ''}</div>
${(CN || []).length ? `<details class="card pad" style="margin-bottom:10px"><summary class="small"><b>الإشعارات الدائنة (${CN.length})</b> · تطلع لما ترجّع مبلغ أو تنلغي فاتورة ضريبية</summary><div class="col" style="gap:6px;margin-top:8px">${CN.map(c => `<div class="row between small" style="border-top:1px dashed var(--line);padding-top:6px"><span>إشعار <span class="num">${c.number}</span> · فاتورة <span class="num">${c.invoice_number}</span> · ${dateAr(c.issued_at)}<br><span class="tiny muted">${esc(c.reason || '')}</span></span><b class="num">${money(-c.amount)}</b></div>`).join('')}</div></details>` : ''}
<div class="col" style="gap:10px">${data.length ? data.map(v => { const [st, sc] = INV_ST(v), due = invDue(v), open = v.status === 'issued'; return `<article class="card pad col" style="gap:6px"><div class="row between wrapx" style="gap:6px"><b>${v.tax_mode === 'none' ? 'فاتورة' : 'فاتورة ضريبية'} <span class="num">${v.number}</span></b><span class="badge ${sc}">${st}</span></div>
<div class="row between small" style="gap:10px"><span class="muted" style="min-width:0">${dateAr(v.issued_at)} · ${esc(v.customer_name || 'عميل')}<br>${v.source === 'site' ? `من الموقع${v.order_number ? ' · ' + esc(v.order_number) : ''}` : esc(v.channel)}${v.by_name ? ' · ' + esc(v.by_name) : ''}</span><span class="col" style="align-items:flex-end;flex:none;gap:2px"><b class="num">${money(v.total)}</b>${open && due > 0 && v.paid > 0 ? `<span class="tiny" style="color:var(--bad)">باقي ${money(due)}</span>` : ''}${v.tax_mode !== 'none' ? `<span class="tiny muted">ضريبة ${money(v.vat_amount)}</span>` : ''}</span></div>
${v.status === 'error' ? `<span class="small" style="color:#8A6510">${ic('alert', 13)} ${esc(v.error_reason || '')}</span>` : ''}${v.resolution ? `<span class="tiny muted">${v.status === 'void' && v.source === 'manual' ? 'سبب الإلغاء' : 'الإدارة'}: ${esc(v.resolution)}</span>` : ''}
<div class="row wrapx" style="gap:8px">${v.token ? `<a class="btn btn-l btn-sm" href="/invoice?t=${encodeURIComponent(v.token)}" target="_blank" rel="noopener">${ic('eye', 15)} عرض وطباعة</a>` : ''}${open && due > 0 ? `<button class="btn btn-p btn-sm" data-pay="${v.id}">استلمت المبلغ</button>${v.customer_whatsapp ? `<a class="btn btn-wa btn-sm" href="${remind(v, due)}" target="_blank" rel="noopener">${ic('wa', 15)} ذكّره</a>` : ''}` : ''}
${full && open ? `${v.source === 'site' && Number(v.delivery_fee) > 0 && v.order_number && !v.courier_paid ? `<button class="btn btn-ghost btn-sm" data-dc="${v.id}">دفعت توصيل لمندوب</button>` : ''}${v.source === 'manual' ? `<button class="btn btn-ghost btn-sm" data-vo="${v.id}">إلغاء</button>` : `<button class="btn btn-ghost btn-sm" data-ei="${v.id}">فيه خطأ</button>`}` : ''}</div></article>`; }).join('')
    : `<div class="card empty"><b>ما فيه فواتير هني</b>فاتورة طلب الموقع تطلع بروحها عند التسليم. وإذا بعت من الواتساب أو المحل، اضغط "فاتورة بدون طلب".</div>`}</div>`;
  const get = id => data.find(v => v.id == id);
  $$('[data-if]', box).forEach(b => b.onclick = () => { invF = b.dataset.if; finInv(box); });
  $$('[data-pay]', box).forEach(b => b.onclick = () => paySheet(get(b.dataset.pay)));
  $$('[data-vo]', box).forEach(b => b.onclick = () => voidSheet(get(b.dataset.vo)));
  $$('[data-ei]', box).forEach(b => b.onclick = () => X.errSheet('invoice', get(b.dataset.ei), 'الفاتورة'));
  $$('[data-dc]', box).forEach(b => b.onclick = () => { const v = get(b.dataset.dc); X.voucherSheet('payment', { order: v.order_number, amount: v.delivery_fee, cat: 'توصيل' }); });
  const cx = $('#invCsv', box); if (cx) cx.onclick = async () => {
    busy(cx, true); const { data: all } = await sb.rpc('store_invoices', { p_limit: 500, ...inSup() }); busy(cx, false);
    const D = { none: 'فاتورة غير ضريبية', simplified: 'فاتورة ضريبية مبسطة', full: 'فاتورة ضريبية' };
    const rows = [['المستند', 'الرقم', 'التاريخ', 'نقطة البيع', 'الطلب', 'العميل', 'المبلغ بدون الضريبة', 'الضريبة', 'الإجمالي', 'المدفوع', 'الباقي', 'الحالة', 'مرجع الفاتورة']]
      .concat((all || []).map(v => [D[v.tax_mode], v.number, String(v.issued_at).slice(0, 10), v.source === 'site' ? 'من الموقع' : v.channel, v.order_number || '', v.customer_name, (v.total - v.vat_amount).toFixed(2), Number(v.vat_amount).toFixed(2), v.total, v.paid, v.status === 'issued' ? invDue(v) : 0, INV_ST(v)[0], '']))
      .concat((CN || []).map(c => ['إشعار دائن', c.number, String(c.issued_at).slice(0, 10), '', '', '', (-(c.amount - c.vat_amount)).toFixed(2), (-c.vat_amount).toFixed(2), -c.amount, '', '', c.reason || '', c.invoice_number]));
    const csv = '\ufeff' + rows.map(r => r.map(x => { x = String(x ?? ''); if (/^[=+@\-]/.test(x) && isNaN(x)) x = "'" + x; return `"${x.replace(/"/g, '""')}"`; }).join(',')).join('\n');
    const a = document.createElement('a'); a.href = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' })); a.download = `فواتير-${X.S.slug}.csv`; a.click();
  };
}
const remind = (v, due) => waLink(v.customer_whatsapp, `السلام عليكم${v.customer_name ? ' ' + v.customer_name : ''}، تذكير بباقي مبلغ فاتورة ${v.number} من ${X.S.name}: ${due} درهم.${v.due_date ? ` موعد السداد ${dateAr(v.due_date)}.` : ''}\nالفاتورة: ${invUrl(v)}\nشكراً لك`);

export async function recvBox(el) {
  const { data } = await sb.rpc('store_receivables', inSup());
  if (!el || !el.isConnected) return;
  if (!data?.length) { el.innerHTML = ''; return; }
  const t = day(), late = data.filter(r => r.due_date && r.due_date < t);
  const sum = L => L.reduce((a, r) => a + Number(r.due), 0);
  el.innerHTML = `<div class="card pad col" style="gap:8px"><div class="row between"><b class="h3">فلوس لك عند العملاء</b><b class="num">${money(sum(data))}</b></div>${late.length ? `<span class="small" style="color:var(--bad)">${ic('alert', 14)} متأخر منها ${money(sum(late))} (${countAr(late.length, 'فاتورة')})</span>` : ''}
${data.slice(0, 30).map(r => `<div class="row between wrapx" style="gap:8px;padding:8px 0;border-top:1px dashed var(--line)"><span class="small" style="min-width:0">فاتورة ${r.number} · ${esc(r.customer_name || 'عميل')}<br><span class="tiny ${r.due_date && r.due_date < t ? '' : 'muted'}" ${r.due_date && r.due_date < t ? 'style="color:var(--bad)"' : ''}>${esc(r.order_number || r.channel || '')} · ${r.due_date ? (r.due_date < t ? 'تأخرت من ' : 'السداد ') + dateAr(r.due_date) : ago(r.issued_at)} · دفع ${money(r.paid)} من ${money(r.total)}</span></span><span class="row" style="gap:6px"><b class="num">${money(r.due)}</b><button class="btn btn-l btn-sm" data-rp="${r.invoice_id}">استلمت</button>${r.customer_whatsapp ? `<a class="btn btn-ghost btn-sm" aria-label="ذكّره على الواتساب" href="${remind(r, r.due)}" target="_blank" rel="noopener">${ic('wa', 15)}</a>` : ''}</span></div>`).join('')}</div>`;
  $$('[data-rp]', el).forEach(b => b.onclick = () => { const r = data.find(x => x.invoice_id == b.dataset.rp); paySheet({ ...r, id: r.invoice_id }); });
}
// حساب المتجر مع شركات التوصيل: اللي حصّله السايق ناقص أجرة التوصيل
export async function shipMoney(el) {
  if (!el || !X.has('finance')) return;
  const { data: D, error } = await sb.rpc('store_ship_money', { p_store: X.S.id });
  if (error || !D || !el.isConnected || !(D.due.length || D.settles.length)) return;
  const wait = D.settles.filter(t => t.status === 'sent'), old = D.settles.filter(t => t.status !== 'sent'), ST = { ok: ['مؤكد', 'b-ok'], disputed: ['اعترضت عليه', 'b-bad'] };
  el.innerHTML = `<div class="card pad col" style="gap:10px;margin-top:14px"><b class="h3">${ic('truck', 18)} حسابك مع شركات التوصيل</b>
${wait.map(t => `<div class="note n-gold col" style="gap:8px"><span><b>${esc(t.name)}</b> ${t.amount >= 0 ? 'تقول إنها حولت لك' : 'تقول إنها استلمت منك'} <b class="num">${money(Math.abs(t.amount))}</b> (${esc(t.method)}) عن ${esc(t.orders || '')}${t.note ? `<br><span class="small">${esc(t.note)}</span>` : ''}</span><div class="row wrapx" style="gap:8px"><button class="btn btn-p btn-sm" data-sok="${t.id}">${t.amount >= 0 ? 'وصلني المبلغ' : 'نعم، دفعته'}</button><button class="btn btn-bad btn-sm" data-sno="${t.id}">مب صحيح</button></div></div>`).join('')}
${D.due.map(d => `<div class="row between wrapx" style="gap:8px;border-top:1px dashed var(--line);padding-top:8px"><span class="small"><b>${esc(d.name)}</b><br><span class="tiny muted">${countAr(d.n, 'طلب')} من ${dateAr(d.since)}</span></span><span class="row" style="gap:8px"><b class="num" style="color:${d.net >= 0 ? 'var(--g)' : 'var(--bad)'}">${d.net >= 0 ? 'لك' : 'عليك'} ${money(Math.abs(d.net))}</b>${d.whatsapp ? `<a class="btn btn-wa btn-sm" aria-label="كلّم ${esc(d.name)}" href="${waLink(d.whatsapp, `السلام عليكم، من ${X.S.name}. بخصوص حساب التوصيل: ${d.net >= 0 ? 'لي عندكم' : 'لكم عندي'} ${Math.abs(d.net)} درهم عن ${d.n} طلبات.`)}" target="_blank" rel="noopener">${ic('wa', 15)}</a>` : ''}</span></div>`).join('')}
${old.length ? `<details><summary class="small">التسويات السابقة (${old.length})</summary><div class="col" style="gap:0;margin-top:6px">${old.map(t => `<div class="row between small" style="padding:7px 0;border-top:1px dashed var(--line)"><span>${esc(t.name)} · <span class="num">${money(Math.abs(t.amount))}</span><br><span class="tiny muted">${dateAr(t.at)} · ${esc(t.orders || '')}</span></span><span class="badge ${ST[t.status][1]}">${ST[t.status][0]}</span></div>`).join('')}</div></details>` : ''}
<span class="tiny muted">المبلغ = اللي حصّله السايق من العميل ناقص أجرة التوصيل. ما يدخل في عدّ الصندوق إلا بعد ما تأكد إنه وصلك.</span></div>`;
  const rep = async (id, ok, note, b) => { busy(b, true); const { error } = await sb.rpc('settle_reply', { p_id: +id, p_ok: ok, p_note: note }); busy(b, false); if (error) { toast(errMsg(error), true); return false; } toast(ok ? 'تأكد، ودخل في حسابك' : 'وصلهم اعتراضك'); el.innerHTML = ''; shipMoney(el); return true; };
  $$('[data-sok]', el).forEach(b => b.onclick = async () => { const t = wait.find(x => x.id == b.dataset.sok); if (await confirmBox(`تأكد إن ${money(Math.abs(t.amount))} ${t.amount >= 0 ? 'وصلتك كاملة' : 'دفعتها كاملة'}؟`, 'نعم')) rep(t.id, true, null, b); });
  $$('[data-sno]', el).forEach(b => b.onclick = () => {
    const s = sheet('وش الغلط؟', `<form class="col" id="snf" style="gap:12px" novalidate><div class="field"><label class="label" for="snt">اكتب السبب للشركة</label><input class="input" id="snt" maxlength="200" placeholder="مثال: ما وصل المبلغ، أو ناقص 20 درهم"></div><div class="err" id="sne" role="alert"></div><button class="btn btn-p">أرسل</button></form>`);
    $('#snf', s.body).onsubmit = async e => { e.preventDefault(); const v = $('#snt', s.body).value.trim(); if (v.length < 3) return $('#sne', s.body).textContent = 'اكتب السبب'; if (await rep(b.dataset.sno, false, v, e.submitter)) s.close(); };
  });
}
// إرسال الطلب لشركة توصيل: الأسعار حسب منطقة العميل
export async function shipTo(o, done, other) {
  const [{ data: L, error }, { data: prev }] = await Promise.all([sb.rpc('ship_offers', { p_order: o.id }), sb.rpc('order_paid', { p_order: o.id })]);
  if (error) return toast(errMsg(error), true);
  const total = Number(o.subtotal || 0) + Number(o.delivery_fee || 0), rest = Math.max(0, r2(total - Number(prev || 0)));
  if (!L.length) { const s = sheet('شركات التوصيل', `<div class="card empty"><b>ما فيه شركة توصل لهالمنطقة الحين</b>تقدر ترسل التفاصيل لموصّل تعرفه على الواتساب.<div style="margin-top:14px"><button class="btn btn-l" id="stO">أرسل على الواتساب</button></div></div>`); $('#stO', s.body).onclick = () => { s.close(); other(); }; return; }
  const s = sheet('أرسل لشركة توصيل', `<form class="col" id="stp" style="gap:14px" novalidate><fieldset style="border:0;margin:0;padding:0"><legend class="label">اختر الشركة</legend><div class="col" style="gap:8px">${L.map((p, i) => `<label class="choice" style="align-items:center"><input type="radio" name="sp" value="${p.id}" ${i === 0 ? 'checked' : ''}><span class="grow col" style="gap:2px"><b style="font-size:14.5px">${esc(p.name)}</b><span class="tiny muted">${[p.done ? 'سلّمت ' + countAr(p.done, 'طلب') : 'جديدة عندنا', p.return_fee > 0 ? `الرجوع ${p.return_fee} درهم` : 'الرجوع بدون رسوم', p.note].filter(Boolean).map(esc).join(' · ')}</span></span><b class="num">${money(p.price)}</b></label>`).join('')}</div></fieldset>
<span class="hint" style="margin-top:-6px">أجرة التوصيل عليك أنت، وتنخصم من المبلغ اللي يحصّله السايق.${Number(o.delivery_fee) ? ` العميل يدفع لك ${o.delivery_fee} درهم توصيل.` : ''}</span>
<div class="field"><label class="label" for="stc">كم يحصّل السايق من العميل؟ (درهم)</label><input class="input" id="stc" inputmode="decimal" value="${rest}"><span class="hint">${Number(prev) ? `العميل دفع ${prev} من قبل، والباقي ${rest}.` : 'قيمة الطلب مع التوصيل.'} إذا العميل حوّل لك المبلغ، اكتب صفر.</span></div>
<div class="field"><label class="label" for="stn">ملاحظة للسايق (اختياري)</label><input class="input" id="stn" maxlength="200" placeholder="مثال: كيكة، لا تنقلب"></div>
<div class="note n-info small">إذا قبلت الشركة، يوصلها اسم العميل وجواله وعنوانه عشان توصل له.</div><div class="err" id="ste" role="alert"></div><button class="btn btn-p">${ic('truck', 18)} أرسل الطلب</button></form>`);
  $('#stp', s.body).onsubmit = async e => {
    e.preventDefault(); const v = parseNum($('#stc', s.body).value) ?? 0, p = L.find(x => x.id == $('[name=sp]:checked', s.body)?.value), er = $('#ste', s.body);
    if (!p) return er.textContent = 'اختر الشركة'; if (!(v >= 0)) return er.textContent = 'اكتب المبلغ رقم';
    busy(e.submitter, true); const { error } = await sb.rpc('ship_send', { p_order: o.id, p_partner: p.id, p_collect: v, p_price: p.price, p_note: $('#stn', s.body).value.trim() || null }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast('انرسل. أول ما ترد الشركة يوصلك تنبيه'); done();
  };
}
export const shipStrip = (h, co) => {
  const [l, c] = SHIP_ST[h.status];
  return `<div class="card col" style="padding:10px 12px;gap:6px;box-shadow:none;background:var(--cream)"><div class="row wrapx" style="gap:8px">${ic('truck', 18)}<b class="grow small">${esc(co?.name || 'شركة التوصيل')}</b><span class="badge ${c}">${l}</span></div>
<span class="tiny muted">أجرتها ${money(h.price)} · ${h.collected != null && h.status === 'delivered' ? 'حصّل السايق ' + money(h.collected) : h.collect > 0 ? 'السايق يحصّل ' + money(h.collect) : 'بدون تحصيل'}${h.driver_name ? ' · السايق ' + esc(h.driver_name) : ''}</span>${(h.fixes || []).map(x => `<span class="tiny muted">الشركة صححت المبلغ من ${money(x.from || 0)} إلى ${money(x.to)}: ${esc(x.why)}</span>`).join('')}${h.reason && ['failed', 'returned', 'rejected', 'cancelled'].includes(h.status) ? `<span class="small">${esc(h.reason)}</span>` : ''}
${['sent', 'accepted', 'picked', 'failed'].includes(h.status) ? `<div class="row wrapx" style="gap:14px">${['sent', 'accepted'].includes(h.status) ? `<button class="link small" data-shx="${h.id}">ألغِ طلب التوصيل</button>` : ''}${co?.whatsapp ? `<a class="small" href="${waLink(co.whatsapp, 'السلام عليكم، بخصوص التوصيل')}" target="_blank" rel="noopener">${ic('wa', 14)} كلّم الشركة</a>` : ''}${h.driver_phone && h.status !== 'sent' ? `<a class="small" href="tel:+${esc(h.driver_phone)}">${ic('phone', 14)} السايق</a>` : ''}</div>` : ''}</div>`;
};
export async function channelBox(el, a, b, label) {
  const { data } = await sb.rpc('sales_by_channel', { p_from: a, p_to: b, ...inSup() });
  if (!el || !el.isConnected || !data?.length) return;
  const mx = Math.max(...data.map(x => Number(x.total)), 1);
  el.innerHTML = `<div class="card pad col" style="gap:10px"><b class="h3">من وين بعت ${label}</b>${data.map(x => `<div class="col" style="gap:4px"><div class="row between small"><span>${esc(x.channel)} <span class="muted">· ${countAr(x.n, 'فاتورة')}</span></span><b class="num">${money(x.total)}</b></div><div class="bar"><span style="width:${Math.round(x.total / mx * 100)}%"></span></div></div>`).join('')}<span class="tiny muted">مجموع الفواتير الصادرة، حتى اللي ما اندفعت للحين.</span></div>`;
}

function paySheet(v) {
  const due = invDue(v);
  const s = sheet('استلمت مبلغ فاتورة ' + v.number, `<form class="col" id="pyf" style="gap:12px" novalidate><div class="row between"><span class="muted">الباقي على العميل</span><b class="num" style="font-size:20px">${money(due)}</b></div>
<div class="field"><label class="label" for="pa">كم استلمت؟ (درهم)</label><input class="input" id="pa" inputmode="decimal" value="${due}"></div>
<div class="field"><label class="label" for="pm2">طريقة الدفع</label><select class="select" id="pm2">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div>
<div class="err" id="pe"></div><button class="btn btn-p btn-block">سجّل سند القبض</button></form>`);
  $('#pyf', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { data: left, error } = await sb.rpc('pay_invoice', { p_id: v.id, p_amount: num($('#pa', s.body).value) || 0, p_method: $('#pm2', s.body).value });
    busy(b, false); if (error) return $('#pe', s.body).textContent = errMsg(error);
    s.close(); toast(left > 0.009 ? `نزل سند القبض. باقي ${money(left)}` : 'نزل سند القبض، والفاتورة مدفوعة'); X.refresh();
  };
}
function voidSheet(v) {
  const s = sheet('إلغاء فاتورة ' + v.number, `<form class="col" id="vof" style="gap:12px" novalidate><div class="note n-info small" style="line-height:1.8">الفاتورة ما تنحذف: تبقى في السجل "ملغاة"، وترجع الكمية للمخزون. إذا فيها غلط، ألغها وأصدر غيرها.</div>
<div class="field"><label class="label" for="vr">السبب</label><input class="input" id="vr" maxlength="200" placeholder="مثال: المبلغ غلط"></div>
${v.paid > 0 ? `<fieldset style="border:0;margin:0;padding:0" class="col"><legend class="label">العميل كان مسجّل إنه دفع ${money(v.paid)}. وين الفلوس؟</legend>
<label class="choice"><input type="radio" name="vm" value="refund" checked><span class="col" style="gap:2px"><b>رجّعتها للعميل</b><span class="tiny muted">ينزل سند صرف بالمبلغ</span></span></label>
<label class="choice"><input type="radio" name="vm" value="mistake"><span class="col" style="gap:2px"><b>ما دخلت أصلاً، تسجيلها كان غلط</b><span class="tiny muted">ينلغي سند القبض</span></span></label></fieldset>` : ''}
<div class="err" id="vre"></div><button class="btn btn-bad btn-block">ألغِ الفاتورة</button></form>`);
  $('#vof', s.body).onsubmit = async e => {
    e.preventDefault(); const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('void_invoice', { p_id: v.id, p_reason: $('#vr', s.body).value.trim(), p_mode: $('[name=vm]:checked', s.body)?.value || 'mistake' });
    busy(b, false); if (error) return $('#vre', s.body).textContent = errMsg(error);
    s.close(); toast('انلغت الفاتورة'); X.refresh();
  };
}

// ---------- فاتورة يدوية ----------
const CH = ['واتساب', 'انستقرام', 'تيك توك', 'المحل أو البيت', 'معرض أو سوق'];
const inSup = () => X.sup ? { p_store: X.S.id } : {}; // المشرف يشوف متجر غيره
export async function newInvoice() {
  if (X.sup) return void sheet('فاتورة بدون طلب', `<div class="col" style="gap:12px"><p style="margin:0;line-height:1.9">أنت داخل متجر <b>${esc(X.S.name)}</b> من لوحة الإدارة. الفاتورة تطلع باسم المتجر وتدخل حساباته، فيصدرها صاحبه أو موظفه من حسابه.</p><p class="small muted" style="margin:0;line-height:1.9">يلقاها عنده في مكانين: الرئيسية › "فاتورة بدون طلب"، والمالية › "فاتورة بدون طلب".</p><button class="btn btn-l" data-close>تمام</button></div>`);
  const { data: PR } = await sb.from('products').select('id,name,price,stock,option_groups').eq('store_id', X.S.id).order('sort').limit(500);
  const P = PR || [], chs = [...CH, ...(X.S.inv_prefs?.channels || [])], vat = X.S.vat_status === 'ok';
  const st = { items: [], ch: '', pay: 'full', key: crypto.randomUUID(), force: false };
  try { const l = localStorage.getItem('sq_ch'); if (chs.includes(l)) st.ch = l; } catch { }
  const s = sheet('فاتورة بدون طلب', `<form class="col" id="nif" style="gap:16px" novalidate>
<section class="col" style="gap:8px"><b class="label">وش بعت؟</b><div class="col" id="nl" style="gap:8px"></div>
<div style="position:relative"><input class="input" id="nq" placeholder="ابحث في منتجاتك، أو اكتب صنف جديد" autocomplete="off" aria-label="أضف صنف"><div class="card" id="nr" hidden style="position:absolute;inset-inline:0;top:52px;z-index:3;max-height:230px;overflow:auto;box-shadow:var(--sh)"></div></div></section>
<section class="col" style="gap:8px"><b class="label">وين صار البيع؟</b><div class="row wrapx" id="nc" style="gap:6px"></div><span class="tiny muted">طلبات الموقع فاتورتها تطلع بروحها، لا تسويها هني.</span></section>
<section class="col" style="gap:8px"><b class="label">الدفع</b><div class="tabs" role="tablist" aria-label="الدفع" id="np">${[['full', 'دفع كامل'], ['part', 'عربون'], ['none', 'ما دفع']].map(([k, l]) => `<button type="button" role="tab" data-py="${k}" aria-selected="${k === 'full'}">${l}</button>`).join('')}</div>
<div class="g sm-2" style="gap:10px"><div class="field" id="ndW" hidden><label class="label" for="nd">كم دفع؟</label><input class="input" id="nd" inputmode="decimal"></div><div class="field" id="nmW"><label class="label" for="nm">الطريقة</label><select class="select" id="nm">${FIN_METHODS.map(m => `<option>${m}</option>`).join('')}</select></div><div class="field" id="nuW" hidden><label class="label" for="nu">موعد السداد</label><input class="input" type="date" id="nu" min="${day()}" value="${day(7)}"></div></div></section>
<section class="col" style="gap:8px"><b class="label">العميل <span class="tiny muted" id="nch" style="font-weight:400">(اختياري)</span></b><div class="g sm-2" style="gap:10px"><input class="input" id="nn" maxlength="60" placeholder="الاسم" aria-label="اسم العميل"><input class="input" id="nh" inputmode="tel" maxlength="20" placeholder="05xxxxxxxx" dir="ltr" style="text-align:right" aria-label="جوال العميل"></div></section>
<details><summary class="small" style="font-weight:800;cursor:pointer">خصم، توصيل، ملاحظة${vat ? '، وعميل ضريبي' : ''}</summary><div class="col" style="gap:10px;margin-top:10px"><div class="g sm-2" style="gap:10px"><div class="field"><label class="label" for="nx">خصم (درهم)</label><input class="input" id="nx" inputmode="decimal"></div><div class="field"><label class="label" for="nf">توصيل (درهم)</label><input class="input" id="nf" inputmode="decimal"></div></div>
<div class="field"><label class="label" for="nt">تاريخ البيع</label><input class="input" type="date" id="nt" value="${day()}" min="${day(-3)}" max="${day()}"><span class="hint">تقدر ترجع 3 أيام بس. وتاريخ الإصدار يبقى اليوم.</span></div>
<div class="field"><label class="label" for="no">ملاحظة تطلع في الفاتورة</label><input class="input" id="no" maxlength="200"></div>
${vat ? `<div class="field"><label class="label" for="nv">الرقم الضريبي للعميل</label><input class="input" id="nv" inputmode="numeric" maxlength="20" dir="ltr" style="text-align:right"><span class="hint">إذا العميل شركة مسجلة في الضريبة، تطلع له فاتورة ضريبية كاملة. لازم فوق 10,000 درهم.</span></div><div class="field"><label class="label" for="na">عنوان العميل</label><input class="input" id="na" maxlength="200"></div>` : ''}</div></details>
<div class="err" id="ne"></div>
<div class="inv-foot"><div class="row between" style="margin-bottom:8px"><b>الإجمالي</b><b class="num" id="ntot" style="font-size:20px;color:var(--g)">${money(0)}</b></div><button class="btn btn-p btn-block" id="nok">أصدر الفاتورة</button></div></form>`, { wide: true });
  const B = s.body, g = q => $(q, B);
  const sub = () => st.items.reduce((a, i) => a + (num(i.price) || 0) * i.qty, 0);
  const tot = () => r2(sub() - (num(g('#nx').value) || 0) + (num(g('#nf').value) || 0));
  const total = () => { const t = tot(), p = num(g('#nd').value) || 0; g('#ntot').textContent = money(Math.max(0, t)); g('#nok').textContent = st.pay === 'full' ? 'أصدرها واستلمت المبلغ' : st.pay === 'part' ? `أصدرها${p && p < t ? ` (باقي ${money(r2(t - p))})` : ''}` : 'أصدرها غير مدفوعة'; };
  const list = () => {
    g('#nl').innerHTML = st.items.map((i, k) => `<div class="card" style="padding:10px;box-shadow:none"><div class="row between" style="gap:8px"><b class="small" style="min-width:0">${esc(i.name)}${i.opt ? ` <span class="badge b-new">${esc(i.opt)}</span>` : ''}${i.stock != null ? ` <span class="tiny muted">(عندك ${i.stock})</span>` : ''}</b><button type="button" class="ibtn" style="width:34px;height:34px;flex:none" data-del="${k}" aria-label="شيل ${esc(i.name)}">${ic('trash', 16)}</button></div>
<div class="row" style="gap:10px;margin-top:8px"><span class="row" style="gap:0;border:1px solid var(--line2);border-radius:10px"><button type="button" class="link" style="padding:9px 13px" data-q="${k}" data-d="1" aria-label="زيد">${ic('plus', 15)}</button><b class="num" style="min-width:26px;text-align:center">${i.qty}</b><button type="button" class="link" style="padding:9px 13px" data-q="${k}" data-d="-1" aria-label="نقص">${ic('minus', 15)}</button></span><span class="row grow" style="gap:6px;min-width:0"><input class="input" style="min-width:0" inputmode="decimal" data-px="${k}" value="${i.price ?? ''}" placeholder="السعر" aria-label="سعر ${esc(i.name)}"><span class="muted">${DH}</span></span></div></div>`).join('');
    $$('[data-del]', B).forEach(b => b.onclick = () => { st.items.splice(+b.dataset.del, 1); list(); });
    $$('[data-q]', B).forEach(b => b.onclick = () => { const i = st.items[+b.dataset.q]; i.qty = Math.max(1, Math.min(i.stock ?? 1000, i.qty + +b.dataset.d)); list(); });
    $$('[data-px]', B).forEach(b => b.oninput = () => { st.items[+b.dataset.px].price = b.value; total(); });
    total();
  };
  const add = i => { const e = i.id && st.items.find(x => x.id === i.id && (x.opt || '') === (i.opt || '')); if (e) e.qty = Math.min(e.stock ?? 1000, e.qty + 1); else st.items.push({ qty: 1, ...i }); g('#nq').value = ''; g('#nr').hidden = true; list(); if (i.price == null) setTimeout(() => $$('[data-px]', B).pop()?.focus(), 20); };
  const find = () => {
    // المنتج اللي له سعر لكل اختيار: كل اختيار سطر بسعره
    const all = P.flatMap(p => { const k = pricedGroup(p); if (k < 0) return [p]; const o = optGroups(p)[k]; return o.v.map(v => ({ ...p, opt: `${o.n}: ${v}`, price: Number(o.p[v]) })); });
    const q = g('#nq').value.trim(), L = all.filter(p => !q || p.name.includes(q)).slice(0, 12);
    g('#nr').innerHTML = L.map((p, ix) => `<button type="button" class="row between" data-ad="${ix}" ${p.stock === 0 ? 'disabled' : ''} style="width:100%;padding:11px 12px;border:0;border-bottom:1px solid var(--line);background:none;text-align:right;gap:8px;cursor:pointer;${p.stock === 0 ? 'opacity:.5' : ''}"><span class="small" style="min-width:0">${esc(p.name)}${p.opt ? ` <span class="muted">(${esc(p.opt)})</span>` : ''}</span><span class="tiny muted" style="flex:none">${p.stock === 0 ? 'نفدت' : p.price != null ? money(p.price) : 'بدون سعر'}</span></button>`).join('') + (q.length > 1 ? `<button type="button" data-free style="width:100%;padding:11px 12px;border:0;background:#F2F8F4;color:var(--g);font-weight:800;text-align:right;cursor:pointer">${ic('plus', 14)} أضف "${esc(q)}" كصنف جديد</button>` : '');
    g('#nr').hidden = !g('#nr').innerHTML;
    $$('[data-ad]', B).forEach(b => b.onclick = () => { const p = L[+b.dataset.ad]; add({ id: p.id, name: p.name, price: p.price, stock: p.stock, ...(p.opt ? { opt: p.opt } : {}) }); });
    const f = g('[data-free]'); if (f) f.onclick = () => add({ name: q, price: null });
  };
  g('#nq').oninput = find; g('#nq').onfocus = find; g('#nq').onkeydown = e => { if (e.key === 'Enter') { e.preventDefault(); (g('[data-ad]:not([disabled])') || g('[data-free]'))?.click(); } };
  B.addEventListener('pointerdown', e => { if (!e.target.closest('#nr,#nq')) g('#nr').hidden = true; });
  const chips = () => {
    g('#nc').innerHTML = chs.map(c => `<button type="button" class="chip ${c === st.ch ? 'on' : ''}" data-ch="${esc(c)}">${esc(c)}</button>`).join('') + `<button type="button" class="chip" id="nca">${ic('plus', 13)} مكان ثاني</button>`;
    $$('[data-ch]', B).forEach(b => b.onclick = () => { st.ch = b.dataset.ch; chips(); });
    g('#nca').onclick = () => { g('#nca').outerHTML = `<input class="input" id="nci" maxlength="30" placeholder="اسم المكان، ثم Enter" style="width:190px;min-height:38px">`; const i = g('#nci'); i.focus(); const ok = () => { const v = i.value.trim(); if (v.length > 1) { if (!chs.includes(v)) chs.push(v); st.ch = v; } chips(); }; i.onkeydown = e => { if (e.key === 'Enter') { e.preventDefault(); i.onblur = null; ok(); } }; i.onblur = ok; };
  };
  $$('[data-py]', B).forEach(b => b.onclick = () => {
    st.pay = b.dataset.py; $$('[data-py]', B).forEach(x => x.setAttribute('aria-selected', x === b));
    g('#ndW').hidden = st.pay !== 'part'; g('#nmW').hidden = st.pay === 'none'; g('#nuW').hidden = st.pay === 'full'; g('#nch').textContent = st.pay === 'full' ? '(اختياري)' : '(إجباري، عشان تذكّره بالباقي)'; total();
  });
  ['#nd', '#nx', '#nf'].forEach(q => g(q).oninput = total);
  list(); chips();
  const send = async () => {
    const er = t => { g('#ne').textContent = t; g('#ne').scrollIntoView({ block: 'center', behavior: 'smooth' }); };
    if (!st.items.length) return er('أضف صنف واحد على الأقل');
    const np = st.items.find(i => !(num(i.price) >= 0)); if (np) return er(`اكتب سعر "${np.name}"`);
    if (!st.ch) return er('اختر وين صار البيع');
    const paid = num(g('#nd').value); if (st.pay === 'part' && !(paid > 0 && paid < tot())) return er('اكتب العربون: أكثر من صفر وأقل من الإجمالي');
    const name = g('#nn').value.trim(), ph = g('#nh').value.trim();
    if (st.pay !== 'full' && (name.length < 2 || !ph)) return er('اكتب اسم العميل وجواله، لأن عليه باقي');
    er(''); const b = g('#nok'); busy(b, true);
    const { data: v, error } = await sb.rpc('create_invoice', { p_items: st.items.map(i => ({ id: i.id || null, name: i.name, qty: i.qty, price: num(i.price), ...(i.opt ? { opt: i.opt } : {}) })), p_channel: st.ch, p_pay: st.pay, p_paid: st.pay === 'part' ? paid : null, p_method: g('#nm').value, p_customer: name || null, p_phone: ph ? normPhone(ph) : null,
      p_discount: num(g('#nx').value) || 0, p_fee: num(g('#nf').value) || 0, p_note: g('#no').value.trim() || null, p_date: g('#nt').value || null, p_due: st.pay === 'full' ? null : g('#nu').value || null, p_trn: vat ? g('#nv').value.trim() || null : null, p_address: vat ? g('#na').value.trim() || null : null, p_key: st.key, p_force: st.force });
    busy(b, false);
    if (error) {
      if (/inv_dup/.test(error.message)) { if (await confirmBox('أصدرت اليوم فاتورة لنفس العميل بنفس المبلغ. متأكد إنها مب مكررة؟', 'مب مكررة، أصدرها')) { st.force = true; send(); } return; }
      return er(errMsg(error));
    }
    try { localStorage.setItem('sq_ch', st.ch); } catch { }
    if (!X.S.inv_prefs?.channels?.includes(st.ch) && !CH.includes(st.ch)) X.reload();
    s.close(); X.refresh();
    const d = sheet(`صدرت فاتورة ${v.number}`, `<div class="col" style="gap:12px;text-align:center;align-items:center"><span class="ring" style="width:60px;height:60px;background:var(--okb);color:var(--ok)">${ic('check', 30)}</span><b class="num" style="font-size:24px">${money(v.total)}</b><span class="small muted">${st.pay === 'full' ? 'ونزل سند القبض' : st.pay === 'part' ? 'نزل سند العربون، والباقي ينتظر السداد' : 'غير مدفوعة. ذكّر العميل من قائمة الفواتير'}</span>
<a class="btn btn-p btn-block" href="/invoice?t=${encodeURIComponent(v.token)}" target="_blank" rel="noopener">${ic('eye', 17)} عرض وطباعة</a>${`<a class="btn btn-wa btn-block" href="${ph ? waLink(normPhone(ph), `فاتورتك من ${X.S.name}: ${invUrl(v)}`) : 'https://wa.me/?text=' + encodeURIComponent(`فاتورتك من ${X.S.name}: ${invUrl(v)}`)}" target="_blank" rel="noopener">${ic('wa', 17)} أرسلها للعميل</a>`}<button class="btn btn-l btn-block" id="nag">${ic('plus', 17)} فاتورة ثانية</button></div>`);
    $('#nag', d.body).onclick = () => { d.close(); newInvoice(); };
  };
  g('#nif').onsubmit = e => { e.preventDefault(); send(); };
}

// ---------- حركة المخزون ----------
export function stockSheet(p, done) {
  const R = ['كمية جديدة', 'تالف أو منتهي', 'عينة أو هدية', 'جرد'];
  const s = sheet('كمية ' + p.name, `<div class="col" style="gap:14px"><div class="row between"><span class="muted">${p.stock == null ? 'المنتج بدون كمية محددة' : 'المتوفر الحين'}</span><b class="num" style="font-size:22px">${p.stock ?? '∞'}</b></div>
<form class="col" id="sf" style="gap:10px" novalidate><div class="row wrapx" style="gap:6px">${R.map((r, i) => `<button type="button" class="chip ${i ? '' : 'on'}" data-r="${r}">${r}</button>`).join('')}</div>
<div class="field"><label class="label" for="sq2" id="sl2">كم زادت؟</label><input class="input" id="sq2" inputmode="numeric"></div><div class="err" id="ser"></div><button class="btn btn-p btn-block">سجّل الحركة</button></form>
<b class="h3">آخر الحركات</b><div class="col" id="smv" style="gap:0"><span class="small muted">لحظة…</span></div></div>`);
  let r = R[0];
  $$('[data-r]', s.body).forEach(b => b.onclick = () => { r = b.dataset.r; $$('[data-r]', s.body).forEach(x => x.classList.toggle('on', x === b)); $('#sl2', s.body).textContent = r === 'كمية جديدة' ? 'كم زادت؟' : r === 'جرد' ? 'كم العدد اللي عندك فعلاً؟' : 'كم نقصت؟'; });
  $('#sf', s.body).onsubmit = async e => {
    e.preventDefault(); const v = num($('#sq2', s.body).value), b = e.submitter;
    if (!Number.isInteger(v) || v < 0) return $('#ser', s.body).textContent = 'اكتب رقم صحيح';
    const d = r === 'كمية جديدة' ? v : r === 'جرد' ? v - (p.stock || 0) : -v;
    if (!d) return $('#ser', s.body).textContent = r === 'جرد' ? 'العدد مطابق، ما يحتاج حركة' : 'اكتب الكمية';
    busy(b, true); const { error } = await sb.rpc('adjust_stock', { p_product: p.id, p_qty: d, p_reason: r }); busy(b, false);
    if (error) return $('#ser', s.body).textContent = errMsg(error);
    s.close(); toast('انسجلت الحركة'); done();
  };
  sb.from('stock_moves').select('qty,left_qty,reason,ref,at').eq('product_id', p.id).order('id', { ascending: false }).limit(30).then(({ data }) => {
    const el = $('#smv', s.body); if (!el) return;
    el.innerHTML = data?.length ? data.map(m => `<div class="row between small" style="padding:8px 0;border-top:1px solid var(--line);gap:8px"><span style="min-width:0">${esc(m.reason)}${m.ref ? ` · <span class="muted">${esc(m.ref)}</span>` : ''}<br><span class="tiny muted">${ago(m.at)} · صار ${m.left_qty}</span></span><b class="num" dir="ltr" style="color:var(${m.qty > 0 ? '--ok' : '--bad'})">${m.qty > 0 ? '+' : '−'}${Math.abs(m.qty)}</b></div>`).join('') : '<span class="small muted">ما فيه حركات للحين. كل بيع وإضافة يطلع هني.</span>';
  });
}

// ---------- شكل الفاتورة ----------
export const SIZES = [['58', 'رول 58 ملم', 'طابعة صغيرة محمولة'], ['80', 'رول 80 ملم', 'طابعة كاشير'], ['a5', 'A5', 'نص ورقة'], ['a4', 'A4', 'ورقة كاملة']];
const COLORS = ['#0F3D2E', '#1D4E89', '#6B2737', '#7A4E2D', '#5B3A8C', '#B3541E', '#0E7C86', '#222222'], CNAME = ['أخضر غامق', 'أزرق', 'عنابي', 'بني', 'بنفسجي', 'برتقالي غامق', 'فيروزي', 'أسود'];
export async function lookView(H) {
  const p = { size: 'a4', color: COLORS[0], note: '', site: true, ...(X.S.inv_prefs || {}) };
  $('#view').innerHTML = `${H('شكل الفاتورة', 'فاتورتك بهوية متجرك: شعارك ولونك وكلمتك. تنطبق على كل فواتيرك')}
<form class="g lg-2" id="lf" style="gap:14px;align-items:start"><div class="card pad col" style="gap:16px">
<fieldset style="border:0;margin:0;padding:0"><legend class="label">مقاس الطابعة</legend><div class="g sm-2" style="gap:8px">${SIZES.map(([k, l, d]) => `<label class="choice"><input type="radio" name="sz" value="${k}" ${k === p.size ? 'checked' : ''}><span class="col" style="gap:2px"><b style="font-size:14px">${l}</b><span class="tiny muted">${d}</span></span></label>`).join('')}</div><span class="hint">هذا الافتراضي، وتقدر تغيره وقت الطباعة.</span></fieldset>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">لون المتجر</legend><div class="row wrapx" style="gap:10px">${COLORS.map((c, i) => `<label style="cursor:pointer" title="${CNAME[i]}"><input type="radio" name="cl" value="${c}" class="sr" aria-label="${CNAME[i]}" ${c === p.color ? 'checked' : ''}><span class="cdot" style="background:${c}"></span></label>`).join('')}<label class="row small" style="gap:6px;cursor:pointer"><input type="color" id="cc" value="${esc(p.color)}" style="width:38px;height:38px;border:0;padding:0;background:none">لون ثاني</label></div></fieldset>
<div class="field"><label class="label" for="ln">كلمة لعميلك تحت الفاتورة</label><input class="input" id="ln" maxlength="120" placeholder="مثال: شكراً لثقتك، ننتظرك مرة ثانية" value="${esc(p.note || '')}"></div>
<label class="switch"><input type="checkbox" id="lq" ${p.qr !== false ? 'checked' : ''}><span class="tr"></span><span>QR يفتح متجرك</span></label>
<div class="err" id="oerr"></div><button class="btn btn-p">احفظ</button></div>
<div class="card" style="overflow:hidden;padding:0"><iframe id="lp" title="معاينة الفاتورة" style="width:100%;height:560px;border:0;display:block;background:#EDE8DF"></iframe></div></form>`;
  const val = () => ({ ...(X.S.inv_prefs || {}), size: $('[name=sz]:checked').value, color: $('#cc').value, note: $('#ln').value.trim(), qr: $('#lq').checked });
  const show = () => { try { sessionStorage.setItem('sq_inv_demo', JSON.stringify({ prefs: val(), store: { name: X.S.name, slug: X.S.slug, logo_url: X.S.logo_url, emirate: X.S.emirate, whatsapp: X.S.whatsapp, instagram: X.S.instagram, license_status: X.S.license_status } })); } catch { } $('#lp').src = '/invoice?demo=' + Date.now(); };
  $$('[name=cl]').forEach(r => r.onchange = () => { $('#cc').value = r.value; show(); });
  $('#cc').onchange = () => { $$('[name=cl]').forEach(r => r.checked = r.value.toLowerCase() === $('#cc').value.toLowerCase()); show(); };
  $$('[name=sz],#lq').forEach(r => r.onchange = show); $('#ln').onchange = show; show();
  $('#lf').onsubmit = async e => { e.preventDefault(); await X.saveStore(e.submitter, { inv_prefs: val() }, 'انحفظ شكل الفاتورة'); };
}

// ---------- إعدادات المتجر: كل الإعدادات في صفحة وحدة ----------
export function setupView(H, items, soon = '') {
  $('#view').innerHTML = `${H('إعدادات المتجر', 'تضبطها مرة وحدة، وترجع لها إذا تغير شي')}<div class="g sm-2 xs-1 md-3" style="gap:10px">${items.map(([k, l, i, d]) => `<a class="card pad row" href="#${k}" style="gap:12px;text-decoration:none;color:var(--ink);align-items:flex-start"><span class="ring" style="width:44px;height:44px;background:#EAF2EE;color:var(--g)">${ic(i, 21)}</span><span class="col" style="gap:3px;min-width:0"><b>${l}${k === 'partners' && soon ? ' ' + soon : ''}</b><span class="tiny muted" style="line-height:1.7">${d}</span></span></a>`).join('')}</div>`;
}
