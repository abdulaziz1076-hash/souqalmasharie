// لوحة شركة التوصيل: الطلبات، السايقين، الأسعار، والحساب مع المتاجر
import { sb, $, $$, esc, ic, money, n, ago, dateAr, dubaiDate, dayAr, whenAr, toast, sheet, confirmBox, busy, errMsg, waLink, normPhone, localPhone, copy, siteUrl, countAr, REGIONS, regionName, slotText, parseNum, SHIP_ST } from '../core.js?v=61';
import { gmaps } from '../map.js?v=61';
import { fixSheet, reasonSheet, doneSheet, kpi, empty, emChips, safe, saveExcel } from './pt-ui.js?v=61';

let X, tab = 'new', q = '', DRV = null;
const H = (...a) => X.H(...a), CUR = () => X.CUR(), has = p => X.has(p);
const drivers = async f => { if (!DRV || f) { const { data } = await sb.rpc('driver_list'); DRV = data || []; } return DRV; };
export const views = c => {
  X = c;
  return { ship: vShip, money: vMoney, drivers: vDrivers, rates: vRates,
    steps: () => [[Object.keys(X.P.rates || {}).length > 0, 'اكتب أسعار المناطق', '#rates'], [X.P.takes, 'شغّل استقبال الطلبات', '#rates'], [X.C.drivers > 0, 'أضف سايق', '#drivers']],
    alerts: () => X.C.new && has('ship') ? `<a class="lvlcard" href="#ship" style="margin-bottom:14px;background:var(--g);border-color:var(--g);color:#fff">${ic('truck', 22)}<span class="grow"><b>${countAr(X.C.new, 'طلب')} ينتظر ردكم</b><span class="small" style="display:block;color:#CFE0D6">الطلب ينلغي إذا ما رديتوا خلال 12 ساعة</span></span>${ic('fwd', 18)}</a>` : '',
    kpis: () => kpi('طلبات جارية', n(X.C.live), 'مقبولة أو في الطريق', has('ship') ? '#ship' : '') + kpi('تسلّمت هالشهر', n(X.C.month)) + kpi('أجرة هالشهر', money(X.C.earn), 'قبل التسوية مع المتاجر', has('money') ? '#money' : '') + kpi('رجعت للمتجر', n(X.C.back), 'هالشهر'),
    main: async el => { const D = X.C.days || [], mx = Math.max(1, ...D.map(x => x.n)); el.innerHTML = `<div class="card pad"><div class="row between"><b class="h3">التسليم اليومي</b><span class="tiny muted">آخر 14 يوم</span></div>${D.some(x => x.n) ? `<div class="bars" role="img" aria-label="رسم الطلبات اللي تسلمت كل يوم">${D.map(x => `<div title="${x.d}: ${x.n}"><span class="num" style="font-size:11px">${x.n || ''}</span><i style="height:${Math.round(x.n / mx * 100)}%"></i><span>${Number(x.d.slice(8))}</span></div>`).join('')}</div>` : '<p class="small muted" style="margin:10px 0 0">أول ما تسلّمون طلب يطلع هني.</p>'}</div>`; },
    how: ['المتجر يختاركم من داخل طلبه، ويشوف سعركم لمنطقة العميل.', 'تقبلون الطلب، وتختارون السايق، وترسلون له رابطه على الواتساب.', 'السايق يضغط "استلمته" و"سلّمته"، والمتجر والعميل يوصلهم التحديث.', 'من "الحساب" تحولون للمتجر اللي حصّلتوه ناقص أجرتكم، وهو يأكد.'] };
};

