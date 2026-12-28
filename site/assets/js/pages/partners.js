import { sb, $, $$, esc, ic, chrome, qs, EMIRATES, errMsg, busy, toast, waLink, skel, setTitle, sheet, CONFIGURED, countAr, myRole, partnersOpen, SOON } from '../core.js?v=48';

chrome({ active: 'partners', tab: 'acct', search: false, ad: true });
setTitle('الشركاء');
const KINDS = {
  delivery: { t: 'شركة توصيل', i: 'truck', f: 'المناطق اللي تغطونها، أنواع التوصيل (عادي، مبرد، نفس اليوم)، والأسعار التقريبية' },
  courier: { t: 'مندوب مستقل', i: 'truck', f: 'المناطق اللي توصل لها، أوقاتك، ونوع سيارتك' },
  supplier: { t: 'مورد', i: 'box', f: 'وش توردون (تغليف، علب، ملصقات، مواد خام)، أقل كمية، ومناطق التوصيل' }
};
const TABS = [['', 'الكل'], ['delivery', 'التوصيل والمناديب'], ['supplier', 'الموردين']];
let tab = ['delivery', 'courier', 'supplier'].includes(qs('k')) ? (qs('k') === 'courier' ? 'delivery' : qs('k')) : '';
let em = (qs('em') || '').split(',').filter(e => EMIRATES.includes(e)), joinKind = qs('k') && KINDS[qs('k')] ? qs('k') : 'delivery', ALL = [];
const app = $('#app');
// الدليل للمسجلين بس، ونموذج "انضم كشريك" مفتوح للكل
const R0 = CONFIGURED ? await myRole().catch(() => null) : null;
// الدليل للمتاجر (داخل لوحتهم) والمشرف بس، ونموذج "انضم كشريك" مفتوح للكل
const R = R0 && (R0.store || R0.admin) ? R0 : null;
if (R && R0.store && !R0.admin && qs('to') !== 'join') location.replace('/dashboard/partners');

const open = await partnersOpen();
app.innerHTML = `<div class="pagehead"><div class="wrap col" style="gap:6px"><h1 class="h2">دليل الشركاء ${open ? '' : SOON}</h1><p class="small">شركات توصيل ومناديب وموردين، يخدمون المشاريع المنزلية في الإمارات.</p></div></div>
<div class="wrap col" style="padding-block:16px;gap:14px">
${R ? `  <div class="scroll-x" id="tabs" role="tablist">${TABS.map(([k, l]) => `<button class="chip" role="tab" data-k="${k}">${l}</button>`).join('')}</div>
  <div class="mk-bar" style="display:flex"><button class="mk-btn" id="ebtn" type="button">${ic('pin', 18)}<span>الإمارة</span><b class="mk-n" id="en"></b></button></div>
  <div class="mk-sub" style="display:flex"><div class="mk-pills" id="pills"></div><span class="tiny muted" id="cnt"></span></div>
  <div class="g md-2 lg-3" id="list">${skel(3, 150)}</div>
  <div class="note n-info small">الشركاء في الدليل يتفقون مع المتجر مباشرة على الأسعار والتفاصيل. إذا صارت مشكلة مع شريك، بلغنا على واتساب الدعم.</div>` : `<div class="card pad col" style="gap:10px;align-items:center;text-align:center"><span class="ring" style="background:#EAF2EE;color:var(--g)">${ic('users', 26)}</span><b>${open ? 'دليل الشركاء للمتاجر' : 'نتفق الحين مع أول الشركاء'}</b><p class="small muted" style="margin:0;line-height:1.9">${open ? '' : 'أول ما ينضمون، '}شركات التوصيل والموردين تطلع للمتاجر داخل لوحة متجرهم. إذا عندك مشروع منزلي افتح متجرك.</p><a class="btn btn-p" href="/merchants">افتح متجرك</a></div>`}
  <section id="join" class="g lg-2" style="gap:16px;align-items:start;scroll-margin-top:90px;margin-top:10px">
    <div class="card pad col" style="gap:12px"><h2 class="h3">انضم كشريك</h2>
      <p style="margin:0;line-height:1.9;color:var(--ink2)">المتاجر عندنا تحتاج توصيل يومي، ومواد تغليف ومواد خام، ودعم يكبر مشاريعهم. سجل بياناتك، ونراجعها ونضيفك في الدليل، والمتاجر تتواصل معك مباشرة.</p>
      <ul style="list-style:none;margin:0;padding:0;display:flex;flex-direction:column;gap:8px">${['ظهور في دليل الشركاء لكل المتاجر', 'لوحة لشركات التوصيل: تكتب أسعارك، وتوصلك الطلبات، وترسل للسايق رابط جاهز', 'طلبات عروض أسعار مباشرة على واتساب'].map(x => `<li class="row" style="gap:8px;align-items:flex-start"><span style="color:var(--ok);margin-top:3px">${ic('check', 16)}</span>${x}</li>`).join('')}</ul></div>
    <form class="card pad col" id="pf" novalidate style="gap:12px">
      <fieldset style="border:0;margin:0;padding:0"><legend class="label">أنت</legend><div class="g sm-2" style="gap:8px">${Object.entries(KINDS).map(([k, v]) => `<label class="choice"><input type="radio" name="jk" value="${k}" ${k === joinKind ? 'checked' : ''}><span class="row" style="gap:6px">${ic(v.i, 18, 'style="color:var(--g)"')}<b style="font-size:13.5px">${v.t}</b></span></label>`).join('')}</div></fieldset>
      <div class="field"><label class="label" for="org">الاسم (الشركة أو الجهة أو اسمك)</label><input class="input" id="org" maxlength="120" required></div>
      <div class="field"><label class="label" for="cn">اسم الشخص المسؤول</label><input class="input" id="cn" maxlength="80" autocomplete="name"></div>
      <div class="field"><label class="label" for="em2">الإمارة</label><select class="select" id="em2"><option value="">كل الإمارات</option>${EMIRATES.map(e => `<option>${e}</option>`).join('')}</select></div>
      <div class="g sm-1 md-2" style="gap:10px"><div class="field"><label class="label" for="ph">الجوال (واتساب)</label><input class="input" id="ph" inputmode="tel" dir="ltr" style="text-align:right" autocomplete="tel" placeholder="05xxxxxxxx"></div>
      <div class="field"><label class="label" for="ml">الإيميل</label><input class="input" id="ml" type="email" dir="ltr" style="text-align:right" autocomplete="email"></div></div>
      <div class="field"><label class="label" for="dt">التفاصيل</label><textarea class="textarea" id="dt" maxlength="1500"></textarea></div>
      <label class="check small"><input type="checkbox" id="ok"><span>أوافق إن الإدارة تتواصل معي، وتعرض اسمي ورقمي في دليل الشركاء بعد المراجعة.</span></label>
      <div class="err" id="er" role="alert"></div>
      <button class="btn btn-p">أرسل</button>
    </form>
  </section>
</div>`;

