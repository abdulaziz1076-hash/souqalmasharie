# سوق المشاريع: النسخة 2.1

موقع ثابت (HTML + JavaScript) مربوط بقاعدة Supabase. ما يحتاج سيرفر ولا build.

```
site/                         ← الموقع الجديد (Render › Publish Directory = site)
(ملفات النسخة الأولى باقية في جذر المستودع كمرجع، بس ما تنعرض)
  assets/js/config.js         ← رابط Supabase والمفتاح العام وإعدادات الدعم والإعلانات
supabase/
  schema.sql                  ← القاعدة الأساسية (موجودة من قبل)
  import_old_stores.sql       ← المتاجر الخمسة (موجودة من قبل)
  migration_v21.sql           ← التحديث الجديد: شغّله مرة وحدة (آمن تعيده)
.github/workflows/
  supabase-keepalive.yml      ← يطلب من القاعدة كل 3 أيام عشان ما تتوقف
```

## 1) تحديث قاعدة البيانات
في مشروع Supabase **llqylxkcieoceueeedpq** (مو أي مشروع ثاني):
**SQL Editor › New query** › الصق `supabase/migration_v21.sql` كامل › **Run**.
لازم يطلع في الآخر سطر واحد: `migration_v21 = ok`.

إذا طلع تنبيه عن `pg_cron`: فعّله من **Database › Extensions** وأعد تشغيل الملف.
pg_cron ينهي الطلبات اللي ما رد عليها التاجر خلال 24 ساعة، ويتابع انتهاء الرخص.

## 2) إعداد الدخول (Auth)
**Authentication › URL Configuration**
- Site URL: `https://souqalmasharie.onrender.com`
- Redirect URLs:
  `https://souqalmasharie.onrender.com/login.html`
  `https://souqalmasharie.onrender.com/dashboard.html`
  `https://souqalmasharie.onrender.com/account.html`

## 3) حساب الإدارة
1. سجّل من الموقع (`login.html` › حساب جديد) بإيميل الإدارة وفعّله.
2. في SQL Editor:
   ```sql
   insert into admin_users (user_id)
   select id from auth.users where email = 'إيميل-الإدارة@example.com';
   ```
3. أول ما تدخل `admin.html` بيطلب منك ربط تطبيق المصادقة (Google Authenticator أو غيره). هذا إجباري للإدارة.

## 4) الرفع
في Codespaces داخل repo `souqalmasharie`:
```bash
unzip -o souq-v21.zip && rm souq-v21.zip
git add -A && git commit -m "v2.1: مجاني، ترتيب، مدونة، QR بالشعار" && git push
```
مرة وحدة بس: في Render افتح خدمة `souqalmasharie` › **Settings** › **Publish Directory** واكتب `site` واحفظ.
بعدها Render ينشر تلقائياً مع كل push. وللرجوع للنسخة الأولى في أي وقت: رجّع Publish Directory إلى `.`

الروابط القديمة (مثل `#/family/11` في أكواد QR المطبوعة، و`project-login.html` و`articles.html`) تتحول تلقائياً للصفحات الجديدة.

## 5) قبل الإطلاق الرسمي
- **الإيميلات:** اربط SMTP خاص (مثل Resend) من **Authentication › Emails › SMTP**، لأن الإيميل الافتراضي محدود بعدد قليل بالساعة.
- **Google login:** بعد ما تجهز إعداداته في Google Cloud و Supabase، غيّر `GOOGLE_LOGIN` إلى `true` في `config.js`.
- **استلام المتاجر:** من الإدارة › المتاجر › افتح المتجر › "سوّ رابط التسليم"، وأرسله للتاجر.
- **الأمان:** لا تحط أبداً مفتاح `service_role` أو `sb_secret_` في أي ملف بالموقع. المفتاح اللي يبدأ بـ `sb_publishable_` عام وعادي.

## ملاحظات التشغيل
- كل شي مجاني حالياً بكل الميزات (حد أمان 500 منتج للمتجر).
- الترتيب "الأنسب": المتجر الجديد يطلع فوق أول 30 يوم، وبعدها حسب الطلبات المكتملة والتقييم والرخصة.
- صور المشاكل تتبادل بالواتساب (ما فيه رفع صور في البلاغات).
- الشركاء (توصيل/موردين) ما لهم حسابات، الإدارة تديرهم من لوحة الإدارة.
