// js/supabase-admin-client.js
// اتصال لوحة المشرف بقاعدة البيانات.
// جلسة المشرف محفوظة باسم خاص فيها، منفصلة عن جلسة التاجر:
// لو دخلت بحساب تاجر في نفس المتصفح (للتجربة)، ما تتغير جلسة المشرف.
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';
import { APP_CONFIG } from '../config.js';

export const supabase = createClient(APP_CONFIG.supabaseUrl, APP_CONFIG.supabaseAnonKey, {
  auth: {
    persistSession: true,
    autoRefreshToken: true,
    detectSessionInUrl: false,
    storageKey: 'souq-admin-session'
  }
});
