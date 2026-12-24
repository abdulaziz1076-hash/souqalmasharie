// سوق المشاريع: التنبيهات على الجوال + حفظ ملفات الموقع في الجهاز
const CACHE = 'souq-files-1';
self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', e => e.waitUntil((async () => {
  for (const k of await caches.keys()) if (k.startsWith('souq-') && k !== CACHE) await caches.delete(k);
  await self.clients.claim();
})()));
// ملفات التصميم والبرمجة والخط والصور الثابتة بس. الصفحات والطلبات والبيانات ما تنحفظ أبداً
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== self.location.origin || !u.pathname.startsWith('/assets/')) return;
  e.respondWith((async () => {
    const c = await caches.open(CACHE), hit = await c.match(e.request);
    const net = fetch(e.request).then(async r => {
      if (r.ok && r.status === 200) {
        // نسخة جديدة من نفس الملف: نشيل القديمة
        if (!hit) for (const k of await c.keys()) if (new URL(k.url).pathname === u.pathname) await c.delete(k);
        await c.put(e.request, r.clone());
      }
      return r;
    });
    if (hit) { e.waitUntil(net.catch(() => { })); return hit; }
    return net;
  })());
});
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (_) { d = { title: e.data && e.data.text() }; }
  e.waitUntil(self.registration.showNotification(d.title || 'سوق المشاريع', {
    body: d.body || '', icon: '/assets/img/icon-192.png', badge: '/assets/img/icon-192.png',
    tag: d.tag, renotify: !!d.tag, dir: 'rtl', lang: 'ar', data: { url: d.url || '/' }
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
