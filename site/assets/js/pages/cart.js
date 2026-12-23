import { sb, $, $$, esc, ic, chrome, money, cart, toast, sheet, errMsg, busy, waLink, normPhone, localPhone, thumb, initial, siteUrl, track, MODES, FULFILL, FOOD_CATS, ALLERGENS, myOrders, me, myRole, trackUrl, licBadge, CONFIGURED, exFor, kindOf , REGIONS, ABU, EMIRATES, regionName, emirateOf, feeFor, openInfo } from '../core.js?v=28';
import { gmaps } from '../map.js?v=28';

chrome({ tab: 'cart', search: false });
const app = $('#app');
const ME = { region: '', ...me.get(), loc: sessionStorage.getItem('sq_loc') || '', when: '' };
let STORES = {}, LIVE = {}, CHOICE = JSON.parse(sessionStorage.getItem('sq_fulfill') || '{}');

async function load() {
  const items = cart.all();
  if (!items.length) return draw();
  const sids = [...new Set(items.map(i => i.store_id))];
  const [{ data: st }, { data: pr }, role] = await Promise.all([
    sb.from('stores').select('id,slug,name,whatsapp,phone,mode,status,min_order,delivery_fee,fee_amount,free_over,delivery_fees,hours,pickup,delivers,courier_ok,emirate,category,license_status,policy_cancel').in('id', sids),
    sb.from('products').select('id,name,price,is_available,images,stock,option_values,allergens,prep_days,category').in('id', [...new Set(items.map(i => i.id))]),
    myRole().catch(() => null)
  ]);
  STORES = Object.fromEntries((st || []).map(s => [s.id, s]));
  LIVE = Object.fromEntries((pr || []).map(p => [p.id, p]));
  if (role?.profile) { ME.name ||= role.profile.name || ''; ME.phone ||= localPhone(role.profile.phone); }
  cart.save(items.map(i => LIVE[i.id] ? { ...i, name: LIVE[i.id].name, price: LIVE[i.id].price, img: (LIVE[i.id].images || [])[0] || '' } : i));
  draw();
}

const fulfillOpts = s => [['delivery', s.delivers], ['pickup', s.pickup], ['courier', s.courier_ok]].filter(x => x[1]).map(x => x[0]);
function feeOf(s, total, f) {
  if (f !== 'delivery') return 0;
  return feeFor(s, ME.region, total);
}
// نص خيار التوصيل
function delivText(s, total) {
  if (!s.delivery_fees) return s.fee_amount != null ? (feeOf(s, total, 'delivery') ? money(feeOf(s, total, 'delivery')) : 'مجاني') : (s.delivery_fee || 'حسب المنطقة');
  if (!ME.region) return 'اختر إمارتك تحت عشان يطلع سعر التوصيل';
  const fee = feeOf(s, total, 'delivery');
  return fee == null ? `ما يوصل لـ ${regionName(ME.region)}` : `${regionName(ME.region)}: ${fee ? money(fee) : 'مجاني'}`;
}

