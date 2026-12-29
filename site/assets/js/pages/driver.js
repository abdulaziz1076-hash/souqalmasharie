// صفحة السايق: رابط بدون حساب. يشوف من وين يستلم ووين يوصل وكم يحصّل، ويضغط بعد كل خطوة
import { sb, $, esc, ic, money, qs, toast, busy, errMsg, waLink, localPhone, brand, setTitle, CONFIGURED, dayAr, whenAr, regionName, slotText, confirmBox, langBtn } from '../core.js?v=56';
import { gmaps } from '../map.js?v=56';
import { doneSheet, reasonSheet } from './pt-ui.js?v=56';

const app = $('#app'), K = qs('k') || '';
setTitle('توصيل طلب');
document.body.insertAdjacentHTML('afterbegin', `<header class="hdr"><div class="wrap"><div class="hdr-in">${brand('التوصيل')}<span class="grow"></span>${langBtn()}</div></div></header>`);
const box = h => app.innerHTML = `<div class="wrap col" style="max-width:520px;padding-block:16px;gap:14px">${h}</div>`;
const end = (t, d) => box(`<div class="card empty"><h1 class="h3">${t}</h1>${d}</div>`);
async function load() {
  if (!K) return end('الرابط ناقص', 'اطلب من شركة التوصيل ترسل لك الرابط كامل.');
  const { data: h, error } = await sb.rpc('driver_page', { p_key: K });
  if (error) { box(`<div class="card empty"><h1 class="h3">ما قدرنا نفتح الطلب</h1>${esc(errMsg(error))}<div style="margin-top:14px"><button class="btn btn-p" id="ag">جرّب مرة ثانية</button></div></div>`); $('#ag').onclick = load; return; }
  if (!h) return end('الرابط ما عاد يشتغل', 'يمكن الطلب انلغى أو تحول لسايق ثاني. كلم شركة التوصيل.');
  if (h.status === 'delivered') return end('تم التسليم ✓', `شكراً ${esc(h.driver || '')}. الطلب ${esc(h.number)} تقفل.`);
  if (!h.customer) return end('هذا الطلب تقفل', 'ما عليك شي فيه.');
  draw(h);
}
const place = (t, i, name, lines, map, phone, msg) => `<section class="card pad col" style="gap:8px"><span class="small muted row" style="gap:6px">${ic(i, 16)} ${t}</span><b style="font-size:18px">${esc(name || '')}</b>${lines.filter(Boolean).map(l => `<span class="small">${esc(l)}</span>`).join('')}
<div class="g sm-2" style="gap:8px;margin-top:4px">${map ? `<a class="btn btn-l" href="${esc(map)}" target="_blank" rel="noopener">${ic('pin', 18)} الموقع</a>` : ''}${phone ? `<a class="btn btn-l" href="tel:+${esc(phone)}">${ic('phone', 18)} اتصل</a><a class="btn btn-wa"${map ? ' style="grid-column:1/-1"' : ''} href="${waLink(phone, msg)}" target="_blank" rel="noopener">${ic('wa', 18)} واتساب</a>` : ''}</div></section>`;
function draw(h) {
  const s = h.store, c = h.customer, going = h.status === 'picked', loc = /^https:\/\//.test(c.location || '') ? c.location : '';
  const A = place('استلم من', 'store', s.name, [[s.area, s.emirate].filter(Boolean).join('، '), s.loc_note], s.lat ? gmaps(s.lat, s.lng) : '', s.phone, `السلام عليكم، أنا ${h.driver || 'السايق'} من ${h.co}، جاي أستلم الطلب ${h.number}`);
  const Bx = place('وصّل إلى', 'pin', c.name, [[regionName(h.region), c.area].filter(Boolean).join('، '), localPhone(c.phone)], loc, c.phone, `السلام عليكم، أنا ${h.driver || 'السايق'} من ${h.co}، معي طلبك ${h.number}`);
  box(`<div class="card pad col" style="gap:6px;background:var(--g);color:#fff"><span class="small" style="color:#CFE0D6">${esc(h.co)} · طلب ${esc(h.number)}</span><h1 class="h2" style="color:#fff">${going ? 'في الطريق للعميل' : h.status === 'failed' ? 'ما تسلّم للحين' : 'روح استلم من المتجر'}</h1><span class="small" style="color:#CFE0D6">الموعد: ${esc(h.delivery_date ? dayAr(h.delivery_date) + (slotText(h.info) ? ' · ' + slotText(h.info) : '') : h.due_at ? whenAr(h.due_at) : 'أقرب وقت')}</span></div>
<div class="card pad row between"><span>تحصّل من العميل</span><b class="num" style="font-size:22px;color:var(--g)">${h.collect > 0 ? money(h.collect) : 'ولا شي'}</b></div>
${h.reason && h.status === 'failed' ? `<div class="note n-warn small">${esc(h.reason)}</div>` : ''}${h.note ? `<div class="note n-info small">ملاحظة المتجر: ${esc(h.note)}</div>` : ''}
${going ? Bx + A : A + Bx}
<section class="card pad col" style="gap:4px"><b class="small">القطع</b>${h.items.map(i => `<span class="small">${i.qty} × ${esc(i.name)}${i.opt ? ` (${esc(i.opt)})` : ''}</span>`).join('')}</section>
${h.pending && !going ? '<div class="note n-warn">المتجر يعدّل الطلب وينتظر موافقة العميل. لا تستلمه للحين.</div>' : ''}<div class="col" style="gap:8px;position:sticky;bottom:0;background:var(--bg,#F8F5F0);padding-block:10px">${going ? `<button class="btn btn-p btn-block" id="dl" style="min-height:56px;font-size:17px">${ic('check', 20)} سلّمته</button><button class="btn btn-bad btn-block" id="fl">ما قدرت أسلّمه</button>` : h.pending ? '<button class="btn btn-l btn-block" id="rl" style="min-height:56px">حدّث الصفحة</button>' : `<button class="btn btn-p btn-block" id="pk" style="min-height:56px;font-size:17px">${h.status === 'failed' ? 'رايح له مرة ثانية' : 'استلمته من المتجر'}</button>`}</div>`);
  const run = async (a, p = {}) => { const { error } = await sb.rpc('driver_act', { p_key: K, p_action: a, p }); if (error) { toast(errMsg(error), true); load(); return false; } toast('انسجل'); await load(); scrollTo(0, 0); return true; };
  if ($('#rl')) $('#rl').onclick = load;
  if ($('#pk')) $('#pk').onclick = async e => { if (!await confirmBox(h.status === 'failed' ? 'رايح للعميل الحين؟' : 'الطلب معك الحين؟ العميل يوصله تنبيه إنك في الطريق.', 'نعم')) return; busy(e.target, true); await run('picked'); };
  if ($('#dl')) $('#dl').onclick = () => doneSheet(h, amt => run('delivered', { amount: amt }));
  if ($('#fl')) $('#fl').onclick = () => reasonSheet(['ما تسلّم الطلب', ['العميل ما يرد', 'العنوان غلط', 'العميل طلب موعد ثاني', 'العميل رفض يستلم'], '', 'يوصل للشركة والمتجر.'], '', t => run('failed', { text: t }));
}
if (CONFIGURED) load();
