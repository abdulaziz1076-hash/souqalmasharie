// ============================================================
//  إعدادات الربط مع Supabase
//  من Supabase: Project Settings › API
//  انسخ Project URL و anon public key والصقهم هنا.
//  (مفتاح anon عام ومسموح يكون في الموقع. لا تحط هنا service_role أبداً)
// ============================================================
export const SUPABASE_URL = 'https://xyepcwptfihnztgghimx.supabase.co';
export const SUPABASE_ANON_KEY = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inh5ZXBjd3B0Zmlobnp0Z2doaW14Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzY0ODA2OTcsImV4cCI6MjA5MjA1NjY5N30.SZvZjWpih1JiUlv24xLhNwjTvzo9RNsrTiI9fchWldE';

// رقم واتساب الدعم والإيميل الرسمي (يظهر في صفحات التواصل)
export const SUPPORT_WHATSAPP = '971564703284';
export const SUPPORT_EMAIL = 'abdulaziz1076@gmail.com';

// رابط الموقع النهائي (يستخدم في روابط المشاركة و QR). خله فاضي ويستخدم الرابط الحالي تلقائياً
export const SITE_URL = '';

// إعلانات قوقل (تظهر بس في صفحات التصفح والمحتوى، ما تظهر في المتجر والسلة واللوحات). خله فاضي عشان توقفها
export const ADSENSE_CLIENT = 'ca-pub-9181437960675118';

// الدخول بحساب Google: خله false لين تفعّله من Supabase › Authentication › Providers › Google
export const GOOGLE_LOGIN = true;

// Google Analytics (نفس الرقم اللي كان في النسخة الأولى). خله فاضي عشان توقفه
export const GA_ID = 'G-P5YLDRQQGE';

// مفتاح التنبيهات العام (VAPID public key). العام بس، والسري يروح Supabase › Edge Functions › Secrets
export const VAPID_PUBLIC = 'BBLsZ_czVmZVZkCZ9ougYGkoBb0OdeBYKxD0J5-Te0hBATjB6areJPMugsQ4A-CxbXjOIfTZkTTtdPv7Pf0MsOg';