const ph = () => $('#dt').placeholder = KINDS[joinKind].f;
ph();
$$('[name=jk]').forEach(r => r.onchange = () => { joinKind = r.value; ph(); });

function draw() {
  $$('[data-k]').forEach(b => b.classList.toggle('on', b.dataset.k === tab));
  const list = ALL.filter(p => KINDS[p.kind] && (!tab || p.kind === tab || (tab === 'delivery' && p.kind === 'courier')) && (!em.length || !p.emirates?.length || em.some(e => p.emirates.includes(e))));
  $('#en').textContent = em.length || ''; $('#ebtn').classList.toggle('on', em.length > 0);
  $('#pills').innerHTML = em.map(e => `<button class="chip on" data-rm="${esc(e)}">${esc(e)} ${ic('x', 14)}</button>`).join('');
  $$('#pills [data-rm]').forEach(b => b.onclick = () => { em = em.filter(x => x !== b.dataset.rm); sync(); });
  $('#cnt').textContent = ALL.length ? `${countAr(list.length, 'شريك')}` : '';
  $('#list').innerHTML = list.length ? list.map(p => {
    const k = KINDS[p.kind];
    const msg = p.kind === 'supplier' ? `السلام عليكم، شفتكم في دليل شركاء سوق المشاريع. عندي مشروع منزلي وأبي عرض سعر على:` : p.kind === 'sponsor' ? 'السلام عليكم، شفتكم في دليل شركاء سوق المشاريع، وأبي أعرف عن برامجكم.' : 'السلام عليكم، شفتكم في دليل شركاء سوق المشاريع. عندي طلبات أبي أوصلها، كم الأسعار؟';
    return `<article class="card pad col" style="gap:10px">
<div class="row" style="gap:12px"><span style="width:52px;height:52px;border-radius:14px;background:#EAF2EE;color:var(--g);overflow:hidden;display:flex;align-items:center;justify-content:center;flex:none">${p.logo_url ? `<img src="${esc(p.logo_url)}" alt="" style="width:100%;height:100%;object-fit:cover">` : ic(k.i, 24)}</span>
<div class="grow col" style="gap:4px"><b>${esc(p.name)}</b><span class="row wrapx" style="gap:4px"><span class="badge b-new">${k.t}</span>${p.is_featured ? '<span class="badge b-feat">شريك مميز</span>' : ''}</span></div></div>
${p.services ? `<span class="small" style="font-weight:700">${esc(p.services)}</span>` : ''}
${p.about ? `<p class="small muted clamp2" style="margin:0;line-height:1.8">${esc(p.about)}</p>` : ''}
<span class="tiny muted">${ic('pin', 12)} ${p.emirates?.length ? p.emirates.map(esc).join('، ') : 'كل الإمارات'}</span>
<div class="row wrapx" style="gap:8px;margin-top:auto">${p.whatsapp ? `<a class="btn btn-wa btn-sm grow" href="${waLink(p.whatsapp, msg)}" target="_blank" rel="noopener">${ic('wa', 16)} ${'اطلب عرض سعر'}</a>` : ''}${p.phone ? `<a class="btn btn-l btn-sm" href="tel:${esc(p.phone)}" aria-label="اتصال">${ic('phone', 16)}</a>` : ''}${p.website ? `<a class="btn btn-l btn-sm" href="${esc(/^https?:/.test(p.website) ? p.website : 'https://' + p.website)}" target="_blank" rel="noopener" aria-label="الموقع">${ic('globe', 16)}</a>` : ''}${p.instagram ? `<a class="btn btn-l btn-sm" href="https://instagram.com/${esc(p.instagram.replace(/^@/, ''))}" target="_blank" rel="noopener" aria-label="انستقرام">${ic('insta', 16)}</a>` : ''}</div>
</article>`;
  }).join('') : `<div class="card empty" style="grid-column:1/-1"><b>الدليل في بدايته</b>${ALL.length ? 'ما فيه شركاء بهذا الفلتر. جرّب إمارة ثانية.' : 'نراجع طلبات الشركاء الحين. إذا عندك شركة توصيل أو كنت مندوب أو مورد، سجل تحت وكن من أول الشركاء.'}<div style="margin-top:12px"><a class="btn btn-l" href="#join">انضم كشريك</a></div></div>`;
}
if (R) $$('[data-k]').forEach(b => b.onclick = () => { tab = b.dataset.k; sync(); });
function sync() { const q = new URLSearchParams(); if (tab) q.set('k', tab); if (em.length) q.set('em', em.join(',')); history.replaceState(null, '', '/partners' + (q.toString() ? '?' + q : '')); draw(); }
if (R) $('#ebtn').onclick = () => {
  let sel = [...em];
  const sh = sheet('الإمارة', `<div class="col" style="gap:14px"><p class="tiny muted" style="margin:0">تقدر تختار أكثر من إمارة. نعرض الشركاء اللي يغطونها.</p><div class="mk-grid multi">${['', ...EMIRATES].map(e => `<button type="button" class="mk-opt" data-e="${e}"><i></i><span>${e || 'كل الإمارات'}</span></button>`).join('')}</div>
<div class="mk-foot"><button class="btn btn-l" id="eclr" type="button">مسح</button><button class="btn btn-p grow" id="eok" type="button">اعرض</button></div></div>`);
  const paint = () => $$('[data-e]', sh.body).forEach(b => b.classList.toggle('on', b.dataset.e ? sel.includes(b.dataset.e) : !sel.length));
  $$('[data-e]', sh.body).forEach(b => b.onclick = () => { const e = b.dataset.e; sel = !e ? [] : sel.includes(e) ? sel.filter(x => x !== e) : [...sel, e]; paint(); });
  $('#eclr', sh.body).onclick = () => { sel = []; paint(); };
  $('#eok', sh.body).onclick = () => { em = sel; sh.close(); sync(); };
  paint();
};

