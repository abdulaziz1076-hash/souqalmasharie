// ضغط الصور في المتصفح قبل الرفع: صورة كاملة (حد أقصى 1200px) + مصغرة (480px)
// النتيجة WebP بجودة عالية وحجم صغير (غالباً 60–180KB للكاملة و 15–40KB للمصغرة)
import { sb } from './core.js?v=41';

function loadImage(file) {
  return new Promise((res, rej) => {
    const url = URL.createObjectURL(file);
    const im = new Image();
    im.onload = () => { URL.revokeObjectURL(url); res(im); };
    im.onerror = () => { URL.revokeObjectURL(url); rej(new Error('bad_image')); };
    im.src = url;
  });
}
function toBlob(canvas, type, q) { return new Promise(r => canvas.toBlob(r, type, q)); }

async function encode(im, max, { square = false, q = 0.82, limit = 950e3 } = {}) {
  let sw = im.naturalWidth, sh = im.naturalHeight, sx = 0, sy = 0;
  if (square) { const m = Math.min(sw, sh); sx = (sw - m) / 2; sy = (sh - m) / 2; sw = sh = m; }
  const k = Math.min(1, max / Math.max(sw, sh));
  const w = Math.max(1, Math.round(sw * k)), h = Math.max(1, Math.round(sh * k));
  const c = document.createElement('canvas'); c.width = w; c.height = h;
  const x = c.getContext('2d'); x.imageSmoothingQuality = 'high';
  x.fillStyle = '#fff'; x.fillRect(0, 0, w, h);
  x.drawImage(im, sx, sy, sw, sh, 0, 0, w, h);
  let b = await toBlob(c, 'image/webp', q);
  // Safari القديم ما يدعم WebP في canvas، نرجع لـ JPEG
  const type = b && b.type === 'image/webp' ? 'image/webp' : 'image/jpeg';
  if (type === 'image/jpeg') b = await toBlob(c, type, q + 0.04);
  // حد التخزين 1 ميغا: صورة مليانة تفاصيل ننزل جودتها شوي بدل ما تنرفض
  for (let k = q - 0.12; b && b.size > limit && k > 0.3; k -= 0.12) b = await toBlob(c, type, k);
  return b;
}

export async function compress(file, { max = 1200, thumb = 480, square = false, limit } = {}) {
  if (/\.(heic|heif)$/i.test(file.name || '') && !file.type) throw new Error('bad_image');
  if (!file.type.startsWith('image/')) throw new Error('not_image');
  if (file.size > 25 * 1024 * 1024) throw new Error('too_big');
  const im = await loadImage(file);
  const full = await encode(im, max, { square, limit });
  const small = thumb ? await encode(im, thumb, { square, q: 0.78 }) : null;
  return { full, small, ext: full.type === 'image/webp' ? 'webp' : 'jpg' };
}

const rid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);

// يرفع صورة لمجلد المتجر ويرجع الرابط العام للصورة الكاملة (المصغرة لها نفس الاسم + _t)
export async function uploadImage(storeId, file, { folder = 'p', max = 1200, thumb = 480, square = false } = {}) {
  const { full, small, ext } = await compress(file, { max, thumb, square });
  const base = `${storeId}/${folder}/${rid()}`;
  const opt = { contentType: full.type, cacheControl: '31536000', upsert: false };
  const { error } = await sb.storage.from('media').upload(`${base}.${ext}`, full, opt);
  if (error) throw error;
  if (small) {
    const { error: e2 } = await sb.storage.from('media').upload(`${base}_t.${ext}`, small, opt);
    if (e2) throw e2;
  }
  return sb.storage.from('media').getPublicUrl(`${base}.${ext}`).data.publicUrl;
}

export async function removeImage(url) {
  const m = String(url || '').match(/\/object\/public\/media\/(.+)$/);
  if (!m) return;
  const p = decodeURIComponent(m[1]);
  await sb.storage.from('media').remove([p, p.replace(/(\.\w+)$/, '_t$1')]).catch(() => {});
}
