// سوق المشاريع: التنبيهات على الجوال + حفظ ملفات الموقع في الجهاز
const CACHE = 'souq-files-2';
self.addEventListener('install', e => {
  // فتح الصفحات يروح للشبكة مباشرة بدون ما ينتظر هالملف يشتغل
  try { e.addRoutes?.({ condition: { requestMode: 'navigate' }, source: 'network' }); } catch (_) { }
  self.skipWaiting();
});
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('souq-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
// ملفات التصميم والبرمجة والخط والصور الثابتة بس. الصفحات والطلبات والبيانات ما تنحفظ أبداً
const FIXED = /^\/assets\/(legacy|fonts)\//; // ما تتغير أبداً: من الجهاز على طول، بدون ما نسأل الشبكة
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== self.location.origin || !u.pathname.startsWith('/assets/')) return;
  e.respondWith((async () => {
    const c = await caches.open(CACHE), hit = await c.match(e.request);
    if (hit && FIXED.test(u.pathname)) return hit;
    const net = async () => {
      const r = await fetch(e.request);
      if (r.status === 200) {
        // نسخة جديدة من نفس الملف: نشيل القديمة
        if (!hit) for (const k of await c.keys()) if (new URL(k.url).pathname === u.pathname) await c.delete(k);
        await c.put(e.request, r.clone());
      }
      return r;
    };
    if (!hit) return net();
    e.waitUntil(net().catch(() => { }));
    return hit;
  })());
});
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { title: e.data && e.data.text() }; }
  const n = d.notification || {};
  e.waitUntil(self.registration.showNotification(d.title || n.title || 'سوق المشاريع', {
    body: d.body || n.body || '', icon: '/assets/img/icon-192.png', badge: '/assets/img/icon-192.png',
    ...(d.tag && !/iphone|ipad|ipod/i.test(self.navigator.userAgent) ? { tag: d.tag, renotify: true } : {}), dir: 'rtl', lang: 'ar', data: { url: d.url || n.navigate || '/' }
  }));
});
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL((e.notification.data && e.notification.data.url) || '/', self.location.origin).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
    for (const c of list) if (c.url.startsWith(self.location.origin) && 'navigate' in c) return c.focus().then(() => c.navigate(url));
    return self.clients.openWindow(url);
  }));
});
