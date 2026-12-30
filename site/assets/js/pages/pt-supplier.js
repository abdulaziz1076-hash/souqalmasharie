// لوحة المورد: طلبات عروض السعر من المتاجر، وقائمة منتجاته
import { sb, $, $$, esc, ic, money, n, ago, dateAr, dubaiDate, toast, sheet, confirmBox, busy, errMsg, waLink, countAr, thumb, parseNum, storeUrl } from '../core.js?v=58';
import { gmaps } from '../map.js?v=58';
import { reasonSheet, kpi, empty, pic, tabsH, Q_ST, linesH, field, saveExcel } from './pt-ui.js?v=58';

let X, tab = 'new', L = [];
const r2 = x => Math.round(x * 100) / 100, day = k => new Date(Date.now() + 4 * 36e5 + k * 864e5).toISOString().slice(0, 10);
export const views = c => {
  X = c;
  return { quotes: vQuotes, items: vItems,
    steps: () => [[X.C.items > 0, 'أضف منتجاتك وأسعارها', '#items'], [X.P.takes, 'شغّل استقبال الطلبات', '#info']],
    alerts: () => X.C.new && X.has('quotes') ? `<a class="lvlcard" href="#quotes" style="margin-bottom:14px;background:var(--g);border-color:var(--g);color:#fff">${ic('orders', 22)}<span class="grow"><b>${countAr(X.C.new, 'متجر')} ينتظر سعرك</b><span class="small" style="display:block;color:#CFE0D6">الرد السريع يخلي المتجر يختارك</span></span>${ic('fwd', 18)}</a>` : '',
    kpis: () => kpi('عروض تنتظر المتجر', n(X.C.offered), 'أرسلتها وما ردوا', X.has('quotes') ? '#quotes' : '') + kpi('طلبات تجهزها', n(X.C.live), 'المتجر وافق عليها', X.has('quotes') ? '#quotes' : '') + kpi('مبيعات هالشهر', money(X.C.month), 'عروض انوافق عليها') + kpi('متاجر تعاملت معك', n(X.C.stores)),
    main: async el => { if (!X.has('quotes')) return; const { data } = await sb.rpc('partner_quotes', { p_tab: 'live' }); el.innerHTML = `<div class="card pad"><b class="h3">طلبات تجهزها الحين</b>${data?.length ? data.slice(0, 6).map(q => `<a class="pt-row" href="#quotes">${pic(q.logo, 'store', 38, 10)}<span class="grow"><b class="small">${esc(q.store_name)}</b><br><span class="tiny muted">${countAr(q.lines.length, 'صنف')} · ${Q_ST[q.status][0]}</span></span><b class="num small">${money(q.total)}</b></a>`).join('') : '<p class="small muted" style="margin:8px 0 0">ما فيه طلبات جارية.</p>'}</div>`; },
    how: ['تضيف منتجاتك بأسعارها وأقل كمية، والمتاجر تشوفها.', 'المتجر يختار الأصناف والكميات ويطلب عرض سعر.', 'ترد بالسعر والتوصيل ومدة التجهيز، وهو يوافق أو لا.', 'توصّل له، وهو يضغط "استلمته". الدفع بينك وبينه مباشرة.'] };
};

