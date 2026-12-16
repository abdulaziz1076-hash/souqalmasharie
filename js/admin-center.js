// js/admin-center.js
// لوحة المشرف: لوحة المعلومات (المهام والأرقام)، ملف المشروع، ومحادثة الدعم.
// admin.html يناديها مرة وحدة: initAdminCenter({ supabase, showToast, escapeHtml, navigateTo })
// وتستخدم دوال admin.html الموجودة (تعديل المنتج، اعتماد الرخصة، الحذف...) من window.

export function initAdminCenter({ supabase, showToast, escapeHtml: esc, navigateTo }) {
  const $ = (id) => document.getElementById(id);
  const S = { overview: null, profileId: null, profileTab: 'overview', ticketId: null, taskFilter: 'all', polling: null };

  // ---------- أدوات صغيرة ----------
  const d = (v) => (v ? new Date(v) : null);
  const fmtDate = (v) => (v ? d(v).toLocaleDateString('ar-AE', { day: 'numeric', month: 'short', year: 'numeric' }) : '—');
  const fmtDateTime = (v) => (v ? d(v).toLocaleString('ar-AE', { day: 'numeric', month: 'short', hour: 'numeric', minute: '2-digit' }) : '—');
  function ago(v) {
    if (!v) return '—';
    const s = Math.round((Date.now() - d(v)) / 1000);
    if (s < 60) return 'الحين';
    const m = Math.round(s / 60); if (m < 60) return `قبل ${m} دقيقة`;
    const h = Math.round(m / 60); if (h < 24) return `قبل ${h} ساعة`;
    const days = Math.round(h / 24); if (days === 1) return 'أمس';
    if (days < 30) return `قبل ${days} يوم`;
    return fmtDate(v);
  }
  function daysLeft(v) { return Math.ceil((d(v) - Date.now()) / 86400000); }
  function leftText(v) {
    const n = daysLeft(v);
    if (n <= 0) return 'ينحذف خلال ساعات';
    if (n === 1) return 'ينحذف بكرة';
    if (n === 2) return 'ينحذف بعد يومين';
    return `ينحذف بعد ${n} أيام`;
  }
  function delta(now, prev) {
    if (!prev && !now) return '<span class="ac-muted">نفس الأسبوع اللي قبله</span>';
    if (!prev) return `<span class="ac-up">جديد هالأسبوع</span>`;
    const p = Math.round(((now - prev) / prev) * 100);
    if (p === 0) return '<span class="ac-muted">نفس الأسبوع اللي قبله</span>';
    return p > 0 ? `<span class="ac-up">▲ ${p}%</span> عن الأسبوع اللي قبله` : `<span class="ac-down">▼ ${Math.abs(p)}%</span> عن الأسبوع اللي قبله`;
  }
  const statusInfo = (p) => ({
    active: ['ok', 'ظاهر للزوار'], suspended: ['bad', 'موقوف من الإدارة'], disabled: ['', 'عطّله صاحبه'],
    deleted: ['', 'محذوف (مخفي)'], pending: ['warn', 'معلّق']
  }[p.status] || ['', p.status || '—']);
  const licenseInfo = (s) => ({
    license_approved: ['ok', 'الرخصة معتمدة'], license_uploaded: ['info', 'الرخصة بانتظارك'],
    license_rejected: ['bad', 'الرخصة مرفوضة'], pending_license: ['', 'ما رفع رخصة'], suspended: ['bad', 'الرخصة موقوفة']
  }[s] || ['', '—']);
  const chip = (tone, text) => `<span class="ac-chip ${tone}">${esc(text)}</span>`;
  const reasonText = (r) => (r === 'trial_expired' ? 'خلصت الفترة التجريبية' : (!r || r === 'removed_by_admin' ? 'حذفه المشرف' : r));

  // ============================================================
  // لوحة المعلومات
  // ============================================================
  async function loadOverview(silent) {
    const box = $('acDashboard');
    if (!silent && box && !S.overview) box.innerHTML = '<div class="ac-card ac-pad ac-muted">جاري التحميل…</div>';
    const { data, error } = await supabase.rpc('admin_overview');
    if (error) {
      if (box) box.innerHTML = `<div class="ac-card ac-pad">تعذر تحميل لوحة المعلومات: ${esc(error.message)}</div>`;
      return;
    }
    S.overview = data;
    updateBadges();
    if (box && $('dashboardTab')?.classList.contains('active')) renderOverview();
  }

  function taskList(o) {
    const t = o.tasks || {};
    const out = [];
    (t.licenses || []).forEach(x => out.push({ kind: 'license', urgent: x.trial_end && daysLeft(x.trial_end) <= 2, x }));
    (t.trials || []).forEach(x => out.push({ kind: 'trial', urgent: true, x }));
    (t.tickets || []).forEach(x => out.push({ kind: 'ticket', x }));
    (t.feedbacks || []).forEach(x => out.push({ kind: 'feedback', x }));
    (t.new_projects || []).forEach(x => out.push({ kind: 'new', x }));
    (t.empty_stores || []).forEach(x => out.push({ kind: 'empty', x }));
    return out;
  }
  const decisionCount = (o) => {
    const t = o.tasks || {};
    return (t.licenses || []).length + (t.trials || []).length + (t.tickets || []).length + (t.feedbacks || []).length;
  };

  function updateBadges() {
    const o = S.overview; if (!o) return;
    const n = decisionCount(o);
    setBadge('dashboard', n);
    setBadge('support', (o.stats || {}).tickets_waiting || 0);
    document.title = (n ? `(${n}) ` : '') + 'لوحة تحكم المشرف – سوق المشاريع';
  }
  function setBadge(tab, n) {
    const btn = document.querySelector(`.sidebar-nav .nav-item[data-tab="${tab}"]`);
    if (!btn) return;
    let b = btn.querySelector('.ac-badge');
    if (!b) { b = document.createElement('span'); b.className = 'badge-side ac-badge'; btn.appendChild(b); }
    b.textContent = n;
    b.style.display = n ? '' : 'none';
    b.classList.toggle('hot', n > 0);
  }

  function renderOverview() {
    const o = S.overview, box = $('acDashboard');
    if (!o || !box) return;
    const st = o.stats || {};
    const tasks = taskList(o);
    const need = decisionCount(o);
    const approvedPct = st.projects_total ? Math.round((st.approved / st.projects_total) * 100) : 0;
    const counts = { all: tasks.length };
    tasks.forEach(t => { counts[t.kind] = (counts[t.kind] || 0) + 1; });
    const filters = [['all', 'الكل'], ['license', 'رخص'], ['trial', 'تجربة تخلص'], ['ticket', 'دعم'], ['feedback', 'شكاوى'], ['new', 'مشاريع جديدة'], ['empty', 'متاجر بدون منتجات']]
      .filter(([k]) => k === 'all' || counts[k]);
    if (!filters.some(([k]) => k === S.taskFilter)) S.taskFilter = 'all';
    const shown = tasks.filter(t => S.taskFilter === 'all' || t.kind === S.taskFilter);

    const weekly = o.weekly_projects || [], daily = o.daily_orders || [];
    const maxW = Math.max(1, ...weekly.map(w => w.n)), maxD = Math.max(1, ...daily.map(x => x.n));
    const live = st.projects_live || 0, trial = st.in_trial || 0, susp = st.suspended || 0, hid = st.hidden_deleted || 0;
    const tot = Math.max(1, live + susp + hid);

    box.innerHTML = `
      <div class="ac-head">
        <div><h2>ملخص اليوم</h2>
          <div class="ac-muted">${esc(new Date().toLocaleDateString('ar-AE', { weekday: 'long', day: 'numeric', month: 'long' }))} · ${need ? `${need} أشياء تحتاج قرارك` : 'ما في شي ينتظر قرارك'} · تتحدث كل دقيقة</div></div>
        <button type="button" class="ac-btn" id="acRefresh"><i class="fas fa-sync-alt"></i> تحديث</button>
      </div>

      <div class="ac-kpis">
        <div class="ac-kpi hot"><span class="lbl">تحتاج قرارك</span><span class="num">${need}</span><span class="sub">رخص، تجارب تخلص، دعم، شكاوى</span></div>
        <div class="ac-kpi"><span class="lbl">متاجر ظاهرة للزوار</span><span class="num">${live}</span><span class="sub">من ${st.projects_total || 0} مشروع · ${st.featured || 0} مميز</span></div>
        <div class="ac-kpi"><span class="lbl">مشاريع جديدة (7 أيام)</span><span class="num">${st.projects_new_7d || 0}</span><span class="sub">${delta(st.projects_new_7d || 0, st.projects_new_prev || 0)}</span></div>
        <div class="ac-kpi"><span class="lbl">في الفترة التجريبية</span><span class="num" style="color:#9a6700">${trial}</span><span class="sub">${st.expired_30d || 0} انحذف تلقائياً آخر 30 يوم</span></div>
        <div class="ac-kpi"><span class="lbl">طلبات (7 أيام)</span><span class="num">${st.orders_7d || 0}</span><span class="sub">${delta(st.orders_7d || 0, st.orders_prev || 0)}</span></div>
        <div class="ac-kpi"><span class="lbl">تذاكر تنتظر ردك</span><span class="num" style="color:#1e3a8a">${st.tickets_waiting || 0}</span><span class="sub">${st.tickets_open || 0} مفتوحة · متوسط ردك ${st.avg_reply_hours == null ? '—' : esc(st.avg_reply_hours) + ' ساعة'}</span></div>
        <div class="ac-kpi"><span class="lbl">نسبة المشاريع المعتمدة</span><span class="num">${approvedPct}%</span><span class="sub">${st.licensed || 0} برخصة معتمدة</span></div>
        <div class="ac-kpi"><span class="lbl">المنتجات والعروض</span><span class="num">${st.products || 0}</span><span class="sub">${st.deals || 0} عرض في المتاجر الظاهرة</span></div>
      </div>

      <div class="ac-cols">
        <div class="ac-main">
          <section class="ac-card" aria-labelledby="acTasksH">
            <div class="ac-row ac-between ac-pad">
              <h3 id="acTasksH" style="font-size:18px">المهام</h3>
              <div class="ac-filters">${filters.map(([k, l]) => `<button type="button" class="ac-filter ${S.taskFilter === k ? 'on' : ''}" data-f="${k}">${l} ${counts[k] || 0}</button>`).join('')}</div>
            </div>
            ${shown.length ? shown.map(renderTask).join('') : '<div class="ac-empty">✅ ما في مهام هنا. كل شي تمام.</div>'}
          </section>

          <div class="ac-cols">
            <section class="ac-card ac-pad" style="flex:1 1 300px;min-width:0">
              <h3 style="font-size:15px">مشاريع جديدة بالأسبوع</h3>
              <div class="ac-bars">${weekly.map((w, i) => `<div class="ac-bar ${i === weekly.length - 1 ? 'now' : ''}"><span class="v">${w.n}</span><div class="fill" style="height:${Math.round((w.n / maxW) * 100)}%"></div><span class="k">${esc(new Date(w.week).toLocaleDateString('ar-AE', { day: 'numeric', month: 'numeric' }))}</span></div>`).join('')}</div>
            </section>
            <section class="ac-card ac-pad" style="flex:1 1 300px;min-width:0">
              <h3 style="font-size:15px">الطلبات باليوم (آخر 14 يوم)</h3>
              <div class="ac-bars">${daily.map((x, i) => `<div class="ac-bar ${i === daily.length - 1 ? 'now' : ''}"><span class="v">${x.n || ''}</span><div class="fill" style="height:${Math.round((x.n / maxD) * 100)}%"></div><span class="k">${new Date(x.day).getDate()}</span></div>`).join('')}</div>
            </section>
          </div>
        </div>

        <aside class="ac-side">
          <section class="ac-card ac-pad">
            <h3 style="font-size:15px">حالة المتاجر</h3>
            <div class="ac-split" aria-hidden="true">
              <div style="width:${(live - Math.min(trial, live)) / tot * 100}%;background:#1A5F44"></div>
              <div style="width:${Math.min(trial, live) / tot * 100}%;background:#D4AF37"></div>
              <div style="width:${susp / tot * 100}%;background:#c2410c"></div>
              <div style="width:${hid / tot * 100}%;background:#94a3b8"></div>
            </div>
            <div class="ac-legend">
              <span><i class="ac-dot" style="background:#1A5F44"></i>معتمد وظاهر ${live - Math.min(trial, live)}</span>
              <span><i class="ac-dot" style="background:#D4AF37"></i>تجربة ${trial}</span>
              <span><i class="ac-dot" style="background:#c2410c"></i>موقوف ${susp}</span>
              <span><i class="ac-dot" style="background:#94a3b8"></i>محذوف مخفي ${hid}</span>
            </div>
          </section>
          <section class="ac-card ac-pad">
            <h3 style="font-size:15px;margin-bottom:10px">الأكثر طلبات (30 يوم)</h3>
            ${(o.top_projects || []).length ? `<ol class="ac-feed">${o.top_projects.map(p => `<li><a href="#project-${p.id}" data-open="${p.id}" style="flex:1">${esc(p.name)}</a><strong>${p.n}</strong></li>`).join('')}</ol>` : '<div class="ac-muted">ما في طلبات آخر 30 يوم.</div>'}
          </section>
          <section class="ac-card ac-pad">
            <h3 style="font-size:15px;margin-bottom:10px">آخر النشاط</h3>
            <ol class="ac-feed">${(o.activity || []).map(renderActivity).join('') || '<li class="ac-muted">ما في نشاط.</li>'}</ol>
          </section>
        </aside>
      </div>`;

    box.querySelectorAll('.ac-filter').forEach(b => b.onclick = () => { S.taskFilter = b.dataset.f; renderOverview(); });
    $('acRefresh').onclick = () => loadOverview();
    bindCommon(box);
  }

  function renderTask(t) {
    const x = t.x, open = (id, label = 'فتح الملف') => `<button type="button" class="ac-btn" data-open="${id}">${label}</button>`;
    const name = (id, n) => `<a href="#project-${id}" data-open="${id}" class="name">${esc(n || 'بدون اسم')}</a>`;
    const row = (tone, label, body, acts, urgent) =>
      `<article class="ac-task ${urgent ? 'urgent' : ''}">${chip(tone, label)}<div class="what">${body}</div><div class="acts">${acts}</div></article>`;
    switch (t.kind) {
      case 'license':
        return row('warn', 'رخصة', `${name(x.id, x.name)}<div class="detail">رفع رخصته ${ago(x.at)}${x.trial_end ? ' · ' + leftText(x.trial_end) + ' إذا ما انعتمد' : ''}</div>`,
          (x.request_id ? `<button type="button" class="ac-btn" data-lic-open="${x.request_id}">عرض الرخصة</button>
           <button type="button" class="ac-btn bad" data-lic="${x.request_id}" data-act="reject">رفض</button>
           <button type="button" class="ac-btn main" data-lic="${x.request_id}" data-act="approve">اعتماد</button>` : open(x.id)), t.urgent);
      case 'trial':
        return row('bad', 'تجربة', `${name(x.id, x.name)}<div class="detail" style="color:#8a1c12">${leftText(x.trial_end)} · ${esc(licenseInfo(x.license)[1])} · ${x.products} منتج</div>`,
          `${open(x.id)}<button type="button" class="ac-btn main" data-approve="${x.id}">موافقة</button>`, true);
      case 'ticket':
        return row('info', 'دعم', `${name(x.project_id, x.name)} · <span dir="ltr" class="ac-muted">#${x.id}</span> <span>${esc(x.subject)}</span><div class="detail">${x.messages > 1 ? 'ردّ التاجر' : 'تذكرة جديدة'} ${ago(x.at)}: «${esc(x.preview || '')}»</div>`,
          `<button type="button" class="ac-btn main" data-ticket="${x.id}">${x.messages > 1 ? 'فتح المحادثة' : 'ردّ'}</button>`);
      case 'feedback':
        return row('purple', x.type === 'complaint' ? 'شكوى' : (x.type === 'report' ? 'بلاغ' : 'اقتراح'),
          `<span class="name">${x.target_type === 'project' && x.target_id ? `عن <a href="#project-${esc(x.target_id)}" data-open="${esc(x.target_id)}">المشروع #${esc(x.target_id)}</a>` : 'من زائر'}</span><div class="detail">«${esc(x.message)}» · ${ago(x.at)}</div>`,
          `<button type="button" class="ac-btn" data-goto="feedbacks">عرض الشكاوى</button>`);
      case 'new':
        return row('ok', 'جديد', `${name(x.id, x.name)}<div class="detail">سجّل ${ago(x.at)} · ${esc(x.emirate || '')} · ${esc(x.category || '')} · ${x.products} منتج</div>`, open(x.id));
      case 'empty':
        return row('', 'بدون منتجات', `${name(x.id, x.name)}<div class="detail">ظاهر للزوار من ${fmtDate(x.at)} وما أضاف ولا منتج</div>`, open(x.id));
    }
    return '';
  }

  function renderActivity(a) {
    const map = {
      project: ['#2563eb', 'مشروع جديد سجّل'], order: ['#1a7f4b', 'طلب جديد'], license: ['#b45309', 'رفع رخصة'],
      message_merchant: ['#2563eb', 'رسالة دعم من التاجر'], message_admin: ['#64748b', 'رديت على تذكرة'], removed: ['#b42318', 'انحذف نهائياً']
    };
    const [color, label] = map[a.kind] || ['#64748b', a.kind];
    const extra = a.kind === 'order' ? ` (${esc(a.extra)})` : (a.kind.startsWith('message') ? `: ${esc(a.extra || '')}` : (a.kind === 'removed' ? ` (${esc(reasonText(a.extra))})` : ''));
    const who = a.project_id && a.kind !== 'removed' ? `<a href="#project-${a.project_id}" data-open="${a.project_id}">${esc(a.name || '')}</a>` : esc(a.name || '');
    return `<li><i class="ac-dot" style="background:${color};margin-top:6px;flex:none"></i><div><strong>${label}</strong> · ${who}${extra}<div class="when">${ago(a.at)}</div></div></li>`;
  }

  // أزرار مشتركة بين لوحة المعلومات وملف المشروع
  function bindCommon(root) {
    root.querySelectorAll('[data-open]').forEach(el => el.onclick = (e) => { e.preventDefault(); openProject(Number(el.dataset.open)); });
    root.querySelectorAll('[data-ticket]').forEach(el => el.onclick = () => openTicketModal(Number(el.dataset.ticket)));
    root.querySelectorAll('[data-goto]').forEach(el => el.onclick = () => navigateTo(el.dataset.goto));
    root.querySelectorAll('[data-approve]').forEach(el => el.onclick = () => approveProject(Number(el.dataset.approve)));
    root.querySelectorAll('[data-lic]').forEach(el => el.onclick = async () => {
      await window.reviewLicense(Number(el.dataset.lic), el.dataset.act);
      await afterChange();
    });
    root.querySelectorAll('[data-lic-open]').forEach(el => el.onclick = async () => {
      const { data } = await supabase.from('project_license_requests').select('license_file_url').eq('id', el.dataset.licOpen).single();
      if (data?.license_file_url) window.openLicense(data.license_file_url);
    });
  }

  async function approveProject(id) {
    const { error } = await supabase.from('projects').update({ approved_at: new Date().toISOString() }).eq('id', id);
    if (error) { showToast(error.message, true); return; }
    showToast('✅ تمت الموافقة، المشروع ما ينحذف');
    await afterChange();
  }

  async function afterChange() {
    await loadOverview(true);
    if ($('projectProfileTab')?.classList.contains('active') && S.profileId) await renderProfile(S.profileId);
  }

  // ============================================================
  // ملف المشروع
  // ============================================================
  async function openProject(id) {
    if (!id) return;
    S.profileId = id;
    if (S.lastProfile !== id) { S.profileTab = 'overview'; S.ticketId = null; }
    S.lastProfile = id;
    navigateTo('projectProfile');
    history.replaceState(null, '', '#project-' + id);
    await renderProfile(id);
  }

  async function renderProfile(id) {
    const box = $('acProfile');
    if (!box) return;
    if (!box.dataset.id || box.dataset.id !== String(id)) box.innerHTML = '<div class="ac-card ac-pad ac-muted">جاري تحميل ملف المشروع…</div>';
    box.dataset.id = id;

    const [proj, owner, products, deals, contacts, orders, licenses, tickets, notes, feedbacks] = await Promise.all([
      supabase.from('projects').select('*').eq('id', id).maybeSingle(),
      supabase.rpc('admin_project_owner', { p_id: id }),
      supabase.from('products').select('*').eq('project_id', id).order('display_order', { ascending: true, nullsFirst: false }),
      supabase.from('deals').select('*').eq('project_id', id),
      supabase.from('contacts').select('*').eq('project_id', id).maybeSingle(),
      supabase.from('admin_order_logs').select('*').eq('project_id', id).order('created_at', { ascending: false }).limit(100),
      supabase.from('project_license_requests').select('*').eq('project_id', id).order('created_at', { ascending: false }),
      supabase.from('support_tickets').select('*').eq('project_id', id).order('created_at', { ascending: false }),
      supabase.from('project_admin_notes').select('*').eq('project_id', id).maybeSingle(),
      supabase.from('feedbacks').select('*').eq('target_type', 'project').eq('target_id', String(id)).order('created_at', { ascending: false })
    ]);
    if (proj.error) { box.innerHTML = `<div class="ac-card ac-pad">تعذر تحميل المشروع: ${esc(proj.error.message)}</div>`; return; }
    if (!proj.data) {
      box.innerHTML = `<button type="button" class="ac-back ac-btn" data-goto="projects">→ كل المشاريع</button>
        <div class="ac-card ac-pad">المشروع رقم ${esc(id)} مو موجود (يمكن انحذف نهائياً).</div>`;
      bindCommon(box); return;
    }
    const P = {
      p: proj.data, owner: (owner.data || [])[0] || null, products: products.data || [], deals: deals.data || [],
      contacts: contacts.data || {}, orders: orders.data || [], licenses: licenses.data || [],
      tickets: (tickets.data || []).sort((a, b) => d(b.last_message_at || b.created_at) - d(a.last_message_at || a.created_at)),
      notes: notes.data?.notes || '', feedbacks: feedbacks.data || []
    };
    S.P = P;
    const p = P.p;
    const [stTone, stText] = statusInfo(p);
    const [licTone, licText] = licenseInfo(p.license_status);
    const pendingReq = P.licenses.find(r => r.status === 'pending');
    const waiting = P.tickets.filter(t => t.status !== 'closed' && t.last_sender === 'merchant').length;
    const trialChip = !p.approved_at && p.trial_end_date && p.status !== 'deleted'
      ? chip(daysLeft(p.trial_end_date) <= 2 ? 'bad' : 'warn', 'تجربة · ' + leftText(p.trial_end_date) + ' إذا ما وافقت')
      : (p.approved_at ? chip('ok', 'موافق عليه') : '');

    const tabs = [
      ['overview', 'نظرة عامة'], ['products', 'المنتجات', P.products.length], ['deals', 'العروض', P.deals.length],
      ['orders', 'الطلبات', P.orders.length], ['license', 'الرخصة', P.licenses.length],
      ['support', 'الدعم الفني', P.tickets.length, waiting], ['log', 'السجل'], ['notes', 'ملاحظاتي']
    ];

    box.innerHTML = `
      <button type="button" class="ac-back ac-btn" data-goto="projects">→ كل المشاريع</button>
      <section class="ac-card ac-pad ac-profile-head" style="margin-bottom:20px">
        <img class="ac-logo" src="${esc(p.image || 'images/default.png')}" alt="" onerror="this.onerror=null;this.src='images/default.png'">
        <div class="ac-title">
          <div class="ac-row"><h2>${esc(p.name_ar)}</h2><span class="ac-muted">${esc(p.name_en || '')}</span>${p.is_featured ? chip('red', 'مميز') : ''}</div>
          <div class="ac-row" style="gap:6px">${chip(stTone, stText)}${trialChip}${chip(licTone, licText)}</div>
          <div class="ac-muted">#${p.id} · ${esc(p.emirate || '')} · ${esc(p.category_ar || '')} · ${esc(p.coverage || '')} · سجّل ${fmtDate(p.created_at)}${P.owner ? ` · صاحبه: <span dir="ltr">${esc(P.owner.email)}</span>` : ' · بدون حساب تاجر'}</div>
          ${p.status_reason && p.status !== 'active' ? `<div class="ac-muted" style="color:#8a1c12">السبب: ${esc(p.status_reason)}</div>` : ''}
        </div>
        <div class="ac-row" style="gap:6px">
          ${pendingReq ? `<button type="button" class="ac-btn main" data-lic="${pendingReq.id}" data-act="approve">اعتماد الرخصة</button><button type="button" class="ac-btn bad" data-lic="${pendingReq.id}" data-act="reject">رفض الرخصة</button>` : ''}
          ${!p.approved_at && p.status !== 'deleted' ? `<button type="button" class="ac-btn ${pendingReq ? '' : 'main'}" data-approve="${p.id}">موافقة</button>` : ''}
          <button type="button" class="ac-btn" id="acFeat">${p.is_featured ? '★ إلغاء التمييز' : '☆ تمييز'}</button>
          <button type="button" class="ac-btn" id="acEdit"><i class="fas fa-edit"></i> تعديل البيانات</button>
          <a class="ac-btn" href="index.html#/family/${p.id}" target="_blank" rel="noopener">عرض في الموقع</a>
          <button type="button" class="ac-btn ${p.status === 'active' ? 'bad' : ''}" id="acToggle">${p.status === 'active' ? 'إيقاف' : 'تفعيل'}</button>
          <button type="button" class="ac-btn bad" id="acDelete">${p.status === 'deleted' ? 'حذف نهائي' : 'حذف'}</button>
        </div>
      </section>

      <div class="ac-cols">
        <section class="ac-card" style="flex:999 1 560px;min-width:0;overflow:hidden">
          <div class="ac-tabs" role="tablist">${tabs.map(([k, l, n, hot]) => `<button type="button" role="tab" class="ac-tab ${S.profileTab === k ? 'on' : ''}" aria-selected="${S.profileTab === k}" data-tab="${k}">${l}${n !== undefined ? ` <span class="n ${hot ? 'hot' : ''}">${hot || n}</span>` : ''}</button>`).join('')}</div>
          <div class="ac-body" id="acTabBody"></div>
        </section>
        <aside class="ac-side">
          <section class="ac-card ac-pad ac-stats">
            <div><div class="num">${P.products.length}</div><div class="ac-muted">منتج</div></div>
            <div><div class="num">${P.deals.length}</div><div class="ac-muted">عرض</div></div>
            <div><div class="num">${P.orders.length}</div><div class="ac-muted">طلب</div></div>
            <div><div class="num" style="color:#1e3a8a">${P.tickets.length}</div><div class="ac-muted">تذكرة دعم</div></div>
          </section>
          <section class="ac-card ac-pad">
            <h3 style="font-size:15px;margin-bottom:10px">التواصل (اللي يشوفه الزوار)</h3>
            ${contactsKv(P.contacts)}
          </section>
          <section class="ac-card ac-pad">
            <h3 style="font-size:15px;margin-bottom:10px">حساب التاجر</h3>
            ${P.owner ? `<dl class="ac-kv"><dt>الإيميل</dt><dd dir="ltr" style="text-align:right">${esc(P.owner.email)}</dd><dt>سجّل</dt><dd>${fmtDate(P.owner.signed_up_at)}</dd><dt>أكّد إيميله</dt><dd>${P.owner.email_confirmed_at ? fmtDate(P.owner.email_confirmed_at) : 'لا'}</dd><dt>آخر دخول</dt><dd>${P.owner.last_sign_in_at ? ago(P.owner.last_sign_in_at) : '—'}</dd></dl>` : '<div class="ac-muted">هالمشروع أضافه المشرف، ما له حساب تاجر.</div>'}
          </section>
        </aside>
      </div>`;

    box.querySelectorAll('.ac-tab').forEach(b => b.onclick = () => { S.profileTab = b.dataset.tab; box.querySelectorAll('.ac-tab').forEach(x => { x.classList.toggle('on', x === b); x.setAttribute('aria-selected', x === b); }); renderTab(); });
    $('acFeat').onclick = async () => { await window.toggleFeatured(p.id); await renderProfile(p.id); };
    $('acEdit').onclick = () => window.editProject(p.id);
    $('acToggle').onclick = async () => { await window.toggleProject(p.id); await afterChange(); };
    $('acDelete').onclick = async () => { await window.deleteProject(p.id); await afterChange(); };
    bindCommon(box);
    renderTab();
  }

  function contactsKv(c) {
    const rows = [['واتساب', c.whatsapp], ['هاتف', c.phone], ['الإيميل', c.email], ['إنستغرام', c.instagram], ['تيك توك', c.tiktok],
      ['سناب شات', c.snapchat], ['تيليجرام', c.telegram], ['فيسبوك', c.facebook], ['X', c.twitter], ['الموقع', c.website]].filter(r => r[1]);
    if (!rows.length) return '<div class="ac-muted">ما أضاف بيانات تواصل.</div>';
    return `<dl class="ac-kv">${rows.map(([k, v]) => `<dt>${k}</dt><dd dir="ltr" style="text-align:right">${esc(v)}</dd>`).join('')}</dl>`;
  }

  function renderTab() {
    const P = S.P, p = P.p, body = $('acTabBody');
    if (!body) return;
    const t = S.profileTab;
    if (t === 'overview') {
      body.innerHTML = `
        <div class="ac-grid" style="grid-template-columns:repeat(auto-fit,minmax(240px,1fr))">
          <div class="ac-card ac-pad"><div class="ac-muted">الوصف</div><p style="margin:8px 0 0;line-height:1.8">${esc(p.description_ar || '—')}</p>${p.long_description_ar ? `<p style="margin:8px 0 0;line-height:1.8;color:#475569;white-space:pre-wrap">${esc(p.long_description_ar)}</p>` : ''}</div>
          <div class="ac-card ac-pad"><div class="ac-muted">الفترة التجريبية والموافقة</div><p style="margin:8px 0 0;line-height:1.8">${p.approved_at ? `موافق عليه من ${fmtDate(p.approved_at)}.` : (p.trial_end_date ? `تخلص ${fmtDateTime(p.trial_end_date)}. ${leftText(p.trial_end_date)} إذا ما وافقت.` : 'ما عنده فترة تجريبية.')}</p></div>
          <div class="ac-card ac-pad"><div class="ac-muted">الظهور في الموقع</div><p style="margin:8px 0 0;line-height:1.8">${p.status === 'active' ? 'ظاهر للزوار' : 'مخفي عن الزوار'}${p.is_featured ? ' · مميز ويطلع أول' : ''} · الترتيب ${esc(p.display_order ?? '—')}${p.adra_license ? ' · عليه شارة (مرخص)' : ''}</p></div>
        </div>
        ${P.feedbacks.length ? `<h3 style="font-size:15px;margin:20px 0 10px">شكاوى وبلاغات عن المشروع (${P.feedbacks.length})</h3>
          <div class="ac-wrap"><table class="ac-table"><thead><tr><th scope="col" style="width:16%">النوع</th><th scope="col" style="width:52%">الرسالة</th><th scope="col" style="width:16%">الحالة</th><th scope="col" style="width:16%">التاريخ</th></tr></thead><tbody>
          ${P.feedbacks.map(f => `<tr><td>${esc(f.type)}</td><td>${esc(f.message)}</td><td>${esc(f.status)}</td><td>${fmtDate(f.created_at)}</td></tr>`).join('')}</tbody></table></div>` : ''}`;
    } else if (t === 'products') {
      body.innerHTML = `<div class="ac-row ac-between" style="margin-bottom:14px"><span class="ac-muted">${P.products.length} منتج</span><button type="button" class="ac-btn main" id="acAddProduct">+ منتج</button></div>
        ${P.products.length ? `<div class="ac-grid">${P.products.map(pr => `
          <div class="ac-item"><img src="${esc(pr.main_image || 'images/default.png')}" alt="" loading="lazy" onerror="this.onerror=null;this.src='images/default.png'">
            <div class="in"><strong>${esc(pr.name_ar)}</strong><span class="ac-muted">${esc(pr.price_ar || pr.price_en || 'السعر عند الطلب')}</span>
              <div class="ac-row" style="gap:6px;margin-top:auto"><button type="button" class="ac-btn" data-edit-product="${esc(pr.id)}">تعديل</button><button type="button" class="ac-btn bad" data-del-product="${esc(pr.id)}">حذف</button></div></div></div>`).join('')}</div>`
        : '<div class="ac-empty">ما أضاف منتجات.</div>'}`;
      $('acAddProduct').onclick = () => addFor('product', p.id);
      body.querySelectorAll('[data-edit-product]').forEach(b => b.onclick = () => window.editProduct(b.dataset.editProduct));
      body.querySelectorAll('[data-del-product]').forEach(b => b.onclick = async () => { await window.deleteProduct(b.dataset.delProduct); await renderProfile(p.id); });
    } else if (t === 'deals') {
      body.innerHTML = `<div class="ac-row ac-between" style="margin-bottom:14px"><span class="ac-muted">${P.deals.length} عرض</span><button type="button" class="ac-btn main" id="acAddDeal">+ عرض</button></div>
        ${P.deals.length ? `<div class="ac-grid">${P.deals.map(dl => `
          <div class="ac-item"><img src="${esc(dl.image || 'images/default.png')}" alt="" loading="lazy" onerror="this.onerror=null;this.src='images/default.png'">
            <div class="in"><strong>${esc(dl.title_ar)}</strong><span class="ac-muted">${dl.expiry_date ? 'ينتهي ' + esc(dl.expiry_date) : 'بدون تاريخ انتهاء'}</span>
              <div class="ac-row" style="gap:6px;margin-top:auto"><button type="button" class="ac-btn" data-edit-deal="${esc(dl.id)}">تعديل</button><button type="button" class="ac-btn bad" data-del-deal="${esc(dl.id)}">حذف</button></div></div></div>`).join('')}</div>`
        : '<div class="ac-empty">ما عنده عروض.</div>'}`;
      $('acAddDeal').onclick = () => addFor('deal', p.id);
      body.querySelectorAll('[data-edit-deal]').forEach(b => b.onclick = () => window.editDeal(b.dataset.editDeal));
      body.querySelectorAll('[data-del-deal]').forEach(b => b.onclick = async () => { await window.deleteDeal(b.dataset.delDeal); await renderProfile(p.id); });
    } else if (t === 'orders') {
      body.innerHTML = P.orders.length ? `<div class="ac-wrap"><table class="ac-table"><thead><tr><th scope="col" style="width:20%">رقم الطلب</th><th scope="col" style="width:24%">العميل</th><th scope="col" style="width:16%">الإجمالي</th><th scope="col" style="width:18%">الحالة</th><th scope="col" style="width:22%">التاريخ</th></tr></thead><tbody>
        ${P.orders.map(o => `<tr><th scope="row"><a href="#" data-order="${esc(o.id)}">${esc(o.order_number)}</a></th><td dir="ltr" style="text-align:right">${esc(o.customer_whatsapp)}</td><td>${esc(o.total_price || '—')}</td><td>${esc(o.status || 'جديد')}</td><td>${fmtDateTime(o.created_at)}</td></tr>`).join('')}
        </tbody></table></div>` : '<div class="ac-empty">ما وصلته طلبات.</div>';
      body.querySelectorAll('[data-order]').forEach(a => a.onclick = (e) => { e.preventDefault(); window.showOrderDetails?.(a.dataset.order); });
    } else if (t === 'license') {
      const st = { pending: ['info', 'بانتظارك'], approved: ['ok', 'معتمدة'], rejected: ['bad', 'مرفوضة'] };
      body.innerHTML = P.licenses.length ? `<div class="ac-wrap"><table class="ac-table"><thead><tr><th scope="col" style="width:22%">رفعها</th><th scope="col" style="width:16%">الحالة</th><th scope="col" style="width:30%">ملاحظة</th><th scope="col" style="width:32%"><span style="position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0)">إجراءات</span></th></tr></thead><tbody>
        ${P.licenses.map(r => `<tr><td>${fmtDateTime(r.created_at)}</td><td>${chip(...(st[r.status] || ['', r.status]))}</td><td>${esc(r.admin_notes || '—')}</td>
          <td><div class="ac-row" style="gap:6px;justify-content:flex-end"><button type="button" class="ac-btn" data-path="${esc(r.license_file_url)}">عرض الملف</button>
          ${r.status === 'pending' ? `<button type="button" class="ac-btn bad" data-lic="${r.id}" data-act="reject">رفض</button><button type="button" class="ac-btn main" data-lic="${r.id}" data-act="approve">اعتماد</button>` : ''}</div></td></tr>`).join('')}
        </tbody></table></div>` : '<div class="ac-empty">ما رفع رخصة.</div>';
      body.querySelectorAll('[data-path]').forEach(b => b.onclick = () => window.openLicense(b.dataset.path));
      bindCommon(body);
    } else if (t === 'support') {
      if (!P.tickets.length) { body.innerHTML = '<div class="ac-empty">ما فتح تذاكر دعم.</div>'; return; }
      if (!S.ticketId || !P.tickets.some(x => x.id === S.ticketId)) S.ticketId = P.tickets[0].id;
      body.innerHTML = `<div class="ac-cols" style="gap:16px">
          <div class="ac-tickets" style="flex:1 1 220px;min-width:0">${P.tickets.map(tk => `
            <button type="button" class="ac-ticket ${tk.id === S.ticketId ? 'on' : ''}" data-tk="${tk.id}">
              <div class="ac-row ac-between" style="gap:6px"><span class="s"><span class="ac-muted" dir="ltr">#${tk.id}</span> ${esc(tk.subject)}</span>${chip(...ticketState(tk))}</div>
              <div class="ac-muted">آخر رسالة ${ago(tk.last_message_at || tk.created_at)}</div></button>`).join('')}</div>
          <div id="acConv" style="flex:999 1 380px;min-width:0"></div></div>`;
      body.querySelectorAll('[data-tk]').forEach(b => b.onclick = () => { S.ticketId = Number(b.dataset.tk); renderTab(); });
      renderConversation($('acConv'), S.ticketId, async () => { await renderProfile(p.id); await loadOverview(true); });
    } else if (t === 'log') {
      const ev = [];
      ev.push([p.created_at, 'سجّل المشروع' + (p.trial_end_date ? ' وبدأت الفترة التجريبية' : '')]);
      if (p.approved_at) ev.push([p.approved_at, 'تمت الموافقة على المشروع']);
      P.licenses.forEach(r => { ev.push([r.created_at, 'رفع رخصة']); if (r.status !== 'pending') ev.push([r.updated_at, r.status === 'approved' ? 'انعتمدت الرخصة' : 'انرفضت الرخصة' + (r.admin_notes ? ': ' + r.admin_notes : '')]); });
      P.tickets.forEach(tk => ev.push([tk.created_at, 'فتح تذكرة دعم: ' + tk.subject]));
      P.orders.slice(0, 20).forEach(o => ev.push([o.created_at, 'طلب ' + o.order_number]));
      if (P.owner?.last_sign_in_at) ev.push([P.owner.last_sign_in_at, 'آخر دخول للوحة التاجر']);
      ev.sort((a, b) => d(b[0]) - d(a[0]));
      body.innerHTML = `<ol class="ac-timeline">${ev.filter(e => e[0]).map(e => `<li><span class="when">${fmtDateTime(e[0])}</span><span>${esc(e[1])}</span></li>`).join('')}</ol>`;
    } else if (t === 'notes') {
      body.innerHTML = `<label for="acNotes" class="ac-muted">ملاحظاتك عن المشروع. التاجر ما يشوفها.</label>
        <textarea id="acNotes" class="ac-notes" style="margin-top:8px" placeholder="مثال: كلمته بالواتساب عن الرخصة يوم الأحد">${esc(P.notes)}</textarea>
        <div class="ac-row" style="justify-content:flex-end;margin-top:10px"><span class="ac-muted" id="acNotesState"></span><button type="button" class="ac-btn main" id="acNotesSave">حفظ</button></div>`;
      $('acNotesSave').onclick = async () => {
        const notes = $('acNotes').value;
        const { error } = await supabase.from('project_admin_notes').upsert({ project_id: p.id, notes, updated_at: new Date().toISOString() });
        if (error) { showToast(error.message, true); return; }
        P.notes = notes; $('acNotesState').textContent = 'انحفظت ✓';
      };
    }
  }

  // إضافة منتج أو عرض لهالمشروع (نفس نافذة الإضافة الموجودة)
  function addFor(kind, id) {
    const sel = $(kind === 'product' ? 'productProjectFilter' : 'dealProjectFilter');
    if (sel && ![...sel.options].some(o => o.value === String(id))) sel.add(new Option(S.P?.p?.name_ar || String(id), String(id)));
    if (sel) sel.value = String(id);
    $(kind === 'product' ? 'addProductBtn' : 'addDealBtn')?.click();
  }

  // ============================================================
  // محادثة الدعم (للمشرف)
  // ============================================================
  // حالة التذكرة من جهة المشرف
  function ticketState(t) {
    if (t.status === 'closed') return ['ok', 'مغلقة'];
    if (t.last_sender === 'admin') return ['warn', 'بانتظار رد التاجر'];
    return ['info', 'تنتظر ردك'];
  }

  // ردود جاهزة (تقدر تعدلها هنا)
  const QUICK_REPLIES = [
    'أهلاً بك، وصلتنا رسالتك ونراجعها الحين، وبنرد عليك بأقرب وقت.',
    'ممكن ترسل لنا صورة للشاشة أو توضح الخطوات اللي سويتها عشان نساعدك أسرع؟',
    'تم حل المشكلة من جهتنا. جرّب الحين وطمّنا، وإذا زبطت تقدر تقفل التذكرة.',
    'شكراً لتواصلك. إذا احتجت أي شي ثاني افتح تذكرة جديدة واختر أنها متابعة لهذي.'
  ];
  const SYSTEM_TEXT = {
    closed_by_admin: 'أغلقت التذكرة', closed_by_merchant: 'التاجر أغلق التذكرة (انحلت مشكلته)',
    reopened_by_admin: 'أعدت فتح التذكرة', closed_no_reply: 'انغلقت تلقائياً: ما رد التاجر خلال 7 أيام من ردك'
  };

  async function renderConversation(box, ticketId, onDone) {
    if (!box) return;
    box.classList.add('ac');  // ألوان وأزرار اللوحة الجديدة داخل النافذة بعد
    box.innerHTML = '<div class="ac-muted">جاري تحميل المحادثة…</div>';
    const [tk, msgs] = await Promise.all([
      supabase.from('support_tickets').select('*').eq('id', ticketId).single(),
      supabase.from('support_messages').select('*').eq('ticket_id', ticketId).order('created_at', { ascending: true }).order('id', { ascending: true })
    ]);
    if (tk.error) { box.innerHTML = `<div class="ac-muted">تعذر تحميل التذكرة: ${esc(tk.error.message)}</div>`; return; }
    const t = tk.data;
    let list = msgs.data || [];
    if (msgs.error || (!list.length && t.message)) {  // قبل تشغيل ملف قاعدة البيانات الجديد
      list = [{ sender: 'merchant', body: t.message, created_at: t.created_at }];
      if (t.admin_reply) list.push({ sender: 'admin', body: t.admin_reply, created_at: t.updated_at });
    }
    const closed = t.status === 'closed';
    const [tone, label] = ticketState(t);
    const waitingLong = !closed && t.last_sender === 'merchant' && (Date.now() - d(t.last_message_at || t.created_at)) > 86400000;
    const msgHtml = (m) => m.sender === 'system'
      ? `<div class="ac-sys">${esc(SYSTEM_TEXT[m.body] || m.body)} · ${fmtDateTime(m.created_at)}</div>`
      : `<div class="ac-msg ${m.sender === 'admin' ? 'admin' : 'merchant'}"><div class="b">${esc(m.body)}</div><div class="m">${m.sender === 'admin' ? 'الدعم (أنت)' : 'التاجر'} · ${fmtDateTime(m.created_at)}</div></div>`;

    box.innerHTML = `
      <div class="ac-row ac-between" style="margin-bottom:10px;align-items:flex-start">
        <div style="min-width:0">
          <h3 style="font-size:16px">${esc(t.subject)}</h3>
          <div class="ac-row" style="gap:6px;margin-top:6px">
            <span class="ac-chip" dir="ltr">#${t.id}</span>${chip(tone, label)}
            ${!closed && t.last_sender === 'merchant' ? `<span class="ac-chip ${waitingLong ? 'bad' : ''}">ينتظر من ${ago(t.last_message_at || t.created_at).replace('قبل ', '')}</span>` : ''}
            ${t.related_ticket_id ? `<span class="ac-muted">متابعة للتذكرة <button type="button" class="ac-link" data-related="${t.related_ticket_id}" dir="ltr">#${t.related_ticket_id}</button></span>` : ''}
          </div>
        </div>
        ${S.profileId !== t.project_id || !$('projectProfileTab')?.classList.contains('active') ? `<button type="button" class="ac-btn" data-open="${t.project_id}">ملف المشروع</button>` : ''}
      </div>
      <div class="ac-chat">${list.map(msgHtml).join('')}</div>
      <div class="ac-reply">
        ${closed ? '<div class="ac-note">التذكرة مغلقة. لو أرسلت رد، ترجع تنفتح والتاجر يقدر يرد عليك.</div>' : ''}
        <div class="ac-row ac-between">
          <label for="acReply" class="ac-muted">ردّك يوصل للتاجر في لوحته، وبعدها يقدر يرد عليك مرة وحدة.</label>
          <select id="acQuick" class="ac-select" aria-label="ردود جاهزة"><option value="">ردود جاهزة…</option>${QUICK_REPLIES.map((q, i) => `<option value="${i}">${esc(q.slice(0, 45))}…</option>`).join('')}</select>
        </div>
        <textarea id="acReply" placeholder="اكتب ردك هنا"></textarea>
        <div class="ac-row ac-between">
          ${closed
            ? '<button type="button" class="ac-btn" data-act="reopen">إعادة فتح بدون رد</button>'
            : '<button type="button" class="ac-btn bad" data-act="close">إغلاق التذكرة</button>'}
          <button type="button" class="ac-btn main" data-act="reply">${closed ? 'إرسال وإعادة فتح' : 'إرسال الرد'}</button>
        </div>
      </div>`;
    const chat = box.querySelector('.ac-chat'); chat.scrollTop = chat.scrollHeight;
    $('acQuick').onchange = (e) => { const q = QUICK_REPLIES[e.target.value]; if (q) { const ta = $('acReply'); ta.value = ta.value ? ta.value + '\n' + q : q; ta.focus(); } e.target.value = ''; };
    box.querySelectorAll('[data-related]').forEach(b => b.onclick = () => {
      const rid = Number(b.dataset.related);
      if (box.id === 'acConv') { S.ticketId = rid; renderTab(); } else openTicketModal(rid);
    });
    bindCommon(box);
    box.querySelectorAll('[data-act]').forEach(b => b.onclick = async () => {
      const act = b.dataset.act, text = $('acReply').value.trim();
      if (act === 'reply' && !text) { showToast('اكتب الرد أول', true); $('acReply').focus(); return; }
      if (act === 'close' && !confirm(text
          ? 'بينرسل ردك وتنغلق التذكرة. التاجر ما يقدر يرد بعدها، ويقدر يفتح تذكرة متابعة. متأكد؟'
          : 'إغلاق التذكرة؟ التاجر ما يقدر يرد بعدها، ويقدر يفتح تذكرة متابعة.')) return;
      box.querySelectorAll('button, textarea, select').forEach(x => x.disabled = true);
      const { error } = await supabase.rpc('admin_reply_ticket', { p_ticket: t.id, p_body: act === 'reopen' ? null : (text || null), p_action: act });
      if (error) { showToast(error.message, true); box.querySelectorAll('button, textarea, select').forEach(x => x.disabled = false); return; }
      showToast(act === 'reply' ? '✅ انرسل ردك، والتذكرة الحين بانتظار رد التاجر' : (act === 'close' ? '✅ انغلقت التذكرة' : '✅ انفتحت التذكرة'));
      if (onDone) await onDone(); else await renderConversation(box, t.id);
    });
  }

  async function openTicketModal(id) {
    const modal = $('ticketReplyModal'), body = $('ticketReplyBody');
    if (!modal || !body) return;
    modal.classList.add('active');
    await renderConversation(body, Number(id), async () => {
      await renderConversation(body, Number(id));
      window.loadSupportTickets?.(1);
      await loadOverview(true);
    });
  }

  // ============================================================
  // ربط مع باقي اللوحة
  // ============================================================
  // لما تنقفل نافذة تعديل (منتج، عرض، مشروع) وملف المشروع مفتوح، نحدّثه
  ['productModal', 'dealModal', 'projectModal'].forEach(mid => {
    const m = $(mid); if (!m) return;
    let was = m.classList.contains('active');
    new MutationObserver(() => {
      const now = m.classList.contains('active');
      if (was && !now && S.profileId && $('projectProfileTab')?.classList.contains('active')) setTimeout(() => renderProfile(S.profileId), 400);
      was = now;
    }).observe(m, { attributes: true, attributeFilter: ['class'] });
  });

  // تحديث كل دقيقة (الأرقام والتنبيهات)
  S.polling = setInterval(() => { if (!document.hidden) loadOverview(true); }, 60000);
  document.addEventListener('visibilitychange', () => { if (!document.hidden) loadOverview(true); });

  window.openProject = openProject;
  window.viewTicket = openTicketModal;
  window.loadAdminOverview = loadOverview;
  window.approveProject = approveProject;
  loadOverview();
}