function draw() {
  const items = cart.all();
  if (!items.length) {
    app.innerHTML = `<div class="wrap sec"><div class="card empty"><span style="display:inline-flex;color:var(--gold);margin-bottom:8px">${ic('cart', 40)}</span><b>سلتك فاضية</b>تصفح السوق وأضف اللي يعجبك.<div class="row" style="justify-content:center;gap:8px;margin-top:16px"><a class="btn btn-p" href="/market">ادخل السوق</a>${myOrders.all().length ? '<a class="btn btn-l" href="/orders">طلباتي</a>' : ''}</div></div></div>`;
    return;
  }
  const groups = {};
  items.forEach(i => (groups[i.store_id] ||= []).push(i));
  const hasFood = items.some(i => (LIVE[i.id]?.allergens || []).length || ['food', 'care'].includes(kindOf(LIVE[i.id]?.category || STORES[i.store_id]?.category)));
  app.innerHTML = `<div class="wrap" style="padding-top:18px">
<h1 class="h2" style="margin-bottom:4px">السلة</h1>
<p class="small muted" style="margin:0 0 14px">كل متجر يستلم طلبه لحاله، ويأكده ويحدد الموعد. الدفع مع التاجر مباشرة.</p>
${hasFood ? `<div class="note n-warn small row" style="gap:10px;align-items:flex-start;margin-bottom:14px">${ic('alert', 18)}<span>في سلتك أكل. راجع المكونات والحساسية في صفحة كل منتج قبل ما ترسل، واكتب أي حساسية في الملاحظات.</span></div>` : ''}
<div class="g side-l" style="gap:16px">
<div class="col" style="gap:14px" id="groups">${Object.entries(groups).map(([sid, list]) => group(+sid, list)).join('')}</div>
<aside class="col" style="gap:12px;position:sticky;top:84px">
  <div class="card pad col" style="gap:12px">
  <h2 class="h3">بياناتك</h2>
  <div class="field"><label class="label" for="cname">الاسم <span style="color:var(--bad)">*</span></label><input class="input" id="cname" value="${esc(ME.name)}" autocomplete="name" maxlength="60" required></div>
  <div class="field"><label class="label" for="cwa">رقم الجوال (واتساب) <span style="color:var(--bad)">*</span></label><input class="input" id="cwa" value="${esc(ME.phone)}" inputmode="tel" autocomplete="tel" placeholder="05xxxxxxxx" dir="ltr" style="text-align:right" required><span class="hint">التاجر يتواصل معك عليه، وبه تتابع طلبك بدون حساب.</span></div>
  <div class="field"><label class="label" for="cem">إمارتك</label><select class="input" id="cem"><option value="">اختر</option>${EMIRATES.map(e => `<option ${e === emirateOf(ME.region) ? 'selected' : ''}>${e}</option>`).join('')}</select><span class="hint">عشان يطلع سعر التوصيل الصح</span></div>
  ${emirateOf(ME.region) === 'أبوظبي' ? `<div class="field"><label class="label" for="csub">وين في أبوظبي؟</label><select class="input" id="csub">${ABU.map(r => `<option value="${r}" ${r === ME.region ? 'selected' : ''}>${regionName(r)}</option>`).join('')}</select></div>` : ''}
  <div class="field"><label class="label" for="carea">المنطقة <span class="small muted">(اختياري)</span></label><input class="input" id="carea" value="${esc(ME.area)}" maxlength="80" placeholder="مثلاً: خليفة أ، أبوظبي"></div>
  <div class="field"><label class="label" for="cwhen">الموعد اللي يناسبك <span class="small muted">(اختياري)</span></label><input class="input" id="cwhen" maxlength="80" placeholder="مثلاً: بكرة بعد العصر"><span class="hint">التاجر يأكد الموعد أو يقترح غيره.</span></div>
  <div class="field"><span class="label">موقع التوصيل <span class="small muted">(اختياري)</span></span><div id="locBox">${locView()}</div></div>
  <p class="tiny muted" style="margin:0">${ic('lock', 12)} بياناتك توصل للمتجر اللي طلبت منه بس، وتنحفظ في جهازك عشان ما تكتبها كل مرة.</p>
  </div>
</aside></div></div>`;
  bind();
}

function locView() {
  return ME.loc ? `<div class="row card" style="padding:10px;gap:8px">${ic('pin', 18, 'style="color:var(--ok)"')}<span class="small grow">انضاف موقعك</span><a class="small" href="${esc(ME.loc)}" target="_blank" rel="noopener">عرض</a><button class="link small" id="locX">شيل</button></div>`
    : `<button class="btn btn-l btn-block" id="locBtn" type="button">${ic('locate', 18)} أرسل موقعي الحالي</button>`;
}

