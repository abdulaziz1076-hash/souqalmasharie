import { sb, $, $$, esc, ic, chrome, ago, myRole, logout, fav, me, normPhone, localPhone, toast, sheet, busy, errMsg, confirmBox, waLink, SUPPORT_WHATSAPP, ORDER_STATUS, LEVELS, prodCard, storeCard, bindAdds, loadCats, withRating, STORE_PUBLIC, skel, setTitle, CONFIGURED, countAr, pushCard, siteUrl, pubRows } from '../core.js?v=54';
import { supportList, newTicket } from '../support.js?v=54';

chrome({ tab: 'acct', search: false });
setTitle('حسابي');
const app = $('#app');
const L = (i, t, h, ext = false, color = '') => `<a href="${h}"${ext ? ' target="_blank" rel="noopener"' : ''}${color ? ` style="color:${color}"` : ''}>${ic(i)}<span class="grow">${t}</span>${ic('fwd', 16)}</a>`;
const general = `<div class="card" style="padding:4px 16px"><div class="menu-list">
${L('heart', 'المفضلة', '/favorites')}${L('orders', 'طلباتي', '/orders')}${L('help', 'كيف تطلب؟', '/guide?to=order')}${L('users', 'انضم كشريك', '/partners?to=join')}
${L('store', 'عندك مشروع؟ افتح متجرك', '/merchants')}<a href="#feedback" data-feedback>${ic('help')}<span class="grow">شكوى أو اقتراح</span>${ic('fwd', 16)}</a>${L('wa', 'تواصل معنا', waLink(SUPPORT_WHATSAPP, 'السلام عليكم، عندي استفسار عن سوق المشاريع'), true)}${L('shield', 'الشروط', '/terms')}${L('lock', 'الخصوصية', '/privacy')}</div></div>`;

