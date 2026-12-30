
import { createClient } from '../vendor/supabase.js?v=62';
import * as CFG from '../js/config.js?v=62';
import { enFetch, enData, ar, tr, out, countAr, arNew } from './lang.js?v=62';
export { countAr, arNew, tr };
const { SUPABASE_URL, SUPABASE_ANON_KEY, SUPPORT_WHATSAPP, SUPPORT_EMAIL, SITE_URL, ADSENSE_CLIENT, GOOGLE_LOGIN } = CFG;

export const later = (fn, ms = 1500) => { const go = () => setTimeout(() => (window.requestIdleCallback || setTimeout)(fn), ms); document.readyState === 'complete' ? go() : addEventListener('load', go, { once: true }); };
// Google Analytics
if (CFG.GA_ID && !/^(localhost|127\.)/.test(location.hostname)) {
  later(() => { const g = document.createElement('script'); g.async = true; g.src = 'https://www.googletagmanager.com/gtag/js?id=' + CFG.GA_ID; document.head.appendChild(g); }, 2500);
  window.dataLayer = window.dataLayer || []; window.gtag = function () { dataLayer.push(arguments); }; gtag('js', new Date()); gtag('config', CFG.GA_ID, { anonymize_ip: true });
}

export { SUPPORT_WHATSAPP, SUPPORT_EMAIL, GOOGLE_LOGIN };

export const RECOVERY = /(^|[#&?])type=recovery(&|$)/.test(location.hash + '&' + location.search);
if (RECOVERY && !/\/login(\.html)?$/.test(location.pathname)) {
  location.replace('/login?reset=1' + location.hash);
  await new Promise(() => {});
}
export const sb = createClient(SUPABASE_URL, SUPABASE_ANON_KEY, {
  global: { fetch: enFetch },
  auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
});
export const CONFIGURED = !SUPABASE_URL.includes('YOUR-PROJECT');

const MISSING = /PGRST20[25]|42883|42P01|schema cache|does not exist/;
export const isMissing = e => MISSING.test(`${e?.code || ''} ${e?.message || ''} ${e?.details || ''}`);
function failCard(updating, err) {

  const view = document.getElementById('view');
  if (view && !updating) {
    const sk = view.querySelector('.sk'); if (!sk) return;
    const box = document.createElement('div'); box.className = 'card empty'; box.setAttribute('role', 'alert');
    box.innerHTML = `<b>This section didn’t load</b><span></span><div style="margin-top:12px"><button class="btn btn-l btn-sm" onclick="location.reload()">Try again</button></div>`;
    box.querySelector('span').textContent = err ? errMsg(err) : "Try again. If it keeps happening, contact us.";
    sk.replaceWith(box); return;
  }
  const app = document.getElementById('app'); if (!app || document.getElementById('failcard')) return;
  const loading = !app.textContent.trim() || app.querySelector('.sk');
  if (!loading && !updating) return;
  const card = document.createElement('main'); card.id = 'failcard';
  card.innerHTML = `<div class="wrap" style="max-width:560px;padding-block:40px"><div class="card pad col" style="gap:12px;text-align:center;align-items:center">
<b style="font-size:18px;color:var(--g)">${updating ? "The site is being updated" : "Something went wrong"}</b>
<p class="small muted" style="margin:0;line-height:1.9">${updating ? "We’re adding an update, and everything will be back in a few minutes. Please try again shortly." : "We couldn’t load the page. Try again, and if it keeps happening, contact us."}</p>
<div class="row wrapx" style="gap:8px;justify-content:center"><button class="btn btn-p" onclick="sessionStorage.clear();location.reload()">Try again</button><a class="btn btn-l" href="/">Home</a><a class="btn btn-l" href="https://wa.me/${SUPPORT_WHATSAPP}" target="_blank" rel="noopener">WhatsApp support</a></div></div></div>`;
  app.style.display = 'none'; app.removeAttribute('id'); app.insertAdjacentElement('afterend', card);
}
let UPDATING = false;
window.addEventListener('unhandledrejection', e => { console.error(e.reason); failCard(UPDATING || isMissing(e.reason), e.reason); });
window.addEventListener('error', e => { if (e.error) failCard(UPDATING, e.error); });

later(async () => {
  if (!CONFIGURED) return true;
  try { const c = JSON.parse(sessionStorage.getItem('sq_schema') || 'null'); if (c && Date.now() - c < 10 * 60e3) return true; } catch { }
  const { error } = await sb.from('posts').select('id').limit(1);
  if (error && isMissing(error)) { UPDATING = true; failCard(true); return false; }
  try { sessionStorage.setItem('sq_schema', Date.now()); } catch { }
  return true;
}, 2500);

if ('serviceWorker' in navigator && location.protocol === 'https:') later(() => navigator.serviceWorker.register('/sw.js', { scope: '/' }).catch(() => { }), 3000);

const early = (fn, args) => {
  const k = fn + '?' + new URLSearchParams(Object.entries(out(args)).filter(([, v]) => v != null)), P = window.__pre, p = P && P[k];
  if (p) delete P[k];
  return p ? p.then(d => d && enData(d)) : null;
};
export async function pageData(fn, args = {}) {
  const got = await early(fn, args); if (got) return got;
  const { data, error } = await sb.rpc(fn, args);
  if (error) throw error;
  return data;
}


export const LANG = 'en', DL = LANG === 'ar' ? 'ar-AE' : 'en-AE';
const OTHER = LANG === 'ar' ? ['en', 'English'] : ['ar', "العربية"];
export const langBtn = (cls = 'acct') => `<button type="button" class="${cls}" data-lang lang="${OTHER[0]}">${cls === 'acct' ? '' : ic('globe')}<span${cls === 'acct' ? '' : ' class="grow"'}>${OTHER[1]}</span></button>`;
document.addEventListener('click', e => {
  if (!e.target.closest?.('[data-lang]')) return;
  const u = new URL(location.href); u.searchParams.delete('lang');
  try { localStorage.setItem('sq_lang', OTHER[0]); } catch { u.searchParams.set('lang', OTHER[0]); }
  u.href === location.href ? location.reload() : location.replace(u.href);
});

async function langSync() {
  let was = 'ar'; try { was = localStorage.getItem('sq_lang_s') || 'ar'; } catch { return; }
  if (was === LANG) return;
  const s = PUSH.can() ? await PUSH.sub().catch(() => null) : null, { data: { session } } = await sb.auth.getSession();
  if (s) { const { error } = await sb.rpc('push_lang', { p_endpoint: s.endpoint, p_lang: LANG }); if (error) return; }
  if (session && (session.user.user_metadata?.lang || 'ar') !== LANG) { const { error } = await sb.auth.updateUser({ data: { lang: LANG === 'ar' ? null : LANG } }); if (error) return; }
  localStorage.setItem('sq_lang_s', LANG);
}
later(() => langSync().catch(() => { }), 4000);
export const VERSION_NOTE = "Beta version, still in development";

export const $ = (s, r = document) => r.querySelector(s);
export const $$ = (s, r = document) => [...r.querySelectorAll(s)];
export const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
export const pathParam = base => { const m = location.pathname.match(new RegExp('^/' + base + '/([^/?#]+)')); return m ? decodeURIComponent(m[1]) : ''; };
export const qs = k => new URLSearchParams(location.search).get(k);
export const siteUrl = () => (SITE_URL || location.origin).replace(/\/?$/, '/');
export const storeUrl = slug => siteUrl() + 'store/' + encodeURIComponent(slug);
export const productUrl = id => '/product/' + encodeURIComponent(id);
export const trackUrl = token => siteUrl() + 'track?t=' + encodeURIComponent(token);
const nf = new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 });

export const DH = '\u20C3';
export const money = v => v == null || v === '' ? '' : `\u2066${Number(v) < 0 ? '−' : ''}${DH}\u00A0${nf.format(Math.abs(Number(v)))}\u2069`;

export const moneyT = v => v == null || v === '' ? '' : nf.format(Number(v)) + " AED";
export const n = v => nf.format(Number(v || 0));
export const debounce = (fn, ms = 300) => { let t; return (...a) => { clearTimeout(t); t = setTimeout(() => fn(...a), ms); }; };
export const ago = d => {
  const s = (Date.now() - new Date(d)) / 1000;
  if (s < 60) return "just now";
  if (s < 3600) return `${Math.floor(s / 60)} min ago`;
  if (s < 86400) return s < 7200 ? "an hour ago" : `${countAr(Math.floor(s / 3600), 'ساعة')} ago`;
  if (s < 86400 * 7) return s < 172800 ? "yesterday" : `${countAr(Math.floor(s / 86400), 'يوم')} ago`;
  return new Date(d).toLocaleDateString(DL, { day: 'numeric', month: 'short' });
};
export const dateAr = d => d ? new Date(d).toLocaleDateString(DL, { day: 'numeric', month: 'long', year: 'numeric' }) : '';
export const whenAr = d => d ? new Date(d).toLocaleString(DL, { weekday: 'long', day: 'numeric', month: 'long', hour: 'numeric', minute: '2-digit' }) : '';
export const dayAr = d => d ? new Date(d).toLocaleDateString(DL, { weekday: 'long', day: 'numeric', month: 'long' }) : '';

export const EMIRATES = ["Abu Dhabi", "Dubai", "Sharjah", "Ajman", "Umm Al Quwain", "Ras Al Khaimah", "Fujairah"];
export const MODES = { open: ["Taking orders", 'b-ok'], busy: ["Busy (orders may take longer)", 'b-warn'], closed: ["Closed for now", 'b-bad'] };
export const ORDER_STATUS = {
  new: ["New order", 'b-gold'], confirmed: ["Confirmed", 'b-new'], preparing: ["Preparing", 'b-new'], ready: ["Ready", 'b-ok'],
  out: ["On the way", 'b-ok'], delivered: ["Delivered", 'b-ok'], cancelled: ["Cancelled", 'b-bad'], declined: ["Declined by store", 'b-bad'],
  no_show: ["Not collected", 'b-bad'], expired: ["Expired, no reply", 'b-bad']
};

export const SHIP_ST = { sent: ["Waiting for the courier company", 'b-gold'], accepted: ["Accepted", 'b-new'], picked: ["On the way", 'b-ok'], failed: ["Not delivered yet", 'b-warn'], delivered: ["Delivered", 'b-ok'], returned: ["Returned to store", 'b-bad'], rejected: ["Declined by courier", 'b-bad'], cancelled: ["Cancelled", 'b-bad'] };
export const partnerUrl = c => siteUrl() + 'account?partner=' + c;
export const OPEN_STATUSES = ['new', 'confirmed', 'preparing', 'ready', 'out'];
export const FULFILL = { delivery: "Delivery", pickup: "Pickup", courier: "Customer’s own courier" };
export const PLANS = { free: "Free", founder: "Founder", pro: "Pro", premium: "Premium" };
export const PRICES = { pro: { m: 29, y: 290 }, premium: { m: 59, y: 590 }, founder: 19 };
export const LEVELS = { new: ["New", 'b-new'], trusted: ["Trusted", 'b-trust'], star: ["Star", 'b-star'] };
export const ALLERGENS = { nuts: "Nuts", milk: "Milk", wheat: "Wheat", egg: "Egg", sesame: "Sesame", seafood: "Seafood", soy: "Soy" };

export const FOOD_CATS = ['food', 'sweets', 'drinks'];

export const kindOf = cat => FOOD_CATS.includes(cat) ? 'food' : ['perfume', 'care', 'spices'].includes(cat) ? 'care' : ['crafts', 'gifts', 'fashion', 'art', 'kids'].includes(cat) ? 'made' : 'other';
export const EX = {
  food: { note: "E.g. no onions, or light sugar", cart: "E.g. nut allergy, or please gift-wrap it", desc: "Size, how many people it serves, how to store it…", ingL: "Ingredients", ing: "E.g. flour, sugar, butter, eggs, vanilla", sec: "E.g. cakes, pastries, offers", g: [["Size", "Small, medium, large"], ["Flavour", "Chocolate, vanilla"]], prop: "E.g. the flavour you chose ran out today. Can we make it vanilla for the same price?" },
  care: { note: "E.g. I’d like a light scent", cart: "E.g. I have sensitive skin, or please gift-wrap it", desc: "Size or weight, how to use it, how long it lasts, expiry…", ingL: "Ingredients", ing: "E.g. oud oil, musk, almond oil", sec: "E.g. oud oil, bakhoor, offers", g: [["Size", "6 ml, 12 ml, 50 ml"], ["Scent", "Oud, rose, musk"]], prop: "E.g. the large size ran out. Can we send two small ones for the same price?" },
  made: { note: "E.g. write the name “Sara” on it, or I’d like it in blue", cart: "E.g. I need it ready before Thursday, or please gift-wrap it", desc: "Size, material, available colours, time to make…", ingL: "Materials", ing: "E.g. beech wood, acrylic, cotton thread", sec: "E.g. keychains, wall art, offers", g: [["Size", "Small, medium, large"], ["Colour", "White, black, gold"]], prop: "E.g. the colour you chose ran out. Can we make it in gold for the same price?" },
  other: { note: "E.g. anything the store should know", cart: "E.g. the best time to contact you", desc: "What it includes, how long it takes, how it’s delivered…", ingL: "Details", ing: '', sec: "E.g. packages, offers", g: [["Package", "Basic, advanced"]], prop: "E.g. we can deliver it in two days instead of tomorrow. Does that work for you?" }
};
export const exFor = cat => EX[kindOf(cat)];

