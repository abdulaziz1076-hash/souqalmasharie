"""أدوات الاختبار المحلي: متصفح يوجه روابط CDN لنسخ محلية، ويستبدل config.js بإعدادات محلية."""
import json, os, re
from playwright.sync_api import sync_playwright

BASE = 'http://127.0.0.1:8801/'
ANON = None
def anon():
    global ANON
    if ANON: return ANON
    ANON = open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'anon.txt')).read().strip(); return ANON

CONFIG = lambda: f"""export const SUPABASE_URL='http://127.0.0.1:8801';
export const SUPABASE_ANON_KEY='{anon()}';
export const SUPPORT_WHATSAPP='971500000000';export const SUPPORT_EMAIL='test@example.com';export const SITE_URL='';export const ADSENSE_CLIENT='';export const GOOGLE_LOGIN=false;export const VAPID_PUBLIC='{__import__("os").environ.get("VAPID","")}';"""

def route(r):
    u = r.request.url
    if '/assets/js/config.js' in u:
        return r.fulfill(status=200, body=CONFIG(), headers={'Content-Type': 'text/javascript'})
    # المكتبات من CDN نفس الموقع الحي. وللتشغيل بدون إنترنت: LOCAL_LIBS=مجلد فيه النسخ
    if any(k in u for k in ('supabase-js', 'leaflet@', 'xlsx@', 'qrcode-generator')):
        lib = os.environ.get('LOCAL_LIBS')
        if not lib: return r.continue_()
        name = next(n for k, n in (('supabase-js', 'supabase.js'), ('leaflet.css', 'leaflet.css'), ('leaflet', 'leaflet.js'), ('xlsx@', 'xlsx.js'), ('qrcode', 'qrcode.js')) if k in u)
        return r.fulfill(status=200, path=os.path.join(lib, name), headers={'Content-Type': 'text/css' if name.endswith('.css') else 'text/javascript'})
    if 'fonts.googleapis' in u or 'fonts.gstatic' in u or 'tile.openstreetmap' in u:
        return r.fulfill(status=200, body='', headers={'Content-Type': 'text/css'})
    if u.startswith('http://127.0.0.1:8801'):
        return r.continue_()
    return r.abort()

class B:
    def __init__(self):
        self.p = sync_playwright().start()
        self.b = self.p.chromium.launch(executable_path=os.environ.get('CHROME', '/usr/bin/google-chrome'), args=['--no-sandbox'])
    def page(self, w=390, h=844, mobile=True, tz=None):
        ctx = self.b.new_context(viewport={'width': w, 'height': h}, device_scale_factor=1, is_mobile=mobile, has_touch=mobile, locale='ar-AE', timezone_id=tz,
                                 geolocation={'latitude': 25.2048, 'longitude': 55.2708}, permissions=['geolocation'])
        ctx.route('**/*', route)
        pg = ctx.new_page()
        pg.errors = []
        pg.on('pageerror', lambda e: pg.errors.append('PAGEERR ' + str(e)))
        pg.on('console', lambda m: m.type == 'error' and pg.errors.append('CONSOLE ' + ((m.location or {}).get('url') or '')[-120:] + ' ' + m.text))
        pg.on('dialog', lambda d: d.accept())
        return pg
    def close(self):
        self.b.close(); self.p.stop()

def overflow(pg):
    return pg.evaluate("""() => { const w = document.documentElement.clientWidth; const out = [];
      document.querySelectorAll('body *').forEach(e => { const r = e.getBoundingClientRect();
        if (r.width && (r.right > w + 1 || r.left < -1) && getComputedStyle(e).position !== 'fixed' && !e.closest('.scroll-x,.tscroll,.leaflet-container,.catrow')) out.push(e.tagName + '.' + e.className + ' ' + Math.round(r.left) + '-' + Math.round(r.right)); });
      return out.slice(0, 8); }""")
