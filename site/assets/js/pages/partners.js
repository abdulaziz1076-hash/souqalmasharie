import { sb, $, $$, esc, ic, chrome, qs, EMIRATES, errMsg, busy, toast, waLink, setTitle, CONFIGURED, myRole } from '../core.js?v=52';
import { pic, site } from './pt-ui.js?v=52';

chrome({ active: 'partners', tab: 'acct', search: false, ad: true });
setTitle('الشركاء');
const KINDS = {
  delivery: { t: 'شركة توصيل', i: 'truck', d: 'توصل لك طلبات المتاجر جاهزة بالعنوان والمبلغ.', l: ['أسعارك لكل إمارة، والمتجر يختارك بضغطة', 'رابط لكل سايق بدون حساب', 'كشف حساب واضح مع كل متجر'], f: 'المناطق اللي تغطونها، أنواع التوصيل (عادي، مبرد، نفس اليوم)، والأسعار التقريبية' },
  courier: { t: 'مندوب مستقل', i: 'user', d: 'توصل بسيارتك؟ خذ طلبات من متاجر منطقتك.', l: ['تكتب سعرك بنفسك', 'تقبل اللي يناسب وقتك', 'تعرف كم تحصّل من كل طلب'], f: 'المناطق اللي توصل لها، أوقاتك، ونوع سيارتك' },
  supplier: { t: 'مورد', i: 'box', d: 'تغليف، علب، ملصقات، أو مواد خام للمشاريع.', l: ['قائمة منتجاتك بأسعارها وأقل كمية', 'المتاجر تطلب عرض سعر وترد من لوحتك', 'تتابع كل طلب لين يستلمه المتجر'], f: 'وش توردون (تغليف، علب، ملصقات، مواد خام)، أقل كمية، ومناطق التوصيل' },
  accountant: { t: 'محاسب مستقل', i: 'chart', d: 'تمسك حسابات أكثر من متجر من مكان واحد.', l: ['فواتير وسندات وضريبة كل متجر شهر بشهر', 'تنزلها Excel، وتكتب ملاحظاتك على المعاملة', 'تعلّم الشهر "تمت مراجعته" والمتجر يشوفها'], f: 'خبرتك، خدماتك (مسك دفاتر، إقرار ضريبي)، ورقم رخصتك إذا عندك، وأتعابك التقريبية' },
  sponsor: { t: 'جهة داعمة', i: 'gift', d: 'تدعمون المشاريع المنزلية بتمويل أو تدريب أو خصومات.', l: ['برامجكم توصل كل المتاجر في لوحتها', 'المتاجر تسجل بضغطة، والأسماء توصلكم مرتبة', 'شعاركم مع الداعمين في الموقع'], f: 'نوع الدعم (تمويل، تدريب، خصم، معرض)، ومين يستفيد منه' }
};
let kind = KINDS[qs('k')] ? qs('k') : 'delivery';
const app = $('#app');
app.innerHTML = `<section class="sec" style="background:var(--g);color:#fff"><div class="wrap col" style="gap:12px;max-width:860px"><span class="kicker" style="color:var(--gold2)">شركاء سوق المشاريع</span><h1 class="h1" style="color:#fff">اخدم المشاريع المنزلية في الإمارات من لوحة وحدة</h1><p class="lead" style="color:#CFE0D6;margin:0">توصيل، توريد، محاسبة، أو دعم. نضيفك في الدليل، ونعطيك لوحتك، والمتاجر تتعامل معك مباشرة. بدون رسوم، والمنصة ما تاخذ نسبة.</p>
<div class="row wrapx" style="gap:10px"><a class="btn btn-g" href="#join">انضم كشريك</a><a class="btn" id="mine" href="/login?next=%2Fpartner" style="border:1.5px solid rgba(255,255,255,.4);color:#fff">عندي لوحة، أدخل</a></div></div></section>
<div class="wrap col" style="padding-block:22px;gap:22px">
<section class="g sm-1 md-2 lg-3" style="gap:12px" aria-label="أنواع الشركاء">${Object.entries(KINDS).map(([k, v]) => `<article class="card pad col" style="gap:10px"><div class="row" style="gap:12px"><span class="ring" style="width:46px;height:46px;background:#EAF2EE">${ic(v.i, 22)}</span><h2 class="h3">${v.t}</h2></div><p class="small muted" style="margin:0;line-height:1.8">${v.d}</p><ul class="pt-ul">${v.l.map(x => `<li>${ic('check', 15)}<span>${x}</span></li>`).join('')}</ul><a class="btn btn-l btn-sm" href="#join" data-pk="${k}" style="margin-top:auto">انضم</a></article>`).join('')}
<article class="card pad col" style="gap:10px;background:var(--licb);border-color:#EBDDB8"><h2 class="h3">عندك متجر؟</h2><p class="small" style="margin:0;line-height:1.9;color:#5A430A">الشركاء كلهم داخل لوحة متجرك في قسم "الشركاء": ترسل للتوصيل، وتطلب أسعار الموردين، وتربط محاسبك.</p><a class="btn btn-p btn-sm" href="/merchants" id="stL" style="margin-top:auto">افتح متجرك</a></article></section>
<section id="spB" hidden></section>
<section id="join" class="g lg-2" style="gap:16px;align-items:start;scroll-margin-top:90px">
<div class="card pad col" style="gap:14px"><h2 class="h3">كيف تنضم؟</h2><ol class="pt-how"><li>ترسل بياناتك من هني.</li><li>الإدارة تراجعها وتتواصل معك على الواتساب.</li><li>يوصلك رابط لوحتك، تدخل بحسابك وتنربط فيه.</li><li>تكمّل أسعارك وبياناتك، والمتاجر تشوفك.</li></ol><div class="note n-info small">الاتفاق والدفع بينك وبين المتجر مباشرة. المنصة ما تستلم أي مبلغ.</div></div>
<form class="card pad col" id="pf" novalidate style="gap:12px"><h2 class="h3">بياناتك</h2>
<fieldset style="border:0;margin:0;padding:0"><legend class="label">أنت</legend><div class="g sm-2" style="gap:8px">${Object.entries(KINDS).map(([k, v]) => `<label class="choice"><input type="radio" name="jk" value="${k}" ${k === kind ? 'checked' : ''}><span class="row" style="gap:6px">${ic(v.i, 18, 'style="color:var(--g)"')}<b style="font-size:13.5px">${v.t}</b></span></label>`).join('')}</div></fieldset>
<div class="field"><label class="label" for="org">الاسم (الشركة أو الجهة أو اسمك)</label><input class="input" id="org" maxlength="120" required></div>
<div class="field"><label class="label" for="cn">اسم الشخص المسؤول</label><input class="input" id="cn" maxlength="80" autocomplete="name"></div>
<div class="field"><label class="label" for="em2">الإمارة</label><select class="select" id="em2"><option value="">كل الإمارات</option>${EMIRATES.map(e => `<option>${e}</option>`).join('')}</select></div>
<div class="g sm-1 md-2" style="gap:10px"><div class="field"><label class="label" for="ph">الجوال (واتساب)</label><input class="input" id="ph" inputmode="tel" dir="ltr" style="text-align:right" autocomplete="tel" placeholder="05xxxxxxxx"></div><div class="field"><label class="label" for="ml">الإيميل</label><input class="input" id="ml" type="email" dir="ltr" style="text-align:right" autocomplete="email"></div></div>
<div class="field"><label class="label" for="dt">التفاصيل</label><textarea class="textarea" id="dt" maxlength="1500"></textarea></div>
<label class="check small"><input type="checkbox" id="ok"><span>أوافق إن الإدارة تتواصل معي، وتعرض اسمي ورقمي في دليل الشركاء بعد المراجعة.</span></label>
<div class="err" id="er" role="alert"></div><button class="btn btn-p">أرسل</button></form></section></div>`;