export const optGroups = p => Array.isArray(p?.option_groups) && p.option_groups.length ? p.option_groups.filter(g => g?.v?.length) : (p?.option_values || []).length ? [{ n: p.option_name || "Type", v: p.option_values }] : [];

export const pricedGroup = p => optGroups(p).findIndex(g => g.p);
export const priceFrom = p => p?.from ?? optGroups(p).some(g => g.p && new Set(Object.values(g.p).map(Number)).size > 1);
export function optPrice(p, picks) {
  const i = pricedGroup(p), v = i < 0 ? null : optGroups(p)[i].p[picks?.[i]];
  return v != null ? Number(v) : p.price;
}
export const priceHtml = p => `${priceFrom(p) ? "<span class=\"small\" style=\"font-weight:400\">from</span> " : ''}${money(p.price)}`;

export const optOk = (p, i) => { const g = optGroups(p); return !g.length || !i.opts || (i.opts.length === g.length && g.every((x, k) => x.v.includes(i.opts[k]))); };


export const dubaiDate = t => t ? new Date(new Date(t).getTime() + 4 * 36e5).toISOString().slice(0, 10) : '';
export const dubaiDay = () => new Date(Date.now() + 4 * 3600e3).toISOString().slice(0, 10);
export const dayFull = s => !!(s && (s.full ?? (s.full_days || []).includes(dubaiDay())));

export const optT = (p, s) => {
  const m = p?.opt_t, t = x => m && Object.hasOwn(m, x) ? m[x] : x; if (!m || !s) return s;
  return t(s) !== s ? t(s) : s.split(' · ').map(x => { const i = x.indexOf(': '); return i < 0 ? t(x) : `${t(x.slice(0, i))}: ${t(x.slice(i + 2))}`; }).join(' · ');
};
export const optLabel = (groups, picks) => groups.map((g, i) => `${g.n}: ${picks[i]}`).join(' · ');

export function missingInfo(p, cat) {
  const k = kindOf(cat), m = [];
  if (!(p.images || []).length) m.push("At least one photo");
  if ((p.description || '').trim().length < 20) m.push("A clear description (20 characters or more)");
  if (p.price == null) m.push("Price");
  if (k !== 'other' && (p.ingredients || '').trim().length < 3) m.push(EX[k].ingL);
  return m;
}
export const CASE_KINDS = { not_as_described: "The product doesn’t match its description", damaged: "It arrived damaged or incomplete", late: "It’s late", not_received: "I didn’t receive the order", other: "Something else" };

