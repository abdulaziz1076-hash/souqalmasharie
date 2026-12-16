// js/dashboard-i18n.js
// ترجمة لوحة التاجر للإنجليزي.
// الفكرة: النصوص تبقى مكتوبة بالعربي في الصفحة، وهالملف يبدّلها بالإنجليزي
// إذا الزائر مختار English من الصفحة الرئيسية. أي نص جديد ينضاف للصفحة
// (رسائل، جداول، نوافذ) يتترجم تلقائياً إذا كان موجود في القاموس تحت.
//
// لإضافة نص جديد: اكتبه بالعربي في الصفحة كالعادة، وأضف سطر هنا:
//   'النص العربي': 'English text',
//
// بيانات التاجر نفسها (أسماء المنتجات...) ما تتترجم: حطها داخل عنصر فيه data-no-i18n

import { lang, OPTIONS_EN } from './page-i18n.js';

export { lang };

export const EN = {
  ...OPTIONS_EN,

  // ---------- العنوان والقائمة ----------
  'لوحة تحكم المشروع | سوق المشاريع': 'Project dashboard | Souq Almasharie',
  'سوق المشاريع': 'Souq Almasharie',
  'لوحة التحكم': 'Dashboard',
  'بيانات المشروع': 'Project details',
  'المنتجات': 'Products',
  'العروض': 'Deals',
  'التواصل': 'Contact',
  'الرخصة': 'License',
  'الطلبات': 'Orders',
  'الدعم الفني': 'Support',
  'البيانات': 'Details',
  'منتجات': 'Products',
  'عروض': 'Deals',
  'تواصل': 'Contact',
  'رخصة': 'License',
  'طلبات': 'Orders',
  'دعم': 'Support',
  'مرحباً': 'Hi',
  'إعادة تنشيط الحساب': 'Reactivate account',
  'تعطيل الحساب': 'Disable account',
  'حذف الحساب': 'Delete account',
  'تسجيل الخروج': 'Log out',

  // ---------- تأكيد الإيميل ----------
  '⚠️ مشروعك غير ظاهر للجمهور': '⚠️ Your project is not visible to the public',
  'لم تقم بتأكيد بريدك الإلكتروني بعد. يرجى الضغط على الزر أدناه لإرسال رابط التأكيد.': "You haven't confirmed your email yet. Press the button below to send the confirmation link.",
  'لم تقم بتأكيد بريدك الإلكتروني بعد. اضغط على الزر أدناه لإرسال رابط التأكيد.': "You haven't confirmed your email yet. Press the button below to send the confirmation link.",
  '📧 إرسال رابط التأكيد': '📧 Send confirmation link',
  '⏳ يرجى الانتظار': '⏳ Please wait',
  'دقيقة قبل إعادة الإرسال.': 'minutes before resending.',
  'دقيقة.': 'minutes.',
  '✅ يمكنك إرسال رابط التأكيد الآن.': '✅ You can send the confirmation link now.',
  'الرجاء تسجيل الدخول أولاً': 'Please log in first',
  '⚠️ تم تجاوز حد الإرسال. انتظر ساعة ثم حاول مجدداً.': '⚠️ Sending limit reached. Wait an hour and try again.',
  '✅ تم إرسال رابط التأكيد. تحقق من بريدك (بما في ذلك Spam).': '✅ Confirmation link sent. Check your inbox (and Spam).',
  '⏳ انتظر 30 دقيقة قبل إعادة الإرسال.': '⏳ Wait 30 minutes before resending.',
  '✅ تم إرسال رابط التأكيد إلى بريدك الإلكتروني.': '✅ Confirmation link sent to your email.',
  '❌ حدث خطأ غير متوقع. حاول مجدداً.': '❌ Something went wrong. Try again.',

  // ---------- بيانات المشروع ----------
  'حفظ التغييرات': 'Save changes',
  'اسم المشروع (عربي)': 'Project name (Arabic)',
  'اسم المشروع (إنجليزي)': 'Project name (English)',
  'الوصف القصير (عربي)': 'Short description (Arabic)',
  'الوصف القصير (إنجليزي)': 'Short description (English)',
  'الوصف الطويل (عربي)': 'Long description (Arabic)',
  'الوصف الطويل (إنجليزي)': 'Long description (English)',
  'الإمارة': 'Emirate',
  'نطاق التغطية': 'Coverage',
  'التصنيف الرئيسي': 'Main category',
  'مرخص (تتفعل تلقائياً بعد ما تعتمد الإدارة رخصتك)': 'Licensed (turns on automatically once the admin approves your license)',
  'شعار المشروع': 'Project logo',
  'لا يوجد شعار': 'No logo',
  'تم حفظ البيانات': 'Saved',
  'خطأ في تحميل بيانات المشروع: ': 'Error loading project data: ',
  'لم يتم العثور على المشروع': 'Project not found',
  'حدث خطأ غير متوقع في تحميل بيانات المشروع': 'Something went wrong loading your project',

  // ---------- المنتجات ----------
  'إضافة منتج': 'Add product',
  'لا توجد منتجات. أضف منتجك الأول.': 'No products yet. Add your first product.',
  'السعر عند الطلب': 'Price on request',
  'الأول': 'Already first',
  'الأخير': 'Already last',
  'حذف المنتج': 'Delete product',
  'هل أنت متأكد؟': 'Are you sure?',
  'تم الحذف': 'Deleted',
  'الاسم (عربي)': 'Name (Arabic)',
  'الاسم (إنجليزي)': 'Name (English)',
  'الصورة الرئيسية': 'Main image',
  'صور إضافية (عدة صور)': 'Extra images (several)',
  'السعر (عربي)': 'Price (Arabic)',
  'السعر (إنجليزي)': 'Price (English)',
  'التصنيف (عربي)': 'Category (Arabic)',
  'التصنيف (إنجليزي)': 'Category (English)',
  'نوع المنتج (عربي)': 'Product type (Arabic)',
  'نوع المنتج (إنجليزي)': 'Product type (English)',
  'تفاصيل إضافية (عربي)': 'More details (Arabic)',
  'تفاصيل إضافية (إنجليزي)': 'More details (English)',
  'تعديل المنتج': 'Edit product',
  'تم حفظ المنتج': 'Product saved',
  'تم حفظ العرض': 'Deal saved',
  'تم حفظ التواصل': 'Contact details saved',
  'تم الحفظ': 'Saved',
  'حفظ': 'Save',
  'إلغاء': 'Cancel',

  // ---------- العروض ----------
  'إضافة عرض': 'Add deal',
  'لا توجد عروض.': 'No deals yet.',
  'حذف العرض': 'Delete deal',
  'تأكيد؟': 'Confirm?',
  'العنوان (عربي)': 'Title (Arabic)',
  'العنوان (إنجليزي)': 'Title (English)',
  'الصورة': 'Image',
  'الوصف (عربي)': 'Description (Arabic)',
  'الوصف (إنجليزي)': 'Description (English)',
  'الشارة (عربي)': 'Badge (Arabic)',
  'الشارة (إنجليزي)': 'Badge (English)',
  'تاريخ الانتهاء': 'Expiry date',

  // ---------- التواصل ----------
  'بيانات التواصل': 'Contact details',
  'واتساب (مع رمز الدولة)': 'WhatsApp (with country code)',
  'هاتف': 'Phone',
  'البريد الإلكتروني': 'Email',
  '(اختياري – يظهر للزوار إذا كتبته)': '(optional – shown to visitors if you add it)',
  'اتركه فاضي إذا ما تبيه يظهر': "Leave empty if you don't want it shown",
  'إنستغرام': 'Instagram',
  'تيليجرام': 'Telegram',
  'سناب شات': 'Snapchat',
  'تيك توك': 'TikTok',
  'فيسبوك': 'Facebook',
  'تويتر (X)': 'X (Twitter)',
  'موقع إلكتروني': 'Website',
  'حفظ بيانات التواصل': 'Save contact details',

  // ---------- الرخصة ----------
  'الرخصة التجارية': 'Trade license',
  'ملف الرخصة (صورة/PDF - حد 5MB)': 'License file (image/PDF – max 5MB)',
  'رفع الرخصة': 'Upload license',
  'لم يتم رفع الرخصة بعد.': 'No license uploaded yet.',
  'جاري المراجعة.': 'Under review.',
  'معتمد.': 'Approved.',
  'مرفوض، أعد رفع ملف صحيح.': 'Rejected, please upload a valid file.',
  'يرجى اختيار ملف': 'Please choose a file',
  'تم رفع الرخصة، جاري المراجعة': 'License uploaded, under review',

  // ---------- الطلبات ----------
  'إدارة الطلبات': 'Orders',
  'لا توجد طلبات حتى الآن': 'No orders yet',
  'رقم الطلب': 'Order no.',
  'العميل': 'Customer',
  'الإجمالي': 'Total',
  'الحالة': 'Status',
  'التاريخ': 'Date',
  'جديد': 'New',
  'قيد التجهيز': 'Preparing',
  'تم التسليم': 'Delivered',
  'ملغي': 'Cancelled',
  'تم تحديث حالة الطلب بنجاح': 'Order status updated',
  '⚠️ حدث خطأ غير متوقع في تحميل الطلبات': '⚠️ Something went wrong loading orders',
  'لم يتم تحديد المشروع': 'No project selected',

  // ---------- الدعم ----------
  'تذكرة جديدة': 'New ticket',
  'تذكرة دعم جديدة': 'New support ticket',
  'الموضوع': 'Subject',
  'الرسالة': 'Message',
  'إرسال': 'Send',
  'املأ الحقول': 'Please fill in the fields',
  'تم الإرسال': 'Sent',
  '⚠️ حدث خطأ غير متوقع في تحميل التذاكر': '⚠️ Something went wrong loading tickets',

  // ---------- الحساب ----------
  'تأكيد': 'Confirm',
  'إعادة تنشيط': 'Reactivate',
  'سيتم إعادة تفعيل المشروع': 'Your project will be reactivated',
  'تم التنشيط': 'Reactivated',
  'سيتم تعطيل المشروع': 'Your project will be disabled',
  'تم التعطيل': 'Disabled',
  'سيتم حذف المشروع': 'Your project will be deleted',
  'تأكيد نهائي': 'Final confirmation',
  'حدث خطأ غير متوقع': 'Something went wrong',
  '⏳ جاري تسجيل الدخول... يرجى الانتظار': '⏳ Signing you in... please wait',
  '⚠️ انتهت مهلة تسجيل الدخول. يرجى تسجيل الدخول يدوياً.': '⚠️ Sign-in timed out. Please log in manually.',

  // ---------- حالة المتجر ----------
  'متجرك موقوف من الإدارة ومخفي عن الزوار': 'Your store was suspended by the admin and is hidden from visitors',
  'تواصل مع الإدارة لمعرفة السبب وطريقة إعادة التفعيل.': 'Contact the admin to find out why and how to reactivate it.',
  'تواصل مع الدعم': 'Contact support',
  'متجرك معطل ومخفي عن الزوار': 'Your store is disabled and hidden from visitors',
  'أنت عطلت متجرك. تقدر ترجّعه في أي وقت.': 'You disabled your store. You can bring it back any time.',
  'إعادة التفعيل': 'Reactivate',
  'متجرك محذوف ومخفي عن الزوار': 'Your store is deleted and hidden from visitors',
  'لو تبي ترجعه، تواصل مع الإدارة.': 'To bring it back, contact the admin.',
  'بياناتك محفوظة. لو تبي ترجعه، راسل الدعم الفني.': 'Your data is kept. To bring it back, message support.',
  'متجرك قيد المراجعة': 'Your store is under review',
  'بيظهر للزوار بعد ما توافق عليه الإدارة.': 'It will be shown to visitors once the admin approves it.',
  'متجرك فعّال وظاهر للزوار': 'Your store is live and visible to visitors',
  'رخصتك معتمدة، وتظهر شارة (مرخص) على متجرك.': 'Your license is approved and the (Licensed) badge shows on your store.',
  'رخصتك وصلت وهي قيد المراجعة. بتشوف النتيجة هنا أول ما تنراجع.': "We received your license and it's under review. You'll see the result here.",
  'متجرك ظاهر للزوار، لكن رخصتك مرفوضة': 'Your store is visible, but your license was rejected',
  'ارفع رخصة صحيحة عشان تحصل على شارة (مرخص).': 'Upload a valid license to get the (Licensed) badge.',
  'ارفع رخصتك عشان تحصل على شارة (مرخص) وتزيد ثقة الزبائن.': 'Upload your license to get the (Licensed) badge and win customer trust.',
  'رخصتك وصلت وهي قيد المراجعة.': "We received your license and it's under review.",
  'ارفع رخصتك عشان تنراجع ويتعتمد متجرك.': 'Upload your license so it can be reviewed and your store approved.',
  'مرحباً، ': 'Hi, ',
  'السبب: ': 'Reason: ',
  'رخصتك مرفوضة: ': 'License rejected: ',
  'لا توجد تذاكر بعد.': 'No tickets yet.',
  'مفتوحة': 'Open',
  'قيد المعالجة': 'In progress',
  'مغلقة': 'Closed',
  'رد الإدارة:': 'Admin reply:',
  'بانتظار رد الإدارة': 'Waiting for the admin',
  'رد جديد من الإدارة': 'New reply from the admin',
  'الإدارة': 'Admin',
  'أنت': 'You',
  'التذكرة مغلقة. إذا عندك شي جديد، افتح تذكرة جديدة.': 'This ticket is closed. For anything new, open a new ticket.',
  'ردّك على الإدارة': 'Your reply to the admin',
  'اكتب ردك هنا': 'Write your reply here',
  'رسالتك وصلت. تقدر ترد مرة ثانية بعد ما ترد الإدارة.': 'Your message was sent. You can reply again once the admin answers.',
  'اكتب الرد أول': 'Write your reply first',
  'متابعة لتذكرة سابقة (اختياري)': 'Follow-up to an earlier ticket (optional)',
  'لا، موضوع جديد': 'No, a new topic',
  'رقم التذكرة': 'Ticket no.',
  'متابعة للتذكرة': 'Follow-up to ticket',
  'بانتظار رد الدعم': 'Waiting for support',
  'وصلك رد، دورك ترد': 'Support replied, your turn',
  'الدعم أغلق التذكرة': 'Support closed the ticket',
  'أغلقت التذكرة': 'You closed the ticket',
  'الدعم أعاد فتح التذكرة': 'Support reopened the ticket',
  'انغلقت تلقائياً لأن ما وصلنا ردك خلال 7 أيام': 'Closed automatically: no reply from you within 7 days',
  'الدعم': 'Support',
  'التذكرة مغلقة. إذا عندك شي جديد بخصوصها، افتح تذكرة متابعة.': 'This ticket is closed. For anything new about it, open a follow-up ticket.',
  'فتح تذكرة متابعة': 'Open a follow-up ticket',
  'ردّك على الدعم': 'Your reply to support',
  'انحلت مشكلتي، أغلق التذكرة': 'My issue is solved, close the ticket',
  'رسالتك وصلت للدعم. بنرد عليك هنا، وبعدها تقدر ترد.': "Your message reached support. We'll reply here, then you can reply again.",
  'إغلاق التذكرة': 'Close ticket',
  'متأكد إن مشكلتك انحلت؟ ما تقدر ترد على التذكرة بعد ما تنغلق.': "Is your issue solved? You can't reply to the ticket once it's closed.",
  'انغلقت التذكرة. شكراً لك': 'Ticket closed. Thank you',
  'انرسل ردك للدعم': 'Your reply was sent to support',
  'آخر يوم': 'last day',
  'باقي يومين': '2 days left',
};