// ---------- الطلبات ----------
const TABS = [['new', 'جديدة'], ['live', 'جارية'], ['done', 'منتهية']];
const when = h => h.delivery_date ? `${dayAr(h.delivery_date)}${slotText(h.info) ? ' · ' + slotText(h.info) : ''}` : h.due_at ? whenAr(h.due_at) : 'حسب الاتفاق';
const drvUrl = h => siteUrl() + 'driver?k=' + h.key;
let LIST = [];
async function vShip() {
  const { data, error } = await sb.rpc('partner_ships', { p_tab: tab }); if (error) throw error;
  if (CUR() !== 'ship') return;
  LIST = data; const off = !X.P.takes || !Object.keys(X.P.rates || {}).length;
  $('#view').innerHTML = `${H('التوصيل', X.C.month ? `سلّمتوا ${countAr(X.C.month, 'طلب')} هالشهر` : 'طلبات المتاجر توصلكم هني')}
${!X.P.is_active ? '<div class="note n-bad" style="margin-bottom:14px"><b>حسابكم موقوف من الإدارة.</b> ما توصلكم طلبات جديدة. كلمونا على الواتساب.</div>' : off ? `<div class="note n-warn" style="margin-bottom:14px"><b>المتاجر ما تشوفكم للحين.</b> ${has('rates') ? '<a href="#rates"><b>اكتبوا أسعاركم وشغّلوا الاستقبال</b></a>' : 'صاحب الشركة لازم يكتب الأسعار ويشغّل الاستقبال'}.</div>` : ''}
<div class="tabs" role="tablist" style="max-width:460px;margin-bottom:14px">${TABS.map(([k, l]) => `<button role="tab" data-t="${k}" aria-selected="${k === tab}">${l}${k === 'new' && X.C.new ? ` (${X.C.new})` : k === 'live' && X.C.live ? ` (${X.C.live})` : ''}</button>`).join('')}</div>
${LIST.length > 3 || tab === 'done' && LIST.length ? `<div class="row" style="gap:8px;margin-bottom:12px"><label class="sr" for="fs">ابحث</label><input class="input" id="fs" type="search" placeholder="ابحث برقم الطلب أو المتجر أو السايق" value="${esc(q)}">${tab === 'done' ? `<button class="btn btn-l" id="xl">${ic('download', 17)} Excel</button>` : ''}</div>` : ''}
<div class="col" id="lst" style="gap:12px">${LIST.length ? LIST.map(card).join('') : `<div class="card empty"><b>${{ new: 'ما فيه طلبات جديدة', live: 'ما فيه طلبات جارية', done: 'ما فيه طلبات منتهية' }[tab]}</b>${tab === 'new' ? 'أول ما يرسل لكم متجر طلب يطلع هني.' : ''}</div>`}</div>`;
  const fs = $('#fs'); if (fs) fs.oninput = () => { q = fs.value.trim(); const s = q.toLowerCase(); $$('#lst > article').forEach((a, i) => { const h = LIST[i]; a.hidden = !!s && ![h.number, h.store.name, h.driver, h.customer?.name, regionName(h.region)].some(x => String(x || '').toLowerCase().includes(s)); }); }; if (fs && q) fs.oninput();
  const xl = $('#xl'); if (xl) xl.onclick = () => saveExcel('التوصيل ' + X.P.name, [['التوصيل', [['الطلب', 'الحالة', 'المتجر', 'المنطقة', 'السايق', 'التحصيل', 'الأجرة', 'التاريخ', 'السبب'], ...LIST.map(h => [h.number, SHIP_ST[h.status][0], h.store.name, regionName(h.region), h.driver || '', h.collected ?? '', h.status === 'returned' ? h.return_fee : h.price, dubaiDate(h.closed_at || h.sent_at), h.reason || ''])]]]);
  $$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; vShip(); });
  $$('[data-a]').forEach(b => b.onclick = () => act(LIST.find(h => h.id === b.dataset.h), b.dataset.a, b));
}
function card(h) {
  const [l, c] = h.status === 'sent' ? ['ينتظر ردكم', 'b-gold'] : SHIP_ST[h.status], s = h.store, cu = h.customer;
  const B = (a, t, k = 'btn-l') => `<button class="btn ${k}" data-a="${a}" data-h="${h.id}">${t}</button>`;
  const pick = s.lat ? gmaps(s.lat, s.lng) : '';
  const acts = { sent: `<div class="g sm-2" style="gap:8px">${B('accept', ic('check', 18) + ' نقبل الطلب', 'btn-p')}${B('reject', 'نعتذر', 'btn-bad')}</div>`,
    accepted: `${h.pending ? '<div class="note n-warn small">المتجر يعدّل الطلب وينتظر موافقة العميل. لا تستلمونه للحين، والمبلغ يمكن يتغير.</div>' : ''}${h.driver ? '' : B('driver', ic('user', 18) + ' حدد السايق', 'btn-p btn-block')}<div class="g sm-2" style="gap:8px">${h.pending ? '' : B('picked', 'استلمناه من المتجر', h.driver ? 'btn-p' : 'btn-l')}${B('reject', 'نعتذر', 'btn-bad')}</div>`,
    picked: `<div class="g sm-2" style="gap:8px">${B('delivered', ic('check', 18) + ' تسلّم', 'btn-p')}${B('failed', 'ما تسلّم', 'btn-bad')}</div>`,
    failed: `<div class="g sm-2" style="gap:8px">${B('picked', 'نحاول مرة ثانية', 'btn-p')}${B('returned', 'رجعناه للمتجر')}</div>` }[h.status] || (h.can_fix ? B('fix', ic('edit', 16) + ' المبلغ غلط؟ صحّحه', 'btn-l btn-block') : '');
  return `<article class="card ocard"><div class="oh"><b class="num" style="font-size:16px">${esc(h.number)}</b><span class="badge ${c}">${l}</span>${h.status === 'accepted' && !['ready', 'out'].includes(h.order_status) ? '<span class="badge b-warn">المتجر يجهزه</span>' : h.status === 'accepted' ? '<span class="badge b-ok">جاهز للاستلام</span>' : ''}<span class="grow"></span><span class="small muted">${ago(h.closed_at || h.sent_at)}</span></div>
<div class="ob">
<div class="kv"><span>${ic('store', 15)} من</span><span><b>${esc(s.name)}</b> · ${esc([s.area, s.emirate].filter(Boolean).join('، '))}</span></div>
<div class="kv"><span>${ic('pin', 15)} إلى</span><span><b>${esc(regionName(h.region))}</b>${cu?.area ? ' · ' + esc(cu.area) : ''}</span></div>
${['delivered', 'returned', 'rejected', 'cancelled'].includes(h.status) ? '' : `<div class="kv"><span>${ic('clock', 15)} الموعد</span><span>${esc(when(h))}</span></div>`}
<div class="kv"><span>${ic('box', 15)} القطع</span><span>${h.items.map(i => `${esc(i.name)} × ${i.qty}`).join('، ')}</span></div>
<div class="kv"><span>${ic('wallet', 15)} يحصّل السايق</span><b class="num">${h.collected != null ? money(h.collected) : h.collect > 0 ? money(h.collect) : 'ولا شي'}</b></div>
<div class="kv"><span>أجرة التوصيل</span><b class="num">${money(h.price)}</b></div>
${cu && !['delivered', 'returned'].includes(h.status) ? `<div class="kv"><span>${ic('user', 15)} العميل</span><span>${esc(cu.name || '')} · <a href="tel:+${esc(cu.phone)}" dir="ltr">${esc(localPhone(cu.phone))}</a></span></div>` : ''}
${h.note ? `<div class="note n-info small">${ic('edit', 13)} ${esc(h.note)}</div>` : ''}${h.reason ? `<div class="note ${h.status === 'failed' ? 'n-warn' : 'n-bad'} small">${esc(h.reason)}</div>` : ''}
${fixLog(h)}${h.driver && !['rejected', 'cancelled'].includes(h.status) ? `<div class="card row" style="padding:10px 12px;gap:10px;box-shadow:none;background:var(--cream)">${ic('truck', 18)}<span class="grow small">السايق: <b>${esc(h.driver)}</b></span>${h.key ? `<button class="link small" data-a="driver" data-h="${h.id}">غيّره</button><button class="btn btn-wa btn-sm" data-a="wa" data-h="${h.id}">${ic('wa', 15)} أرسل الرابط</button>` : ''}</div>` : ''}
${acts}
${cu && ['accepted', 'picked', 'failed'].includes(h.status) ? `<div class="row wrapx" style="gap:14px">${pick ? `<a class="small" href="${esc(pick)}" target="_blank" rel="noopener">${ic('pin', 14)} موقع المتجر</a>` : ''}${safe(cu.location) ? `<a class="small" href="${esc(cu.location)}" target="_blank" rel="noopener">${ic('pin', 14)} موقع العميل</a>` : ''}${s.phone ? `<a class="small" href="${waLink(s.phone, `السلام عليكم، بخصوص توصيل الطلب ${h.number}`)}" target="_blank" rel="noopener">${ic('wa', 14)} كلّم المتجر</a>` : ''}</div>` : ''}
</div></article>`;
}
const fixLog = h => (h.fixes || []).map(x => `<span class="tiny muted">تصحح المبلغ من ${money(x.from || 0)} إلى ${money(x.to)} · ${esc(x.by || '')} · ${dateAr(x.at)} · ${esc(x.why)}</span>`).join('');
const fix = (h, after) => fixSheet(h, async (v, t) => { const { error } = await sb.rpc('ship_fix', { p_id: h.id, p_amount: v, p_reason: t }); if (error) return errMsg(error); toast('تصحح المبلغ، ووصل المتجر تنبيه'); await X.reload(); after(); });
async function run(h, a, p = {}) {
  const { error } = await sb.rpc('ship_act', { p_id: h.id, p_action: a, p });
  if (error) { if (/bad_transition|not_allowed/.test(error.message)) { $$('.ovl').forEach(x => x.remove()); document.body.style.overflow = ''; vShip(); } toast(errMsg(error), true); return false; }
  await X.reload();
  return true;
}
const drvMsg = h => `${h.driver}، عندك توصيل ${h.number} من ${h.store.name} إلى ${regionName(h.region)}.\nالتفاصيل والموقع هني، واضغط بعد كل خطوة:\n${drvUrl(h)}`;
async function act(h, a, btn) {
  if (!h) return;
  if (a === 'fix') return fix(h, vShip);
  if (a === 'wa') return open(waLink(h.driver_phone, drvMsg(h)), '_blank', 'noopener');
  if (a === 'accept') { busy(btn, true); const ok = await run(h, 'accept'); busy(btn, false); if (ok) { toast('قبلتوا الطلب، ووصل المتجر تنبيه'); tab = 'live'; vShip(); } return; }
  if (a === 'picked') { if (!await confirmBox(h.status === 'failed' ? 'بتحاولون مرة ثانية؟ العميل يوصله تنبيه إن الطلب في الطريق.' : 'استلمتوا الطلب من المتجر؟ العميل يوصله تنبيه إنه في الطريق.', 'نعم')) return; busy(btn, true); const ok = await run(h, 'picked'); busy(btn, false); if (ok) vShip(); return; }
  if (a === 'driver') {
    const last = (await drivers(true)).filter(d => d.on).map(d => ({ n: d.name, p: d.phone, live: d.live }));
    const s = sheet('السايق', `<form class="col" id="df" style="gap:12px" novalidate>${last.length ? `<div class="row wrapx" style="gap:6px">${last.map((d, i) => `<button type="button" class="chip" data-d="${i}">${esc(d.n)}${d.live ? ` <span class="tiny muted">معه ${d.live}</span>` : ''}</button>`).join('')}</div>` : ''}
<div class="field"><label class="label" for="dn">اسمه</label><input class="input" id="dn" maxlength="60" value="${esc(h.driver || '')}"></div><div class="field"><label class="label" for="dp">جواله (واتساب)</label><input class="input" id="dp" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(localPhone(h.driver_phone))}"><span class="hint">نجهز له رابط فيه الموقع والمبلغ وأزرار التسليم، بدون حساب. إذا غيّرت السايق، الرابط القديم يوقف.</span></div><div class="err" id="de" role="alert"></div><button class="btn btn-p">احفظ وجهّز الرابط</button></form>`);
    $$('[data-d]', s.body).forEach(b => b.onclick = () => { const d = last[+b.dataset.d]; $('#dn', s.body).value = d.n; $('#dp', s.body).value = localPhone(d.p); });
    $('#df', s.body).onsubmit = async e => {
      e.preventDefault(); const nm = $('#dn', s.body).value.trim(), ph = normPhone($('#dp', s.body).value);
      if (nm.length < 2) return $('#de', s.body).textContent = 'اكتب اسم السايق'; if (!/^\d{11,15}$/.test(ph)) return $('#de', s.body).textContent = 'اكتب جواله صح، مثال 0501234567';
      busy(e.submitter, true); const ok = await run(h, 'driver', { name: nm, phone: ph }); busy(e.submitter, false); if (!ok) return;
if (!DRV.some(d => d.phone === ph)) sb.rpc('driver_save', { p_id: null, p_name: nm, p_phone: ph }).then(() => { });
      s.close(); await vShip(); const x = LIST.find(y => y.id === h.id); if (!x?.key) return;
      const z = sheet('رابط السايق جاهز', `<div class="col" style="gap:12px"><p class="small" style="margin:0;line-height:1.9">أرسله لـ <b>${esc(nm)}</b>. يشوف فيه موقع المتجر والعميل والمبلغ، ويضغط "استلمته" و"سلّمته"، والكل يوصله التحديث.</p><a class="btn btn-wa" href="${waLink(ph, drvMsg(x))}" target="_blank" rel="noopener">${ic('wa', 18)} أرسل له على الواتساب</a><button class="btn btn-l" id="cpd">${ic('copy', 16)} انسخ الرابط</button></div>`);
      $('#cpd', z.body).onclick = () => copy(drvUrl(x), 'نسخنا الرابط');
    };
    return;
  }
  if (a === 'delivered') return doneSheet(h, async amt => { const ok = await run(h, 'delivered', { amount: amt }); if (ok) { toast('انسجل التسليم'); vShip(); } return ok; });
  const R = { reject: ['الاعتذار عن الطلب', ['ما عندنا سايق متوفر', 'المنطقة بعيدة', 'الموعد ما يناسب'], 'اعتذرنا', 'المتجر يشوف السبب ويختار شركة ثانية.'], failed: ['ما تسلّم الطلب', ['العميل ما يرد', 'العنوان غلط', 'العميل طلب موعد ثاني', 'العميل رفض يستلم'], 'انسجل', 'يوصل المتجر على طول. بعدها تحاولون مرة ثانية أو ترجعونه.'], returned: ['رجوع الطلب للمتجر', ['العميل رفض يستلم', 'ما قدرنا نوصل للعميل'], 'انسجل الرجوع', h.return_fee > 0 ? `تنحسب رسوم الرجوع ${h.return_fee} درهم على المتجر.` : ''] }[a];
  reasonSheet(R, h.reason, async t => { const ok = await run(h, a, { text: t }); if (ok) { toast(R[2]); vShip(); } return ok; });
}
// ---------- السايقين ----------
async function vDrivers() {
  const L = await drivers(true); if (CUR() !== 'drivers') return;
  $('#view').innerHTML = `${H('السايقين', 'أداء آخر 30 يوم. السايق ما يحتاج حساب، يشتغل من رابط الطلب', `<button class="btn btn-p" id="dN">${ic('plus', 18)} سايق جديد</button>`)}
<div class="g sm-1 md-2" style="gap:12px">${L.length ? L.map(d => `<article class="card pad col" style="gap:10px${d.on ? '' : ';opacity:.65'}"><div class="row between"><span class="col" style="gap:2px"><b>${esc(d.name)}</b><a class="small" href="tel:+${esc(d.phone)}" dir="ltr" style="text-align:right">${esc(localPhone(d.phone))}</a></span><span class="badge ${d.on ? d.live ? 'b-ok' : 'b-new' : 'b-bad'}">${d.on ? d.live ? `معه ${d.live}` : 'فاضي' : 'موقوف'}</span></div>
<div class="pt-mini"><span><b class="num">${n(d.done)}</b>سلّم</span><span><b class="num">${n(d.back)}</b>رجّع</span><span><b class="num">${money(d.cash)}</b>حصّل</span></div>
<div class="row wrapx" style="gap:8px"><a class="btn btn-wa btn-sm" href="${waLink(d.phone)}" target="_blank" rel="noopener">${ic('wa', 15)} واتساب</a><button class="btn btn-l btn-sm" data-de="${d.id}">${ic('edit', 15)} عدّل</button></div></article>`).join('') : `<div style="grid-column:1/-1">${empty('ما عندك سايقين', 'أضفهم مرة وحدة، وتختار منهم مع كل طلب.')}</div>`}</div>`;
  const ed = d => {
    const s = sheet(d ? 'تعديل السايق' : 'سايق جديد', `<form class="col" id="dv" style="gap:12px" novalidate><div class="field"><label class="label" for="vn">اسمه</label><input class="input" id="vn" maxlength="60" value="${esc(d?.name || '')}"></div><div class="field"><label class="label" for="vp">جواله (واتساب)</label><input class="input" id="vp" inputmode="tel" dir="ltr" style="text-align:right" placeholder="05xxxxxxxx" value="${esc(localPhone(d?.phone))}"></div>${d ? `<label class="switch"><input type="checkbox" id="vo" ${d.on ? 'checked' : ''}><span class="tr"></span><span>يشتغل معنا</span></label>` : ''}<div class="err" id="ve" role="alert"></div><button class="btn btn-p">احفظ</button></form>`);
    $('#dv', s.body).onsubmit = async e => {
      e.preventDefault(); const nm = $('#vn', s.body).value.trim(), ph = normPhone($('#vp', s.body).value), er = $('#ve', s.body); if (nm.length < 2) return er.textContent = 'اكتب اسم السايق'; if (!/^\d{11,15}$/.test(ph)) return er.textContent = 'اكتب جواله صح، مثال 0501234567';
      busy(e.submitter, true); const { error } = await sb.rpc('driver_save', { p_id: d?.id || null, p_name: nm, p_phone: ph, p_on: $('#vo', s.body)?.checked ?? true }); busy(e.submitter, false); if (error) return er.textContent = errMsg(error); s.close(); toast('انحفظ'); X.reload(); vDrivers();
    };
  };
  $('#dN').onclick = () => ed(null); $$('[data-de]').forEach(b => b.onclick = () => ed(L.find(d => d.id == b.dataset.de)));
}

