// خرائط Leaflet + OpenStreetMap (مجانية بدون مفتاح)
let loading;
export function loadLeaflet() {
  if (window.L) return Promise.resolve(window.L);
  if (loading) return loading;
  loading = new Promise((res, rej) => {
    const css = document.createElement('link'); css.rel = 'stylesheet';
    css.href = 'https://cdn.jsdelivr.net/npm/leaflet@1.9.4/dist/leaflet.css'; document.head.appendChild(css);
    const s = document.createElement('script'); s.src = 'https://cdn.jsdelivr.net/npm/leaflet@1.9.4/dist/leaflet.js';
    s.onload = () => res(window.L); s.onerror = rej; document.head.appendChild(s);
  });
  return loading;
}
const PIN = L => L.divIcon({ className: '', iconSize: [34, 44], iconAnchor: [17, 42], html: '<svg width="34" height="44" viewBox="0 0 34 44" aria-hidden="true"><path d="M17 43S2 27.5 2 16.5A15 15 0 0 1 32 16.5C32 27.5 17 43 17 43z" fill="#0F3D2E" stroke="#D4AF37" stroke-width="2.5"/><circle cx="17" cy="16.5" r="5.5" fill="#D4AF37"/></svg>' });
function base(L, el, lat, lng, z) {
  const m = L.map(el, { scrollWheelZoom: false, attributionControl: true }).setView([lat, lng], z);
  L.tileLayer('https://tile.openstreetmap.org/{z}/{x}/{y}.png', { maxZoom: 19, attribution: '© OpenStreetMap' }).addTo(m);
  return m;
}
export async function showMap(el, lat, lng) {
  const L = await loadLeaflet(); const m = base(L, el, lat, lng, 15);
  L.marker([lat, lng], { icon: PIN(L), keyboard: false }).addTo(m); return m;
}
// منتقي موقع: يرجع دالة get() للإحداثيات
export async function pickMap(el, lat, lng, onChange) {
  const L = await loadLeaflet();
  const has = lat != null && lng != null;
  const m = base(L, el, has ? lat : 24.45, has ? lng : 54.6, has ? 16 : 7);
  let mk = has ? L.marker([lat, lng], { icon: PIN(L), draggable: true }).addTo(m) : null;
  const set = (a, b, fly) => {
    if (!mk) { mk = L.marker([a, b], { icon: PIN(L), draggable: true }).addTo(m); mk.on('dragend', () => { const p = mk.getLatLng(); onChange(p.lat, p.lng); }); }
    else mk.setLatLng([a, b]);
    if (fly) m.setView([a, b], 16);
    onChange(a, b);
  };
  if (mk) mk.on('dragend', () => { const p = mk.getLatLng(); onChange(p.lat, p.lng); });
  m.on('click', e => set(e.latlng.lat, e.latlng.lng, false));
  return { map: m, set };
}
export const gmaps = (lat, lng) => `https://www.google.com/maps?q=${(+lat).toFixed(6)},${(+lng).toFixed(6)}`;