// نصوص تبدأ بجملة ثابتة وبعدها تفاصيل متغيرة (مثل رسالة خطأ)
const PREFIXES = [
  ['مرحباً، ', 'Hi, '],
  ['السبب: ', 'Reason: '],
  ['رخصتك مرفوضة: ', 'License rejected: '],
  ['فشل الحفظ: ', 'Save failed: '],
  ['فشل الإرسال: ', 'Sending failed: '],
  ['❌ فشل الإرسال: ', '❌ Sending failed: '],
  ['فشل تحديث الحالة: ', 'Status update failed: '],
  ['فشل رفع الملف: ', 'Upload failed: '],
  ['فشل حفظ الرخصة: ', 'Saving license failed: '],
  ['حدث خطأ غير متوقع: ', 'Something went wrong: '],
  ['خطأ في تحميل بيانات المشروع: ', 'Error loading project data: '],
  ['⚠️ خطأ في تحميل التذاكر: ', '⚠️ Error loading tickets: '],
  ['⚠️ خطأ في تحميل الطلبات: ', '⚠️ Error loading orders: '],
  ['الملف كبير', 'File too large'],
];

/** نص عربي ← نفس النص أو ترجمته حسب لغة الزائر */
export function L(ar) {
  return lang === 'en' && EN[ar] !== undefined ? EN[ar] : ar;
}

