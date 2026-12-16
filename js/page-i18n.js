// js/page-i18n.js
// لغة صفحات الحساب (الدخول، التسجيل، الاستعادة...)
// تتبع اللغة اللي اختارها الزائر في الصفحة الرئيسية (projectSouqLang)
// وتضيف زر صغير لتغيير اللغة في زاوية الصفحة.

export const lang = (() => {
  try { return localStorage.getItem('projectSouqLang') === 'en' ? 'en' : 'ar'; }
  catch (e) { return 'ar'; }
})();

/**
 * يطبّق اللغة على الصفحة:
 * - العناصر اللي فيها data-i18n="key" يتغير نصها
 * - العناصر اللي فيها data-i18n-placeholder="key" يتغير النص الخفيف داخلها
 * - خيارات القوائم (option) يتغير نصها بس قيمتها تبقى عربي عشان قاعدة البيانات
 * يرجع دالة t(key) للرسائل اللي تطلع من الكود.
 */
export function setupPage(dict, options = {}) {
  const html = document.documentElement;
  html.lang = lang;
  html.dir = lang === 'en' ? 'ltr' : 'rtl';
  html.classList.toggle('en-mode', lang === 'en');

  const t = (key) => {
    const v = dict[lang] && dict[lang][key];
    if (v !== undefined) return v;
    return (dict.ar && dict.ar[key]) !== undefined ? dict.ar[key] : key;
  };

  document.querySelectorAll('[data-i18n]').forEach(el => { el.textContent = t(el.dataset.i18n); });
  document.querySelectorAll('[data-i18n-placeholder]').forEach(el => { el.placeholder = t(el.dataset.i18nPlaceholder); });

  if (lang === 'en' && dict.options) {
    document.querySelectorAll('option').forEach(opt => {
      const ar = opt.textContent.trim();
      if (!opt.hasAttribute('value')) opt.value = ar;  // القيمة تبقى عربي
      if (dict.options[ar]) opt.textContent = dict.options[ar];
    });
  }

  if (dict[lang] && dict[lang].pageTitle) document.title = dict[lang].pageTitle;
  if (options.switcher !== false) addLangSwitch();
  return t;
}

function addLangSwitch() {
  if (document.querySelector('.lang-switch')) return;
  const btn = document.createElement('button');
  btn.type = 'button';
  btn.className = 'lang-switch';
  btn.textContent = lang === 'en' ? 'عربي' : 'English';
  btn.addEventListener('click', () => {
    try { localStorage.setItem('projectSouqLang', lang === 'en' ? 'ar' : 'en'); } catch (e) { /* ignore */ }
    location.reload();
  });
  document.body.appendChild(btn);
}

/** أسماء الإمارات والتصنيفات بالإنجليزي (القيمة المحفوظة تبقى عربي) */
export const OPTIONS_EN = {
  'أبوظبي': 'Abu Dhabi', 'دبي': 'Dubai', 'الشارقة': 'Sharjah', 'عجمان': 'Ajman',
  'رأس الخيمة': 'Ras Al Khaimah', 'الفجيرة': 'Fujairah', 'أم القيوين': 'Umm Al Quwain',
  'أطعمة ومشروبات': 'Food & Beverages', 'الرقميات': 'IT', 'روائح وعطور': 'Scents & Perfumes',
  'عناية': 'Care', 'حلويات': 'Sweets', 'تجميل': 'Beauty', 'ملابس': 'Clothes', 'يدويات': 'Handmade',
  'هدايا': 'Gifts', 'عطارة': 'Apothecary', 'فنون': 'Arts', 'نباتات': 'Plants', 'ترفيه': 'Entertainment',
  'الإمارة فقط': 'Emirate only', 'جميع إمارات الدولة': 'All UAE', 'دول الخليج': 'GCC countries', 'العالم': 'Worldwide'
};