$('#pf').onsubmit = async ev => {
  ev.preventDefault();
  if (!CONFIGURED) return;
  const v = id => $(id).value.trim();
  if (v('#org').length < 2) return $('#er').textContent = 'اكتب الاسم';
  if (!v('#ph') && !v('#ml')) return $('#er').textContent = 'اكتب الجوال أو الإيميل عشان نتواصل معك';
  if (!$('#ok').checked) return $('#er').textContent = 'وافق على التواصل والعرض في الدليل';
  const b = ev.submitter; busy(b, true); $('#er').textContent = '';
  const { error } = await sb.rpc('submit_partner', { p_kind: joinKind, p_org: v('#org'), p_contact: v('#cn') || null, p_emirate: v('#em2') || null, p_phone: v('#ph') || null, p_email: v('#ml') || null, p_details: v('#dt') || null });
  busy(b, false);
  if (error) return $('#er').textContent = errMsg(error);
  $('#pf').innerHTML = `<div class="col" style="gap:10px;align-items:center;text-align:center;padding:20px 0"><span class="ring" style="background:var(--okb);color:var(--ok)">${ic('check', 30)}</span><b class="h3">وصلنا طلبك</b><p class="small muted" style="margin:0">نراجعه ونتواصل معك قريب، وبعدها تطلع في الدليل.</p></div>`;
  toast('وصلنا طلبك');
};

if (R) {
  const { data } = await sb.from('partners').select('*').eq('is_active', true).order('is_featured', { ascending: false }).order('created_at', { ascending: false });
  ALL = data || [];
}
if (R) draw();