async function boot() {
  app.innerHTML = `<div class="wrap" style="max-width:720px;padding-top:18px">${skel(3, 120)}</div>`;
  const r = CONFIGURED ? await myRole(true).catch(() => null) : null;
  if (!r) return guest();
  const code = new URLSearchParams(location.search).get('invite');
  const pc = (new URLSearchParams(location.search).get('partner') || '').replace(/[^a-f0-9]/g, ''), pn = pc && !r.partner ? (await sb.rpc('partner_claim', { p_code: pc, p_ok: false })).data : null;
  const inv = (r.invites || []).find(i => i.code === code) || r.invites?.[0];
  let prof = r.profile;
  if (!prof) { const { data } = await sb.rpc('ensure_profile', { p_name: me.get().name || null, p_phone: me.get().phone ? normPhone(me.get().phone) : null }); prof = data || { name: me.get().name || '', points: 0, orders_done: 0, level: 'new' }; }
  await fav.sync(r.uid).catch(() => {});
  const lv = prof.level || 'new';
  const next = lv === 'new' ? ['موثوق', 3] : lv === 'trusted' ? ['نجم', 15] : null;
  const pct = next ? Math.min(100, Math.round(prof.orders_done / next[1] * 100)) : 100;
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px"><h1 class="sr">حسابي</h1>
${pn ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">لوحة ${esc(pn)}</b><span class="small muted">هذا رابط لوحتك في سوق المشاريع. تنربط بحسابك أنت، وبعدها تقدر تضيف موظفينك منها.</span><span class="small">أنت داخل بـ <b dir="ltr">${esc(r.email || '')}</b></span><button class="btn btn-p" id="pcOk">اربطها بحسابي وافتحها</button></div>` : pc && !r.partner ? '<div class="note n-warn">رابط لوحة الشريك مب صحيح أو انستخدم من قبل. كلّم إدارة سوق المشاريع ترسل لك رابط جديد.</div>' : ''}
${inv ? `<div class="card pad col" style="gap:10px;border:2px solid var(--gold)"><b class="h3">دعوة عمل: ${inv.scope !== 'platform' ? esc(inv.store || 'متجر') : 'فريق سوق المشاريع'}</b><span class="small muted">إذا قبلت، تفتح لك لوحة العمل بالصلاحيات اللي اختارها لك صاحبها.</span><button class="btn btn-p" id="invOk">اقبل الدعوة</button></div>` : code && !r.store && !r.admin ? `<div class="note n-warn">الدعوة لإيميل ثاني أو انلغت. أنت داخل بـ <b dir="ltr">${esc(r.email || '')}</b>. اطلع وادخل بالإيميل اللي وصلته الدعوة.</div>` : ''}
${!r.store && !r.admin ? '<div id="pushBox" hidden></div>' : ''}
${r.admin ? `<a class="lvlcard" href="/admin">${ic('shield', 22)}<span class="grow"><b>لوحة الإدارة</b><span class="small" style="display:block">أنت مشرف في سوق المشاريع</span></span>${ic('fwd', 18)}</a>` : ''}
${r.partner ? `<a class="lvlcard" href="/partner" style="background:#EAF2EE;border-color:#CFE3D7;color:var(--g)">${ic({ accountant: 'chart', supplier: 'box', sponsor: 'gift' }[r.partner.kind] || 'truck', 22)}<span class="grow"><b>لوحة الشريك: ${esc(r.partner.name)}</b><span class="small" style="display:block">${{ accountant: 'متاجرك وحساباتها', supplier: 'طلبات السعر ومنتجاتك', sponsor: 'برامجكم والمتاجر المسجلة' }[r.partner.kind] || 'طلبات التوصيل والأسعار والحساب'}</span></span>${ic('fwd', 18)}</a>` : ''}
${r.store ? `<a class="lvlcard" href="/dashboard" style="background:#EAF2EE;border-color:#CFE3D7;color:var(--g)">${ic('store', 22)}<span class="grow"><b>${r.staff ? 'لوحة العمل' : 'لوحة متجري'}: ${esc(r.store.name)}</b><span class="small" style="display:block">الطلبات والمنتجات والإعدادات</span></span>${ic('fwd', 18)}</a>` : ''}
<div class="card pad col" style="gap:12px">
  <div class="row" style="gap:12px"><span class="ring" style="width:54px;height:54px;background:#EAF2EE">${ic('user', 26)}</span>
  <div class="grow col" style="gap:4px"><b style="font-size:17px">${esc(prof.name || 'بدون اسم')}</b><span class="tiny muted" dir="ltr" style="text-align:right">${esc(r.email || '')}</span></div><span class="badge ${LEVELS[lv][1]}">${LEVELS[lv][0]}</span></div>
  <div class="col" style="gap:6px"><div class="row between small"><b>${countAr(prof.points, 'نقطة')} · ${countAr(prof.orders_done, 'طلب')} مكتمل</b>${next ? `<span class="muted">باقي ${countAr(Math.max(0, next[1] - prof.orders_done), 'طلب')} لمستوى "${next[0]}"</span>` : '<span class="muted">أعلى مستوى</span>'}</div>
  <div class="bar"><span style="width:${pct}%"></span></div>
  <span class="tiny muted" style="line-height:1.7">10 نقاط لكل طلب يكتمل، و5 إذا قيّمت. المتجر يشوف مستواك مع طلبك ويطمئن لك، خصوصاً في الطلبات الكبيرة.</span></div>
</div>

<section class="col" style="gap:10px"><div class="row between"><h2 class="h3">المفضلة</h2><a href="/favorites" class="small">الكل</a></div>
<div class="tabs" role="tablist"><button role="tab" aria-selected="true" data-t="product">المنتجات (${fav.all('product').length})</button><button role="tab" aria-selected="false" data-t="store">المتاجر (${fav.all('store').length})</button></div>
<div class="g sm-2 md-3" id="favs"></div></section>

<section class="card" style="padding:12px 16px 4px"><div class="row between"><h2 class="h3">آخر طلباتي</h2><a href="/orders" class="small">الكل</a></div><div id="ords" class="menu-list">${skel(2, 50)}</div></section>

<section class="card" style="padding:4px 16px"><div class="menu-list">
<button id="edit">${ic('edit')}<span class="grow">اسمي ورقم جوالي</span>${ic('fwd', 16)}</button>
<button id="sec">${ic('lock')}<span class="grow">الإيميل وكلمة المرور</span>${ic('fwd', 16)}</button>
<button id="sup">${ic('help')}<span class="grow">الدعم الفني (تذاكري)</span>${ic('fwd', 16)}</button>
${general.match(/<div class="menu-list">([\s\S]*)<\/div><\/div>$/)[1].replace(r.store ? /<a href="\/merchants">[\s\S]*?<\/a>/ : /$^/, '')}
<button id="del" style="color:var(--bad)">${ic('trash')}<span class="grow">${r.store && !r.staff ? 'احذف حسابي ومتجري' : 'احذف حسابي وبياناتي'}</span>${ic('fwd', 16)}</button>
<button id="out">${ic('logout')}<span class="grow">تسجيل الخروج</span></button></div></section>
</div>`;
  const po = $('#pcOk'); if (po) po.onclick = async () => { busy(po, true); const { data, error } = await sb.rpc('partner_claim', { p_code: pc, p_ok: true }); if (error || !data) { busy(po, false); return toast(error ? errMsg(error) : 'الرابط انستخدم من قبل', true); } sessionStorage.removeItem('sq_role'); location.replace('/partner'); };
  const io = $('#invOk'); if (io) io.onclick = async () => {
    busy(io, true); const { data, error } = await sb.rpc('staff_accept', { p_code: inv.code });
    if (error) { busy(io, false); return toast(errMsg(error), true); }
    sessionStorage.removeItem('sq_role'); location.replace({ platform: '/admin', partner: '/partner' }[data.scope] || '/dashboard');
  };
  pushCard($('#pushBox'), { title: 'تنبيه طلباتك على جوالك', why: 'يوصلك إشعار إذا المتجر قبل طلبك أو جهّزه أو رد على مشكلتك', test: true });

  const favTab = async k => {
    $$('[data-t]').forEach(b => b.setAttribute('aria-selected', b.dataset.t === k));
    const ids = fav.all(k);
    if (!ids.length) { $('#favs').innerHTML = `<div class="card empty" style="grid-column:1/-1"><b>ما فيه ${k === 'product' ? 'منتجات' : 'متاجر'} مفضلة</b>اضغط القلب على أي ${k === 'product' ? 'منتج' : 'متجر'} عشان ترجع له بسرعة.</div>`; return; }
    $('#favs').innerHTML = skel(2, 200);
    if (k === 'product') {
      const ps = await pubRows('products', ids.slice(0, 12));
      const sids = [...new Set((ps || []).map(p => p.store_id))];
      const ss = await pubRows('stores', sids);
      const list = (ps || []).map(p => ({ ...p, img: p.images?.[0], available: p.is_available, store: (ss || []).find(s => s.id === p.store_id) })).filter(p => p.store);
      $('#favs').innerHTML = list.map(p => prodCard(p)).join('') || '<div class="card empty" style="grid-column:1/-1"><b>المنتجات المفضلة ما عادت متوفرة</b></div>';
      bindAdds($('#favs'), list);
    } else {
      await loadCats();
      const data = await pubRows('stores', ids.map(Number).filter(Boolean));
      $('#favs').innerHTML = (data || []).map(s => storeCard(withRating(s))).join('') || '<div class="card empty" style="grid-column:1/-1"><b>المتاجر المفضلة ما عادت متاحة</b></div>';
    }
  };
  $$('[data-t]').forEach(b => b.onclick = () => favTab(b.dataset.t));
  favTab('product');

  sb.rpc('my_orders').then(({ data }) => {
    const list = (data || []).slice(0, 3);
    $('#ords').innerHTML = list.length ? list.map(o => `<a href="/track?t=${encodeURIComponent(o.token)}"><span class="grow col" style="gap:2px"><b class="small">${esc(o.number)} · ${esc(o.store_name)}</b><span class="tiny muted">${ago(o.created_at)}</span></span><span class="badge ${ORDER_STATUS[o.status][1]}">${ORDER_STATUS[o.status][0]}</span></a>`).join('') : '<p class="small muted" style="padding:8px 0;margin:0">ما فيه طلبات على حسابك للحين.</p>';
  });

  $('#out').onclick = () => logout();
  $('#sec').onclick = () => securitySheet(r.email || '');
  $('#edit').onclick = () => {
    const s = sheet('بياناتي', `<form class="col" id="pf"><div class="field"><label class="label" for="pn">الاسم</label><input class="input" id="pn" maxlength="60" value="${esc(prof.name || '')}"></div>
<div class="field"><label class="label" for="pp">الجوال</label><input class="input" id="pp" inputmode="tel" dir="ltr" style="text-align:right" value="${esc(localPhone(prof.phone))}" placeholder="05xxxxxxxx"><span class="hint">يطلع تلقائياً في السلة.</span></div><button class="btn btn-p">احفظ</button></form>`);
    $('#pf', s.body).onsubmit = async e => {
      e.preventDefault(); const b = e.submitter; busy(b, true);
      const name = $('#pn', s.body).value.trim(), phone = normPhone($('#pp', s.body).value);
      const { error } = await sb.rpc('ensure_profile', { p_name: name || null, p_phone: phone || null }); busy(b, false);
      if (error) return toast(errMsg(error), true);
      me.set('name', name); me.set('phone', localPhone(phone)); sessionStorage.removeItem('sq_role'); s.close(); toast('انحفظ'); boot();
    };
  };
  $('#sup').onclick = () => {
    const s = sheet('الدعم الفني', `<div class="col" style="gap:12px"><button class="btn btn-p" id="nt">${ic('plus', 18)} تذكرة جديدة</button><div id="tl"></div></div>`);
    const go = () => supportList($('#tl', s.body), { uid: r.uid, storeId: r.store?.id });
    $('#nt', s.body).onclick = () => newTicket({ onDone: go });
    go();
  };
  $('#del').onclick = async () => {
    if (r.admin) return toast('حساب المشرف ما ينحذف من هني.', true);
    if (r.store) {
      if (!await confirmBox(`حسابك مربوط بمتجر "${r.store.name}". نرسل طلب حذف للدعم، ويحذفون الحساب والمتجر ويأكدون لك في التذكرة.`, 'أرسل طلب الحذف', true)) return;
      const { error } = await sb.rpc('open_ticket', { p_subject: 'طلب حذف الحساب والمتجر', p_body: `أبي أحذف حسابي ومتجري "${r.store.name}" نهائياً.`, p_kind: 'delete' });
      if (error) return toast(errMsg(error), true);
      return toast('وصل طلبك للدعم. تابعه من "الدعم الفني"');
    }
    if (!await confirmBox('بنحذف حسابك نهائياً: الاسم، الجوال، النقاط والمفضلة. طلباتك القديمة تبقى عند المتاجر بدون ربط بحسابك. ما تقدر ترجع الحساب. متأكد؟', 'احذف حسابي نهائياً', true)) return;
    const { error } = await sb.rpc('delete_my_data'); if (error) return toast(errMsg(error), true);
    ['sq_name', 'sq_me', 'sq_area', 'sq_fav_v3'].forEach(k => localStorage.removeItem(k));
    toast('انحذف حسابك'); setTimeout(() => logout(), 900);
  };
}

// تغيير الإيميل أو كلمة المرور: لازم كلمة المرور الحالية، عشان لو أحد مسك جواله وهو داخل
async function securitySheet(email) {
  const { data: { user } } = await sb.auth.getUser();
  const google = !(user?.identities || []).some(i => i.provider === 'email') && (user?.app_metadata?.providers || [user?.app_metadata?.provider]).includes('google') && !(user?.app_metadata?.providers || []).includes('email');
  if (google) return sheet('الإيميل وكلمة المرور', `<p class="lead" style="margin:0;line-height:1.9">أنت تدخل بحساب Google (<b dir="ltr">${esc(email)}</b>)، فكلمة المرور والإيميل تتغير من Google نفسه.</p>`);
  const pw = (id, l, ac) => `<div class="field"><label class="label" for="${id}">${l}</label><input class="input" id="${id}" type="password" autocomplete="${ac}" required></div>`;
  const s = sheet('الإيميل وكلمة المرور', `<div class="col" style="gap:14px"><div class="tabs" role="tablist"><button type="button" role="tab" data-k="pw" aria-selected="true">كلمة المرور</button><button type="button" role="tab" data-k="em" aria-selected="false">الإيميل</button></div>
<form class="col" id="scf" novalidate></form></div>`);
  const cur = async v => { const { error } = await sb.auth.signInWithPassword({ email, password: v }); return error ? (/invalid/i.test(error.message) ? 'كلمة المرور الحالية غلط' : errMsg(error)) : ''; };
  let k = 'pw';
  const draw = () => {
    $$('[data-k]', s.body).forEach(b => b.setAttribute('aria-selected', b.dataset.k === k));
    $('#scf', s.body).innerHTML = (k === 'pw' ? pw('sc0', 'كلمة المرور الحالية', 'current-password') + pw('sc1', 'كلمة المرور الجديدة (8 أحرف أو أكثر)', 'new-password')
      : `<p class="small muted" style="margin:0">إيميلك الحالي: <b dir="ltr">${esc(email)}</b></p><div class="field"><label class="label" for="sc2">الإيميل الجديد</label><input class="input" id="sc2" type="email" autocomplete="email" dir="ltr" style="text-align:right" required></div>` + pw('sc0', 'كلمة المرور الحالية', 'current-password'))
      + `<div class="err" id="sce" role="alert"></div><button class="btn btn-p">${k === 'pw' ? 'غيّر كلمة المرور' : 'أرسل رسالة التأكيد'}</button><a class="link small" href="/login?reset=1" id="scfg" style="align-self:center">نسيت كلمة المرور الحالية؟</a>`;
    $('#scfg', s.body).onclick = async e => { e.preventDefault(); const { error } = await sb.auth.resetPasswordForEmail(email, { redirectTo: siteUrl() + 'login?reset=1' }); toast(error ? errMsg(error) : 'أرسلنا لك رابط على إيميلك تغير منه كلمة المرور', !!error); };
  };
  draw();
  $$('[data-k]', s.body).forEach(b => b.onclick = () => { k = b.dataset.k; draw(); });
  $('#scf', s.body).onsubmit = async e => {
    e.preventDefault(); const er = m => { $('#sce', s.body).textContent = m; }, b = e.submitter; er('');
    const old = $('#sc0', s.body).value, np = $('#sc1', s.body)?.value, ne = $('#sc2', s.body)?.value.trim();
    if (k === 'em' && !/^\S+@\S+\.\S+$/.test(ne)) return er('اكتب الإيميل صح'); if (k === 'em' && ne.toLowerCase() === email.toLowerCase()) return er('هذا نفس إيميلك الحالي');
    if (!old) return er('اكتب كلمة المرور الحالية'); if (k === 'pw' && np.length < 8) return er('كلمة المرور الجديدة لازم 8 أحرف أو أكثر'); if (k === 'pw' && np === old) return er('الجديدة نفس الحالية، اختر غيرها');
    busy(b, true); const bad = await cur(old); if (bad) { busy(b, false); return er(bad); }
    const { error } = k === 'pw' ? await sb.auth.updateUser({ password: np }) : await sb.auth.updateUser({ email: ne }, { emailRedirectTo: siteUrl() + 'confirmed?chg=1' });
    busy(b, false); if (error) return er(errMsg(error));
    if (k === 'pw') { s.close(); return toast('تغيرت كلمة المرور'); }
    s.close(); sheet('باقي التأكيد', `<div class="col" style="gap:10px;text-align:center;align-items:center"><span class="ring" style="background:var(--licb)">${ic('mail', 30)}</span><p class="lead" style="margin:0;line-height:1.9">أرسلنا رسالة إلى <b dir="ltr">${esc(ne)}</b>، ويمكن توصل رسالة ثانية على إيميلك القديم. أكد من كل رسالة وصلتك.<br>لين تأكد، دخولك يبقى بالإيميل الحالي. ولو طلعت في السبام، انقلها للوارد أول.</p></div>`);
  };
}

function guest() {
  const code = (new URLSearchParams(location.search).get('invite') || '').replace(/[^a-f0-9]/g, ''), pc = (new URLSearchParams(location.search).get('partner') || '').replace(/[^a-f0-9]/g, ''), nx = encodeURIComponent('/account' + (code ? '?invite=' + code : pc ? '?partner=' + pc : ''));
  app.innerHTML = `<div class="wrap col" style="max-width:720px;padding-block:18px;gap:14px">
${pc ? '<div class="note n-gold"><b>هذا رابط لوحة الشريك.</b> ادخل بحسابك أو افتح حساب جديد، وبعدها نربطها فيه.</div>' : ''}${code ? '<div class="note n-gold"><b>وصلتك دعوة عمل.</b> ادخل بالإيميل اللي وصلته الدعوة، وإذا ما عندك حساب افتح واحد بنفس الإيميل.</div>' : ''}
<div class="card pad col" style="gap:12px;text-align:center;align-items:center;padding:22px">
  <span class="ring" style="background:#EAF2EE">${ic('user', 30)}</span>
  <h1 class="h2">حسابك في سوق المشاريع</h1>
  <p class="lead" style="margin:0">تقدر تطلب بدون حساب. الحساب يخلي طلباتك ومفضلتك معك في أي جهاز، وتجمع نقاط ويطلع مستواك للمتاجر.</p>
  <div class="g sm-2" style="gap:8px;width:100%;max-width:420px"><a class="btn btn-p" href="/login?next=${nx}">دخول</a><a class="btn btn-l" href="/login?mode=signup&next=${nx}">حساب جديد</a></div>
  <span class="tiny muted">أصحاب المتاجر والمشرفين يدخلون من نفس المكان، ونوديهم للوحتهم.</span>
</div>
${general}</div>`;
}

boot();