function group(sid, list) {
  const s = STORES[sid];
  const name = s?.name || list[0].store_name;
  const total = list.reduce((a, i) => a + (i.price || 0) * i.qty, 0);
  const unpriced = list.some(i => i.price == null);
  const gone = list.filter(i => !LIVE[i.id] || !LIVE[i.id].is_available || LIVE[i.id].stock === 0 || (LIVE[i.id].stock != null && LIVE[i.id].stock < i.qty));
  const closed = !s || s.mode === 'closed' || s.status !== 'active';
  const below = s?.min_order && !unpriced && total < s.min_order;
  const opts = s ? fulfillOpts(s) : [];
  let f = CHOICE[sid]; if (!opts.includes(f)) f = opts[0];
  const fee = s && f ? feeOf(s, total, f) : 0;
  const noArea = f === 'delivery' && s?.delivery_fees && (!ME.region || fee == null);
  const oi = s ? openInfo(s.hours) : null;
  const prep = Math.max(0, ...list.map(i => LIVE[i.id]?.prep_days || 0));
  const algs = [...new Set(list.flatMap(i => LIVE[i.id]?.allergens || []))];
  const note = sessionStorage.getItem('sq_note_' + sid) || '';
  return `<section class="card" id="s${sid}" aria-label="طلب ${esc(name)}" data-sid="${sid}">
<div class="row between pad" style="border-bottom:1px solid var(--line);padding-block:12px"><a href="/store/${encodeURIComponent(s?.slug || list[0].store_slug)}" class="row" style="text-decoration:none;color:var(--ink);gap:8px">${ic('store', 18, 'style="color:var(--g)"')}<strong>${esc(name)}</strong></a><span class="row" style="gap:4px">${licBadge(s?.license_status === 'approved')}${s ? `<span class="badge ${MODES[s.mode][1]}">${MODES[s.mode][0].split(' ')[0]}</span>` : '<span class="badge b-bad">غير متاح</span>'}</span></div>
<div class="col" style="gap:0">${list.map(i => {
    const lp = LIVE[i.id]; const bad = gone.includes(i);
    return `<div class="row pad" style="gap:12px;border-bottom:1px solid #F3EEE6;padding-block:12px">
<a href="/product/${i.id}" style="width:60px;height:60px;border-radius:10px;overflow:hidden;background:var(--sand);flex:none;display:flex;align-items:center;justify-content:center;font-weight:800;color:#7A6A44;text-decoration:none">${i.img ? `<img src="${esc(thumb(i.img))}" alt="" loading="lazy" style="width:100%;height:100%;object-fit:cover" onerror="this.onerror=null;this.src='${esc(i.img)}'">` : initial(i.name)}</a>
<div class="grow col" style="gap:3px"><strong class="clamp2" style="font-size:14px">${esc(i.name)}${i.opt ? ` <span class="badge b-new">${esc(i.opt)}</span>` : ''}</strong>
<span class="small ${bad ? 'err' : 'muted'}">${bad ? (lp && lp.stock != null && lp.stock > 0 ? `متوفر ${lp.stock} بس` : 'غير متوفر الحين') : i.price != null ? money(i.price) : 'السعر حسب الطلب'}</span></div>
<div class="qty"><button data-q="${esc(i.key)}" data-d="1" aria-label="زيادة">${ic('plus', 16)}</button><b class="num">${i.qty}</b><button data-q="${esc(i.key)}" data-d="-1" aria-label="${i.qty > 1 ? 'نقص' : 'حذف'}">${ic(i.qty > 1 ? 'minus' : 'trash', 16)}</button></div></div>`;
  }).join('')}</div>
<div class="pad col" style="gap:12px">
${algs.length ? `<div class="row wrapx" style="gap:6px"><span class="small">يحتوي على:</span>${algs.map(a => `<span class="alg">${ALLERGENS[a] || esc(a)}</span>`).join('')}</div>` : ''}
${prep ? `<div class="note n-gold small">${ic('clock', 14)} فيه منتجات تحتاج ${prep} ${prep === 1 ? 'يوم' : 'أيام'} تحضير، فأقرب موعد ${new Date(Date.now() + prep * 864e5).toLocaleDateString('ar-AE', { weekday: 'long', day: 'numeric', month: 'long' })}.</div>` : ''}
${opts.length ? `<fieldset style="border:0;padding:0;margin:0" class="col"><legend class="label">طريقة الاستلام</legend><div class="col" style="gap:8px">${opts.map(k => {
    const d = { delivery: delivText(s, total), pickup: 'مجاناً، الموقع يوصلك بعد التأكيد', courier: 'أنت ترسل المندوب، والتاجر يشاركه موقع الاستلام' }[k];
    return `<label class="choice"><input type="radio" name="f${sid}" value="${k}" ${k === f ? 'checked' : ''}><span class="grow col" style="gap:2px"><b style="font-size:14px">${FULFILL[k]}</b><span class="small muted">${esc(d)}</span></span></label>`;
  }).join('')}</div></fieldset>` : s ? '<div class="note n-warn small">التاجر ما حدد طريقة الاستلام بعد. اسأله على واتساب.</div>' : ''}
<div class="field"><label class="label" for="n${sid}">ملاحظات للمتجر</label><textarea class="textarea" id="n${sid}" maxlength="300" style="min-height:70px" placeholder="${esc(exFor(list.map(i => LIVE[i.id]?.category).find(Boolean) || s?.category).cart)}">${esc(note)}</textarea></div>
<div class="col" style="gap:4px;border-top:1px solid #EFEBE4;padding-top:10px">
  <div class="kv"><span>المنتجات</span><span class="num">${total ? money(total) : '—'}${unpriced ? ' + أصناف حسب الاتفاق' : ''}</span></div>
  ${f === 'delivery' ? `<div class="kv"><span>التوصيل</span><span class="num">${noArea ? '—' : fee == null ? 'حسب الاتفاق' : fee ? money(fee) : 'مجاني'}</span></div>` : ''}
  <div class="kv tot"><span>الإجمالي</span><span class="num">${money(total + (fee || 0))}${fee == null && f === 'delivery' && !noArea ? ' + التوصيل' : ''}</span></div>
</div>
${noArea && ME.region ? `<div class="note n-warn small">${ic('truck', 14)} التاجر ما يوصل لـ ${esc(regionName(ME.region))}. اختر الاستلام${s.courier_ok ? ' أو مندوبك' : ''}.</div>` : ''}
${oi && !oi.open && !closed ? `<div class="note n-gold small">${ic('clock', 14)} المتجر ${esc(oi.label)}. تقدر ترسل طلبك الحين، والتاجر يرد لما يفتح، ومهلة الـ 24 ساعة تبدأ من وقت الفتح.</div>` : ''}
${below ? `<div class="note n-warn small">أقل طلب عند هذا المتجر ${money(s.min_order)}</div>` : ''}
${closed ? `<div class="note n-bad small">${s ? 'المتجر مغلق مؤقتاً وما يستقبل طلبات.' : 'المتجر غير متاح حالياً.'}</div>`
      : `<label class="check small"><input type="checkbox" data-agree="${sid}"><span>قريت <a href="/store/${encodeURIComponent(s.slug)}?to=policy" target="_blank" rel="noopener">سياسة المتجر</a>، وفاهم إن الدفع مع التاجر مباشرة والسعر ينقفل وقت الطلب.</span></label>
<button class="btn btn-p btn-block" data-send="${sid}" ${gone.length || below || !opts.length || (noArea && ME.region) ? 'disabled' : ''} style="min-height:54px;font-size:16px">أرسل الطلب لـ ${esc(name)}</button>`}
</div></section>`;
}

