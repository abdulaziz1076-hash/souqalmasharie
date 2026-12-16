// js/supabase-client.js
// الاتصال الوحيد بقاعدة البيانات (Supabase) لكل صفحات الموقع.
// أي صفحة أو ملف يحتاج قاعدة البيانات يستورده من هنا:
//   import { supabase } from './js/supabase-client.js';
// المتصفح يحمّل الملف مرة وحدة بس في كل صفحة، فيكون فيه اتصال واحد مشترك.

import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';
import { APP_CONFIG } from '../config.js';

export const supabase = createClient(APP_CONFIG.supabaseUrl, APP_CONFIG.supabaseAnonKey, {
  auth: {
    persistSession: true,      // يبقى المستخدم مسجل دخول بعد تحديث الصفحة
    autoRefreshToken: true,
    detectSessionInUrl: true   // لروابط تأكيد الإيميل واستعادة كلمة المرور
  }
});
