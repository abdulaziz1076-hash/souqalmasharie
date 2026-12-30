import { optT, sb, $, $$, esc, ic, chrome, qs, money, toast, sheet, errMsg, busy, waLink, normPhone, myOrders, me, ORDER_STATUS, FULFILL, CASE_KINDS, whenAr, dayAr, ago, stars, trackUrl, copy, confirmBox, setTitle, CONFIGURED, PUSH, RET_STATUS, myRole, planText, slotText, returnText, payNames, payChips, feeText, refsSheet, contactOf } from '../core.js?v=61';
import { gmaps } from '../map.js?v=61';

chrome({ tab: 'orders', search: false });
const app = $('#app');
let token = qs('t'), O = null, timer, KEY = null;   // KEY: مفتاح العميل من جهازه. الرابط نفسه للمشاهدة
const ref = () => KEY || token;

function lookup(msg = '') {
  setTitle('تابع طلبك');
  const m = me.get();
  app.innerHTML = `<div class="wrap" style="max-width:520px;padding-block:22px"><div class="card pad col" style="gap:14px;padding:20px">
<div><h1 class="h2">تابع طلبك</h1><p class="small muted" style="margin:4px 0 0">اكتب رقم الطلب والجوال اللي طلبت فيه.</p></div>
${msg ? `<div class="note n-bad small">${esc(msg)}</div>` : ''}
<form class="col" id="lf" novalidate>
<div class="field"><label class="label" for="on">رقم الطلب</label><input class="input" id="on" placeholder="SQ-1024" dir="ltr" style="text-align:right" required></div>
<div class="field"><label class="label" for="op">الجوال</label><input class="input" id="op" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(m.phone)}" required></div>
<button class="btn btn-p">اعرض الطلب</button></form>
<a href="/orders" class="small" style="text-align:center">طلباتي على هذا الجهاز</a></div></div>`;
  $('#lf').onsubmit = async e => {
    e.preventDefault();
    if (!$('#on').value.trim() || normPhone($('#op').value).length < 9) return toast('اكتب رقم الطلب والجوال', true);
    const b = e.submitter; busy(b, true);
    const { data, error } = await sb.rpc('find_order', { p_number: $('#on').value, p_phone: normPhone($('#op').value) });
    busy(b, false);
    if (error || !data) return toast(errMsg(error || 'order_not_found'), true);
    token = data; history.replaceState(null, '', '/track?t=' + encodeURIComponent(token)); load();
  };
}

async function load(quiet = false) {
  if (!quiet) app.innerHTML = `<div class="wrap" style="max-width:720px;padding-top:18px"><div class="sk" style="height:110px;margin-bottom:12px"></div><div class="sk" style="height:300px"></div></div>`;
  const { data, error } = await (KEY = myOrders.key(token), sb.rpc('track_order', { p_token: ref() }));
  if (error) return lookup(errMsg(error));
  O = data; O.can_act ??= true;
  // رجع من رابط شاركه المتجر على نفس الجهاز: المفتاح محفوظ عندنا برقم الطلب
  if (!O.can_act) { const k = myOrders.key(token, O.number); if (k) { KEY = k; const r2 = await sb.rpc('track_order', { p_token: k }); if (r2.data) O = { ...r2.data, can_act: r2.data.can_act ?? true }; } }
  // رابط قديم فيه المفتاح نفسه: ننقله للجهاز ونخلي الرابط للمشاهدة
  if (O.can_act && O.token && O.token !== token) { if (!KEY) KEY = token; token = O.token; history.replaceState(null, '', '/track?t=' + encodeURIComponent(token)); }
  myOrders.add({ token, ...(KEY ? { key: KEY } : {}), number: O.number, store_name: O.store.name, at: O.created_at, status: O.status });
  setTitle('طلب ' + O.number);
  LOGGED = !!(await sb.auth.getSession().catch(() => null))?.data?.session;
  render(); pushRow();
  clearTimeout(timer);
  if (['new', 'confirmed', 'preparing', 'ready', 'out'].includes(O.status) || O.case?.status === 'open') timer = setTimeout(() => load(true), 60000);
}