// ---------- الأسعار ----------
async function vRates() {
  const R = X.P.rates || {};
  $('#view').innerHTML = `${H('الأسعار', 'المتجر يشوف سعركم لإمارة العميل، ويرسل لكم الطلب بضغطة')}
<form id="rf" class="col" style="gap:14px" novalidate>
<div class="card pad col" style="gap:10px"><label class="switch"><input type="checkbox" id="tk" ${X.P.takes ? 'checked' : ''}><span class="tr"></span><span>نستقبل طلبات الحين</span></label><span class="hint">إذا طفيته ما توصلكم طلبات جديدة، واللي عندكم تكملونها عادي.</span></div>
<fieldset class="card pad col" style="gap:10px;border:1px solid var(--line);margin:0"><legend class="sr">من وين تستلمون</legend><b class="h3">من وين تستلمون؟</b><span class="hint" style="margin-top:-6px">متاجر الإمارات اللي تختارونها بس تشوفكم. إذا ما اخترتوا شي، كل الإمارات.</span>${emChips(X.P.emirates)}</fieldset>
<div class="card pad col" style="gap:10px"><b class="h3">سعر التوصيل إلى</b><span class="hint" style="margin-top:-6px">بالدرهم. المنطقة اللي ما توصلون لها خلوها فاضية.</span><div class="g sm-2 md-3" style="gap:10px">${REGIONS.map((r, i) => `<div class="field" style="margin:0"><label class="label" for="r${i}">${regionName(r)}</label><input class="input" id="r${i}" data-r="${r}" inputmode="decimal" value="${R[r] ?? ''}" placeholder="ما نوصل"></div>`).join('')}</div></div>
<div class="card pad col" style="gap:12px"><div class="field" style="margin:0"><label class="label" for="rfee">رسوم الرجوع إذا العميل ما استلم (درهم)</label><input class="input" id="rfee" inputmode="decimal" value="${X.P.return_fee || ''}" placeholder="0" style="max-width:180px"><span class="hint">يشوفها المتجر قبل ما يرسل لكم.</span></div>
<div class="field" style="margin:0"><label class="label" for="nt">ملاحظة للمتاجر (اختياري)</label><input class="input" id="nt" maxlength="200" value="${esc(X.P.ship_note || '')}" placeholder="مثال: نستلم لين 6 المغرب، وعندنا سيارات مبردة"></div></div>
<div class="err" id="er" role="alert"></div><button class="btn btn-p">احفظ</button></form>`;
  $('#rf').onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#er').textContent = m; $('#er').scrollIntoView({ block: 'center' }); }, rates = {}; er('');
    for (const x of $$('[data-r]')) { if (!x.value.trim()) continue; const v = parseNum(x.value); if (!(v >= 0 && v <= 2000)) { x.focus(); return er(`سعر ${regionName(x.dataset.r)} لازم رقم من 0 إلى 2000`); } rates[x.dataset.r] = v; }
    const fee = parseNum($('#rfee').value) ?? 0; if (!(fee >= 0 && fee <= 2000)) return er('رسوم الرجوع لازم رقم');
    if ($('#tk').checked && !Object.keys(rates).length) return er('اكتبوا سعر منطقة وحدة على الأقل عشان تستقبلون طلبات');
    busy(e.submitter, true); const { error } = await sb.rpc('partner_save', { p: { rates, takes: $('#tk').checked, return_fee: fee, ship_note: $('#nt').value.trim(), emirates: $$('[data-e]:checked').map(c => c.value) } }); busy(e.submitter, false);
    if (error) return er(errMsg(error)); await X.reload(); toast('انحفظ');
  };
}

