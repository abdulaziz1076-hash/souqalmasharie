// الدعم الفني: نفس الشاشة للعميل والتاجر
import { sb, $, $$, esc, ic, ago, toast, sheet, busy, errMsg } from './core.js?v=39';

export const TICKET_KINDS = {
  account: 'حسابي (الدخول، كلمة المرور، بياناتي)',
  delete: 'أبي أحذف حسابي وبياناتي',
  order: 'طلب أو مشكلة مع متجر',
  store: 'متجري (المنتجات، الإعدادات، الرخصة)',
  bug: 'شي في الموقع ما يشتغل',
  other: 'سؤال أو اقتراح'
};
const ST = { open: ['بانتظار الدعم', 'b-new'], answered: ['وصلك رد', 'b-warn'], closed: ['مغلقة', 'b-ok'] };

// قائمة تذاكري + زر تذكرة جديدة داخل عنصر
export async function supportList(box, { uid, storeId, onChange } = {}) {
  let q = sb.from('tickets').select('*').order('updated_at', { ascending: false }).limit(50);
  q = storeId ? q.or(`user_id.eq.${uid},store_id.eq.${storeId}`) : q.eq('user_id', uid);
  const { data: t, error } = await q;
  if (error) { box.innerHTML = `<div class="note n-bad small">${esc(errMsg(error))}</div>`; return; }
  box.innerHTML = `<div class="col" style="gap:10px">${t.length ? t.map(x => `<button class="card pad row" data-t="${x.id}" style="text-align:right;cursor:pointer;gap:10px;width:100%"><span class="grow col" style="gap:2px"><b>${esc(x.subject)}</b><span class="tiny muted">#${x.id} · ${esc(TICKET_KINDS[x.kind] || '')} · ${ago(x.updated_at)}</span></span><span class="badge ${ST[x.status][1]}">${ST[x.status][0]}</span></button>`).join('') : '<div class="card empty"><b>ما عندك تذاكر</b>إذا عندك أي مشكلة أو سؤال، افتح تذكرة ونرد عليك هني.</div>'}</div>`;
  const re = () => { supportList(box, { uid, storeId, onChange }); onChange?.(); };
  $$('[data-t]', box).forEach(b => b.onclick = () => thread(t.find(x => x.id == b.dataset.t), re));
}

export function newTicket({ kind = '', body = '', onDone } = {}) {
  const s = sheet('تذكرة جديدة', `<form class="col" id="tf" novalidate>
<div class="field"><label class="label" for="tk">وش الموضوع؟</label><select class="select" id="tk" required><option value="">اختر</option>${Object.entries(TICKET_KINDS).map(([k, l]) => `<option value="${k}" ${k === kind ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
<div class="field"><label class="label" for="ts">العنوان <span class="tiny muted" style="font-weight:400">(اختياري)</span></label><input class="input" id="ts" maxlength="120" placeholder="مثال: ما أقدر أدخل حسابي"></div>
<div class="field"><label class="label" for="tb">اشرح لنا</label><textarea class="textarea" id="tb" maxlength="2000" required placeholder="وش صار؟ ومتى؟ وإذا فيه رقم طلب اكتبه">${esc(body)}</textarea></div>
<p class="tiny muted" style="margin:0">${ic('lock', 12)} نشوف حسابك وإيميلك مع التذكرة، فما تحتاج تكتبها.</p>
<div class="err" id="ter" role="alert"></div>
<button class="btn btn-p">أرسل</button></form>`);
  $('#tf', s.body).onsubmit = async e => {
    e.preventDefault();
    const k = $('#tk', s.body).value, b0 = $('#tb', s.body).value.trim();
    if (!k) return $('#ter', s.body).textContent = 'اختر الموضوع';
    if (b0.length < 3) return $('#ter', s.body).textContent = 'اكتب التفاصيل';
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('open_ticket', { p_subject: $('#ts', s.body).value.trim() || null, p_body: b0, p_kind: k });
    busy(b, false); if (error) return $('#ter', s.body).textContent = errMsg(error);
    s.close(); toast('وصلت تذكرتك، ونرد عليك هني'); onDone?.();
  };
}

async function thread(t, re) {
  const { data: m } = await sb.from('ticket_messages').select('*').eq('ticket_id', t.id).order('created_at');
  const s = sheet(t.subject, `<div class="col" style="gap:8px;margin-bottom:12px">${(m || []).map(x => x.sender === 'system' ? `<div class="tiny muted" style="text-align:center">${esc(x.body)} · ${ago(x.created_at)}</div>` : `<div style="max-width:85%;align-self:${x.sender === 'merchant' ? 'flex-start' : 'flex-end'};background:${x.sender === 'merchant' ? 'var(--cream)' : 'var(--okb)'};border-radius:14px;padding:10px 12px"><div class="tiny" style="font-weight:800;color:var(--g)">${x.sender === 'merchant' ? 'أنت' : 'الدعم'}</div><div style="white-space:pre-line;font-size:14px">${esc(x.body)}</div><div class="tiny muted">${ago(x.created_at)}</div></div>`).join('')}</div>
${t.status === 'answered' ? `<form class="col" id="rf"><label class="sr" for="rb">ردك</label><textarea class="textarea" id="rb" maxlength="2000" placeholder="اكتب ردك" required></textarea><div class="row" style="gap:8px"><button class="btn btn-p grow">أرسل</button><button type="button" class="btn btn-l" id="cl">انحلت، أغلق التذكرة</button></div></form>`
      : t.status === 'open' ? '<div class="note n-info small">رسالتك وصلت. تقدر ترد مرة ثانية بعد ما يرد الدعم.</div>' : '<div class="note n-ok small">التذكرة مغلقة.</div>'}`);
  const f = $('#rf', s.body); if (!f) return;
  f.onsubmit = async e => { e.preventDefault(); const b = e.submitter; busy(b, true); const { error } = await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: $('#rb', s.body).value }); busy(b, false); if (error) return toast(errMsg(error), true); s.close(); toast('انرسل ردك'); re(); };
  $('#cl', s.body).onclick = async () => { const { error } = await sb.rpc('reply_ticket', { p_ticket: t.id, p_body: null, p_close: true }); if (error) return toast(errMsg(error), true); s.close(); re(); };
}
