// ============================================================
//  إعدادات الربط مع Supabase
//  من Supabase: Project Settings › API
//  انسخ Project URL و anon public key والصقهم هنا.
//  (مفتاح anon عام ومسموح يكون في الموقع. لا تحط هنا service_role أبداً)
// ============================================================
export const SUPABASE_URL = 'https://llqylxkcieoceueeedpq.supabase.co';
export const SUPABASE_ANON_KEY = 'sb_publishable_ecSXg6kCvzRh19iSAbB3Ow_3p3l9BgA';

// رقم واتساب الدعم والإيميل الرسمي (يظهر في صفحات التواصل)
export const SUPPORT_WHATSAPP = '971564703284';
export const SUPPORT_EMAIL = 'abdulaziz1076@gmail.com';

// رابط الموقع النهائي (يستخدم في روابط المشاركة و QR). خله فاضي ويستخدم الرابط الحالي تلقائياً
export const SITE_URL = '';

// إعلانات قوقل (تظهر بس في صفحات التصفح والمحتوى، ما تظهر في المتجر والسلة واللوحات). خله فاضي عشان توقفها
export const ADSENSE_CLIENT = 'ca-pub-9181437960675118';

// الدخول بحساب Google: خله false لين تفعّله من Supabase › Authentication › Providers › Google
export const GOOGLE_LOGIN = false;

// Google Analytics (نفس الرقم اللي كان في النسخة الأولى). خله فاضي عشان توقفه
export const GA_ID = 'G-P5YLDRQQGE';