function stages() {
  const pick = O.fulfillment === 'pickup';
  const list = [
    ['new', 'طلب جديد', O.status === 'new' && O.proposal_status === 'pending' ? 'ينتظر ردك على التعديل' : `وصل للمتجر ${ago(O.created_at)}`],
    ['confirmed', 'مؤكد', O.due_at ? `الموعد: ${whenAr(O.due_at)}` : 'المتجر يأكد ويحدد الموعد'],
    ['preparing', 'قيد التحضير', 'المتجر يجهز طلبك'],
    ['ready', pick ? 'جاهز للاستلام' : 'جاهز', pick ? 'تقدر تستلمه من الموقع تحت' : 'نجهزه للتوصيل'],
    ...(pick ? [] : [['out', 'في الطريق', O.delivery_info?.m === 'co' ? `مع ${O.delivery_info.co || 'شركة التوصيل'}` : 'طلبك في الطريق لك']]),
    ['delivered', 'تم التسليم', O.delivered_at ? whenAr(O.delivered_at) : 'تأكد إن كل شي تمام']
  ];
  const order = list.map(x => x[0]);
  const bad = ['cancelled', 'declined', 'expired', 'no_show'].includes(O.status);
  const reached = O.status === 'out' && pick ? order.indexOf('ready') : order.indexOf(O.status);
  const lastOk = bad ? (O.status === 'no_show' ? order.indexOf('ready') : O.confirmed_at ? order.indexOf('confirmed') : 0) : reached;
  const rows = list.map(([k, t, d], i) => {
    const cls = i < lastOk || (i === lastOk && (O.status === 'delivered' || bad)) ? 'done' : i === lastOk ? 'now' : 'next';
    return `<li class="${cls}"><span class="dot">${cls === 'done' ? ic('check', 14) : ''}</span><div><b>${t}</b><span>${esc(d)}</span></div></li>`;
  });
  if (bad) rows.splice(lastOk + 1, rows.length, `<li class="bad"><span class="dot">${ic('x', 14)}</span><div><b style="color:var(--bad)">${ORDER_STATUS[O.status][0]}</b><span>${esc(O.reason || '')}</span></div></li>`);
  return `<ol class="journey">${rows.join('')}</ol>`;
}

function nudgeMsg() {
  const lines = (O.items || []).map(i => `- ${i.name_ar || i.name}${i.opt ? ' (' + i.opt + ')' : ''} × ${i.qty}`).join('\n');
  return `السلام عليكم، عندي طلب جديد في متجرك على سوق المشاريع\nرقم الطلب: ${O.number}\n${lines}\nالمجموع: ${money(Number(O.subtotal) + Number(O.fee || 0))}\n\nتفاصيل الطلب في لوحتك: ${location.origin}/dashboard/orders`;
}
// تنبيه العميل إذا تغيّر طلبه
async function pushRow() {
  const el = $('#pushT'); if (!el) return;
  const st = await PUSH.state();
  if (st === 'soon' || st === 'none' || st === 'old') return;
  el.innerHTML = `<div class="card pad row between wrapx" style="gap:8px">${st === 'on' ? `<span class="small">${ic('bell', 16)} بيوصلك تنبيه إذا تغيّر طلبك</span>`
    : st === 'install' ? `<span class="small muted" style="line-height:1.8">${ic('bell', 16)} تبي تنبيه إذا تغيّر طلبك؟ في الآيفون: زر المشاركة › إضافة إلى الشاشة الرئيسية، وافتحه من الأيقونة الجديدة، وارجع لطلبك من "طلباتي".</span>`
    : st === 'blocked' ? `<span class="small muted">${ic('bell', 16)} التنبيهات مقفلة من إعدادات المتصفح</span>`
    : `<span class="small">${ic('bell', 16)} تبي تنبيه إذا تغيّر طلبك؟</span><button class="btn btn-l btn-sm" id="pOnT">نبّهني</button>`}</div>`;
  const b = $('#pOnT'); if (b) b.onclick = async () => { busy(b, true); try { await PUSH.on(ref()); toast('بيوصلك تنبيه ✓'); } catch (e) { toast(PUSH.say(e), true); } pushRow(); };
}

