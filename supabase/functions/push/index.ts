// دالة push: ترسل تنبيهات الجوال من طابور التنبيهات
// المفاتيح من Secrets في Supabase: VAPID_PUBLIC_KEY و VAPID_PRIVATE_KEY (ما تنكتب هنا أبداً)
import webpush from 'npm:web-push@3.6.7';
import { createClient } from 'npm:@supabase/supabase-js@2';

const SITE = 'https://souqalmasharie.onrender.com';
const sb = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
webpush.setVapidDetails(SITE, Deno.env.get('VAPID_PUBLIC_KEY')!.trim(), Deno.env.get('VAPID_PRIVATE_KEY')!.trim());

// آيفون 18.4 وفوق يعرض التنبيه بنفسه من notification. والباقي ياخذ title و body ويعرضها ملف sw.js
function payload(r: any) {
  const url = new URL(r.url || '/', SITE).href;
  return JSON.stringify({
    web_push: 8030,
    notification: { title: r.title, body: r.body || '', navigate: url, lang: 'ar', dir: 'rtl', silent: false },
    title: r.title, body: r.body || '', url: r.url || '/', tag: r.tag || undefined
  });
}

Deno.serve(async () => {
  let sent = 0, failed = 0, why = '';
  const gone: string[] = [], to: Record<string, number> = {};
  for (let round = 0; round < 5; round++) {
    const { data, error } = await sb.rpc('push_batch', { p_limit: 200 });
    if (error) return new Response(JSON.stringify({ error: error.message }), { status: 500 });
    if (!data?.length) break;
    await Promise.all(data.map(async (r: any) => {
      try {
        await webpush.sendNotification(
          { endpoint: r.endpoint, keys: { p256dh: r.p256dh, auth: r.auth } }, payload(r),
          { TTL: 60 * 60 * 24, urgency: 'high' });
        sent++;
        const k = r.endpoint.includes('push.apple.com') ? 'apple' : 'other'; to[k] = (to[k] || 0) + 1;
      } catch (e: any) {
        failed++; why = `${e?.statusCode || ''} ${String(e?.body || e?.message || '').slice(0, 80)}`.trim(); // سبب الرفض يطلع في فحص التنبيه
        if (e?.statusCode === 404 || e?.statusCode === 410) gone.push(r.endpoint);
      }
    }));
  }
  if (gone.length) await sb.rpc('push_gone', { p_endpoints: gone });
  return new Response(JSON.stringify({ sent, failed, to, removed: gone.length, why, v: 50 }), { headers: { 'Content-Type': 'application/json' } });
});
