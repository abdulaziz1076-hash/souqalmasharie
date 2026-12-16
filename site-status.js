// =========================================================
//  site-status.js — وضع الصيانة
// ---------------------------------------------------------
//  false = الموقع شغال عادي
//  true  = كل صفحات الموقع تتحول لصفحة الصيانة
//          (لوحة المشرف وصفحة تأكيد الإيميل تظل شغالة)
//
//  للتفعيل: غيّر false إلى true واحفظ، وRender ينشر خلال دقايق.
//  عشان تشوف الموقع وهو في الصيانة (لك أنت بس):
//    افتح  /maintenance.html?preview=on   وللإلغاء  ?preview=off
// =========================================================
var SITE_MAINTENANCE = false;

(function () {
  if (!SITE_MAINTENANCE) return;
  if (/\/maintenance\.html$/.test(location.pathname)) return;
  try { if (localStorage.getItem('maintenancePreview') === '1') return; } catch (e) { /* ignore */ }
  location.replace('/maintenance.html');
})();