let LOGGED = false;
function render() {
  const st = ORDER_STATUS[O.status];
  const bad = ['cancelled', 'declined', 'expired', 'no_show'].includes(O.status);
  const total = Number(O.subtotal) + Number(O.fee || 0);
  const pend = O.proposal_status === 'pending' && O.proposal;
  const ask = `السلام عليكم، بخصوص طلبي رقم ${O.number} من سوق المشاريع`;
  const head = bad ? 'bad' : O.status === 'delivered' ? 'ok' : '';
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px">
<div class="statusband ${head}">
  <span class="small" style="color:#CFE0D6">طلب ${esc(O.number)} · ${esc(O.store.name)}</span>
  <h1 style="font-size:22px;margin:0;color:inherit">${st[0]}</h1>
  <span class="small" style="color:#E3EEE8;line-height:1.7">${O.status === 'new' ? (!pend && O.opens_at && new Date(O.opens_at) > Date.now() ? `المتجر مسكّر الحين ويفتح ${whenAr(O.opens_at)}. المتجر يرد عليك بعدها، ومهلة الـ 24 ساعة تبدأ من وقت الفتح.` : pend ? 'المتجر اقترح تعديل وينتظر ردك أنت. رد عليه تحت عشان يكمل طلبك.' : 'ينتظر تأكيد المتجر. إذا ما رد خلال 24 ساعة ينلغي تلقائياً.') : O.due_at && !bad && O.status !== 'delivered' ? 'الموعد المتفق عليه: ' + whenAr(O.due_at) : O.status === 'delivered' ? 'نتمنى إن الطلب عجبك' : esc(O.reason || '')}${O.earliest_date && O.status === 'new' ? `<br>أقرب موعد ممكن: ${dayAr(O.earliest_date)}` : ''}</span>
</div>

${pend ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">${ic('alert', 18)} المتجر يقترح تعديل</b><p style="margin:0;line-height:1.8">${esc(O.proposal.note)}</p>${O.proposal.total != null ? `<div class="kv"><span>المنتجات بعد التعديل</span><b class="num">${money(O.proposal.total)}</b></div>${O.fulfillment === 'delivery' ? `<div class="kv"><span>التوصيل</span><span class="num">${feeText(O.fee)}</span></div>` : ''}<div class="kv tot"><span>الإجمالي الجديد</span><b class="num">${money(Number(O.proposal.total) + Number(O.fee || 0))}${O.fee == null && O.fulfillment === 'delivery' ? ' + التوصيل' : ''}</b></div>` : ''}
${O.can_act ? '<div class="g sm-2" style="gap:8px"><button class="btn btn-p" id="pAcc">أوافق على التعديل</button><button class="btn btn-l" id="pRej">ما أوافق، أبي طلبي مثل ما هو</button></div>' : O.store.whatsapp ? `<a class="btn btn-wa" href="${waLink(O.store.whatsapp, `السلام عليكم، موافق على التعديل على طلبي رقم ${O.number}${O.proposal.total != null ? `، والإجمالي الجديد ${Number(O.proposal.total) + Number(O.fee || 0)} درهم` : ''}.`)}" target="_blank" rel="noopener">${ic('wa', 18)} موافق، أبلغ المتجر على الواتساب</a>` : ''}
${O.can_cancel && O.can_act ? '<button class="link small" id="pCan" style="align-self:center;color:var(--bad)">أبي ألغي الطلب كله</button>' : ''}</div>` : ''}
${!O.can_act && !bad ? `<div class="note n-info small">${ic('lock', 14)} هذا الرابط للمشاهدة. عشان توافق أو تعدل أو تلغي، افتحه من الجهاز اللي طلبت منه، أو <a href="/login?next=${encodeURIComponent('/track?t=' + token)}"><b>ادخل بحسابك</b></a> إذا طلبت وأنت داخل.</div>` : ''}
${O.proposal_status === 'accepted' && O.proposal?.by === 'store' && !bad ? `<div class="note n-info small">${ic('check', 14)} المتجر سجّل إنك وافقت على التعديل${O.proposal.total != null ? ` (المجموع ${money(O.proposal.total)})` : ''}. إذا ما وافقت، كلمه أو افتح مشكلة.</div>` : ''}
${O.proposal_status === 'rejected' && ['new', 'confirmed', 'preparing'].includes(O.status) ? `<div class="note n-info small">${ic('alert', 14)} رفضت التعديل، وطلبك باقي مثل ما طلبته. ${O.status === 'new' ? 'المتجر بيأكده أو يعتذر عنه.' : 'المتجر يكمله لك.'}</div>` : ''}

${O.nudge && O.store.whatsapp ? `<div class="card pad col" style="gap:8px;border:2px solid var(--gold)"><b class="h3">${ic('alert', 18)} المتجر ما شاف طلبك للحين</b><p class="small muted" style="margin:0;line-height:1.8">أرسل له الطلب على الواتساب عشان ينتبه له. الرسالة جاهزة، اضغط إرسال بس.</p><a class="btn btn-wa" href="${waLink(O.store.whatsapp, nudgeMsg())}" target="_blank" rel="noopener">${ic('wa', 18)} أرسل الطلب للمتجر</a></div>` : ''}
${!bad && O.status !== 'delivered' ? '<div id="pushT"></div>' : ''}

<div class="card pad">${stages()}</div>
${O.fulfillment === 'delivery' && !bad && O.status !== 'delivered' && (O.delivery_date || O.delivery_info?.m === 'co' || O.tracking_no || O.ship) ? `<div class="card pad col" style="gap:6px"><b class="h3">${ic('truck', 18)} التوصيل</b>${O.delivery_date ? `<span>${O.status === 'new' ? 'اليوم اللي اخترته' : 'يوم التوصيل'}: <b>${dayAr(O.delivery_date)}</b>${slotText(O.delivery_info) ? ` · ${slotText(O.delivery_info)}` : ''}</span>` : ''}${O.delivery_info?.m === 'co' ? `<span>${esc(O.delivery_info.a ? planText(O.delivery_info) : 'عن طريق ' + O.delivery_info.co)}</span>` : ''}${O.tracking_no ? `<span class="row wrapx" style="gap:8px">رقم الشحنة: <b class="num" dir="ltr">${esc(O.tracking_no)}</b><button class="btn btn-l btn-sm" id="cpTr">${ic('copy', 14)} نسخ</button></span>` : ''}${O.ship?.phone ? `<span class="row wrapx" style="gap:8px"><span>السايق: <b>${esc(O.ship.driver || O.ship.co)}</b></span><a class="btn btn-l btn-sm" href="tel:+${esc(O.ship.phone)}">${ic('phone', 14)} اتصل فيه</a></span>` : ''}</div>` : ''}

${O.pickup_location ? `<div class="card pad col" style="gap:8px"><b class="h3">${ic('pin', 18)} موقع الاستلام</b>${O.pickup_location.note ? `<span class="small muted">${esc(O.pickup_location.note)}</span>` : ''}<a class="btn btn-o btn-sm" href="${gmaps(O.pickup_location.lat, O.pickup_location.lng)}" target="_blank" rel="noopener">افتح في الخرائط</a></div>` : ''}

<div class="g sm-2" style="gap:8px">
  ${(C => C ? `<a class="btn ${C.k === 'wa' ? 'btn-wa' : 'btn-o'}" href="${esc(C.h)}" target="_blank" rel="noopener" ${C.a}>${ic(C.i, 18)} كلّم المتجر${C.k === 'wa' ? '' : ' ' + C.on}</a>` : '')(contactOf(O.store, ask))}
  ${O.can_act && O.status === 'new' && O.proposal_status !== 'pending' && !(O.proposal_status === 'accepted' && O.proposal?.total != null) ? `<button class="btn btn-l" id="editO">${ic('edit', 18)} عدّل طلبك</button>` : ''}
  ${O.can_cancel && O.can_act ? '<button class="btn btn-l" id="cancel">ألغِ الطلب</button>' : ''}
  ${O.can_case ? `<button class="btn btn-l" id="caseBtn">${ic('flag', 18)} عندي مشكلة</button>` : ''}
  ${O.can_return && O.can_act ? `<button class="btn btn-l" id="retBtn">${ic('back', 18)} أبي أرجّع</button>` : ''}
  ${O.has_invoice ? `<a class="btn btn-l" href="/invoice?t=${encodeURIComponent(token)}" target="_blank" rel="noopener">${ic('download', 18)} الفاتورة</a>` : ''}
  <button class="btn btn-l" id="cpLink">${ic('link', 18)} انسخ الرابط</button>
</div>
${O.status === 'delivered' && O.return_policy ? `<p class="tiny muted" style="margin:-4px 0 0">${O.return_policy.ok ? `سياسة المتجر: الإرجاع خلال ${O.return_policy.days} ${O.return_policy.days > 2 ? 'أيام' : 'يوم'} من الاستلام، ويرجّع المبلغ خلال ${O.return_policy.refund_days} ${O.return_policy.refund_days > 2 ? 'أيام' : 'يوم'}${O.return_policy.terms ? '. ' + esc(O.return_policy.terms) : ''}.` : 'هذا المتجر ما يقبل إرجاع. إذا المنتج فيه خلل، افتح "عندي مشكلة".'}</p>` : ''}
${O.return ? (() => { const r = O.return, st = RET_STATUS[r.status]; const late = ['accepted', 'received'].includes(r.status) && r.accepted_at && (Date.now() - new Date(r.accepted_at)) / 864e5 > (O.return_policy?.refund_days || 3); return `<div class="card pad col" style="gap:8px"><div class="row between"><b class="h3">طلب الإرجاع</b><span class="badge ${st[1]}">${st[0]}</span></div>
<span class="small">${r.items.map(i => `${esc(i.name)} × ${i.qty}`).join('، ')} · <b class="num">${money(r.amount)}</b></span>
${r.status === 'requested' ? '<span class="small muted">ينتظر رد المتجر، ويوصلك إشعار.</span>' : ''}${r.status === 'accepted' ? '<span class="small">المتجر قبل. رجّع المنتج له، وبعدها يرجّع لك المبلغ.</span>' : ''}${r.reject_reason ? `<div class="note n-bad small">سبب الرفض: ${esc(r.reject_reason)}</div>` : ''}
<div class="row wrapx" style="gap:8px">${r.status === 'refunded' ? '<button class="btn btn-p btn-sm" id="retOk">وصلني المبلغ</button>' : ''}${r.status === 'rejected' || late ? '<button class="btn btn-l btn-sm" id="retEsc">ارفعها للإدارة</button>' : ''}</div></div>`; })() : ''}
${!O.can_case && !O.case && !bad && O.status !== 'delivered' ? '<p class="tiny muted" style="margin:-4px 0 0">زر "عندي مشكلة" يطلع بعد التسليم لمدة 48 ساعة، أو إذا عدى الموعد وما وصل الطلب.</p>' : ''}

${O.case ? `<div class="card pad col" style="gap:10px;border-color:#E9C98F"><div class="row between"><b class="h3">المشكلة: ${CASE_KINDS[O.case.kind]}</b><span class="badge ${O.case.status === 'resolved' || O.case.status === 'closed' ? 'b-ok' : O.case.status === 'escalated' ? 'b-bad' : 'b-gold'}">${{ open: 'تنتظر رد المتجر', replied: 'رد المتجر', escalated: 'عند الإدارة', resolved: 'انحلت', closed: 'مغلقة' }[O.case.status]}</span></div>
<p class="small" style="margin:0;white-space:pre-line">${esc(O.case.details)}</p>
${O.case.merchant_reply ? `<div class="note n-info small"><b>رد المتجر:</b> ${esc(O.case.merchant_reply)}</div>` : ''}
${O.case.outcome ? `<div class="note n-ok small"><b>النتيجة:</b> ${esc(O.case.outcome)}</div>` : ''}
${['open', 'replied'].includes(O.case.status) ? `<div class="row wrapx" style="gap:8px">${O.can_act ? '<button class="btn btn-p btn-sm" id="cRes">انحلت، شكراً</button>' : ''}${O.case.can_escalate ? '<button class="btn btn-l btn-sm" id="cEsc">ما انحلت، حولها للإدارة</button>' : '<span class="tiny muted">تقدر تحولها للإدارة بعد رد المتجر أو بعد 48 ساعة.</span>'}</div>` : ''}
<span class="tiny muted">الدفع يكون مع المتجر مباشرة، فأي استرجاع يكون منه. الإدارة تتابع وتوصي، ونوقف المتجر اللي تتكرر عليه المشاكل.</span></div>` : ''}

${O.can_review && O.can_act && !LOGGED ? `<div class="card pad col" style="gap:10px"><b class="h3">قيّم طلبك</b><p class="small muted" style="margin:0;line-height:1.8">عشان تكون التقييمات من عملاء حقيقيين، التقييم للي عنده حساب بس. بـ Google ياخذ ثواني.</p><a class="btn btn-p" href="/login?next=${encodeURIComponent('/track?t=' + token)}">ادخل وقيّم</a></div>` : ''}
${O.can_review && O.can_act && LOGGED ? `<form class="card pad col" id="rvf" style="gap:10px"><b class="h3">قيّم طلبك</b><div class="row" role="radiogroup" aria-label="التقييم" style="gap:4px">${[1, 2, 3, 4, 5].map(i => `<button type="button" class="ibtn" data-r="${i}" role="radio" aria-checked="false" aria-label="${i} من 5" style="border:0;color:#C99A12">${ic('star', 28)}</button>`).join('')}</div>
<label class="sr" for="rvc">تعليقك</label><textarea class="textarea" id="rvc" maxlength="500" placeholder="وش عجبك؟ وش ممكن يتحسن؟ (اختياري)" style="min-height:80px"></textarea>
<button class="btn btn-p">أرسل التقييم</button><span class="tiny muted">يطلع باسمك الأول بس.</span></form>` : ''}
${O.review ? `<div class="card pad col" style="gap:6px"><b class="h3">تقييمك</b>${stars(O.review.rating, 18)}${O.review.comment ? `<p class="small" style="margin:0">${esc(O.review.comment)}</p>` : ''}${O.review.reply ? `<div class="note n-info small"><b>رد المتجر:</b> ${esc(O.review.reply)}</div>` : ''}</div>` : ''}

<div class="card pad col" style="gap:4px"><b class="h3" style="margin-bottom:6px">ملخص الطلب</b>
${O.items.map(i => `<div class="kv"><span>${esc(i.name)}${i.opt ? ` (${esc(optT(i, i.opt))})` : ''} × ${i.qty}</span><span class="num">${i.price != null ? money(i.price * i.qty) : 'حسب الاتفاق'}</span></div>`).join('')}
<div class="kv"><span>${FULFILL[O.fulfillment]}</span><span class="num">${O.fulfillment === 'delivery' ? feeText(O.fee) : ''}</span></div>
<div class="kv tot"><span>الإجمالي</span><span class="num">${money(total)}${O.fee == null && O.fulfillment === 'delivery' ? ' + التوصيل' : ''}</span></div>
${O.refs_n ? `<div class="kv"><span>صور أرفقتها</span><span>${(O.refs || []).length ? `<button class="link small" id="refs">شوفها (${O.refs_n})</button>` : O.refs_n}</span></div>` : ''}
${O.proposal_status === 'accepted' ? '<span class="tiny muted">المجموع بعد التعديل اللي وافقت عليه.</span>' : ''}
<span class="tiny muted row" style="gap:4px">${ic('lock', 12)} السعر مقفول من وقت الطلب ${ago(O.created_at)}.</span>
${bad ? '' : `<div class="col" style="gap:6px;border-top:1px solid #EFEBE4;padding-top:10px;margin-top:6px"><b class="small">طرق الدفع عند المتجر</b>${payChips(O.store)}<span class="small muted" style="line-height:1.8">${payNames(O.store).length ? `${O.store.pay_note ? esc(O.store.pay_note) + '. ' : ''}تدفع للمتجر مباشرة، مو في الموقع.` : 'المتجر ما حددها للحين، اسأله قبل ما تدفع.'}</span></div>`}</div>
<details class="card pad"><summary class="h3" style="cursor:pointer">سياسة المتجر</summary>${O.store.policy_cancel ? `<p class="small" style="margin:8px 0 0"><b>الإلغاء:</b> ${esc(O.store.policy_cancel)}</p>` : ''}<p class="small" style="margin:6px 0 0"><b>الإرجاع:</b> ${esc(returnText({ policy_return: O.store.policy_return, return_ok: O.return_policy?.ok, return_days: O.return_policy?.days, refund_days: O.return_policy?.refund_days, return_terms: O.return_policy?.terms }))}</p></details>
<a href="/store/${encodeURIComponent(O.store.slug)}" class="small" style="text-align:center">اطلب مرة ثانية من ${esc(O.store.name)}</a>
</div>`;

  const act = async (fn, args, ok) => { const { error } = await sb.rpc(fn, { p_token: ref(), ...args }); if (error) return toast(errMsg(error), true); toast(ok); load(true); };
  if ($('#refs')) $('#refs').onclick = () => refsSheet(O.refs);
  if ($('#cpTr')) $('#cpTr').onclick = () => copy(O.tracking_no, 'نسخنا رقم الشحنة');
  $('#cpLink').onclick = () => copy(trackUrl(token), 'نسخنا رابط الطلب');
  const rb = $('#retBtn'); if (rb) rb.onclick = async () => {
    const R = await myRole().catch(() => null);
    if (!R) { if (await confirmBox('الإرجاع يحتاج حساب عشان نتابعه معك. تسوي حساب أو تدخل الحين؟ طلبك بينربط بحسابك بروحه.', 'دخول أو حساب جديد')) location.href = '/login?next=' + encodeURIComponent('/track?t=' + token); return; }
    const s = sheet('طلب إرجاع', `<form class="col" style="gap:12px" id="rf"><p class="small muted" style="margin:0">اختر اللي تبي ترجّعه وكميته. المبلغ ينحسب من السعر المتفق عليه، وما يزيد عن اللي دفعته.</p>${O.items.map((i, k) => `<div class="row between" style="gap:8px"><span class="small grow">${esc(i.name)}${i.opt ? ' (' + esc(optT(i, i.opt)) + ')' : ''}${(p => p != null ? ' · ' + money(Math.round(p * 100) / 100) : '')(O.units?.[k] ?? i.price)}</span><select class="input" data-rq="${k}" style="width:84px">${Array.from({ length: (i.qty || 1) + 1 }, (_, n) => `<option value="${n}">${n}</option>`).join('')}</select></div>`).join('')}
<div class="field"><label class="label" for="rr">السبب</label><input class="input" id="rr" maxlength="300" required placeholder="مثال: المقاس ما ناسبني"></div><div class="err" id="re"></div><button class="btn btn-p btn-block">أرسل طلب الإرجاع</button></form>`);
    $('#rf', s.body).onsubmit = async e => {
      e.preventDefault();
      const qty = O.items.map((_, k) => +$(`[data-rq="${k}"]`, s.body).value);
      if (!qty.some(x => x > 0)) return $('#re', s.body).textContent = 'اختر منتج واحد على الأقل';
      const b = e.submitter; busy(b, true);
      const { error } = await sb.rpc('request_return', { p_token: ref(), p_qty: qty, p_reason: $('#rr', s.body).value.trim() });
      busy(b, false);
      if (error) return $('#re', s.body).textContent = errMsg(error);
      s.close(); toast('وصل طلب الإرجاع للمتجر'); load(true);
    };
  };
  const ro = $('#retOk'); if (ro) ro.onclick = async () => { const { error } = await sb.rpc('return_action', { p_id: O.return.id, p_action: 'confirm' }); toast(error ? errMsg(error) : 'شكراً، خلص الإرجاع', !!error); load(true); };
  const re = $('#retEsc'); if (re) re.onclick = async () => { const note = prompt('وش المشكلة؟ (توصل للإدارة)'); if (!note) return; const { error } = await sb.rpc('return_action', { p_id: O.return.id, p_action: 'escalate', p_note: note }); toast(error ? errMsg(error) : 'وصلت للإدارة', !!error); load(true); };
  const pa = $('#pAcc'); if (pa) pa.onclick = () => act('respond_proposal', { p_accept: true }, 'وافقت على التعديل');
  const pr = $('#pRej'); if (pr) pr.onclick = async () => { if (await confirmBox('نرسل للمتجر إنك تبي الطلب مثل ما طلبته بدون تعديل. هو بعدها يأكده أو يعتذر.', 'تمام، أرسل')) act('respond_proposal', { p_accept: false }, 'وصل ردك للمتجر'); };
  const eo = $('#editO'); if (eo) eo.onclick = () => {
    const q = O.items.map(i => i.qty);
    const s = sheet('عدّل طلبك', `<div class="col" style="gap:12px"><p class="small muted" style="margin:0">تقدر تعدل قبل ما يأكد المتجر. لإضافة منتج جديد، سوّ طلب ثاني.</p>
<div class="col" style="gap:8px">${O.items.map((i, k) => `<div class="row between" style="gap:8px"><span class="grow small"><b>${esc(i.name)}</b>${i.opt ? ` <span class="muted">(${esc(optT(i, i.opt))})</span>` : ''}${i.price != null ? `<br><span class="tiny muted">${money(i.price)} للحبة</span>` : ''}</span>
<div class="qty" role="group" aria-label="كمية ${esc(i.name)}"><button type="button" data-m="${k}" aria-label="أقل">−</button><output id="eq${k}">${i.qty}</output><button type="button" data-p="${k}" aria-label="أكثر">+</button></div></div>`).join('')}</div>
<div class="field"><label class="label" for="en">ملاحظة للمتجر <span class="tiny muted" style="font-weight:400">(اختياري، تبدّل ملاحظتك القديمة)</span></label><textarea class="textarea" id="en" maxlength="300" style="min-height:70px"></textarea></div>
<div class="err" id="ee" role="alert"></div><button class="btn btn-p" id="es">احفظ التعديل</button></div>`);
    const draw = () => O.items.forEach((_, k) => { $(`#eq${k}`, s.body).textContent = q[k] || 'شيله'; });
    $$('[data-m]', s.body).forEach(b => b.onclick = () => { const k = +b.dataset.m; q[k] = Math.max(0, q[k] - 1); draw(); });
    $$('[data-p]', s.body).forEach(b => b.onclick = () => { const k = +b.dataset.p; q[k] = Math.min(50, q[k] + 1); draw(); });
    $('#es', s.body).onclick = async e => {
      if (!q.some(Boolean)) return $('#ee', s.body).textContent = 'لازم يبقى منتج واحد على الأقل. إذا ما تبي شي، ألغِ الطلب.';
      busy(e.target, true);
      const { error } = await sb.rpc('customer_edit_order', { p_token: ref(), p_qty: q, p_note: $('#en', s.body).value.trim() || null });
      busy(e.target, false); if (error) return $('#ee', s.body).textContent = errMsg(error);
      s.close(); toast('انحفظ تعديلك ووصل للمتجر'); load();
    };
  };
  const pc = $('#pCan'); if (pc) pc.onclick = () => $('#cancel')?.click();
  const c = $('#cancel'); if (c) c.onclick = () => {
    const s = sheet('إلغاء الطلب', `<form class="col" id="cf"><div class="field"><label class="label" for="cr">السبب (اختياري)</label><input class="input" id="cr" maxlength="200"></div><button class="btn btn-bad">ألغِ الطلب</button></form>`);
    $('#cf', s.body).onsubmit = e => { e.preventDefault(); s.close(); act('customer_cancel', { p_reason: $('#cr', s.body).value.trim() || null }, 'انلغى الطلب'); };
  };
  const cb = $('#caseBtn'); if (cb) cb.onclick = () => {
    const late = O.status !== 'delivered';
    const s = sheet('عندي مشكلة في الطلب', `<form class="col" id="kf">
<p class="small muted" style="margin:0">المشكلة توصل المتجر أول، وعنده 48 ساعة يرد. إذا ما انحلت تقدر تحولها للإدارة.</p>
<div class="field"><label class="label" for="kk">نوع المشكلة</label><select class="select" id="kk">${Object.entries(CASE_KINDS).filter(([k]) => late ? ['late', 'not_received', 'other'].includes(k) : k !== 'late').map(([k, l]) => `<option value="${k}">${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="kd">وش صار؟</label><textarea class="textarea" id="kd" maxlength="1000" required placeholder="اكتب التفاصيل بوضوح"></textarea><span class="hint">عندك صور؟ أرسلها للمتجر على واتساب واذكرها هني.</span></div>
<button class="btn btn-p">أرسل</button></form>`);
    $('#kf', s.body).onsubmit = async e => { e.preventDefault(); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('open_case', { p_token: ref(), p_kind: $('#kk', s.body).value, p_details: $('#kd', s.body).value }); busy(b, false); if (error) return toast(errMsg(error), true); s.close(); toast('وصلت مشكلتك للمتجر'); load(true); };
  };
  const cr = $('#cRes'); if (cr) cr.onclick = () => act('case_customer', { p_action: 'resolved' }, 'الحمدلله، انحلت');
  const ce = $('#cEsc'); if (ce) ce.onclick = () => act('case_customer', { p_action: 'escalate' }, 'حولناها للإدارة');
  const rf = $('#rvf'); if (rf) {
    let rating = 0;
    $$('[data-r]', rf).forEach(b => b.onclick = () => { rating = +b.dataset.r; $$('[data-r]', rf).forEach(x => { const on = +x.dataset.r <= rating; x.setAttribute('aria-checked', +x.dataset.r === rating); x.querySelector('svg').setAttribute('fill', on ? 'currentColor' : 'none'); }); });
    rf.onsubmit = async e => { e.preventDefault(); if (!rating) return toast('اختر عدد النجوم', true); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('submit_review', { p_token: ref(), p_rating: rating, p_comment: $('#rvc').value.trim() || null }); busy(b, false); if (error) return toast(errMsg(error), true); toast('شكراً على تقييمك'); load(true); };
  }
}

if (!CONFIGURED) lookup('الموقع غير مربوط بقاعدة البيانات');
else if (token) load(); else lookup();