export function parseNum(v) {
  let s = String(v ?? '').replace(/[٠-٩]/g, d => '٠١٢٣٤٥٦٧٨٩'.indexOf(d)).replace(/[۰-۹]/g, d => '۰۱۲۳۴۵۶۷۸۹'.indexOf(d))
    .replace(/درهم|دراهم|د\.?\s?إ\.?|إ\.?\s?د\.?|aed|dhs?\.?|\u20c3/gi, '').replace(/[\s٬'\u200e\u200f\u2066-\u2069\u00a0]/g, '').replace(/٫/g, '.').replace(/،/g, ',');
  if (s === '') return null;
  if (s.includes(',')) {
    if (/^-?[1-9]\d{0,2}(,\d{3})+(\.\d+)?$/.test(s)) s = s.replace(/,/g, '');
    else if (/^-?[1-9]\d{0,2}(\.\d{3})+,\d+$/.test(s)) s = s.replace(/\./g, '').replace(',', '.');
    else if (/^-?\d*,\d+$/.test(s)) s = s.replace(',', '.');
    else return NaN;
  }
  return /^-?(\d+\.?\d*|\.\d+)$/.test(s) ? Number(s) : NaN;
}
export const localDay = (d = 0) => new Date(Date.now() + 4 * 36e5 + d * 864e5).toISOString().slice(0, 10); // تاريخ اليوم في الإمارات

export function normPhone(v) {
  let d = String(v || '').replace(/[٠-٩]/g, x => '٠١٢٣٤٥٦٧٨٩'.indexOf(x)).replace(/[^0-9]/g, '');
  if (d.startsWith('00')) d = d.slice(2);
  if (d.startsWith('05')) d = '971' + d.slice(1);
  else if (d.length === 9 && d.startsWith('5')) d = '971' + d;
  return d;
}
export const localPhone = v => v && String(v).startsWith('971') ? '0' + String(v).slice(3) : (v || '');

export const CH = ['whatsapp', 'instagram', 'phone', 'snapchat', 'tiktok', 'public_email', 'website'];
export function contactOf(s, text = '') {
  if (!s) return null; const u = x => encodeURIComponent(String(x).trim().replace(/^@/, '')), k = CH.find(c => String(s[c] || '').trim()), v = s[k]; if (!k) return null;
  const [i, on, h] = { whatsapp: ['wa', "on WhatsApp", () => waLink(v, text)], instagram: ['insta', "on Instagram", () => 'https://ig.me/m/' + u(v)], phone: ['phone', "by phone", () => 'tel:' + String(v).replace(/[^\d+]/g, '')], snapchat: ['share', "on Snapchat", () => 'https://www.snapchat.com/add/' + u(v)], tiktok: ['share', "on TikTok", () => 'https://www.tiktok.com/@' + u(v)], public_email: ['mail', "by email", () => `mailto:${v}?body=${encodeURIComponent(text)}`], website: ['globe', "on their website", () => /^https?:/.test(v) ? v : 'https://' + v] }[k];
  return { k: k === 'whatsapp' ? 'wa' : k, i, on, h: h(), a: text && ['instagram', 'snapchat', 'tiktok', 'website'].includes(k) ? `data-cm="${esc(text)}"` : '' };
}

export const orderVia = s => {
  const C = s?.claimed === false && s.mode !== 'closed' ? contactOf(s) : null; if (!C) return '';
  return `<div class="small muted row" style="gap:6px;align-items:flex-start;line-height:1.7" data-via><span style="flex:none;margin-top:3px">${ic(C.i, 15)}</span><span>This store takes orders ${C.on} for now. ${C.k === 'phone' ? "We prepare the order details and you call." : "We prepare the message and you send it."}</span></div>`;
};
document.addEventListener('click', e => { const a = e.target.closest?.('[data-cm]'); if (a && copyNow(a.dataset.cm)) toast("We copied a message for you. Paste it to the store"); });
export const waLink = (num, text) => `https://wa.me/${normPhone(num)}${text ? '?text=' + encodeURIComponent(text) : ''}`;
export const waShare = text => 'https://wa.me/?text=' + encodeURIComponent(text);

const ERR = {
  bad_image: "We couldn’t open the photo. If it’s a HEIC from an iPhone, upload it from the phone itself or save it as JPG", not_image: "The file must be an image", too_big: "The photo is larger than 25 MB", 'exceeded the maximum allowed size': "The file is too large. Make it smaller and try again",
  slug_taken: "This link is taken. Choose another", whatsapp_required: "A WhatsApp number is required, because orders reach you there", 'numeric field overflow': "The number is too large. Check it",
  email_exists: "This email is used by another account", 'already been registered': "This email is used by another account", 'should be different from the old': "The new password is the same as the old one. Choose a different one",
  not_allowed: "You don’t have permission to do this", status_locked: "The store’s status is locked by the Souq team",
  plan_limit_products: "You’ve reached the maximum number of products (500)", comments_closed: "Comments are closed on this topic", bad_vote: "Invalid vote",
  staff_has_store: "Your account has a store, and a store owner can’t be staff with the same account. Log in with another email", staff_busy: "Your account is already staff somewhere else. They need to deactivate you there first", staff_exists: "This email was already added", staff_self: "This is your own email, and you already have full access",
  perms_required: "Choose at least one permission", bad_email: "The email isn’t valid", invite_gone: "The invitation was cancelled or is too old. Ask for a new one", invite_other_email: "The invitation is for another email. Log out, then log in with the email that received it",
  owner_only: "Only the store owner can do this", channel_required: "Choose where the sale happened", channel_site: "Invoices for site orders are created automatically on delivery, not by hand", inv_date: "The sale date must be today or up to 3 days ago",
  inv_customer: "Add the customer’s name and phone, because there’s a balance due", inv_trn: "For a full tax invoice: a 15-digit TRN starting with 100, plus the name and address", inv_item_name: "Enter the item name", inv_part: "The deposit must be less than the total", inv_closed: "The invoice is void or under review by the Souq team",
  store_unavailable: "The store isn’t available right now", store_closed: "The store is closed for now and isn’t taking orders",
  bad_whatsapp: "The mobile number isn’t valid. Write it like 0501234567", bad_items: "Your cart is empty", too_many_orders: "You’ve reached the daily order limit. Try again tomorrow",
  product_unavailable: "A product in your cart is no longer available. Refresh the cart and try again",
  out_of_stock: "There’s less in stock than you asked for", option_required: "Choose an option for the product", product_incomplete: "Some product details are missing", cannot_edit: "You can’t change the order after it’s confirmed", empty_order: "At least one product must stay", product_blocked: "The Souq team hid this product. See the reason, fix it, then contact support", support_access_required: "The store owner has to allow support first (from the store dashboard › Support)", proposal_rejected: "The customer rejected the change",
  emirate_required: "Choose your emirate for delivery", address_required: "Enter the delivery address or send your location", store_unclaimed: "This store still takes orders on WhatsApp. Refresh the cart and send your order with the WhatsApp button",
  name_required: "Enter your name", no_delivery: "This store doesn’t deliver. Choose pickup", no_delivery_area: "The store doesn’t deliver to your area", no_pickup: "This store has no pickup",
  no_courier: "Choose pickup or delivery", bad_delivery_date: "That delivery day is no longer available. Choose another", blocked: "We can’t send your order to this store",
  too_many_tries: "Too many wrong attempts. Try again in an hour, or open your order from “My orders” on the same device",
  too_many_noshows: "Your number has several orders that weren’t collected, so ordering is paused. Contact support",
  below_min: "Your order is below the store’s minimum", order_not_found: "We couldn’t find the order. Check the order number and mobile",
  cannot_cancel: "You can’t cancel after the store confirms. Contact the store", no_proposal: "There’s no change waiting for a reply",
  bad_qty: "The quantity must be more than zero", driver_exists: "This mobile is registered to another driver", wa_required: "Add a WhatsApp number so stores can contact you", month_open: "The month isn’t over yet. Review it after it ends", acc_exists: "Your store already has an accountant or an open request. End it first", own_partner: "This is your own dashboard. You can’t deal with yourself",
  lines_required: "Choose at least one item", item_gone: "An item is no longer available. Open the list again", days_required: "Enter the preparation time in days", price_required: "Enter a price for at least one item", offer_expired: "The quote has expired. Ask for a new one", title_required: "Enter the programme name", about_required: "Add more details",
  bad_link: "The link must start with https://", code_required: "Enter the discount code", program_off: "This programme is no longer open", program_full: "This programme is full", joined: "Your store already joined", not_worked: "You can review them after you deal with them", partner_kind: "The type can’t change once the dashboard is linked",
  over_cap: "This order is above your daily limit", refunded_more: "The amount is less than what was refunded to the customer. Check with the store before correcting it",
  over_collect: "The amount is more than what the customer still owes on this order. Check the number", proposal_wait: "The store changed the order and is waiting for the customer to agree. Don’t pick it up until then", ship_settled: "The amount is part of a settlement. You can correct it if the store disputes the settlement",
  stock_short: "You don’t have enough stock for this order. Add stock, suggest a change, or decline it", min_qty: "The quantity is below the supplier’s minimum", store_no_wa: "This store isn’t taking orders yet", contact_required: "Keep at least one contact channel so customers can reach you",
  with_courier: "The order is with the courier company, and they close it on delivery. If it’s still open after 12 hours, you can close it yourself", ship_exists: "The order was already sent to a courier company", partner_off: "This company isn’t taking orders right now. Choose another",
  price_changed: "The company just changed its price. Open the list again", ship_late: "The company already picked up the order, so it can’t be cancelled here. Contact them", partner_busy: "They have open shipments. Those must be closed first", driver_required: "Enter a valid driver name and mobile",
  link_gone: "This link was stopped. Contact the courier company", rates_required: "Enter a price for at least one area", nothing_due: "There’s no open amount with this store", net_changed: "A new order came in and the amount changed. Refresh the page and check it", bad_amount: "The amount isn’t valid",
  one_priced_option: "Only one option can set the price (such as size)", bad_option_price: "Enter a price for each choice, more than zero",
  day_full: "This store’s orders are full for today. Try tomorrow, your cart is saved", date_full: "Orders for this day are full. Choose another day", stores_day_cap_ok: "The order limit must be between 1 and 500",
  refs_off: "This store doesn’t take photos with orders", bad_ref: "We couldn’t attach the photo. Remove it and add it again",
  view_only: "This link is view-only. Open the order on the device you ordered from, or from your account", agreed_price: "You agreed a price with the store for this order. Contact them if you want to change the quantity",
  own_store: "You can’t review your own store", review_limit: "You reviewed this store today. Try again tomorrow", too_many_open: "You have 3 orders waiting for this store’s reply. Wait for a reply or cancel one",
  too_many_orders: "You’ve reached the order limit. Try again in a while", bad_location: "The location link isn’t valid. Press “Send my current location” again",
  proposal_pending: "A change is waiting for the customer’s approval", bad_transition: "This step doesn’t fit the order’s current status",
  due_required: "Set the delivery or pickup time", reason_required: "Enter the reason", cannot_review: "You can leave a review after delivery, for 14 days",
  already_reviewed: "You already reviewed this order", case_exists: "There’s already an open issue on this order",
  cannot_open_case: "You can open an issue within 48 hours of delivery, or if the order is late",
  details_required: "Enter the details", cannot_escalate: "You can pass it to the Souq team after the store replies, or after 48 hours",
  has_store: "Your account is linked to a store", license_expired: "The licence expiry date must be after today",
  wait_for_admin: "Wait for support to reply before sending another message", too_many: "You’ve reached the daily limit. Try again tomorrow",
  contact_required: "Enter a phone number or an email", returns_not_allowed: "This store doesn’t accept returns", return_expired: "The store’s return period has ended", return_exists: "There’s already a return request on this order", return_not_delivered: "Returns are only possible after delivery", invoice_not_ready: "The invoice is issued after the order is received", bad_amount: "Enter a valid amount", period_closed: "This month is closed. If something is missing, contact the accountant", bad_trn: "The TRN must be 15 digits and start with 100", license_required: "The store’s licence must be approved first", over_paid: "The amount is more than the order’s balance", bad_date: "The date isn’t valid", no_store: "You don’t have a store yet", login_required: "Log in first",
  'Invalid login credentials': "Wrong email or password", 'Email not confirmed': "First activate your account from the email we sent you",
  'User already registered': "This email is already registered. Log in instead",
  'duplicate key value violates unique constraint "stores_slug_key"': "This link is taken. Choose another",
  'Failed to fetch': "We couldn’t connect. Check your internet and try again",
  'Invalid TOTP code': "The code is wrong or expired. Enter the new code from the app"
};
export function errMsg(e) {
  const m = (e && (e.message || e.error_description || e.msg)) || String(e || '');
  for (const k in ERR) if (m.includes(k)) {
    const extra = m.match(/^(out_of_stock|option_required|product_incomplete|stock_short|min_qty):(.+)$/);
    return ERR[k] + (extra ? ` (${extra[2]})` : '');
  }
  if (/check constraint/.test(m)) return "A field has a value that isn’t allowed. Check your details";
  if (/rate limit/i.test(m)) return "Too many attempts. Wait a little and try again";
  if (/Password should be/i.test(m)) return "The password must be 8 characters or more";
  return "Something went wrong: " + m;
}

const P = {
  home: '<path d="M3 11l9-7 9 7"/><path d="M5 10v10h14V10"/>',
  grid: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
  cart: '<circle cx="9" cy="20" r="1.5"/><circle cx="18" cy="20" r="1.5"/><path d="M2 3h3l2.5 12h11.5l2-8H6.5"/>',
  heart: '<path d="M12 20s-7-4.4-7-10a4 4 0 0 1 7-2.6A4 4 0 0 1 19 10c0 5.6-7 10-7 10z"/>',
  more: '<circle cx="5" cy="12" r="1.2"/><circle cx="12" cy="12" r="1.2"/><circle cx="19" cy="12" r="1.2"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>',
  check: '<path d="M20 6L9 17l-5-5"/>',
  wa: '<path d="M21 12a8.5 8.5 0 0 1-12.6 7.4L3 21l1.6-5.2A8.5 8.5 0 1 1 21 12z"/><path d="M9 9.5c.4 2 1.7 3.6 3.8 4.6l1.2-1 2 .8c-.2 1.2-1.1 1.8-2.2 1.6-3-.6-5.6-3.2-6.2-6.2-.2-1.1.4-2 1.6-2.2l.8 2z"/>',
  wallet: '<rect x="3" y="6" width="18" height="13" rx="2"/><path d="M3 10h18"/><path d="M16 14.5h2"/>',
  bell: '<path d="M18 16v-5a6 6 0 0 0-12 0v5l-2 2h16z"/><path d="M10 21a2 2 0 0 0 4 0"/>',
  share: '<circle cx="18" cy="5" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="19" r="2.5"/><path d="M8.2 10.8l7.6-4.4M8.2 13.2l7.6 4.4"/>',
  phone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a2 2 0 0 1-2 2A16 16 0 0 1 3 6a2 2 0 0 1 2-2"/>',
  pin: '<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>',
  clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
  truck: '<path d="M3 7h11v9H3z"/><path d="M14 10h4l3 3v3h-7z"/><circle cx="7" cy="18" r="1.6"/><circle cx="17" cy="18" r="1.6"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  minus: '<path d="M5 12h14"/>',
  trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
  edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/>',
  x: '<path d="M6 6l12 12M18 6L6 18"/>',
  insta: '<rect x="3.5" y="3.5" width="17" height="17" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.2" cy="6.8" r=".8"/>',
  globe: '<circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.5 3 14.5 0 18M12 3c-3 3.5-3 14.5 0 18"/>',
  mail: '<rect x="3" y="5" width="18" height="14" rx="2"/><path d="M3 7l9 6 9-6"/>',
  image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>',
  chart: '<path d="M4 20V10M10 20V4M16 20v-7M22 20H2"/>',
  orders: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6"/>',
  box: '<path d="M21 8l-9-5-9 5 9 5z"/><path d="M3 8v8l9 5 9-5V8"/><path d="M12 13v8"/>',
  store: '<path d="M3 9l2-5h14l2 5"/><path d="M4 9v11h16V9"/><path d="M3 9h18"/><path d="M9 20v-6h6v6"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 0 0 .3 1.8l.1.1a2 2 0 1 1-2.8 2.8l-.1-.1a1.7 1.7 0 0 0-1.8-.3 1.7 1.7 0 0 0-1 1.5V21a2 2 0 0 1-4 0v-.1a1.7 1.7 0 0 0-1.1-1.5 1.7 1.7 0 0 0-1.8.3l-.1.1a2 2 0 1 1-2.8-2.8l.1-.1a1.7 1.7 0 0 0 .3-1.8 1.7 1.7 0 0 0-1.5-1H3a2 2 0 0 1 0-4h.1a1.7 1.7 0 0 0 1.5-1.1 1.7 1.7 0 0 0-.3-1.8l-.1-.1a2 2 0 1 1 2.8-2.8l.1.1a1.7 1.7 0 0 0 1.8.3H9a1.7 1.7 0 0 0 1-1.5V3a2 2 0 0 1 4 0v.1a1.7 1.7 0 0 0 1 1.5 1.7 1.7 0 0 0 1.8-.3l.1-.1a2 2 0 1 1 2.8 2.8l-.1.1a1.7 1.7 0 0 0-.3 1.8V9a1.7 1.7 0 0 0 1.5 1H21a2 2 0 0 1 0 4h-.1a1.7 1.7 0 0 0-1.5 1z"/>',
  qr: '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/><path d="M14 14h3v3h-3zM20 14v.01M14 20h.01M17 17h4v4h-4"/>',
  shield: '<path d="M12 3l8 3v6c0 5-3.5 8-8 9-4.5-1-8-4-8-9V6z"/><path d="M9 12l2 2 4-4"/>',
  help: '<circle cx="12" cy="12" r="9"/><path d="M9.5 9.5a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.6V14"/><path d="M12 17.5v.01"/>',
  logout: '<path d="M15 4h4v16h-4M10 8l-4 4 4 4M6 12h10"/>',
  eye: '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
  star: '<path d="M12 3l2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
  flag: '<path d="M5 21V4M5 4h11l-2 4 2 4H5"/>',
  copy: '<rect x="8" y="8" width="12" height="12" rx="2"/><path d="M16 8V5a1 1 0 0 0-1-1H5a1 1 0 0 0-1 1v10a1 1 0 0 0 1 1h3"/>',
  fwd: '<path d="M9 6l6 6-6 6"/>',
  back: '<path d="M15 6l-6 6 6 6"/>',
  users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.5a3.5 3.5 0 0 1 0 7M18 14a6 6 0 0 1 3.5 6"/>',
  user: '<circle cx="12" cy="8" r="4"/><path d="M4 21c1.5-4 4.5-6 8-6s6.5 2 8 6"/>',
  gov: '<path d="M3 21h18"/><path d="M5 21V10l7-5 7 5v11"/><path d="M9 21v-6h6v6"/>',
  gift: '<rect x="3" y="8" width="18" height="5" rx="1"/><path d="M5 13v8h14v-8M12 8v13M12 8C9 8 7.5 4 10 4c1.5 0 2 2 2 4zM12 8c3 0 4.5-4 2-4-1.5 0-2 2-2 4z"/>',
  bolt: '<path d="M13 3L4 14h7l-1 7 9-11h-7z"/>',
  lock: '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
  download: '<path d="M12 4v11M7 10l5 5 5-5M5 20h14"/>',
  locate: '<circle cx="12" cy="12" r="3"/><path d="M12 2v3M12 19v3M2 12h3M19 12h3"/><circle cx="12" cy="12" r="7"/>',
  alert: '<path d="M12 3l10 18H2z"/><path d="M12 10v5M12 18h.01"/>',
  ban: '<circle cx="12" cy="12" r="9"/><path d="M5.6 5.6l12.8 12.8"/>',
  trophy: '<path d="M8 4h8v5a4 4 0 0 1-8 0z"/><path d="M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4"/><path d="M12 13v4M8 21h8M9 17h6v4H9z"/>',
  filter: '<path d="M4 5h16l-6 8v6l-4-2v-4z"/>',
  bank: '<path d="M3 10l9-6 9 6z"/><path d="M5 10v8M10 10v8M14 10v8M19 10v8M3 20h18"/>',
  card: '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M2.5 10h19M6 15h4"/>',
  link: '<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>',
  food: '<path d="M4 11h16a8 8 0 0 1-16 0z"/><path d="M8 7c0-1.5 1-2 1-3M12 7c0-1.5 1-2 1-3M16 7c0-1.5 1-2 1-3"/>',
  cake: '<path d="M4 20h16v-7H4z"/><path d="M4 16c2 1.5 4-1.5 6 0s4-1.5 6 0 4-1.5 4 0"/><path d="M8 13V9M12 13V9M16 13V9"/>',
  cup: '<path d="M5 8h12v6a6 6 0 0 1-12 0z"/><path d="M17 10h1.5a2.5 2.5 0 0 1 0 5H17"/><path d="M8 3v2M11 3v2M14 3v2"/>',
  smoke: '<path d="M7 21h10l-1.5-6h-7z"/><path d="M12 12c-2-2 2-3 0-5s2-3 0-4"/>',
  spark: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5L18 18M6 18l2.5-2.5M15.5 8.5L18 6"/>',
  shirt: '<path d="M8 3l-5 3 2 4 2-1v12h10V9l2 1 2-4-5-3c0 2-2 3-4 3s-4-1-4-3z"/>',
  hand: '<path d="M7 11V5a1.5 1.5 0 0 1 3 0v5M10 10V4a1.5 1.5 0 0 1 3 0v6M13 10V5a1.5 1.5 0 0 1 3 0v6M16 11V8a1.5 1.5 0 0 1 3 0v6a7 7 0 0 1-7 7 6 6 0 0 1-5-3l-3-5a1.5 1.5 0 0 1 2.5-1.5L7 14"/>',
  leaf: '<path d="M5 19c0-9 5-14 15-14 0 10-5 15-14 15"/><path d="M5 19l8-8"/>',
  palette: '<path d="M12 3a9 9 0 0 0 0 18c1.5 0 2-1 2-2s-1-1.5-1-2.5 1-1.5 2-1.5h2a4 4 0 0 0 4-4c0-4.5-4-8-9-8z"/><circle cx="7.5" cy="11" r="1"/><circle cx="10" cy="7" r="1"/><circle cx="15" cy="7" r="1"/>',
  toy: '<rect x="4" y="4" width="16" height="16" rx="3"/><circle cx="9" cy="9" r="1.3"/><circle cx="15" cy="15" r="1.3"/><circle cx="15" cy="9" r="1.3"/><circle cx="9" cy="15" r="1.3"/>',
  google: ''
};
export const ic = (k, s = 20, extra = '') => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" ${/fill=/.test(extra) ? '' : 'fill="none" '}stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true" ${extra}>${P[k] || ''}</svg>`;
export const GOOGLE_ICON = '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path fill="#4285F4" d="M22 12.2c0-.7-.1-1.4-.2-2H12v3.8h5.6a4.8 4.8 0 0 1-2.1 3.1v2.6h3.4c2-1.8 3.1-4.5 3.1-7.5z"/><path fill="#34A853" d="M12 22c2.8 0 5.2-.9 6.9-2.5l-3.4-2.6c-.9.6-2.1 1-3.5 1-2.7 0-5-1.8-5.8-4.3H2.7v2.7A10 10 0 0 0 12 22z"/><path fill="#FBBC05" d="M6.2 13.6a6 6 0 0 1 0-3.8V7.1H2.7a10 10 0 0 0 0 9.2z"/><path fill="#EA4335" d="M12 6c1.5 0 2.9.5 4 1.5l3-3A10 10 0 0 0 2.7 7.1l3.5 2.7C7 7.8 9.3 6 12 6z"/></svg>';
export const CAT_ICONS = { food: 'food', sweets: 'cake', drinks: 'cup', perfume: 'smoke', care: 'spark', fashion: 'shirt', crafts: 'hand', gifts: 'gift', spices: 'leaf', art: 'palette', plants: 'leaf', kids: 'toy', digital: 'globe', tools: 'box', other: 'grid' };

export function visitor() {
  let v = localStorage.getItem('sq_v');
  if (!v) { v = 'v' + Math.random().toString(36).slice(2, 12) + Date.now().toString(36); localStorage.setItem('sq_v', v); }
  return v;
}
export function track(store, kind, product = null) {
  if (!CONFIGURED) return;
  sb.rpc('track_event', { p_store: store, p_kind: kind, p_visitor: visitor(), p_product: product }).then(() => {}, () => {});
}

let ROLE = null;
export async function getSession() { const { data } = await sb.auth.getSession(); return data.session; }
export async function myRole(force = false) {
  const s = await getSession();
  if (!s) { ROLE = null; sessionStorage.removeItem('sq_role'); return null; }
  if (!force) {
    const c = JSON.parse(sessionStorage.getItem('sq_role') || 'null');
    if (c && c.uid === s.user.id && Date.now() - c.at < 5 * 60e3) return (ROLE = c.r);
  }
  const { data, error } = await sb.rpc('my_role');
  if (error && isMissing(error)) { UPDATING = true; failCard(true); throw error; }
  ROLE = { ...(data || {}), email: s.user.email, uid: s.user.id };
  sessionStorage.setItem('sq_role', JSON.stringify({ uid: s.user.id, at: Date.now(), r: ROLE }));
  return ROLE;
}
export const homeFor = r => !r ? '/login' : r.invites?.length && !r.store && !r.admin && !r.partner ? '/account' : r.admin ? '/admin' : r.store ? '/dashboard' : r.partner ? '/partner' : '/account';
export async function logout(to = '/') { await sb.auth.signOut(); sessionStorage.removeItem('sq_role'); location.replace(to); }

const CK = 'sq_cart_v3';
const keyOf = (id, opt) => id + (opt ? '|' + opt : '');
export const cart = {
  all() {
    try {
      const a = JSON.parse(localStorage.getItem(CK));
      if (a) return a;
      const old = JSON.parse(localStorage.getItem('sq_cart_v2') || '[]');
      return old.map(i => ({ ...i, key: keyOf(i.id), opt: null }));
    } catch { return []; }
  },
  save(a) { localStorage.setItem(CK, JSON.stringify(a)); updateCounts(); },
  count() { return this.all().reduce((s, i) => s + i.qty, 0); },
  add(p, store, qty = 1, opt = null, opts = null) {
    const a = this.all(); const k = keyOf(p.id, opt); const f = a.find(i => i.key === k);
    if (f) f.qty = Math.min(50, f.qty + qty);
    else a.push({ key: k, id: p.id, opt, opts, name: p.name, price: p.price, img: p.img || (p.images || [])[0] || '', qty, store_id: store.id, store_name: store.name, store_slug: store.slug });
    this.save(a);
  },
  setQty(k, q) { let a = this.all(); const f = a.find(i => i.key === k); if (!f) return; if (q <= 0) a = a.filter(i => i.key !== k); else f.qty = Math.min(50, q); this.save(a); },
  clearStore(sid) { this.save(this.all().filter(i => i.store_id !== sid)); }
};

const FK = 'sq_fav_v3';
let FAV_UID = null;
export const fav = {
  _get() {
    try { const v = JSON.parse(localStorage.getItem(FK)); if (v) return v; } catch { }
    let old = []; try { old = JSON.parse(localStorage.getItem('sq_fav_v2') || '[]'); } catch { }
    return { store: old.map(String), product: [] };
  },
  _set(v) { localStorage.setItem(FK, JSON.stringify(v)); },
  all(kind) { return this._get()[kind] || []; },
  has(kind, id) { return this.all(kind).includes(String(id)); },
  toggle(kind, id) {
    const v = this._get(); id = String(id); const list = v[kind] || [];
    const on = !list.includes(id);
    v[kind] = on ? [id, ...list] : list.filter(x => x !== id); this._set(v); updateCounts();
    if (FAV_UID) (on ? sb.from('favorites').upsert({ user_id: FAV_UID, kind, ref: id }) : sb.from('favorites').delete().match({ user_id: FAV_UID, kind, ref: id })).then(() => {}, () => {});
    return on;
  },
  async sync(uid) {
    FAV_UID = uid;
    const { data, error } = await sb.from('favorites').select('kind,ref');
    if (error) return;
    const v = this._get(); const server = { store: [], product: [] };
    (data || []).forEach(r => server[r.kind].push(r.ref));
    const missing = [];
    ['store', 'product'].forEach(k => (v[k] || []).forEach(id => { if (!server[k].includes(id)) missing.push({ user_id: uid, kind: k, ref: id }); }));
    if (missing.length) await sb.from('favorites').upsert(missing);
    this._set({ store: [...new Set([...(v.store || []), ...server.store])], product: [...new Set([...(v.product || []), ...server.product])] });
    updateCounts();
  }
};
export function favBtn(kind, id, label) {
  const on = fav.has(kind, id);
  return `<button class="favb${on ? ' on' : ''}" data-fav="${kind}:${esc(id)}" aria-pressed="${on}" aria-label="${on ? "Remove" : "Add"} ${esc(label)} ${on ? "from" : "to"} favourites">${ic('heart', 22, on ? 'fill="currentColor"' : '')}</button>`;
}
export function bindFavs(root = document) {
  $$('[data-fav]', root).forEach(b => b.onclick = e => {
    e.preventDefault(); e.stopPropagation();
    const [kind, id] = b.dataset.fav.split(':');
    const on = fav.toggle(kind, id);
    b.classList.toggle('on', on); b.setAttribute('aria-pressed', on);
    b.querySelector('svg').setAttribute('fill', on ? 'currentColor' : 'none');
    toast(on ? "Added to favourites" : "Removed from favourites");
  });
}

const OK = 'sq_orders_v1';
export const myOrders = {
  all() { try { return JSON.parse(localStorage.getItem(OK)) || []; } catch { return []; } },

  key(t, n) { return this.all().find(x => x.key && (x.token === t || x.key === t || (n && x.number === n)))?.key || null; },
  add(o) { const l = this.all(), old = l.find(x => x.token === o.token || (o.number && x.number === o.number)), a = l.filter(x => x !== old); a.unshift({ ...o, ...(o.key || old?.key ? { key: o.key || old.key } : {}), at: o.at || new Date().toISOString() }); localStorage.setItem(OK, JSON.stringify(a.slice(0, 40))); updateCounts(); },
  remove(t) { localStorage.setItem(OK, JSON.stringify(this.all().filter(x => x.token !== t))); }
};
export const me = {
  get() { return { name: localStorage.getItem('sq_name') || '', phone: localStorage.getItem('sq_me') || '', area: localStorage.getItem('sq_area') || '', region: tr(localStorage.getItem('sq_region') || '') }; },
  set(k, v) { localStorage.setItem({ name: 'sq_name', phone: 'sq_me', area: 'sq_area', region: 'sq_region' }[k], (k === 'region' ? ar(v) : v) || ''); }
};

export function updateCounts() {
  const c = cart.count();
  $$('[data-cart-count]').forEach(e => e.textContent = c ? c : '');
  const f = fav.all('product').length + fav.all('store').length;
  $$('[data-fav-count]').forEach(e => e.textContent = f ? f : '');
}

export async function pubRows(kind, ids) {
  if (!ids.length) return [];
  const { data, error } = await sb.rpc(kind + '_public', { p_ids: ids });
  if (!error) return data || [];
  return (await sb.from(kind).select('*').in('id', ids)).data || [];
}

export async function favItems(kind) {
  const ids = fav.all(kind); if (!ids.length) return [];
  if (kind === 'product') {
    const ps = await pubRows('products', ids.slice(0, 100));
    const sids = [...new Set((ps || []).map(p => p.store_id))];
    const ss = await pubRows('stores', sids);
    return ids.map(i => (ps || []).find(p => p.id === i)).filter(Boolean).map(p => ({ ...p, img: p.images?.[0], available: p.is_available, store: (ss || []).find(s => s.id === p.store_id) })).filter(p => p.store);
  }
  await loadCats();
  const data = await pubRows('stores', ids.map(Number).filter(Boolean));
  return ids.map(i => (data || []).find(s => String(s.id) === i)).filter(Boolean).map(withRating);
}

export const thumb = u => u && !/^assets\/legacy\/.*-sq\.webp$/.test(u) ? u.replace(/(\.\w+)(\?.*)?$/, '_t$1') : (u || '');
export function img(u, alt, { sizes = '(min-width:1100px) 25vw, 50vw', cls = '', eager = false, full = false, small = false } = {}) {
  if (!u) return '';
  const t = thumb(u);


  const pr = Number(eager) > 1 || eager === true ? 'fetchpriority="high" decoding="sync"' : eager ? 'decoding="async"' : 'loading="lazy" decoding="async"';
  if (small) return `<img src="${esc(t)}" alt="${esc(alt || '')}" ${pr} class="${cls}" onerror="this.onerror=null;if(this.src!=='${esc(u)}')this.src='${esc(u)}'">`;
  return `<img src="${esc(full ? u : t)}" srcset="${esc(t)} 480w, ${esc(u)} 1200w" sizes="${esc(sizes)}" alt="${esc(alt || '')}" ${pr} class="${cls}" onerror="this.onerror=null;if(this.src!=='${esc(u)}'){this.removeAttribute('srcset');this.src='${esc(u)}'}">`;
}
export const initial = name => esc((String(name || "?").trim()[0]) || "?");

export async function refsSheet(paths) {
  const s = sheet("Order photos", `<div class="col" style="gap:12px" id="refB"><div class="sk" style="height:220px"></div></div>`);
  const u = await Promise.all(paths.map(p => sb.storage.from('refs').createSignedUrl(p, 600).then(r => r.data?.signedUrl).catch(() => null)));
  const ok = u.filter(Boolean);
  $('#refB', s.body).innerHTML = (ok.length ? ok.map((x, i) => `<a href="${esc(x)}" target="_blank" rel="noopener" style="display:block"><img src="${esc(x)}" alt="Customer photo ${i + 1}" style="width:100%;border-radius:12px;border:1px solid var(--line)"></a>`).join('') : "<div class=\"note n-warn small\">The photos are no longer available. We delete them 60 days after the order ends.</div>")
    + (ok.length ? "<span class=\"tiny muted\">Tap a photo to open it in full. Photos are deleted 60 days after the order ends.</span>" : '');
}

export function toast(msg, bad = false) {
  $$('.toast').forEach(t => t.remove());
  const t = document.createElement('div');
  t.className = 'toast' + (bad ? ' bad' : ''); t.setAttribute('role', 'status'); t.textContent = msg;
  document.body.appendChild(t); setTimeout(() => t.remove(), 3400);
}
export function sheet(title, body, { onClose, wide = false } = {}) {
  const prev = document.activeElement;
  const o = document.createElement('div'); o.className = 'ovl';
  o.innerHTML = `<div class="sheet" role="dialog" aria-modal="true" aria-label="${esc(title)}" style="${wide ? 'max-width:720px' : ''}"><div class="sheet-h"><strong class="h3">${esc(title)}</strong><button class="ibtn" data-close aria-label="Close">${ic('x')}</button></div><div data-body></div></div>`;
  const b = $('[data-body]', o); if (typeof body === 'string') b.innerHTML = body; else b.appendChild(body);
  let dirty = false, asking = false;
  const close = () => { o.remove(); document.removeEventListener('keydown', key); if (!$('.ovl')) document.body.style.overflow = ''; onClose && onClose(); prev && prev.focus && prev.focus(); };

  const leave = async () => {
    if (!dirty) return close(); if (asking) return; asking = true;
    const yes = await confirmBox("You have unsaved changes. Close and lose them?", "Close without saving", true); asking = false; if (yes) close();
  };
  const top = () => { const a = $$('.ovl'); return a[a.length - 1] === o; };
  const key = e => { if (e.key === 'Escape' && top()) { e.stopImmediatePropagation(); leave(); } };
  b.addEventListener('input', e => { if (e.target.matches('textarea,input:not([type=search]):not([type=radio]):not([type=checkbox])') && !e.target.closest('[data-nodirty]')) dirty = true; });
  o.addEventListener('click', e => { if (e.target === o || e.target.closest('[data-close]')) leave(); });
  document.addEventListener('keydown', key);
  document.body.appendChild(o); document.body.style.overflow = 'hidden';
  setTimeout(() => ($('input:not([type=hidden]),select,textarea', b) || $('[data-close]', o)).focus(), 30);
  return { el: o, body: b, close };
}
export function confirmBox(text, okLabel = "Confirm", bad = false) {
  return new Promise(res => {
    const s = sheet("Confirm", `<p class="lead" style="margin-bottom:16px">${esc(text)}</p><div class="row"><button class="btn ${bad ? 'btn-bad' : 'btn-p'} grow" data-ok>${esc(okLabel)}</button><button class="btn btn-l grow" data-close>Back</button></div>`, { onClose: () => res(false) });
    $('[data-ok]', s.body).onclick = () => { res(true); s.close(); };
  });
}
export async function share(title, url, text = '') {
  if (navigator.share) { try { await navigator.share({ title, text, url }); return; } catch (e) { if (e.name === 'AbortError') return; } }
  copy(url, "Link copied");
}

export async function openStore(d) {
  const r = await sb.rpc('create_my_store', { p_name: d.name, p_category: d.category, p_emirate: d.emirate, p_whatsapp: d.whatsapp || '' });
  if (!r.error && d.instagram && r.data?.id) await sb.from('stores').update({ instagram: d.instagram }).eq('id', r.data.id);
  return r;
}

export function copyNow(text) { try { const t = document.createElement('textarea'); t.value = text; t.setAttribute('readonly', ''); t.style.cssText = 'position:fixed;opacity:0'; document.body.appendChild(t); t.select(); const ok = document.execCommand('copy'); t.remove(); return ok; } catch { return false; } }
export async function copy(text, msg = "Copied") {
  try { await navigator.clipboard.writeText(text); return toast(msg); } catch { }
  try { const t = document.createElement('textarea'); t.value = text; t.setAttribute('readonly', ''); t.style.cssText = 'position:fixed;opacity:0'; document.body.appendChild(t); t.select(); const ok = document.execCommand('copy'); t.remove(); if (ok) return toast(msg); } catch { }
  const s = sheet("Copy", `<div class="col" style="gap:10px">${/\n/.test(text) ? `<textarea class="textarea" readonly id="cpx" style="min-height:160px">${esc(text)}</textarea>` : `<input class="input" dir="ltr" readonly value="${esc(text)}" id="cpx">`}<span class="tiny muted">Press and hold the text, then choose Copy.</span></div>`);
  const i = s.body.querySelector('#cpx'); i.focus(); i.select();
}
export function busy(btn, on, label) {
  if (!btn) return;
  if (on) { btn.dataset.t = btn.innerHTML; btn.disabled = true; btn.innerHTML = label || "One moment…"; }
  else { btn.disabled = false; if (btn.dataset.t) btn.innerHTML = btn.dataset.t; }
}

function ads() {
  if (!ADSENSE_CLIENT || document.querySelector('script[data-ads]')) return;
  const s = document.createElement('script'); s.async = true; s.dataset.ads = '1'; s.crossOrigin = 'anonymous';
  s.src = 'https://pagead2.googlesyndication.com/pagead/js/adsbygoogle.js?client=' + ADSENSE_CLIENT;
  document.head.appendChild(s);
}


export const normAr = s => String(s ?? '').toLowerCase().replace(/[\u064B-\u065F\u0670\u0640]/g, '').replace(/[أإآٱ]/g, "ا").replace(/ة/g, "ه").replace(/[ىئ]/g, "ي").replace(/ؤ/g, "و")
  .replace(/[^\u0621-\u064Aa-z0-9٠-٩]+/g, ' ').trim().split(' ').map(w => w.replace(/^ال(?=.{3,})/, '')).join(' ');
export const matchAr = (term, ...texts) => { const h = ' ' + texts.map(normAr).join(' '), c = h.replace(/ /g, ''); return normAr(term).split(' ').every(w => !w || h.includes(w) || c.includes(w) || (w.length > 3 && /[هاي]$/.test(w) && h.includes(w.slice(0, -1)))); };
export const lastQ = { all() { try { return JSON.parse(localStorage.getItem('sq_q') || '[]').filter(x => typeof x === 'string').slice(0, 5); } catch { return []; } },
  add(q) { q = String(q || '').trim().slice(0, 60); if (q.length < 2) return; try { localStorage.setItem('sq_q', JSON.stringify([q, ...this.all().filter(x => normAr(x) !== normAr(q))].slice(0, 5))); } catch { } },
  clear() { try { localStorage.removeItem('sq_q'); } catch { } } };
let SID = 0;
function bindSearch(form) {
  const inp = form.querySelector('input'), box = document.createElement('div'), id = 'sg' + (++SID);
  box.className = 'sgs'; box.id = id; box.hidden = true; box.setAttribute('role', 'listbox'); box.setAttribute('aria-label', "Search suggestions"); form.append(box);
  Object.entries({ role: 'combobox', autocomplete: 'off', 'aria-autocomplete': 'list', 'aria-expanded': 'false', 'aria-controls': id }).forEach(([k, v]) => inp.setAttribute(k, v));
  let run = 0, t = 0, cur = -1; const memo = {};
  const open = html => { cur = -1; box.innerHTML = html; box.hidden = !html; inp.setAttribute('aria-expanded', String(!!html)); inp.removeAttribute('aria-activedescendant'); $$('a', box).forEach((a, i) => { a.id = id + '-' + i; a.setAttribute('role', 'option'); a.tabIndex = -1; }); };
  const close = () => open('');
  const go = q => '/market?q=' + encodeURIComponent(q);
  const row = (href, left, name, sub = '', end = '') => `<a href="${esc(href)}"><span class="sg-i">${left}</span><span class="grow col" style="gap:0;min-width:0"><b class="clamp1">${esc(name)}</b>${sub ? `<span class="tiny muted clamp1">${esc(sub)}</span>` : ''}</span>${end}</a>`;
  const empty = async () => {
    const r = lastQ.all(), cs = (await loadCats().catch(() => [])).slice(0, 8);
    if (inp.value.trim() || document.activeElement !== inp) return;
    open(`${r.length ? `<div class="sg-h"><span>Recent searches</span><button type="button" class="link small" data-clr>Clear</button></div>${r.map(q => row(go(q), ic('clock', 17), q)).join('')}` : ''}${cs.length ? `<div class="sg-h"><span>Categories</span></div><div class="sg-c">${cs.map(c => `<a class="chip" href="/market?cat=${esc(c.slug)}">${esc(c.name)}</a>`).join('')}</div>` : ''}`);
    const c = $('[data-clr]', box); if (c) c.onclick = () => { lastQ.clear(); inp.focus(); empty(); };
  };
  const draw = (q, d) => {
    const P = d.products || [], S = d.stores || [], C = d.cats || [];
    if (!P.length && !S.length && !C.length) return open(`<div class="sg-n">We couldn’t find “${esc(q)}”. Try a shorter word, or <a href="/market">browse the market</a>.</div>`);
    open(`${C.map(c => row('/market?cat=' + c.slug, ic(CAT_ICONS[c.slug] || 'grid', 18), c.name, "Category")).join('')}${S.map(s => row('/store/' + encodeURIComponent(s.slug), s.logo ? `<img src="${esc(thumb(s.logo))}" alt="">` : ic('store', 18), s.name, "Store")).join('')}${P.length ? `${d.near ? "<div class=\"sg-h\"><span>Closest to your search</span></div>" : ''}${P.map(p => row('/product/' + p.id, p.img ? `<img src="${esc(thumb(p.img))}" alt="">` : ic('box', 18), p.name, p.store, p.price != null ? `<span class="num small">${money(p.price)}</span>` : '')).join('')}` : ''}${d.n > P.length ? `<a class="sg-all" href="${esc(go(q))}">Show all results (${d.n})</a>` : ''}`);
  };
  const ask = async () => {
    const q = inp.value.trim(), my = ++run;
    if (!q) return empty();
    if (normAr(q).length < 2 || !CONFIGURED) return close();
    let d = memo[q];
    if (!d) { const r = await sb.rpc('search_suggest', { p_q: q }, { get: true }); if (r.error) return; d = memo[q] = r.data || {}; }
    if (my === run && document.activeElement === inp) draw(q, d);
  };
  inp.addEventListener('input', () => { clearTimeout(t); t = setTimeout(ask, 180); });
  inp.addEventListener('focus', ask);
  inp.addEventListener('keydown', e => {
    const as = $$('a', box);
    if (e.key === 'Escape') { if (!box.hidden) { e.preventDefault(); close(); } return; }
    if ((e.key === 'ArrowDown' || e.key === 'ArrowUp') && as.length) { e.preventDefault(); cur = (cur + (e.key === 'ArrowDown' ? 1 : -1) + as.length) % as.length; as.forEach((a, i) => { a.classList.toggle('on', i === cur); a.setAttribute('aria-selected', String(i === cur)); }); inp.setAttribute('aria-activedescendant', as[cur].id); as[cur].scrollIntoView({ block: 'nearest' }); }
    if (e.key === 'Enter' && cur >= 0 && as[cur]) { e.preventDefault(); as[cur].click(); }
  });
  box.addEventListener('mousedown', e => { if (!e.target.closest('input')) e.preventDefault(); }); // ما يضيع التركيز قبل الضغطة
  box.addEventListener('click', e => { if (e.target.closest('a')) lastQ.add(inp.value); });
  form.addEventListener('submit', e => { if (!inp.value.trim()) { e.preventDefault(); location.href = '/market'; return; } lastQ.add(inp.value); });
  document.addEventListener('pointerdown', e => { if (!form.contains(e.target)) close(); });
  form.addEventListener('focusout', e => { if (e.relatedTarget && !form.contains(e.relatedTarget)) close(); });
}

export function brand(sub = '') {
  return `<a class="logo" href="/" aria-label="Souq Almasharie, home"><img src="assets/img/logo-w.webp" alt="Souq Almasharie" width="62" height="44">${sub ? `<span class="logo-sub md-up">${esc(sub)}</span>` : ''}</a>`;
}
export function chrome({ active = '', tab = '', search = true, bottom = true, ad = false } = {}) {
  const a = (k, l, h) => `<a href="${h}"${k === active ? ' class="on" aria-current="page"' : ''}>${l}</a>`;
  const q = esc(qs('q') || '');
  const hdr = document.createElement('header'); hdr.className = 'hdr';
  hdr.innerHTML = `<div class="wrap"><div class="hdr-in">
${brand()}
<nav class="nav md-up" aria-label="Main menu">${a('market', "Market", '/market')}${a('offers', "Offers", '/market?f=offers')}${a('blog', "Blog", '/blog')}</nav>
<span class="grow"></span>
<form class="hsearch hsearch-d lg-up" action="/market" role="search">${ic('search', 18)}<label class="sr" for="hq">Search</label><input id="hq" name="q" value="${q}" placeholder="Search for a product, store or category" enterkeyhint="search"></form>
<a href="/favorites" class="ibtn md-up" aria-label="Favourites">${ic('heart')}<span class="cnt" data-fav-count></span></a>
<a href="/orders" class="ibtn md-up" aria-label="My orders">${ic('orders')}</a>
<a href="/cart" class="ibtn md-up" aria-label="Cart">${ic('cart')}<span class="cnt" data-cart-count></span></a>
${langBtn()}
<a class="acct" href="/login" data-acct>${ic('user', 18)}<span>Log in</span></a>
</div>${search ? `<form class="lt-lg" action="/market" role="search" style="padding-bottom:12px"><div class="hsearch grow">${ic('search', 18)}<label class="sr" for="hq2">Search</label><input id="hq2" name="q" value="${q}" placeholder="Search for a product, store or category" enterkeyhint="search"></div></form>` : ''}</div>`;
  document.body.prepend(hdr);
  $$('form[role=search]', hdr).forEach(bindSearch);

  const ftr = document.createElement('footer'); ftr.className = 'ftr';
  ftr.innerHTML = `<div class="wrap ftr-in"><div class="ftr-g">
<div class="ftr-brand"><img src="assets/img/logo-w.webp" alt="Souq Almasharie" width="84" height="60"><span class="ftr-tag">A marketplace for home businesses in the UAE: order directly from the owner and follow your order step by step.</span></div>
<nav class="ftr-col" aria-label="For customers"><strong>For customers</strong><a class="md-up" href="/market">Market</a><a href="/market?f=offers">Offers</a><a class="md-up" href="/orders">My orders</a><a href="/guide?to=order">How to order</a></nav>
<nav class="ftr-col" aria-label="For business owners"><strong>For business owners</strong><a href="/merchants">Open your store</a><a href="/post/home-business-licenses-uae">Licence guide</a><a href="/login">Store dashboard login</a><a href="/partners?to=join">Join as a partner</a></nav>
<nav class="ftr-col" aria-label="About the platform"><strong>About the platform</strong><a href="/blog">Blog</a><a href="/guide?to=about">About us</a><a href="${waLink(SUPPORT_WHATSAPP)}" target="_blank" rel="noopener">Contact us</a><a href="#feedback" data-feedback>Complaint or suggestion</a></nav>
</div>
<div class="ftr-bot"><span>© ${new Date().getFullYear()} Souq Almasharie</span><span class="ftr-legal"><a href="/terms">Terms</a><i>·</i><a href="/privacy">Privacy</a></span><span class="ftr-ver">Beta</span></div></div>`;
  document.body.appendChild(ftr);

  if (bottom) {
    const t = (k, l, h, i, x = '') => `<a href="${h}"${k === tab ? ' class="on" aria-current="page"' : ''}>${ic(i, 22)}${x}${l}</a>`;
    const bn = document.createElement('nav'); bn.className = 'botnav'; bn.setAttribute('aria-label', "Navigation");
    bn.innerHTML = t('home', "Home", '/', 'home') + t('market', "Categories", '/market', 'grid') + t('fav', "Favourites", '/favorites', 'heart', '<span class="cnt" data-fav-count></span>') + t('cart', "Cart", '/cart', 'cart', '<span class="cnt" data-cart-count></span>') + t('orders', "My orders", '/orders', 'orders');
    document.body.appendChild(bn); document.body.classList.add('has-bn');
  }
  updateCounts();
  if (!CONFIGURED) {
    const w = document.createElement('div'); w.className = 'wrap'; w.style.paddingTop = '12px';
    w.innerHTML = "<div class=\"note n-warn\">The site isn’t connected to a database. Open <b>assets/js/config.js</b> and add the Supabase URL and the public key.</div>";
    hdr.after(w);
  }

  if (ad) { const go = () => { EV.forEach(e => removeEventListener(e, go)); ads(); }, EV = ['scroll', 'pointerdown', 'keydown']; later(() => EV.forEach(e => addEventListener(e, go, { passive: true })), 1500); later(go, 6000); }
  myRole().then(r => {
    if (!r) return;
    $$('[data-auth]').forEach(e => e.hidden = false);
    $$('[data-acct]').forEach(e => { e.href = homeFor(r); e.querySelector('span').textContent = r.admin ? "Admin" : r.store ? "My store dashboard" : r.partner ? "Partner dashboard" : "My account"; });
    fav.sync(r.uid);
  }).catch(() => {});
  window.addEventListener('storage', updateCounts);
}

export function levelBadge(l) { const x = LEVELS[l]; return x && l !== 'new' ? `<span class="badge ${x[1]}">${l === 'star' ? ic('star', 12, 'fill="currentColor"') : ''}${x[0]}</span>` : ''; }
export const licBadge = on => on ? `<span class="badge b-lic">${ic('shield', 13)} Licensed</span>` : '';
export function stars(r, size = 14) { const v = Math.round(Number(r) || 0); return `<span class="stars" role="img" aria-label="${r} out of 5">${[1, 2, 3, 4, 5].map(i => ic('star', size, i <= v ? 'fill="currentColor"' : '')).join('')}</span>`; }

export function storeCard(s, { sizes } = {}) {
  const lic = s.license_status === 'approved';
  const cat = catName(s.category);
  return `<a class="card scard" href="/store/${encodeURIComponent(s.slug)}">
<div class="cv">${s.cover_url ? img(s.cover_url, '', { small: true }) : `<div class="ph" style="background:${tint(s.id)}"></div>`}
<div class="tags">${s.is_featured ? "<span class=\"badge b-feat\">Featured</span>" : ''}${s.mode === 'closed' ? "<span class=\"badge b-bad\">Closed for now</span>" : ''}</div></div>
<div class="bd"><span class="lg">${s.logo_url ? `<img src="${esc(s.logo_url)}" alt="" loading="lazy">` : initial(s.name)}</span>
<strong class="clamp1" style="font-size:15px">${esc(s.name)}</strong><span class="small muted clamp1">${esc(s.emirate)}${cat ? ' · ' + esc(cat) : ''}</span>
<span class="row" style="gap:4px;flex-wrap:wrap;margin-top:4px">${licBadge(lic)}${levelBadge(s.level)}${s.rating ? `<span class="badge b-gold">${ic('star', 12, 'fill="currentColor"')} ${s.rating}</span>` : ''}${!lic && !s.rating && s.level === 'new' ? "<span class=\"badge b-new\">New</span>" : ''}</span></div></a>`;
}

export const isOffer = p => (p.old_price && p.price && p.old_price > p.price) || /^((ال)?عرو?ض|offers?)$/i.test((p.section || '').trim());

export function prodCard(p, { sizes = '(min-width:1100px) 22vw, (min-width:700px) 33vw, 50vw', showStore = true, eager = false } = {}) {
  const s = p.store || {};
  const off = p.old_price && p.price && p.old_price > p.price ? Math.round((1 - p.price / p.old_price) * 100) : 0;
  const needsOpt = (p.option_values || []).length > 0;
  const soldOut = p.stock === 0 || p.available === false;
  return `<article class="card pcard">
<a class="im" href="${productUrl(p.id)}" aria-label="${esc(p.name)}">${p.img ? img(p.img, p.name, { small: true, eager }) : `<span class="ph" style="background:${tint(s.id)}">${initial(p.name)}</span>`}</a>
${favBtn('product', p.id, p.name)}
<div class="ptags">${off ? `<span class="badge b-gold">${off}% off</span>` : isOffer(p) ? `<span class="badge b-gold">${ic('gift', 12)} Offer</span>` : ''}${p.prep_days > 0 ? `<span class="badge b-gold">${ic('clock', 12)} Pre-order</span>` : s.mode !== 'closed' && !soldOut ? (dayFull(s) ? "<span class=\"badge b-warn\">Full for today</span>" : "<span class=\"badge b-ok\">Available today</span>") : ''}</div>
${soldOut ? "<span class=\"soldout\">Out of stock</span>" : ''}
<div class="bd"><a href="${productUrl(p.id)}" class="nm clamp2">${esc(p.name)}</a>
${showStore ? `<a href="/store/${encodeURIComponent(s.slug)}" class="tiny muted clamp1" style="text-decoration:none">${esc(s.name)} · ${esc(s.emirate)}</a>` : ''}
<div class="row between" style="margin-top:auto;gap:6px"><span><span class="price">${p.price != null ? priceHtml(p) : "<span class=\"small\">Ask for the price</span>"}</span>${off ? ` <span class="oldp">${money(p.old_price)}</span>` : ''}</span>
${s.mode === 'closed' || soldOut ? '' : needsOpt ? `<a class="addb" href="${productUrl(p.id)}" aria-label="Choose an option for ${esc(p.name)}">${ic('plus', 18)}</a>` : `<button class="addb" data-add="${p.id}" aria-label="Add ${esc(p.name)} to cart">${ic('plus', 18)}</button>`}</div></div></article>`;
}

export const prio = i => i < 4 ? 2 : i < 8 ? 1 : 0;
export const skelCards = n => Array.from({ length: n }, () => '<div class="card pcard" aria-hidden="true"><div class="im sk"></div><div class="bd sk-b"><i class="sk"></i><i class="sk"></i><i class="sk"></i></div></div>').join('');

document.addEventListener('pointerdown', e => {
  const a = e.target.closest?.('.pcard a[href^="/product/"]'), im = a && a.closest('.pcard').querySelector('.im img'); if (!im) return;
  const t = im.getAttribute('src'), id = a.getAttribute('href').split('/')[2];
  try { sessionStorage.setItem('sq_pv', JSON.stringify({ id, t })); } catch { }
  new Image().src = t.replace(/_t(\.\w+)(\?.*)?$/, '$1');
}, { passive: true });
export function bindAdds(root, list) {
  $$('[data-add]', root).forEach(b => b.onclick = () => {
    const p = list.find(x => x.id === b.dataset.add); if (!p) return;
    cart.add(p, p.store, 1, null); toast("Added to cart");
  });
  bindFavs(root);
}
const TINTS = ['#E9F2EC', '#F4EBD9', '#EAEFF4', '#F3E6E1', '#ECEAF3', '#E6F0EE'];
export const tint = id => TINTS[Number(id || 0) % TINTS.length];

let CATS = null, CATP = null;
try { const c = JSON.parse(localStorage.getItem('sq_cats3_en') || 'null'); if (c && Date.now() - c.at < 6 * 36e5) CATS = c.d; } catch { }
export const setCats = c => { if (c?.length) { CATS = c; try { localStorage.setItem('sq_cats3_en', JSON.stringify({ at: Date.now(), d: c })); } catch { } } };
export const catName = slug => (CATS || []).find(c => c.slug === slug)?.name || '';
export async function loadCats() {
  if (CATS) return CATS;
  CATP ||= sb.from('categories').select('slug,name,sort').order('sort').then(({ data }) => { CATP = null; if (data?.length) setCats(data); return data || []; });
  return CATP;
}

export const STORE_PUBLIC = 'id,slug,name,tagline,category,emirate,area,logo_url,cover_url,mode,license_status,is_featured,plan,level,rating_sum,rating_count,orders_done,created_at';
export const withRating = s => s && ({ ...s, rating: s.rating_count ? Math.round(s.rating_sum / s.rating_count * 10) / 10 : null });

export function md(src) {
  const inline = t => esc(t)
    .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
    .replace(/\[([^\]]+)\]\((https?:\/\/[^\s)]+)\)/g, (m, a, h) => `<a href="${h}" target="_blank" rel="noopener nofollow">${a}</a>`);
  const L = String(src || '').replace(/\r/g, '').split('\n');
  const out = []; let i = 0;
  const take = re => { const g = []; while (i < L.length && re.test(L[i].trim())) g.push(L[i++].trim()); return g; };
  while (i < L.length) {
    const t = L[i].trim();
    if (!t) { i++; continue; }
    if (t.startsWith('### ')) { out.push(`<h3 class="h3">${inline(t.slice(4))}</h3>`); i++; continue; }
    if (t.startsWith('## ')) { out.push(`<h2 class="h2" style="font-size:20px">${inline(t.slice(3))}</h2>`); i++; continue; }
    if (t.startsWith('# ')) { out.push(`<h2 class="h2">${inline(t.slice(2))}</h2>`); i++; continue; }
    if (t.startsWith('|')) {
      const rows = take(/^\|/).filter(l => !/^\|[\s:|-]+\|?$/.test(l)).map(l => l.replace(/^\||\|$/g, '').split('|').map(c => c.trim()));
      const [h, ...r] = rows;
      out.push(`<div class="tscroll" style="margin:10px 0;border:1px solid var(--line);border-radius:12px"><table class="tbl"><thead><tr>${h.map(c => `<th>${inline(c)}</th>`).join('')}</tr></thead><tbody>${r.map(x => `<tr>${x.map(c => `<td>${inline(c)}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`);
      continue;
    }
    if (/^[-•*]\s/.test(t)) { out.push(`<ul>${take(/^[-•*]\s/).map(l => `<li>${inline(l.replace(/^[-•*]\s/, ''))}</li>`).join('')}</ul>`); continue; }
    if (/^\d+[.)]\s/.test(t)) { out.push(`<ol>${take(/^\d+[.)]\s/).map(l => `<li>${inline(l.replace(/^\d+[.)]\s/, ''))}</li>`).join('')}</ol>`); continue; }
    if (/^>\s?/.test(t)) { out.push(`<blockquote class="note n-gold">${take(/^>/).map(l => inline(l.replace(/^>\s?/, ''))).join('<br>')}</blockquote>`); continue; }
    const p = []; while (i < L.length && L[i].trim() && !/^(#{1,3} |\||[-•*]\s|\d+[.)]\s|>)/.test(L[i].trim())) p.push(L[i++].trim());
    out.push(`<p>${p.map(inline).join('<br>')}</p>`);
  }
  return out.join('');
}

export function skel(n = 4, h = 220) { return Array.from({ length: n }, () => `<div class="sk" style="height:${h}px"></div>`).join(''); }
export function setTitle(t) { document.title = t ? `${t} · Souq Almasharie` : "Souq Almasharie"; }

export function feedbackSheet() {
  const s = sheet("Complaint or suggestion", `<form class="col" id="fbf" novalidate style="gap:12px">
<fieldset style="border:0;margin:0;padding:0"><legend class="label">What would you like to send?</legend><div class="g sm-2" style="gap:8px">
<label class="choice"><input type="radio" name="fbk" value="other" checked><span>Complaint or problem</span></label>
<label class="choice"><input type="radio" name="fbk" value="suggestion"><span>Suggestion or idea</span></label></div></fieldset>
<div class="field"><label class="label" for="fbd">Write to us</label><textarea class="textarea" id="fbd" maxlength="1000" required placeholder="What happened? Or what do you suggest? If it’s about a store or an order, mention its name or number"></textarea></div>
<div class="field"><label class="label" for="fbc">Your mobile or email <span class="tiny muted" style="font-weight:400">(optional, so we can reply)</span></label><input class="input" id="fbc" maxlength="80" dir="ltr" style="text-align:left"></div>
<div class="err" id="fbe" role="alert"></div><button class="btn btn-p">Send</button></form>`);
  $('#fbf', s.body).onsubmit = async e => {
    e.preventDefault(); const d = $('#fbd', s.body).value.trim();
    if (d.length < 5) return $('#fbe', s.body).textContent = "Enter the details";
    const b = e.submitter; busy(b, true);
    const { error } = await sb.rpc('submit_report', { p_store: null, p_reason: $('[name=fbk]:checked', s.body).value, p_details: `[${location.pathname.split('/').pop() || '/'}] ` + d, p_contact: $('#fbc', s.body).value.trim() || null, p_visitor: visitor() });
    busy(b, false); if (error) return $('#fbe', s.body).textContent = errMsg(error);
    s.close(); toast("We got your message, thank you");
  };
}
document.addEventListener('click', e => { const a = e.target.closest?.('[data-feedback]'); if (a) { e.preventDefault(); feedbackSheet(); } });


export function viewRouter(base, views, onRoute) {
  const cur = () => { const k = location.pathname.split('/')[2] || ''; return views[k] ? k : 'home'; };
  const h = location.hash.slice(1) || new URLSearchParams(location.search).get('v');
  if (h && views[h]) { const q = new URLSearchParams(location.search); q.delete('v'); history.replaceState(null, '', `/${base}${h === 'home' ? '' : '/' + h}${q.toString() ? '?' + q : ''}`); }
  const keep = () => { const q = new URLSearchParams(location.search); ['v', 'welcome', 'to', 't'].forEach(x => q.delete(x)); return q.toString() ? '?' + q : ''; };
  window.VIEW_NAV = k => { if (!views[k]) return false; if (k !== cur()) history.pushState(null, '', `/${base}${k === 'home' ? '' : '/' + k}${keep()}`); onRoute(); return true; };
  addEventListener('popstate', onRoute);
  addEventListener('hashchange', () => { const k = location.hash.slice(1); if (views[k]) { history.replaceState(null, '', `/${base}${k === 'home' ? '' : '/' + k}`); onRoute(); } });
  return cur;
}

document.addEventListener('click', e => {
  const a = e.target.closest?.('a[href^="#"]');
  if (!a || e.defaultPrevented || a.hasAttribute('data-feedback') || e.ctrlKey || e.metaKey) return;
  const id = decodeURIComponent(a.getAttribute('href').slice(1));
  e.preventDefault();
  if (!id) return;
  if (window.VIEW_NAV && window.VIEW_NAV(id)) return;
  const t = document.getElementById(id); if (t) { t.scrollIntoView({ behavior: 'smooth', block: 'start' }); if (id === 'app') t.focus({ preventScroll: true }); }
});

{
  const to = new URLSearchParams(location.search).get('to');
  if (to) { let k = 0; const t = setInterval(() => { const el = document.getElementById(to); if (el || ++k > 50) { clearInterval(t); el?.scrollIntoView({ block: 'start' }); } }, 100); }
}

const b64u = s => { const p = '='.repeat((4 - s.length % 4) % 4), r = atob((s + p).replace(/-/g, '+').replace(/_/g, '/')); return Uint8Array.from(r, c => c.charCodeAt(0)); };
export const PUSH = {
  ios: () => /iphone|ipad|ipod/i.test(navigator.userAgent) || (navigator.platform === 'MacIntel' && navigator.maxTouchPoints > 1),

  iosOld: () => { const m = navigator.userAgent.match(/OS (\d+)_(\d+)/); return PUSH.ios() && !!m && (+m[1] * 100 + +m[2]) < 1604; },
  app: () => matchMedia('(display-mode: standalone)').matches || navigator.standalone === true,
  can: () => 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window,
  async reg() { return navigator.serviceWorker.register('/sw.js', { scope: '/' }); },
  async sub() { if (!PUSH.can()) return null; const r = await navigator.serviceWorker.getRegistration('/'); return r ? r.pushManager.getSubscription() : null; },

  async state() {
    if (!CFG.VAPID_PUBLIC) return 'soon';
    if (PUSH.iosOld()) return 'old';
    if (!PUSH.can()) return PUSH.ios() && !PUSH.app() ? 'install' : 'none';
    if (Notification.permission === 'denied') return 'blocked';
    return (await PUSH.sub()) ? 'on' : 'off';
  },

  async step(name, p, ms = 15000) {
    let t; try { return await Promise.race([p, new Promise((_, no) => { t = setTimeout(() => no(new Error('timeout')), ms); })]); }
    catch (e) { if (!e.step) { e.step = name; } throw e; } finally { clearTimeout(t); }
  },
  async on(orderToken = null) {
    try { await PUSH.join(orderToken); try { localStorage.setItem('sq_push', String(Date.now())); } catch { } }
    catch (e) {
      if (!/push_(blocked|dismissed)/.test(e.message)) sb.rpc('push_fail', { p_step: e.step || '', p_error: `${e.name || ''}: ${e.message || e}`.slice(0, 200), p_ua: navigator.userAgent.slice(0, 200) + (PUSH.app() ? ' [app]' : '') }).then(() => { }, () => { });
      throw e;
    }
  },

  say(e) {
    if (e.message === 'push_blocked') return PUSH.ios() ? "Notifications are blocked. Settings › Notifications › Souq Almasharie › Allow Notifications" : "You blocked notifications in the browser";
    if (e.message === 'push_dismissed') return "You didn’t choose “Allow”. Press again and choose it";
    const w = { sw: "Preparing the site on your phone", key: "Registering with your phone’s provider", save: "Saving your device with us" }[e.step];
    return w ? `Setup stopped at: ${w} (${e.message === 'timeout' ? "no reply" : String(e.message || e.name).slice(0, 90)})` : errMsg(e);
  },
  async join(orderToken) {
    const perm = await Notification.requestPermission();
    if (perm !== 'granted') throw new Error(perm === 'denied' ? 'push_blocked' : 'push_dismissed');
    const r = await PUSH.step('sw', PUSH.reg());
    if (!r.active) await PUSH.step('sw', navigator.serviceWorker.ready);
    const key = b64u(CFG.VAPID_PUBLIC); let s = await PUSH.step('key', r.pushManager.getSubscription());

    const old = s?.options?.applicationServerKey && new Uint8Array(s.options.applicationServerKey);
    if (old && (old.length !== key.length || old.some((x, i) => x !== key[i]))) { await s.unsubscribe(); s = null; }
    s ||= await PUSH.step('key', r.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key }), 25000);
    const j = s.toJSON();
    const { error } = await PUSH.step('save', sb.rpc('save_push', { p_endpoint: j.endpoint, p_p256dh: j.keys.p256dh, p_auth: j.keys.auth, p_order_token: orderToken }));
    if (error) throw Object.assign(new Error(error.message), { step: 'save' });
    if (LANG !== 'ar') await sb.rpc('push_lang', { p_endpoint: j.endpoint, p_lang: LANG });
  },

  async keep() {
    try {
      const at = +localStorage.getItem('sq_push') || 0;
      if (!CFG.VAPID_PUBLIC || !PUSH.can() || Notification.permission !== 'granted') return;
      const s = await PUSH.sub(); if (at ? (s && Date.now() - at < 864e5) : !s) return;
      await PUSH.on();
    } catch { }
  },

  async test() {
    const s = await PUSH.sub(); if (!s) return ['bad', "This device isn’t active. Press “Turn off notifications”, then turn them on again."];
    await PUSH.on(); // يجدد الاشتراك ويربطه بحسابك
    const { error } = await sb.rpc('test_push'); if (error) return ['bad', errMsg(error)];
    let c = null;
    for (let i = 0; i < 9; i++) { await new Promise(r => setTimeout(r, 1300)); const r = await sb.rpc('push_check'); if (r.error) return ['info', "We sent a test. If it doesn’t arrive within a minute, see the notes below."]; c = r.data; if (c.status || (c.error && c.error !== 'net')) break; }
    let b = {}; try { b = JSON.parse(c.body || '{}'); } catch { }
    if (c.status === 200 && b.sent > 0) return ['ok', `Notification sent to ${b.sent === 1 ? "your device" : b.sent + " devices"} ✓ Did you get it?`];
    if (c.status === 200 && b.failed > 0) return ['bad', `The phone provider rejected the notification${b.why ? ` (${b.why})` : ''}. Most likely the notification keys in Supabase don’t match the site’s key.`, 1];
    if (c.status === 200) return c.taken ? ['info', "Sent with another batch. If it doesn’t arrive within a minute, try again."] : ['bad', "No device is registered on your account. Turn notifications off, then on again."];
    if (c.status === 401) return ['bad', "The notification function rejected the request (401).", 1];
    if (c.status === 404) return ['bad', "The notification function (push) doesn’t exist in Supabase (404).", 1];
    if (c.status >= 500) return ['bad', `The notification function didn’t work (${c.status}). Most likely the VAPID keys are missing in Supabase.`, 1];
    if (!c.kicked) return ['bad', "The database didn’t call the notification function. Most likely the pg_net extension is off.", 1];
    return ['info', "The request was sent but no reply came back yet. If nothing arrives within a minute, try again."];
  },
  async off() { try { localStorage.removeItem('sq_push'); } catch { } const s = await PUSH.sub(); if (!s) return; await sb.rpc('drop_push', { p_endpoint: s.endpoint }); await s.unsubscribe(); }
};

export const IN_APP = /FBAN|FBAV|Instagram|Line\/|Snapchat|TikTok|musical_ly|BytedanceWebview|; wv\)/i.test(navigator.userAgent);
export const inAppNote = () => IN_APP ? `<div class="note n-warn small" style="line-height:1.9">You opened the site inside another app, and Google login doesn’t work here. Press <b>⋯</b> at the top and choose <b>Open in browser</b>, or continue with email below.<button type="button" class="btn btn-l btn-sm" style="margin-top:8px" onclick="navigator.clipboard.writeText(location.href).then(()=>{this.textContent='Copied ✓ Paste it in Safari or Chrome'},()=>{})">Copy page link</button></div>` : '';

export async function pushCard(el, { title = "Order notifications on your phone", why = "You get a notification as soon as an order arrives, even when the site is closed", test = true } = {}) {
  if (!el) return;
  await PUSH.keep();
  const st = await PUSH.state();
  if (st === 'soon') { el.hidden = true; return; }
  const ua = navigator.userAgent, inApp = /FBAN|FBAV|Instagram|Line\/|Snapchat|TikTok|musical_ly|WhatsApp/i.test(ua), v26 = +((ua.match(/Version\/(\d+)/) || [])[1] || 0) >= 26;
  const steps = `${inApp ? "<div class=\"note n-warn small\">You opened the site inside another app. Open it from <b>Safari</b> first.</div>" : ''}<ol class="small" style="margin:6px 0 0;padding-inline-start:20px;line-height:2.1">
    <li>from <b>Safari</b>, press ${v26 ? "<b>⋯</b> Then " : ''}<b>Share</b> ${ic('share', 14)}</li><li>Choose <b>Add to Home Screen</b>, and if you see the option <b>Open as Web App</b> , leave it on</li><li>Close Safari and open <b>Souq Almasharie</b> from the new icon</li><li>Log in to your account, come back to this card and press <b>Turn on notifications</b> › <b>Allow</b></li></ol>
    <div class="note n-info small" style="line-height:1.9">Do you have an old icon that opens in Safari? Delete it and add the site again.</div>`;
  const body = {
    on: `<span class="badge b-ok">${ic('check', 12)} On for this device</span><div class="row wrapx" style="gap:8px;margin-top:8px">${test ? "<button class=\"btn btn-l btn-sm\" id=\"pTest\">Test notification</button>" : ''}<button class="btn btn-ghost btn-sm" id="pOff">Turn off notifications</button></div><div id="pRes" role="status"></div>`,
    off: `<p class="small muted" style="margin:0">${why}</p><button class="btn btn-p" id="pOn" style="margin-top:8px">${ic('bell', 16)} Turn on notifications</button><div id="pRes" role="status"></div>`,
    blocked: `<p class="small" style="margin:0;line-height:1.9">${PUSH.ios() ? "Notifications are off. Open <b>Settings › Notifications › Souq Almasharie</b> and turn on Allow Notifications, then open the site again from the icon." : "Notifications are blocked in the browser. Open the site settings in the browser (the lock beside the address) › Notifications › Allow, then refresh the page."}</p>`,
    install: `<p class="small muted" style="margin:0">${why}. On iPhone you first need to add the site to your Home Screen:</p>${steps}`,
    old: `<p class="small" style="margin:0;line-height:1.8">Your phone needs <b>iOS 16.4 or later</b> for notifications (iPhone 8 and up). Update it if you can, or turn them on from another phone or from Chrome on a computer.</p>${/الطلبات|Order/.test(title) ? "<p class=\"small muted\" style=\"margin:0;line-height:1.8\">Until then: if you take more than 10 minutes to answer an order, the customer sends it to you on WhatsApp.</p>" : ''}`,
    none: `<p class="small muted" style="margin:0">This browser doesn’t support notifications. Try Chrome on Android, or Safari on iPhone after you add the site to your Home Screen.</p>`
  }[st];
  el.hidden = false;
  el.innerHTML = `<div class="card pad col push-card" style="gap:6px;${st === 'off' ? 'border:2px solid var(--gold)' : ''}"><b class="h3">${ic('bell', 18)} ${title}</b>${body}</div>`;
  const again = () => pushCard(el, { title, why, test });
  const on = $('#pOn', el); if (on) on.onclick = async () => { busy(on, true); try { await PUSH.on(); toast("Notifications are on ✓"); } catch (e) { const m = PUSH.say(e); toast(m, true); await again(); const r = $('#pRes', el); if (r) r.innerHTML = `<div class="note n-bad small" style="margin-top:8px;line-height:1.9">${esc(m)}</div>`; return; } again(); };
  const off = $('#pOff', el); if (off) off.onclick = async () => { busy(off, true); await PUSH.off().catch(() => {}); toast("Notifications are off on this device"); again(); };
  const tt = $('#pTest', el); if (tt) tt.onclick = async () => {
    busy(tt, true); const [k, m, tech] = await PUSH.test().catch(e => ['bad', PUSH.say(e)]); busy(tt, false);
    const r = $('#pRes', el); if (!r) return;
    const help = PUSH.ios() ? `<ol style="margin:4px 0 0;padding-inline-start:20px;line-height:2"><li>Settings › Notifications › <b>Souq Almasharie</b>: turn on “Allow Notifications”, Lock Screen and Sounds, and keep delivery on <b>Immediate</b> , not “Scheduled Summary”</li><li>Make sure “Do Not Disturb” or any “Focus” is off</li><li>Press <b>Register my device again</b> and test with the site closed</li><li>Still nothing? Delete the site icon, add it again from Safari, and restart the phone</li></ol>`
      : "Make sure browser notifications are allowed in your phone’s settings and “Do Not Disturb” is off.";
    r.innerHTML = `<div class="note n-${k} small col" style="gap:6px;margin-top:8px;line-height:1.9"><b>${esc(m)}</b>${tech ? "<span>This is a site setup problem, not your phone. Take a screenshot of the message and send it to support.</span>" : k === 'ok' ? "<div class=\"row wrapx\" style=\"gap:8px\"><button class=\"btn btn-l btn-sm\" data-pok>I got it ✓</button><button class=\"btn btn-ghost btn-sm\" data-pno>I didn’t get it</button></div>" : ''}<div data-phelp ${k === 'ok' || tech ? 'hidden' : ''}>${help}<button class="btn btn-l btn-sm" data-pre style="margin-top:6px">Register my device again</button></div></div>`;
    const q = s => r.querySelector(s);
    if (q('[data-pok]')) q('[data-pok]').onclick = () => { r.innerHTML = ''; toast("Great, notifications are working ✓"); };
    if (q('[data-pno]')) q('[data-pno]').onclick = () => { q('[data-phelp]').hidden = false; sb.rpc('push_fail', { p_step: 'show', p_error: "Sent, but it didn’t show on the phone", p_ua: navigator.userAgent.slice(0, 200) + (PUSH.app() ? ' [app]' : '') }).then(() => { }, () => { }); };
    if (q('[data-pre]')) q('[data-pre]').onclick = async e => { busy(e.target, true); try { await PUSH.off().catch(() => { }); await PUSH.on(); toast("Your device was registered again ✓ Test the notification"); await again(); } catch (x) { busy(e.target, false); toast(PUSH.say(x), true); } };
  };
}

export function ding() {
  try { const A = new (window.AudioContext || window.webkitAudioContext)(); [0, .18].forEach((t, i) => { const o = A.createOscillator(), g = A.createGain(); o.frequency.value = i ? 1175 : 880; o.connect(g); g.connect(A.destination); g.gain.setValueAtTime(.0001, A.currentTime + t); g.gain.exponentialRampToValueAtTime(.3, A.currentTime + t + .02); g.gain.exponentialRampToValueAtTime(.0001, A.currentTime + t + .3); o.start(A.currentTime + t); o.stop(A.currentTime + t + .32); }); } catch (_) { }
}

export const REGIONS = ["Abu Dhabi", "Al Ain", "Al Dhafra", "Dubai", "Sharjah", "Ajman", "Umm Al Quwain", "Ras Al Khaimah", "Fujairah"];

export const ABU = ["Abu Dhabi", "Al Ain", "Al Dhafra"];
export const regionName = r => r === "Al Dhafra" ? "Al Dhafra region" : r;
export const emirateOf = r => ABU.includes(r) ? "Abu Dhabi" : r;

export function feeFor(s, region, total = 0) {
  if (!s.delivery_fees) return s.free_over != null && total >= s.free_over ? 0 : s.fee_amount;
  if (!region || !(region in s.delivery_fees)) return null;
  if (s.free_over != null && total >= s.free_over) return 0;
  return Number(s.delivery_fees[region] || 0);
}

const listAr = a => a.length < 2 ? a.join('') : a.slice(0, -1).join(", ") + ' and ' + a[a.length - 1];
export const regionsText = rs => rs.length === REGIONS.length ? "All emirates" : REGIONS.filter(r => rs.includes(r)).map(regionName).join(", ");
export const daysText = d => !d?.length || d.length === 7 ? "Every day" : listAr([6, 0, 1, 2, 3, 4, 5].filter(x => d.includes(x)).map(x => DAYS_AR[x]));
export const etaText = p => { const a = +p.a || 1, b = Math.max(a, +p.b || a); return a === b ? (a === 1 ? "within 1 working day" : a === 2 ? "within 2 working days" : `within ${a} working days`) : a === 1 && b === 2 ? "within 1 to 2 working days" : `within ${a} to ${b} working days`; };
export const slotText = p => p?.f && p?.t ? `${timeAr(p.f)} to ${timeAr(p.t)}` : '';
export const planText = p => !p ? '' : p.m === 'co' ? `via ${tr(p.co) || "a courier company"} · ${etaText(p)}` : [daysText(p.d), slotText(p)].filter(Boolean).join(' · ');

export function deliveryGroups(s) {
  const m = new Map();
  REGIONS.filter(r => r in (s.delivery_fees || {})).forEach(r => {
    const fee = Number(s.delivery_fees[r]) || 0, plan = s.delivery_plan?.[r] || null, k = JSON.stringify([fee, plan && [plan.m, plan.d, plan.f, plan.t, plan.co, plan.a, plan.b]]);
    if (!m.has(k)) m.set(k, { fee, plan, regions: [] }); m.get(k).regions.push(r);
  });
  return [...m.values()].sort((a, b) => a.fee - b.fee);
}

export function deliveryDates(s, region, prep = 0, max = 6) {
  const p = s.delivery_plan?.[region]; if (!p || p.m !== 'self') return [];
  const now = new Date(Date.now() + 4 * 3600e3), hm = now.toISOString().slice(11, 16), lead = s.delivery_lead || 0;
  const cut = s.delivery_cut || (lead === 0 ? p.t : null);
  const from = Math.max(lead + (cut && hm >= cut ? 1 : 0), prep), out = [];
  for (let i = from; i <= 60 && out.length < max; i++) {
    const d = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate() + i));
    if ((p.d || []).includes(d.getUTCDay()) && !(s.full_days || []).includes(d.toISOString().slice(0, 10))) out.push({ iso: d.toISOString().slice(0, 10), day: i === 0 ? "Today" : i === 1 ? "Tomorrow" : DAYS_AR[d.getUTCDay()], date: d.toLocaleDateString(DL, { day: 'numeric', month: 'long', timeZone: 'UTC' }) });
  }
  return out;
}

export const dlvUnset = s => !!s && !s.delivery_fees && s.fee_amount == null && (s.delivers || !s.pickup);
export const canPickup = s => !!s && (s.pickup || (dlvUnset(s) && (s.claimed === false || !s.delivers)));

export const invDue = v => Math.max(0, Math.round((v.due ?? v.total - v.paid) * 100) / 100);
export const canDeliver = s => !!s && (s.delivers || dlvUnset(s));
export const feeText = fee => fee == null ? (/^\/(dashboard|admin|partner|driver|invoice)(\/|\.|$)/.test(location.pathname) ? "Paid by customer" : 'Paid by you') : fee > 0 ? money(fee) : "Free";
export const dlvHead = s => { const p = canPickup(s), d = canDeliver(s); return [d ? 'truck' : 'store', d && p ? "Pickup and delivery" : d ? "Delivery" : "Pickup"]; };

export function deliveryHtml(s) {
  const out = [];
  if (canPickup(s)) out.push(`<div class="dlv-h">${ic('store', 14)} Pickup${s.pickup_note ? `<span class="dlv-who">${esc(s.pickup_note)}</span>` : ''}</div>`);
  if (canDeliver(s)) {
    const g = deliveryGroups(s);
    const row = (fee, name, sub) => `<div class="dlv-r"><b class="num">${fee}</b><span>${name}${sub ? `<small>${sub}</small>` : ''}</span></div>`;
    const rows = g.length ? g.map(x => row(x.fee ? money(x.fee) : "Free", esc(regionsText(x.regions)), esc(planText(x.plan)))).join('')
      : s.fee_amount != null ? row(s.fee_amount > 0 ? money(s.fee_amount) : "Free", "All areas we deliver to") : row('Delivery paid by you', "Agree the price with the store, or send your own driver");
    const lead = g.some(x => x.plan?.m === 'self') && s.delivery_lead ? `Order ${({ 1: "one day", 2: "two days" })[s.delivery_lead] || `${s.delivery_lead} days`} before the delivery day${s.delivery_cut ? " by " + timeAr(s.delivery_cut) : ''}` : '';
    out.push(`<div class="dlv-h">${ic('truck', 14)} Delivery</div><div class="dlv-t">${rows}</div>${s.free_over ? `<div class="dlv-x">${ic('gift', 14)} Free delivery on orders over ${money(s.free_over)}</div>` : ''}${lead ? `<div class="dlv-x">${ic('clock', 14)} ${lead}</div>` : ''}${s.delivery_note ? `<div class="dlv-x">${ic('edit', 14)} ${esc(s.delivery_note)}</div>` : ''}`);
  }
  if (!out.length) out.push("<div class=\"dlv-h\">Ask the store about pickup or delivery</div>");
  return { html: `<div class="dlv">${out.join('')}</div>` };
}

export const PAY = { cod: ["Cash", 'wallet', "On pickup or delivery"], transfer: ["Bank transfer", 'bank', "You send the customer your account number on WhatsApp"], link: ["Payment link", 'link', "You send them a link to pay by card"], card: ["Card on delivery", 'card', "You have a card machine"] };
export const payNames = s => (s?.pay_methods || []).filter(k => PAY[k]).map(k => PAY[k][0]);
export const payText = s => { const l = payNames(s); return l.length ? `${l.join(", ")}${s.pay_note ? `. ${s.pay_note}` : ''}. You pay the store directly, not on the site.` : "The store hasn’t set its payment methods yet, so ask before you pay. You pay the store directly, not on the site."; };
export const payChips = s => { const l = (s?.pay_methods || []).filter(k => PAY[k]); return l.length ? `<div class="row wrapx" style="gap:6px">${l.map(k => `<span class="badge b-new">${ic(PAY[k][1], 13)} ${PAY[k][0]}</span>`).join('')}</div>` : ''; };

let PO; export const partnersOpen = () => PO ||= sb.rpc('partners_open').then(r => r.data === true, () => false);
export const SOON = "<span class=\"badge b-gold\">Coming soon</span>";

export const returnText = s => (s.return_ok ? `The store accepts returns within ${countAr(s.return_days || 3, 'يوم')} of receiving the product, and refunds the amount within ${countAr(s.refund_days || 3, 'يوم')} of accepting the return.${s.return_terms ? " Conditions: " + s.return_terms.replace(/[.\s]+$/, '') + '.' : ''}` : "The store doesn’t accept returns if the product arrived in good condition.")
  + ' ' + (s.policy_return || "If it arrives damaged, incomplete or different from its description, open an issue from your order page within 48 hours of receiving it.");

export const DAYS_AR = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const mins = t => { const [h, m] = String(t).split(':').map(Number); return h * 60 + (m || 0); };
export const timeAr = t => { const m = mins(t), h = Math.floor(m / 60) % 24, mm = m % 60; return `${h % 12 || 12}${mm ? ':' + String(mm).padStart(2, '0') : ''} ${h < 12 ? "am" : h < 16 ? "pm" : h < 19 ? "pm" : "pm"}`; };

export function openInfo(hours) {
  if (!hours || !Object.keys(hours).length) return null;
  const now = Date.now() + 4 * 3600e3, d0 = new Date(now); let best = null;
  for (let d = -1; d <= 7; d++) {
    const day = Date.UTC(d0.getUTCFullYear(), d0.getUTCMonth(), d0.getUTCDate() + d), dow = new Date(day).getUTCDay(), r = hours[dow];
    if (!Array.isArray(r) || r.length < 2) continue;
    const st = day + mins(r[0]) * 6e4; let en = day + mins(r[1]) * 6e4; if (en <= st) en += 864e5;
    if (now >= st && now < en) return { open: true, label: "Open now · closes " + timeAr(r[1]) };
    if (st > now && (!best || st < best.st)) best = { st, d, dow, t: r[0] };
  }
  if (!best) return { open: false, label: "Closed" };
  const when = best.d === 0 ? "Today" : best.d === 1 ? "Tomorrow" : DAYS_AR[best.dow];
  return { open: false, label: `Closed · opens ${when} ${timeAr(best.t)}` };
}

export const FIN_CATS = {
  receipt: ["Order sale", "Deposit", "Capital", "Loan", "Other"],
  payment: ["Raw materials", "Packaging", "Delivery", "Advertising", "Tools and equipment", "Fees and licences", "Refunds", "Other"]
};
export const FIN_METHODS = ["Cash", "Bank transfer", "Card", "Other"];
export const RET_STATUS = { requested: ["New return request", 'b-warn'], accepted: ["Accepted: waiting for the product", 'b-new'], rejected: ["Rejected", 'b-bad'], received: ["Product received", 'b-new'], refunded: ["Refunded", 'b-ok'], done: ["Done", 'b-ok'], escalated: ["With the Souq team", 'b-bad'], closed: ["Closed by the Souq team", 'b-new'] };