function bind() {
  $$('[data-q]').forEach(b => b.onclick = () => { const i = cart.all().find(x => x.key === b.dataset.q); cart.setQty(b.dataset.q, i.qty + +b.dataset.d); draw(); });
  $$('input[type=radio][name^=f]').forEach(r => r.onchange = () => { CHOICE[r.name.slice(1)] = r.value; sessionStorage.setItem('sq_fulfill', JSON.stringify(CHOICE)); draw(); });
  $$('textarea[id^=n]').forEach(t => t.oninput = () => sessionStorage.setItem('sq_note_' + t.id.slice(1), t.value));
  $('#cname').oninput = e => me.set('name', ME.name = e.target.value.trim());
  $('#cwa').oninput = e => me.set('phone', ME.phone = e.target.value.trim());
  $('#carea').oninput = e => me.set('area', ME.area = e.target.value.trim());
  $('#cem').onchange = e => { me.set('region', ME.region = e.target.value); draw(); };
  if ($('#csub')) $('#csub').onchange = e => { me.set('region', ME.region = e.target.value); draw(); };
  $('#cwhen').value = ME.when; $('#cwhen').oninput = e => ME.when = e.target.value.trim();
  bindLoc();
  $$('[data-send]').forEach(b => b.onclick = () => send(+b.dataset.send, b));

}
function bindLoc() {
  const lb = $('#locBtn'), lx = $('#locX');
  if (lx) lx.onclick = () => { ME.loc = ''; sessionStorage.removeItem('sq_loc'); $('#locBox').innerHTML = locView(); bindLoc(); };
  if (lb) lb.onclick = () => {
    if (!navigator.geolocation) return toast('جهازك ما يدعم تحديد الموقع', true);
    busy(lb, true, 'نحدد موقعك…');
    navigator.geolocation.getCurrentPosition(p => {
      ME.loc = gmaps(p.coords.latitude, p.coords.longitude); sessionStorage.setItem('sq_loc', ME.loc);
      $('#locBox').innerHTML = locView(); bindLoc(); toast('انضاف موقعك');
    }, () => { busy(lb, false); toast('ما قدرنا نحدد موقعك. تأكد إنك سمحت للمتصفح', true); }, { enableHighAccuracy: true, timeout: 15000 });
  };
}