const TABS = () => [['new', 'جديدة', X.C.new, 1], ['wait', 'تنتظر المتجر', X.C.offered], ['live', 'جارية', X.C.live], ['done', 'منتهية']];
async function vQuotes() {
  const { data, error } = await sb.rpc('partner_quotes', { p_tab: tab }); if (error) throw error; if (X.CUR() !== 'quotes') return; L = data;
  $('#view').innerHTML = `${X.H('طلبات السعر', 'المتاجر تطلب، وأنت ترد بالسعر', tab === 'done' && L.length ? `<button class="btn btn-l" id="xl">${ic('download', 17)} Excel</button>` : '')}
${!X.P.takes ? `<div class="note n-warn" style="margin-bottom:14px"><b>الاستقبال موقف.</b> ${X.OWN ? '<a href="#info"><b>شغّله من بياناتك</b></a>' : 'صاحب الحساب يشغّله'}.</div>` : ''}${tabsH(TABS(), tab)}
<div class="col" style="gap:12px">${L.length ? L.map(card).join('') : empty({ new: 'ما فيه طلبات جديدة', wait: 'ما فيه عروض تنتظر رد', live: 'ما فيه طلبات جارية', done: 'ما فيه طلبات منتهية' }[tab], tab === 'new' ? 'أول ما يطلب متجر سعر منك يطلع هني.' : '')}</div>`;
  $$('[data-t]').forEach(b => b.onclick = () => { tab = b.dataset.t; vQuotes(); });
  $$('[data-a]').forEach(b => b.onclick = () => act(L.find(q => q.id == b.dataset.q), b.dataset.a, b));
  const xl = $('#xl'); if (xl) xl.onclick = () => saveExcel('طلبات ' + X.P.name, [['الطلبات', [['الرقم', 'المتجر', 'الإمارة', 'الحالة', 'الأصناف', 'التوصيل', 'الإجمالي', 'التاريخ', 'السبب'], ...L.map(q => [q.id, q.store_name, q.emirate || '', Q_ST[q.status][0], q.lines.map(l => `${l.name} × ${l.qty}`).join('، '), +q.delivery_fee, q.total ?? '', dubaiDate(q.asked_at), q.reason || ''])]]]);
}
function card(q) {
  const [l, c] = q.status === 'asked' ? ['ينتظر سعرك', 'b-gold'] : q.status === 'offered' ? ['عند المتجر', 'b-new'] : Q_ST[q.status], B = (a, t, k = 'btn-l') => `<button class="btn ${k}" data-a="${a}" data-q="${q.id}">${t}</button>`;
  return `<article class="card ocard"><div class="oh">${pic(q.logo, 'store', 34, 10)}<span class="grow" style="min-width:0"><b class="clamp1">${esc(q.store_name || 'متجر')}</b><span class="tiny muted">رقم ${q.id} · ${ago(q.asked_at)}</span></span><span class="badge ${c}">${l}</span></div><div class="ob">
<div class="kv"><span>${ic('pin', 15)} المكان</span><span>${esc([q.area, q.emirate].filter(Boolean).join('، ') || 'غير محدد')}</span></div>${linesH(q)}
${q.note ? `<div class="note n-info small">${esc(q.note)}</div>` : ''}${q.status !== 'asked' && q.days != null ? `<span class="small muted">التجهيز ${q.days ? countAr(q.days, 'يوم') : 'نفس اليوم'}${q.status === 'offered' ? ` · العرض ساري لين ${dateAr(q.valid_until)}` : ''}</span>` : ''}${q.reason ? `<div class="note n-bad small">${esc(q.reason)}</div>` : ''}
${{ asked: `<div class="g sm-2" style="gap:8px">${B('offer', ic('wallet', 17) + ' رد بالسعر', 'btn-p')}${B('reject', 'أعتذر', 'btn-bad')}</div>`, offered: `<div class="g sm-2" style="gap:8px">${B('offer', ic('edit', 16) + ' عدّل العرض')}${B('reject', 'اسحب العرض', 'btn-bad')}</div>`, accepted: `<div class="g sm-2" style="gap:8px">${B('sent', ic('truck', 17) + ' طلع له', 'btn-p')}${B('cancel', 'ما أقدر أكمله', 'btn-bad')}</div>`, sent: `<span class="small muted">ينتظر المتجر يضغط "استلمته".</span>${B('cancel', 'ما تم، ألغِ الطلب', 'btn-l btn-sm')}` }[q.status] || ''}
<div class="row wrapx" style="gap:14px">${q.whatsapp ? `<a class="small" href="${waLink(q.whatsapp, `السلام عليكم، أنا من ${X.P.name}، بخصوص طلب السعر رقم ${q.id} في سوق المشاريع`)}" target="_blank" rel="noopener">${ic('wa', 14)} كلّم المتجر</a>` : ''}${q.slug ? `<a class="small" href="${storeUrl(q.slug)}" target="_blank" rel="noopener">${ic('store', 14)} شوف المتجر</a>` : ''}${q.lat ? `<a class="small" href="${esc(gmaps(q.lat, q.lng))}" target="_blank" rel="noopener">${ic('pin', 14)} الموقع</a>` : ''}</div></div></article>`;
}
async function act(q, a, btn) {
  if (a === 'offer') return offer(q);
  const run = async (p = {}) => { const { error } = await sb.rpc('quote_act', { p_id: q.id, p_action: a, p }); if (error) { toast(errMsg(error), true); if (/bad_transition/.test(error.message)) vQuotes(); return false; } toast('انحفظ، ووصل المتجر تنبيه'); await X.reload(); vQuotes(); return true; };
  if (a === 'sent') { if (!await confirmBox('الطلب طلع للمتجر؟', 'نعم')) return; busy(btn, true); await run(); return busy(btn, false); }
  reasonSheet(a === 'reject' ? ['الاعتذار عن الطلب', ['الكمية أقل من الحد', 'ما نوصل لهالمنطقة', 'الصنف خلص عندنا'], '', 'المتجر يشوف السبب.'] : ['إلغاء الطلب', q.status === 'sent' ? ['المتجر ما استلم', 'رجع لنا الطلب'] : ['الصنف خلص', 'تأخر علينا التوريد'], '', 'المتجر وافق على العرض، فكلّمه قبل.'], '', t => run({ text: t }));
}
function offer(q) {
  const s = sheet('عرض السعر لـ ' + q.store_name, `<form class="col" id="of" style="gap:14px" novalidate><div class="col" style="gap:0">${q.lines.map((l, i) => `<div class="pt-off"><label class="grow small" for="p${i}"><b>${esc(l.name)}</b><br><span class="tiny muted">${esc(String(l.qty))} ${esc(l.unit)}</span></label><span class="col" style="gap:2px"><input class="input num" id="p${i}" data-p="${i}" inputmode="decimal" value="${l.price ?? l.list ?? ''}" placeholder="سعر ${esc(l.unit)}"><span class="tiny muted" data-s="${i}"></span></span></div>`).join('')}</div><span class="hint" style="margin-top:-6px">السعر لكل وحدة. الصنف اللي ما عندك خله فاضي.</span>
<div class="g sm-2" style="gap:10px">${field('of1', 'التوصيل (درهم)', Number(q.delivery_fee) || '', 'inputmode="decimal" placeholder="0 = مجاني"')}${field('of2', 'مدة التجهيز (أيام)', q.days ?? '', 'inputmode="numeric" placeholder="مثال: 2"')}</div>${field('of3', 'العرض ساري لين', q.valid_until || day(7), `type="date" min="${day(0)}" max="${day(90)}"`)}
<div class="field"><label class="label" for="of4">ملاحظة (اختياري)</label><textarea class="textarea" id="of4" maxlength="500" style="min-height:70px">${esc(q.reply || '')}</textarea></div><div class="kv tot"><span>الإجمالي</span><b class="num" id="ot"></b></div><div class="err" id="oe" role="alert"></div><button class="btn btn-p">أرسل العرض للمتجر</button></form>`);
  const val = x => { const t = $(x, s.body).value.trim(); return t ? parseNum(t) : null; };
  const calc = () => { let t = val('#of1') || 0; q.lines.forEach((l, i) => { const p = val('#p' + i), z = p >= 0 && p != null ? r2(p * l.qty) : null; $(`[data-s="${i}"]`, s.body).textContent = z == null ? '' : z + ' درهم'; t += z || 0; }); $('#ot', s.body).innerHTML = money(r2(t)); }; calc(); $('#of', s.body).oninput = calc;
  $('#of', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#oe', s.body), P = q.lines.map((_, i) => val('#p' + i)), f = val('#of1') ?? 0, d = val('#of2');
    if (P.some(p => p != null && !(p >= 0)) || !(f >= 0)) return er.textContent = 'الأسعار لازم أرقام'; if (!P.some(p => p != null)) return er.textContent = 'اكتب سعر صنف واحد على الأقل'; if (!Number.isInteger(d) || d < 0) return er.textContent = 'اكتب مدة التجهيز بالأيام (0 = نفس اليوم)';
    busy(e.submitter, true); const { error } = await sb.rpc('quote_offer', { p_id: q.id, p_prices: P, p_fee: f, p_days: d, p_valid: $('#of3', s.body).value || null, p_text: $('#of4', s.body).value.trim() || null }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast('وصل العرض للمتجر'); await X.reload(); vQuotes();
  };
}

// ---------- منتجاته ----------
async function vItems() {
  const { data, error } = await sb.rpc('item_list'); if (error) throw error; if (X.CUR() !== 'items') return;
  $('#view').innerHTML = `${X.H('منتجاتي', data.length ? `${countAr(data.filter(i => i.is_active).length, 'منتج')} ظاهر للمتاجر` : 'المتاجر تختار منها لما تطلب سعر', `<button class="btn btn-p" id="iN">${ic('plus', 18)} منتج جديد</button>`)}
<div class="g sm-2 md-3 lg-3" style="gap:12px">${data.length ? data.map(i => `<button class="card pt-item" data-i="${i.id}" ${i.is_active ? '' : 'style="opacity:.6"'}><span class="im">${i.image_url ? `<img src="${esc(thumb(i.image_url))}" alt="" loading="lazy">` : ic('box', 30)}</span><span class="col" style="gap:3px;padding:10px 12px;text-align:right">${i.section ? `<span class="tiny muted">${esc(i.section)}</span>` : ''}<b class="small clamp2">${esc(i.name)}</b><span class="small"><b class="num" style="color:var(--g)">${i.price != null ? money(i.price) : 'حسب الطلب'}</b>${i.price != null ? ` <span class="tiny muted">/ ${esc(i.unit)}</span>` : ''}</span><span class="tiny muted">أقل كمية ${n(i.min_qty)} ${esc(i.unit)}${i.is_active ? '' : ' · مخفي'}</span></span></button>`).join('') : `<div style="grid-column:1/-1">${empty('ما أضفت منتجات', 'أضف المنتجات اللي تحتاجها المشاريع المنزلية: علب، أكياس، ملصقات، مواد خام.')}</div>`}</div>`;
  $('#iN').onclick = () => edit(null, data); $$('[data-i]').forEach(b => b.onclick = () => edit(data.find(i => i.id == b.dataset.i), data));
}
function edit(i, all) {
  let img = i?.image_url || '', up = null; const secs = [...new Set(all.map(x => x.section).filter(Boolean))];
  const s = sheet(i ? i.name : 'منتج جديد', `<form class="col" id="if" style="gap:12px" novalidate><div class="row" style="gap:12px"><span id="ip">${pic(img, 'image', 84, 16)}</span><div class="col" style="gap:6px"><label class="btn btn-l btn-sm" for="ii">${img ? 'غيّر الصورة' : 'أضف صورة'}</label><input type="file" id="ii" accept="image/*" class="sr"></div></div>
${field('i1', 'الاسم', i?.name, 'maxlength="80" placeholder="مثال: علبة كيك 20 سم"')}${field('i2', 'القسم (اختياري)', i?.section, `maxlength="40" list="isl" placeholder="مثال: علب"`)}<datalist id="isl">${secs.map(x => `<option value="${esc(x)}">`).join('')}</datalist>
<div class="g sm-2" style="gap:10px">${field('i3', 'السعر (درهم)', i?.price ?? '', 'inputmode="decimal" placeholder="فاضي = حسب الطلب"')}${field('i4', 'الوحدة', i?.unit || 'حبة', 'maxlength="20" placeholder="حبة، كرتون، كيلو"')}</div>${field('i5', 'أقل كمية', i?.min_qty ?? 1, 'inputmode="numeric" style="max-width:180px"')}
<div class="field"><label class="label" for="i6">الوصف (اختياري)</label><textarea class="textarea" id="i6" maxlength="300">${esc(i?.descr || '')}</textarea></div><label class="switch"><input type="checkbox" id="i7" ${!i || i.is_active ? 'checked' : ''}><span class="tr"></span><span>ظاهر للمتاجر</span></label>
<div class="err" id="ie" role="alert"></div><button class="btn btn-p">احفظ</button>${i ? '<button type="button" class="btn btn-bad" id="ix">احذف المنتج</button>' : ''}</form>`);
  $('#ii', s.body).onchange = e => { const f = e.target.files[0]; if (!f) return; const lb = $('label[for=ii]', s.body); lb.textContent = 'نرفع الصورة…'; up = (async () => { try { const { uploadImage } = await import('../image.js?v=58'); img = await uploadImage('pt' + X.P.id, f, { folder: 'i', max: 900, thumb: 480 }); $('#ip', s.body).innerHTML = pic(img, 'image', 84, 16); lb.textContent = 'غيّر الصورة'; } catch (er) { lb.textContent = 'أضف صورة'; toast(errMsg(er), true); } })(); };
  $('#if', s.body).onsubmit = async e => {
    e.preventDefault(); const er = $('#ie', s.body), v = x => $(x, s.body).value.trim(), pr = v('#i3') ? parseNum(v('#i3')) : null, mq = v('#i5') ? parseNum(v('#i5')) : 1;
    if (v('#i1').length < 2) return er.textContent = 'اكتب اسم المنتج'; if (pr != null && !(pr >= 0)) return er.textContent = 'السعر لازم رقم'; if (!Number.isInteger(mq) || mq < 1) return er.textContent = 'أقل كمية لازم رقم صحيح';
    busy(e.submitter, true); if (up) await up; const { error } = await sb.rpc('item_save', { p: { id: i?.id || null, name: v('#i1'), section: v('#i2'), price: pr, unit: v('#i4'), min_qty: mq, descr: v('#i6'), image_url: img || null, is_active: $('#i7', s.body).checked } }); busy(e.submitter, false);
    if (error) return er.textContent = errMsg(error); s.close(); toast('انحفظ'); X.reload(); vItems();
  };
  const x = $('#ix', s.body); if (x) x.onclick = async () => { if (!await confirmBox(`تحذف "${i.name}"؟ الطلبات القديمة ما تتأثر.`, 'احذف', true)) return; const { error } = await sb.rpc('item_delete', { p_id: i.id }); if (error) return toast(errMsg(error), true); s.close(); toast('انحذف'); X.reload(); vItems(); };
}
