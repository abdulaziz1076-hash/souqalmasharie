import { sb, $, esc, ic, qs, money, errMsg, setTitle, CONFIGURED, licBadge } from '../core.js?v=32';
// فاتورة الطلب: تطلع من رابط الطلب، والعميل أو التاجر يطبعها أو يحفظها PDF
const app = $('#app');
const token = qs('t');
async function load() {
  if (!CONFIGURED || !token) { app.innerHTML = '<div class="wrap sec"><div class="card empty"><b>الرابط ناقص</b>افتح الفاتورة من صفحة طلبك.</div></div>'; return; }
  const { data: v, error } = await sb.rpc('invoice_by_token', { p_token: token });
  if (error) { app.innerHTML = `<div class="wrap sec"><div class="card empty"><b>ما قدرنا نفتح الفاتورة</b>${esc(errMsg(error))}<div style="margin-top:12px"><a class="btn btn-l" href="/track?t=${encodeURIComponent(token)}">رجوع للطلب</a></div></div></div>`; return; }
  const tax = v.tax_mode === 'simplified';
  const docName = tax ? 'فاتورة ضريبية مبسطة' : 'فاتورة';
  setTitle(`${docName} ${v.number} · ${v.store.name}`);
  const cns = v.credit_notes || [];
  const rate = Number(v.vat_rate || 0);
  const refunded = (v.returns || []).reduce((a, r) => a + Number(r.amount || 0), 0);
  const d = new Date(v.issued_at).toLocaleDateString('ar-AE', { day: 'numeric', month: 'long', year: 'numeric' });
  app.innerHTML = `<style>
.inv{max-width:720px;margin:18px auto;background:#fff;border:1px solid var(--line);border-radius:16px;padding:22px}
.inv table{width:100%;border-collapse:collapse;font-size:14px}.inv th,.inv td{padding:8px 6px;border-bottom:1px solid #EFEAE2;text-align:start}.inv th{color:var(--mute);font-weight:700;font-size:12.5px}
.inv .tot td{font-weight:800;font-size:16px;border-bottom:0}.noprint{max-width:720px;margin:0 auto 10px;display:flex;gap:8px;justify-content:flex-end;padding:0 12px}
@media print{header,footer,nav,.botnav,.noprint{display:none!important}.inv{border:0;margin:0;padding:0}body{background:#fff}}
</style>
<div class="noprint" style="margin-top:14px"><a class="btn btn-l btn-sm" href="/track?t=${encodeURIComponent(token)}">${ic('back', 15)} الطلب</a><button class="btn btn-p btn-sm" id="pr">${ic('download', 15)} طباعة أو حفظ PDF</button></div>
<div class="inv">
  <div class="row between" style="align-items:flex-start;gap:12px;margin-bottom:14px">
    <div class="col" style="gap:4px"><b style="font-size:20px">${docName} رقم <span class="num">${v.number}</span></b>${tax ? '<span class="tiny muted" dir="ltr" style="text-align:start">Simplified Tax Invoice</span>' : ''}<span class="small muted">${d} · طلب ${esc(v.order_number)}</span>${v.status !== 'issued' ? `<span class="badge b-warn" style="align-self:flex-start">${v.status === 'void' ? 'ملغاة' : 'تحت المراجعة'}</span>` : ''}</div>
    <div class="col" style="gap:4px;align-items:flex-end;text-align:end">${v.store.logo_url ? `<img src="${esc(v.store.logo_url)}" alt="" style="width:54px;height:54px;border-radius:50%;object-fit:cover">` : ''}<b>${esc(tax ? (v.seller_name || v.store.name) : v.store.name)}</b>${tax ? `<span class="tiny">${esc(v.seller_address || '')}</span><span class="tiny">الرقم الضريبي (TRN): <b class="num">${esc(v.trn || '')}</b></span>` : `<span class="tiny muted">${esc(v.store.emirate || '')}${v.store.license_status === 'approved' ? ' · مرخص' : ''}</span>`}</div>
  </div>
  <div class="small" style="margin-bottom:10px">العميل: <b>${esc(v.customer_name || '—')}</b></div>
  <table><thead><tr><th>الصنف</th><th>الكمية</th><th>السعر</th><th>المجموع</th></tr></thead><tbody>
  ${v.items.map(i => `<tr><td>${esc(i.name)}${i.opt ? `<div class="tiny muted">${esc(i.opt)}</div>` : ''}</td><td class="num">${i.qty}</td><td class="num">${i.price != null ? money(i.price) : 'حسب الاتفاق'}</td><td class="num">${i.price != null ? money(i.price * i.qty) : '—'}</td></tr>`).join('')}
  <tr><td colspan="3">المنتجات</td><td class="num">${money(v.subtotal)}</td></tr>
  ${Number(v.fee) ? `<tr><td colspan="3">التوصيل</td><td class="num">${money(v.fee)}</td></tr>` : ''}
  ${tax ? `<tr><td colspan="3">المجموع بدون الضريبة</td><td class="num">${money(Number(v.total) - Number(v.vat_amount))}</td></tr><tr><td colspan="3">ضريبة القيمة المضافة ${rate}%</td><td class="num">${money(v.vat_amount)}</td></tr>` : ''}
  <tr class="tot"><td colspan="3">الإجمالي${tax ? ' شامل الضريبة' : ''}</td><td class="num">${money(v.total)}</td></tr>
  ${refunded ? `<tr><td colspan="3">مرتجع (رجع للعميل)</td><td class="num">−${money(refunded)}</td></tr><tr class="tot"><td colspan="3">الصافي</td><td class="num">${money(v.total - refunded)}</td></tr>` : ''}
  <tr><td colspan="3">المدفوع</td><td class="num">${money(v.paid || 0)}</td></tr>
  ${Number(v.total) - Number(v.paid || 0) > 0.009 ? `<tr class="tot"><td colspan="3">الباقي على العميل</td><td class="num">${money(Number(v.total) - Number(v.paid || 0))}</td></tr>` : ''}
  </tbody></table>
  ${cns.length ? `<div style="margin-top:18px"><b>${tax ? 'إشعارات دائنة ضريبية' : 'إشعارات دائنة'}</b><table style="margin-top:6px"><thead><tr><th>الرقم</th><th>التاريخ</th><th>السبب</th>${tax ? '<th>بدون الضريبة</th><th>الضريبة</th>' : ''}<th>المبلغ</th></tr></thead><tbody>${cns.map(c => `<tr><td class="num">${c.number}</td><td class="num">${new Date(c.at).toLocaleDateString('ar-AE')}</td><td class="small">${esc(c.reason || '')}</td>${tax ? `<td class="num">${money(Number(c.amount) - Number(c.vat))}</td><td class="num">${money(c.vat)}</td>` : ''}<td class="num">${money(c.amount)}</td></tr>`).join('')}</tbody></table></div>` : ''}
  <p class="tiny muted" style="margin:16px 0 0;line-height:1.8">${tax ? `الأسعار شاملة ضريبة القيمة المضافة ${rate}%. التاجر مسؤول عن الإقرار الضريبي وتوريد الضريبة. ` : ''}الدفع يكون مع التاجر مباشرة. هذي فاتورة إلكترونية من سوق المشاريع وما تحتاج توقيع${tax ? '.' : '، وهي مو فاتورة ضريبية.'}</p>
</div>`;
  $('#pr').onclick = () => print();
}
load();