async function send(sid, btn) {
  const phone = normPhone(ME.phone);
  if (ME.name.length < 2) { toast('اكتب اسمك', true); $('#cname').focus(); return; }
  if (!(/^9715\d{8}$/.test(phone) || (/^\d{11,15}$/.test(phone) && !phone.startsWith('971')))) { toast('اكتب رقم جوالك صح، مثال 0501234567', true); $('#cwa').focus(); return; }
  if (!$(`[data-agree="${sid}"]`).checked) { toast('أكد إنك قريت سياسة المتجر', true); $(`[data-agree="${sid}"]`).focus(); return; }
  const s = STORES[sid];
  const list = cart.all().filter(i => i.store_id === sid);
  const f = $(`input[name=f${sid}]:checked`)?.value;
  const note = $('#n' + sid).value.trim();
  if (f === 'delivery' && s?.delivery_fees && !ME.region) { toast('اختر إمارتك عشان نحسب التوصيل', true); $('#cem').focus(); return; }
  busy(btn, true, 'نرسل طلبك…');
  const { data, error } = await sb.rpc('place_order', {
    p_store: sid, p_items: list.map(i => ({ id: i.id, qty: i.qty, opt: i.opt, opts: i.opts || null })), p_phone: phone, p_name: ME.name,
    p_area: ME.area || null, p_fulfillment: f, p_preferred: ME.when || null, p_note: note || null, p_location: f === 'delivery' ? ME.loc || null : null, p_emirate: ME.region || null
  });
  busy(btn, false);
  if (error) { toast(errMsg(error), true); if (/product_unavailable|out_of_stock/.test(error.message)) load(); return; }
  track(sid, 'order');
  myOrders.add({ token: data.token, number: data.number, store_name: data.store_name });
  cart.clearStore(sid); sessionStorage.removeItem('sq_note_' + sid);
  const lines = data.lines.map(l => `• ${l.qty} × ${l.name}${l.opt ? ` (${l.opt})` : ''}${l.price != null ? ` - ${money(l.price)}` : ''}`).join('\n');
  const msg = `السلام عليكم ${data.store_name}،\nوصلكم طلب جديد من سوق المشاريع\nرقم الطلب: ${data.number}\n\n${lines}\n\nالمجموع: ${money(data.subtotal)}${data.priced ? '' : ' + أصناف حسب الاتفاق'}\nالاستلام: ${FULFILL[data.fulfillment]}\nالاسم: ${ME.name}${ME.area ? `\nالمنطقة: ${ME.area}` : ''}${ME.when ? `\nالموعد المفضل: ${ME.when}` : ''}${note ? `\nملاحظات: ${note}` : ''}${ME.loc && f === 'delivery' ? `\nموقعي: ${ME.loc}` : ''}\n\nأكدوا الطلب وحددوا الموعد من لوحة المتجر:\n${siteUrl()}dashboard.html#orders`;
  const sh = sheet('وصل طلبك', `<div class="col" style="gap:14px;text-align:center">
<span style="margin:auto;width:64px;height:64px;border-radius:50%;background:var(--okb);color:var(--ok);display:flex;align-items:center;justify-content:center">${ic('check', 32)}</span>
<div><div class="muted small">رقم طلبك</div><b style="font-size:26px;color:var(--g)" class="num">${esc(data.number)}</b></div>
<p class="lead" style="margin:0">الطلب وصل لـ <b>${esc(data.store_name)}</b>. الخطوة الجاية: التاجر يأكد ويحدد الموعد، وتشوف كل تحديث في صفحة طلبك.</p>
<a class="btn btn-p btn-block" href="/track?t=${encodeURIComponent(data.token)}" style="min-height:54px">${ic('orders', 18)} تابع طلبك</a>
${data.store_whatsapp ? `<a class="btn btn-wa btn-block" href="${esc(waLink(data.store_whatsapp, msg))}" target="_blank" rel="noopener">${ic('wa')} نبّه التاجر على واتساب</a><span class="tiny muted">اختياري: يوصله تنبيه أسرع على جواله.</span>` : ''}
<span class="tiny muted">احفظ رابط المتابعة. تلقاه بعدين في "طلباتي" على هذا الجهاز، أو برقم الطلب وجوالك.</span></div>`, { onClose: () => load() });
}

if (CONFIGURED) load(); else draw();
addEventListener('pageshow', e => { if (e.persisted) load(); });
