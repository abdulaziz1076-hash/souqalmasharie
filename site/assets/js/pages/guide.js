import { $, ic, chrome } from '../core.js?v=24';

chrome({ active: 'guide', tab: 'acct', search: false, ad: true });
$('#app').innerHTML = `<div class="wrap col" style="padding-block:18px;gap:16px;max-width:820px">
<h1 class="h2">الدليل</h1>
<nav class="scroll-x" aria-label="أقسام الدليل"><a class="chip" href="#order">كيف تطلب؟</a><a class="chip" href="#license">دليل التراخيص</a><a class="chip" href="#about">من نحن</a></nav>

<section id="order" class="card pad col" style="gap:12px;scroll-margin-top:90px">
<h2 class="h3">كيف تطلب من سوق المشاريع؟</h2>
<div class="steps">
<div class="step"><div><b>تصفح السوق وأضف للسلة</b><div class="small muted">ابحث باسم المنتج، أو اختر قسم وإمارة. تقدر تطلب من أكثر من متجر، وكل متجر يستلم طلبه لحاله.</div></div></div>
<div class="step"><div><b>اختر طريقة الاستلام واكتب اسمك وجوالك</b><div class="small muted">التاجر يوصل، أو تستلم منه، أو ترسل مندوبك. ما تحتاج حساب.</div></div></div>
<div class="step"><div><b>التاجر يأكد ويحدد الموعد</b><div class="small muted">أغلب المشاريع المنزلية تحضّر بالطلب، فالتاجر يأكد أول. إذا ما رد خلال 24 ساعة، الطلب ينلغي تلقائياً.</div></div></div>
<div class="step"><div><b>تابع طلبك خطوة بخطوة</b><div class="small muted">من رابط الطلب أو "طلباتي": مؤكد، قيد التحضير، جاهز، في الطريق، تم التسليم.</div></div></div>
<div class="step"><div><b>قيّم، أو افتح مشكلة إذا صار شي</b><div class="small muted">التقييم بس من طلب مكتمل. وعندك 48 ساعة بعد الاستلام تفتح مشكلة، والتاجر يرد، وإذا ما انحلت تحولها للإدارة.</div></div></div>
</div>
<div class="note n-info small">السعر ينقفل وقت ما ترسل الطلب، وأي تعديل من التاجر يحتاج موافقتك. الدفع يكون مع صاحب المشروع مباشرة (كاش أو تحويل)، وما ناخذ عمولة على طلبك.</div>
</section>

<section id="license" class="card pad col" style="gap:12px;scroll-margin-top:90px">
<h2 class="h3">دليل تراخيص المشاريع المنزلية</h2>
<p style="margin:0;line-height:1.9;color:var(--ink2)">في الإمارات أغلب الإمارات عندها رخص مخصصة للأعمال من البيت، وتختلف شروطها ورسومها حسب الإمارة ونوع النشاط. أمثلة معروفة:</p>
<ul style="margin:0;padding-inline-start:20px;line-height:2;color:var(--ink2)">
<li><b>أبوظبي:</b> رخصة "تاجر أبوظبي" من دائرة التنمية الاقتصادية.</li>
<li><b>دبي:</b> رخص الأعمال المنزلية وبرنامج "انطلاق" من دائرة الاقتصاد والسياحة.</li>
<li><b>الشارقة:</b> رخصة "اعتماد" للأعمال المنزلية من دائرة التنمية الاقتصادية.</li>
<li><b>الإمارات الثانية:</b> رخص منزلية من الدوائر الاقتصادية المحلية.</li>
</ul>
<div class="note n-gold small"><b>للأكل المنزلي:</b> غالباً تحتاج فوق الرخصة موافقة سلامة الغذاء من البلدية (مثل بلدية دبي مع رخصة انطلاق، وتفتيش بلدية الشارقة مع رخصة اعتماد). وفي سوق المشاريع، منتجات الأكل لازم يكون فيها المكونات ومسببات الحساسية.</div>
<div class="note n-warn small">الشروط تتغير، فتأكد دايماً من الموقع الرسمي للدائرة الاقتصادية في إمارتك قبل ما تقدم. هذا الدليل للتعريف بس.</div>
<h3 class="h3" style="margin-top:4px">ليش ترفع رخصتك في سوق المشاريع؟</h3>
<ul style="margin:0;padding-inline-start:20px;line-height:2;color:var(--ink2)">
<li>متجرك يطلع بشارة ${ic('shield', 14)} <b>مرخص</b>، والعملاء يثقون فيه أكثر.</li>
<li>المتجر الجديد يظهر 7 أيام تجربة، وبعد اعتماد الرخصة يبقى ظاهر بشكل دائم.</li>
<li>تكتب تاريخ انتهاء الرخصة، ونذكرك قبلها بشهر، والشارة تنشال تلقائياً إذا انتهت.</li>
<li>الرخصة تنحفظ في مكان خاص، ما يشوفها إلا إدارة المنصة.</li>
</ul>
<div class="row wrapx" style="gap:8px"><a class="btn btn-p" href="dashboard.html#license">ارفع رخصتك من لوحتك</a><a class="btn btn-l" href="post.html?s=home-business-licenses-uae">الدليل الكامل لكل إمارة</a></div>
</section>

<section id="about" class="card pad col" style="gap:10px;scroll-margin-top:90px">
<h2 class="h3">من نحن</h2>
<p style="margin:0;line-height:1.9;color:var(--ink2)">سوق المشاريع منصة إماراتية تجمع المشاريع المنزلية في مكان واحد: العميل يلقى اللي يبيه من أسر منتجة قريبة منه، وصاحب المشروع يحصل صفحة مرتبة وطلبات واضحة بدون عمولة. وهدفنا نربط التجار بشركات التوصيل والموردين والجهات الداعمة عشان المشروع الصغير يكبر.</p>
</section>
</div>`;
if (location.hash) setTimeout(() => { const t = document.querySelector(location.hash); t && t.scrollIntoView(); }, 50);
