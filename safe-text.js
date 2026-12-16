// js/safe-text.js
// يحوّل أي نص جاي من قاعدة البيانات إلى نص آمن قبل ما ينحط في الصفحة.
// يمنع إن أحد يكتب كود (HTML أو JavaScript) في اسم مشروع أو وصف منتج
// ويشتغل عند الزوار.

const SAFE_MAP = {
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '’',  // علامة ’ بدل ' عشان ما تكسر النصوص داخل onclick
  '`': 'ˋ',
  '\\': '/'
};

/** نص واحد → نص آمن للعرض */
export function safeText(value) {
  if (value === null || value === undefined) return value;
  return String(value).replace(/[&<>"'`\\]/g, ch => SAFE_MAP[ch]);
}

/** يمر على كائن أو مصفوفة كاملة ويأمّن كل النصوص اللي فيها */
export function sanitizeDeep(value) {
  if (typeof value === 'string') return safeText(value);
  if (Array.isArray(value)) return value.map(sanitizeDeep);
  if (value && typeof value === 'object') {
    const out = {};
    for (const key of Object.keys(value)) out[key] = sanitizeDeep(value[key]);
    return out;
  }
  return value;
}