// ---------- الحساب مع المتاجر ----------
const SET_ST = { sent: ['ينتظر تأكيد المتجر', 'b-warn'], ok: ['مؤكد', 'b-ok'], disputed: ['المتجر اعترض', 'b-bad'] };
async function vMoney() {
  const { data: D, error } = await sb.rpc('partner_money'); if (error) throw error;
  if (CUR() !== 'money') return;
  const give = D.stores.filter(s => s.net > 0).reduce((a, s) => a + Number(s.net), 0), take = D.stores.filter(s => s.net < 0).reduce((a, s) => a - Number(s.net), 0);
  $('#view').innerHTML = `${H('الحساب', 'اللي حصّله السايق ناقص أجرة التوصيل')}
<div class="g sm-2" style="gap:12px;margin-bottom:14px"><div class="card kpi"><span>عليكم للمتاجر</span><b class="num">${money(give)}</b></div><div class="card kpi"><span>لكم عند المتاجر</span><b class="num">${money(take)}</b></div></div>
<div class="note n-info small" style="margin-bottom:14px">سوق المشاريع ما يستلم أي مبلغ. حوّلوا للمتجر مباشرة، وسجّلوها هني عشان يأكد ويتقفل الحساب.</div>
<div class="col" style="gap:12px">${D.stores.length ? D.stores.map((s, i) => `<article class="card pad col" style="gap:8px"><div class="row between wrapx"><b>${esc(s.name)}</b><b class="num" style="color:${s.net >= 0 ? 'var(--g)' : '#8A6510'}">${s.net >= 0 ? 'عليكم' : 'لكم'} ${money(Math.abs(s.net))}</b></div>
<span class="small muted">${countAr(s.n, 'طلب')} · حصّلتوا ${money(s.collected)} · أجرتكم ${money(s.charge)}</span>
<details><summary class="small">التفاصيل</summary><div class="col" style="gap:0;margin-top:6px">${s.list.map(x => `<div class="row between small" style="padding:7px 0;border-top:1px dashed var(--line)"><span>${esc(x.number)}${x.status === 'returned' ? ' · رجع' : ''} <span class="tiny muted">${dateAr(x.at)}</span></span><span class="row" style="gap:10px"><span class="num">${n(x.collected)} − ${n(x.charge)}</span>${x.id && x.status === 'delivered' ? `<button class="link small" data-fx="${x.id}">صحّح</button>` : ''}</span></div>${fixLog(x)}`).join('')}</div></details>
<div class="row wrapx" style="gap:8px"><button class="btn btn-l btn-sm" data-x="${i}" aria-label="نزّل كشف ${esc(s.name)}">${ic('download', 15)} كشف</button><button class="btn btn-p btn-sm" data-s="${s.id}">${s.net >= 0 ? 'سجّل إنكم حولتوا' : 'سجّل إنكم استلمتوا'}</button>${s.phone ? `<a class="btn btn-wa btn-sm" href="${waLink(s.phone, `السلام عليكم، من ${X.P.name}. حساب التوصيل: ${s.net >= 0 ? 'لكم عندنا' : 'لنا عندكم'} ${Math.abs(s.net)} درهم عن ${s.n} طلبات.`)}" target="_blank" rel="noopener">${ic('wa', 15)} كلّمه</a>` : ''}</div></article>`).join('') : '<div class="card empty"><b>الحسابات مقفولة</b>أول ما يتسلّم طلب جديد يطلع حسابه هني.</div>'}</div>
${D.settles.length ? `<h2 class="h3" style="margin:20px 0 10px">السجل</h2><div class="card pad col" style="gap:0">${D.settles.map(t => `<div class="col" style="gap:3px;padding:10px 0;border-top:1px solid var(--line)"><div class="row between wrapx small"><span><b>${esc(t.store || 'متجر')}</b> · ${t.amount >= 0 ? 'حولتوا' : 'استلمتوا'} <b class="num">${money(Math.abs(t.amount))}</b> · ${esc(t.method)}</span><span class="badge ${SET_ST[t.status][1]}">${SET_ST[t.status][0]}</span></div><span class="tiny muted">${dateAr(t.at)} · ${countAr(t.n, 'طلب')}${t.note ? ' · ' + esc(t.note) : ''}</span>${t.reply ? `<span class="small" style="color:var(--bad)">${esc(t.reply)}</span>` : ''}</div>`).join('')}</div>` : ''}`;
  $$('[data-fx]').forEach(b => b.onclick = () => fix(D.stores.flatMap(s => s.list).find(x => x.id === b.dataset.fx), vMoney));
  $$('[data-x]').forEach(b => b.onclick = () => { const s = D.stores[+b.dataset.x]; saveExcel(`كشف ${s.name}`, [['الكشف', [['الطلب', 'التاريخ', 'الحالة', 'حصّل السايق', 'أجرة التوصيل', 'الصافي'], ...s.list.map(x => [x.number, dubaiDate(x.at), SHIP_ST[x.status][0], x.collected, x.charge, x.collected - x.charge]), ['الإجمالي', '', '', s.collected, s.charge, s.net]]]]); });
  $$('[data-s]').forEach(b => b.onclick = () => {
    const st = D.stores.find(x => x.id == b.dataset.s), g = st.net >= 0;
    const s = sheet(g ? 'تحويل للمتجر' : 'استلام من المتجر', `<form class="col" id="sf" style="gap:12px"><div class="note n-info small">${esc(st.name)}: <b class="num">${money(Math.abs(st.net))}</b> عن ${countAr(st.n, 'طلب')}. ${g ? 'سجّلها بعد ما تحولون المبلغ كامل.' : 'سجّلها بعد ما تستلمون المبلغ كامل.'}</div><div class="field"><label class="label" for="sm">الطريقة</label><select class="select" id="sm"><option>تحويل بنكي</option><option>كاش</option></select></div><div class="field"><label class="label" for="sn">ملاحظة (اختياري)</label><input class="input" id="sn" maxlength="120" placeholder="مثال: رقم الحوالة"></div><div class="err" id="se" role="alert"></div><button class="btn btn-p">${g ? 'حولنا المبلغ' : 'استلمنا المبلغ'}</button></form>`);
    $('#sf', s.body).onsubmit = async e => { e.preventDefault(); busy(e.submitter, true); const { error } = await sb.rpc('partner_settle', { p_store: st.id, p_net: st.net, p_method: $('#sm', s.body).value, p_note: $('#sn', s.body).value.trim() || null }); busy(e.submitter, false); if (error) { $('#se', s.body).textContent = errMsg(error); return; } s.close(); toast('انسجلت، ووصل المتجر تنبيه يأكد'); vMoney(); };
  });
}