function translateString(text) {
  const key = text.trim();
  if (!key || !/[؀-ۿ]/.test(key)) return null;
  if (EN[key] !== undefined) return text.replace(key, EN[key]);
  for (const [ar, en] of PREFIXES) {
    if (key.startsWith(ar)) return text.replace(ar, en);
  }
  return null;
}

const SKIP = 'script, style, textarea, [data-no-i18n]';

function translateNode(node) {
  const parent = node.parentElement;
  if (!parent || parent.closest(SKIP)) return;
  const out = translateString(node.data);
  if (out === null || out === node.data) return;
  // خيار في قائمة بدون value: نثبّت القيمة العربية عشان اللي ينحفظ ما يتغير
  if (parent.tagName === 'OPTION' && !parent.hasAttribute('value')) parent.value = parent.textContent.trim();
  node.data = out;
}

function translateTree(root) {
  if (root.nodeType === Node.TEXT_NODE) { translateNode(root); return; }
  if (root.nodeType !== Node.ELEMENT_NODE || root.closest(SKIP)) return;
  const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
  const nodes = [];
  while (walker.nextNode()) nodes.push(walker.currentNode);
  nodes.forEach(translateNode);
  const els = [root, ...root.querySelectorAll('[placeholder], [title]')];
  els.forEach(el => {
    if (!el.closest || el.closest(SKIP)) return;
    ['placeholder', 'title'].forEach(attr => {
      const v = el.getAttribute && el.getAttribute(attr);
      if (!v) return;
      const out = translateString(v);
      if (out !== null) el.setAttribute(attr, out);
    });
  });
}

/** يشغّل الترجمة على الصفحة وعلى أي شي ينضاف لها بعدين */
export function startDashboardI18n() {
  const html = document.documentElement;
  html.lang = lang;
  html.dir = lang === 'en' ? 'ltr' : 'rtl';
  html.classList.toggle('en-mode', lang === 'en');
  if (lang !== 'en') return;
  document.title = L(document.title.trim());
  translateTree(document.body);
  new MutationObserver(muts => {
    for (const m of muts) {
      if (m.type === 'characterData') translateNode(m.target);
      else m.addedNodes.forEach(translateTree);
    }
  }).observe(document.body, { childList: true, subtree: true, characterData: true });
}

/** يبدّل اللغة ويعيد تحميل الصفحة */
export function toggleLanguage() {
  try { localStorage.setItem('projectSouqLang', lang === 'en' ? 'ar' : 'en'); } catch (e) { /* ignore */ }
  location.reload();
}