const ph = () => { $('#dt').placeholder = KINDS[kind].f; }; ph();
$$('[name=jk]').forEach(r => r.onchange = () => { kind = r.value; ph(); });
$$('[data-pk]').forEach(a => a.addEventListener('click', () => { kind = a.dataset.pk; $(`[name=jk][value=${kind}]`).checked = true; ph(); }));
$('#pf').onsubmit = async ev => {
  ev.preventDefault(); if (!CONFIGURED) return; const v = id => $(id).value.trim();
  if (v('#org').length < 2) return $('#er').textContent = 'اكتب الاسم';
  if (!v('#ph') && !v('#ml')) return $('#er').textContent = 'اكتب الجوال أو الإيميل عشان نتواصل معك';
  if (!$('#ok').checked) return $('#er').textContent = 'وافق على التواصل والعرض في الدليل';
  const b = ev.submitter; busy(b, true); $('#er').textContent = '';
  const { error } = await sb.rpc('submit_partner', { p_kind: kind, p_org: v('#org'), p_contact: v('#cn') || null, p_emirate: v('#em2') || null, p_phone: v('#ph') || null, p_email: v('#ml') || null, p_details: v('#dt') || null }); busy(b, false);
  if (error) return $('#er').textContent = errMsg(error);
  $('#pf').innerHTML = `<div class="col" style="gap:10px;align-items:center;text-align:center;padding:20px 0"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 30)}</span><b class="h3">وصلنا طلبك</b><p class="small muted" style="margin:0">نراجعه ونتواصل معك قريب، ونرسل لك رابط لوحتك.</p></div>`; toast('وصلنا طلبك');
};
if (CONFIGURED) {
  myRole().then(r => { if (r?.partner) { $('#mine').href = '/partner'; $('#mine').textContent = 'افتح لوحتي'; } if (r?.store) { $('#stL').href = '/dashboard/partners'; $('#stL').textContent = 'شوف الشركاء في لوحتك'; } }).catch(() => { });
  sb.rpc('sponsors_public').then(({ data }) => { if (data?.length) { $('#spB').hidden = false; $('#spB').innerHTML = `<h2 class="h2" style="margin-bottom:10px">يدعمون المشاريع المنزلية</h2><div class="pt-sp">${data.map(s => `<${s.website ? `a href="${esc(site(s.website))}" target="_blank" rel="noopener"` : 'div'} class="card">${pic(s.logo, 'gift', 44, 12)}<b class="small">${esc(s.name)}</b></${s.website ? 'a' : 'div'}>`).join('')}</div>`; } });
}
