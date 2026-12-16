// main.js - كامل مع نظام السلة وديناميكية Meta Tags (نسخة 2026-06-26)
import { APP_CONFIG } from './config.js';
import { translations, setLanguage, getCurrentLang } from './i18n.js';
import { createClient } from 'https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/+esm';
import { sanitizeDeep, safeText } from './safe-text.js';

const supabase = createClient(APP_CONFIG.supabaseUrl, APP_CONFIG.supabaseAnonKey);
let projectsData = [];
let contactsData = {};
let currentVariants = [];

// ===== تحديث Meta Tags ديناميكياً =====
function updateMetaTags(title, description) {
    // تحديث عنوان الصفحة
    document.title = title + ' | سوق المشاريع';
    
    // تحديث Meta Description
    let metaDesc = document.querySelector('meta[name="description"]');
    if (!metaDesc) {
        metaDesc = document.createElement('meta');
        metaDesc.name = 'description';
        document.head.appendChild(metaDesc);
    }
    metaDesc.setAttribute('content', description);
    
    // تحديث Open Graph Title
    let ogTitle = document.querySelector('meta[property="og:title"]');
    if (!ogTitle) {
        ogTitle = document.createElement('meta');
        ogTitle.setAttribute('property', 'og:title');
        document.head.appendChild(ogTitle);
    }
    ogTitle.setAttribute('content', title);
    
    // تحديث Open Graph Description
    let ogDesc = document.querySelector('meta[property="og:description"]');
    if (!ogDesc) {
        ogDesc = document.createElement('meta');
        ogDesc.setAttribute('property', 'og:description');
        document.head.appendChild(ogDesc);
    }
    ogDesc.setAttribute('content', description);
}

// ==================== App State ====================
const appState = {
    currentPage: 'home',
    currentEmirate: 'all',
    currentCategory: 'all',
    currentProductType: 'all',
    currentFamilyId: null,
    currentProductId: null,
    searchQuery: '',
    currentLanguage: 'ar',
    favorites: (() => {
        try {
            return JSON.parse(localStorage.getItem('projectSouqFavorites')) || [];
        } catch (e) {
            return [];
        }
    })(),
    currentZoomImages: [],
    currentZoomIndex: 0
};
console.log("main.js is loaded successfully");



// ========== سلة التسوق ==========
function getCart() { return JSON.parse(localStorage.getItem('projectCart') || '[]'); }
function saveCart(cart) { localStorage.setItem('projectCart', JSON.stringify(cart)); updateCartCount(); }
function updateCartCount() {
    const cart = getCart();
    const total = cart.reduce((s, i) => s + i.quantity, 0);
    const badge = document.getElementById('cartCount');
    if (badge) badge.innerText = total;
}
// الأزرار ترسل رقم المشروع والمنتج بس، والبيانات تنقرا من projectsData (المأمّنة)
window.addToCartById = function(familyId, productId) {
    const family = projectsData.find(f => String(f.id) === String(familyId));
    const product = family && family.products.find(p => String(p.id) === String(productId));
    if (family && product) window.addToCart(product, family);
};

window.addToCart = function(product, project) {
    let cart = getCart();
    const existing = cart.find(i => i.productId === product.id);

    if (existing) existing.quantity += 1;
    else {
        cart.push({
            productId: product.id,
            quantity: 1,
            projectId: project.id,
            productPrice: getPriceDisplay(product)
        });
    }
    saveCart(cart);
    showToast(translations[appState.currentLanguage].addToCart);
};

// ==================== Helper: Build Sell Points ====================
function buildSellPoints(contact) {
    const points = [];
    if (contact.instagram) points.push({ type: 'instagram', value: contact.instagram });
    if (contact.telegram) points.push({ type: 'telegram', value: contact.telegram });
    if (contact.snapchat) points.push({ type: 'snapchat', value: contact.snapchat });
    if (contact.tiktok) points.push({ type: 'tiktok', value: contact.tiktok });
    if (contact.facebook) points.push({ type: 'facebook', value: contact.facebook });
    if (contact.twitter) points.push({ type: 'twitter', value: contact.twitter });
    if (contact.website) points.push({ type: 'website', value: contact.website });
    return points;
}

function renderProductTypeFilter(familyId) {
    const container = document.getElementById('productTypeFilterContainer');
    if (!container) return;

    const family = projectsData.find(f => f.id == familyId);
    if (!family) return;

    const isFoodOrBeverages = (family.category === 'أطعمة ومشروبات') || (family.categoryEn === 'Food & Beverages');
    if (!isFoodOrBeverages) {
        container.innerHTML = '';
        return;
    }

    const t = translations[appState.currentLanguage];
    const types = [
        { id: 'all', name: t.productTypeAll || (appState.currentLanguage === 'ar' ? 'الكل' : 'All'), icon: 'fas fa-th-large' },
        { id: 'main', name: t.productTypeMain || (appState.currentLanguage === 'ar' ? 'أطباق رئيسية' : 'Main Dishes'), icon: 'fas fa-utensils' },
        { id: 'drinks', name: t.productTypeDrinks || (appState.currentLanguage === 'ar' ? 'مشروبات' : 'Drinks'), icon: 'fas fa-mug-hot' },
        { id: 'desserts', name: t.productTypeDesserts || (appState.currentLanguage === 'ar' ? 'حلويات' : 'Desserts'), icon: 'fas fa-cake-candles' },
        { id: 'other', name: t.productTypeOther || (appState.currentLanguage === 'ar' ? 'أخرى' : 'Other'), icon: 'fas fa-box' }
    ];

    container.innerHTML = `
        <div class="scroll-container" style="margin-bottom: 15px;" id="productTypeScroll">
            ${types.map(type => `
                <div class="filter-chip ${appState.currentProductType === type.id ? 'active' : ''}" 
                     data-type="${type.id}" 
                     onclick="filterProductsByType('${type.id}', ${familyId})">
                    <i class="${type.icon}"></i>
                    <span>${type.name}</span>
                </div>
            `).join('')}
        </div>
    `;
}

function filterProductsByType(typeId, familyId) {
    appState.currentProductType = typeId;
    renderProductTypeFilter(familyId);
    const family = projectsData.find(f => f.id == familyId);
    if (family) {
        renderProductsByType(family);
    }
}

// ==================== Load Data from Supabase ====================
async function loadProjectsFromSupabase() {
    try {
        showLoader();
        console.log('🔄 Loading data from Supabase...');

        // ✅ استعلام محسّن: يعرض المشاريع الفعالة والمعلقة، مع تجاهل شرط التأكيد البريدي مؤقتاً
        const { data: projects, error } = await supabase
            .from('projects')
            .select(`*, products (*), deals (*), contacts (*)`)
            .in('status', ['active', 'pending'])   // ← التعديل الجوهري
            // .eq('is_email_verified', true)     // علّق هذا السطر مؤقتاً
            .order('display_order', { ascending: true, nullsFirst: false });

        if (error) {
            console.error('❌ Supabase error:', error);
            showToast('حدث خطأ في تحميل البيانات: ' + error.message);
            projectsData = [];
            window.projectsData = [];
            hideLoader();
            return;
        }

        // إذا لم توجد مشاريع، نعرض رسالة بدلاً من تعطيل الموقع
        if (!projects || projects.length === 0) {
            console.warn('⚠️ No projects found. Showing empty state.');
            projectsData = [];
            window.projectsData = [];
            hideLoader();
            if (appState.currentPage === 'families') renderFamilies();  // تعرض رسالة "لا توجد مشاريع"
            return;
        }

        // تأمين كل النصوص القادمة من قاعدة البيانات قبل عرضها
        const safeProjects = sanitizeDeep(projects);

        // تحويل البيانات إلى الشكل المطلوب (كما هو موجود)
        projectsData = safeProjects.map(project => ({
            id: project.id,
            name: project.name_ar,
            nameEn: project.name_en,
            is_paid: project.is_paid,
            emirate: project.emirate,
            description: project.description_ar,
            descriptionEn: project.description_en,
            longDescription: project.long_description_ar,
            longDescriptionEn: project.long_description_en,
            image: project.image,
            adra_license: project.adra_license ? "نعم" : "لا",
            coverage: project.coverage,
            category: project.category_ar,
            categoryEn: project.category_en,
            display_order: project.display_order ?? 0,
            products: (project.products || []).map(p => ({
                id: p.id,
                name: p.name_ar,
                nameEn: p.name_en,
                description: p.description_ar,
                descriptionEn: p.description_en,
                longDescription: p.long_description_ar,
                longDescriptionEn: p.long_description_en,
                mainImage: p.main_image,
                images: p.images || [],
                details: p.details_ar || [],
                detailsEn: p.details_en || [],
                category: p.category_ar,
                categoryEn: p.category_en,
                type: p.type_ar,
                typeEn: p.type_en,
                price_ar: p.price_ar,
                price_en: p.price_en,
                variants: []  // سيتم ملؤها لاحقاً
            })),
            deals: (project.deals || []).map(d => ({
                id: d.id,
                title: d.title_ar,
                titleEn: d.title_en,
                description: d.description_ar,
                descriptionEn: d.description_en,
                image: d.image,
                images: d.images || [],
                badge: d.badge_ar,
                badgeEn: d.badge_en,
                expiry: d.expiry_date
            })),
            whatsapp: null,
            phone: null,
            email: null,
            sell_points: []
        }));

        // جلب بيانات التواصل بشكل منفصل (لتجنب مشاكل RLS)
        const contactIds = projects.map(p => p.id);
        if (contactIds.length > 0) {
            const { data: contacts, error: contactError } = await supabase
                .from('contacts')
                .select('*')
                .in('project_id', contactIds);
            if (!contactError && contacts) {
                contactsData = {};
                sanitizeDeep(contacts).forEach(c => {
                    const sellPoints = [];
                    if (c.instagram) sellPoints.push({ type: 'instagram', value: c.instagram });
                    if (c.telegram) sellPoints.push({ type: 'telegram', value: c.telegram });
                    if (c.snapchat) sellPoints.push({ type: 'snapchat', value: c.snapchat });
                    if (c.tiktok) sellPoints.push({ type: 'tiktok', value: c.tiktok });
                    if (c.facebook) sellPoints.push({ type: 'facebook', value: c.facebook });
                    if (c.twitter) sellPoints.push({ type: 'twitter', value: c.twitter });
                    if (c.website) sellPoints.push({ type: 'website', value: c.website });

                    contactsData[c.project_id] = {
                        whatsapp: c.whatsapp || null,
                        phone: c.phone || null,
                        email: c.email || null,
                        sell_points: sellPoints
                    };
                });
                // ربط بيانات التواصل بالمشاريع
                projectsData.forEach(p => {
                    const contact = contactsData[p.id];
                    if (contact) {
                        p.whatsapp = contact.whatsapp;
                        p.phone = contact.phone;
                        p.email = contact.email;
                        p.sell_points = contact.sell_points;
                    }
                });
            }
        }

        // جلب المتغيرات (Variants) إن وجدت
        const { data: allVariants, error: varError } = await supabase
            .from('product_variants')
            .select('*');
        if (!varError && allVariants) {
            const variantsByProduct = {};
            sanitizeDeep(allVariants).forEach(v => {
                if (!variantsByProduct[v.product_id]) variantsByProduct[v.product_id] = [];
                variantsByProduct[v.product_id].push(v);
            });
            projectsData.forEach(p => {
                p.products.forEach(prod => {
                    prod.variants = variantsByProduct[prod.id] || [];
                });
            });
        }

        window.projectsData = projectsData;
        window.contactsData = contactsData;

        console.log(`✅ Loaded ${projectsData.length} projects`);

        // إعادة عرض الصفحة الحالية
        if (appState.currentPage === 'families') renderFamilies();
        else if (appState.currentPage === 'products' && appState.currentFamilyId) 
            showFamilyProducts(appState.currentFamilyId, false);
        else if (appState.currentPage === 'product-detail' && appState.currentFamilyId && appState.currentProductId) 
            showProductDetail(appState.currentFamilyId, appState.currentProductId, false);
        else if (appState.currentPage === 'offers') renderOffers();

    } catch (error) {
        console.error('❌ Fatal error:', error);
        projectsData = [];
        window.projectsData = [];
        showToast('حدث خطأ جاد في تحميل البيانات، يرجى تحديث الصفحة');
    } finally {
        hideLoader();
    }
}

// ============================================================
// Keep-Alive: منع إيقاف المشروع بسبب عدم النشاط
// ============================================================
function keepAlive() {
    // إرسال طلب بسيط لقراءة عدد المشاريع (يُحدث النشاط)
    supabase.from('projects').select('id', { count: 'exact', head: true })
        .then(({ count }) => {
            console.log(`💓 Keep-alive ping: ${count} projects active.`);
        })
        .catch(err => console.warn('Keep-alive failed:', err.message));
}

// تشغيل الـ ping كل 6 ساعات (21600000 مللي)
setInterval(keepAlive, 6 * 60 * 60 * 1000);

// تنفيذ أول ping بعد 5 دقائق من تحميل الصفحة
setTimeout(keepAlive, 5 * 60 * 1000);

// ==================== Scroll Position ====================
function saveScrollPosition() {
    let pageType = 'home',
        pageId = '';
    if (appState.currentPage === 'families') { pageType = 'families';
        pageId = appState.currentEmirate; } else if (appState.currentPage === 'products') { pageType = 'products';
        pageId = appState.currentFamilyId; } else if (appState.currentPage === 'product-detail') { pageType = 'product';
        pageId = `${appState.currentFamilyId}_${appState.currentProductId}`; } else if (appState.currentPage === 'favorites') { pageType = 'favorites'; } else if (appState.currentPage === 'offers') { pageType = 'offers'; }
    const scrollKey = `scroll_${pageType}_${pageId}`;
    sessionStorage.setItem(scrollKey, window.scrollY);
}

async function restoreScrollPosition() {
    let pageType = 'home',
        pageId = '';
    if (appState.currentPage === 'families') { pageType = 'families';
        pageId = appState.currentEmirate; } else if (appState.currentPage === 'products') { pageType = 'products';
        pageId = appState.currentFamilyId; } else if (appState.currentPage === 'product-detail') { pageType = 'product';
        pageId = `${appState.currentFamilyId}_${appState.currentProductId}`; } else if (appState.currentPage === 'favorites') { pageType = 'favorites'; } else if (appState.currentPage === 'offers') { pageType = 'offers'; }
    const scrollKey = `scroll_${pageType}_${pageId}`;
    const savedPosition = sessionStorage.getItem(scrollKey);
    if (savedPosition && parseInt(savedPosition) > 0) {
        await new Promise(resolve => setTimeout(resolve, 200));
        window.scrollTo({ top: parseInt(savedPosition), behavior: 'auto' });
    } else {
        window.scrollTo({ top: 0, behavior: 'auto' });
    }
}

function saveScrollBeforeNavigate() { saveScrollPosition(); }

function setupScrollSaveOnUnload() { window.addEventListener('beforeunload', () => saveScrollPosition()); }

// ==================== Loader ====================
function showLoader() {
    const loader = document.getElementById('loader');
    if (loader) loader.classList.add('show');
}

function hideLoader() {
    const loader = document.getElementById('loader');
    if (loader) loader.classList.remove('show');
}

function ensureLoaderHidden() { setTimeout(() => hideLoader(), 100); }

// ==================== Gallery Functions ====================
let currentProductImagesArray = [];
let currentProductImageIndex = 0;

function changeMainImage(imgSrc, element, index) {
    const mainImage = document.getElementById('currentMainImage');
    if (mainImage) mainImage.src = imgSrc;
    document.querySelectorAll('.product-thumbnail').forEach(thumb => thumb.classList.remove('active'));
    if (element) element.classList.add('active');
    currentProductImageIndex = index;
}

function openZoomGallery(images, startIndex = 0) {
    if (!images || images.length === 0) return;
    startIndex = Math.min(Math.max(0, startIndex), images.length - 1);
    appState.currentZoomImages = images;
    appState.currentZoomIndex = startIndex;
    const modal = document.getElementById('zoomModal');
    const container = document.getElementById('zoomImageContainer');
    const dotsContainer = document.getElementById('zoomDots');
    if (!modal || !container || !dotsContainer) return;
    container.innerHTML = '';
    dotsContainer.innerHTML = '';
    images.forEach((img, idx) => {
        const slide = document.createElement('div');
        slide.className = 'zoom-slide';
        slide.innerHTML = `<img src="${img}" loading="lazy">`;
        container.appendChild(slide);
        const dot = document.createElement('div');
        dot.className = `zoom-dot ${idx === startIndex ? 'active' : ''}`;
        dot.setAttribute('data-index', idx);
        dot.onclick = (function(i) { return function() { scrollToZoomImage(i); }; })(idx);
        dotsContainer.appendChild(dot);
    });
    modal.classList.add('active');
    document.body.style.overflow = 'hidden';
    setTimeout(() => {
        const slideWidth = container.clientWidth;
        if (slideWidth > 0) {
            if (appState.currentLanguage === 'ar') container.scrollLeft = (images.length - 1 - startIndex) * slideWidth;
            else container.scrollLeft = startIndex * slideWidth;
        }
    }, 100);
    modal.onclick = function(e) { if (e.target === modal) closeZoomModal(); };
}

function openZoomFromMainImage() {
    if (currentProductImagesArray && currentProductImagesArray.length > 0) {
        let indexToShow = currentProductImageIndex;
        if (indexToShow === undefined || indexToShow < 0 || indexToShow >= currentProductImagesArray.length) indexToShow = 0;
        openZoomGallery(currentProductImagesArray, indexToShow);
    }
}

function closeZoomModal() {
    const modal = document.getElementById('zoomModal');
    if (modal) modal.classList.remove('active');
    document.body.style.overflow = '';
    appState.currentZoomImages = [];
    appState.currentZoomIndex = 0;
}

function scrollToZoomImage(index) {
    const container = document.getElementById('zoomImageContainer');
    if (!container) return;
    const targetSlide = container.children[index];
    if (targetSlide) targetSlide.scrollIntoView({ behavior: 'smooth', block: 'nearest', inline: 'center' });
}

// ==================== Favorites ====================
function isFavorite(id, type) { return appState.favorites.includes(`${type}_${id}`); }

function toggleFavorite(id, type) {
    const key = `${type}_${id}`;
    const index = appState.favorites.indexOf(key);
    const t = translations[appState.currentLanguage];
    if (index === -1) {
        appState.favorites.push(key);
        showToast(t.addToFavorites);
    } else {
        appState.favorites.splice(index, 1);
        showToast(t.removeFromFavorites);
    }
    localStorage.setItem('projectSouqFavorites', JSON.stringify(appState.favorites));
    updateFavoriteUI(id, type);
    if (appState.currentPage === 'favorites') renderFavorites();
}

function updateFavoriteUI(id, type) {
    document.querySelectorAll(`.favorite-btn[data-id="${id}"][data-type="${type}"]`).forEach(btn => {
        if (isFavorite(id, type)) btn.classList.add('active');
        else btn.classList.remove('active');
    });
    if (type === 'product') {
        document.querySelectorAll(`.product-card[data-product-id="${id}"]`).forEach(card => {
            if (isFavorite(id, 'product')) card.classList.add('favorite-active');
            else card.classList.remove('favorite-active');
        });
    }
}

function showFavorites() { navigateTo('/favorites'); }

function renderFavorites() {
    const container = document.getElementById('favoritesContent');
    const t = translations[appState.currentLanguage];
    const favoriteProducts = [];
    projectsData.forEach(family => {
        family.products.forEach(product => {
            if (isFavorite(product.id, 'product')) favoriteProducts.push({ family, product });
        });
    });
    if (favoriteProducts.length === 0) {
        container.innerHTML = `<div class="empty-favorites"><i class="fas fa-heart"></i><p>${t.emptyFavoritesProducts}</p></div>`;
        return;
    }
    let html = '<div class="favorites-list">';
    favoriteProducts.forEach(({ family, product }) => {
        const productName = appState.currentLanguage === 'ar' ? product.name : product.nameEn;
        const familyName = appState.currentLanguage === 'ar' ? family.name : family.nameEn;
        html += `
            <div class="favorite-list-item" onclick="navigateTo('/product/${family.id}/${product.id}')">
                <div class="favorite-item-image"><img src="${product.mainImage || product.image}" alt="${productName}" loading="lazy"></div>
                <div class="favorite-item-info">
                    <div class="favorite-item-title">${productName}</div>
                    <div class="favorite-item-meta"><i class="fas fa-store"></i> <span>${familyName}</span></div>
                </div>
            </div>
        `;
    });
    html += '</div>';
    container.innerHTML = html;
}

// ==================== Parse Sell Points ====================
function parseSellPoints(sellPoints) {
    if (!sellPoints || !Array.isArray(sellPoints)) return [];
    return sellPoints.map(sp => {
        let type = sp.type;
        let value = sp.value;
        if (!value) return null;
        let cleanValue = String(value).replace(/^@/, '');
        let url = '',
            icon = '',
            bg = '';
        switch (type) {
            case 'instagram':
                url = `https://instagram.com/${cleanValue}`;
                icon = 'fa-instagram';
                bg = 'instagram-bg';
                break;
            case 'twitter':
                url = `https://x.com/${cleanValue}`;
                icon = 'fa-x';
                bg = 'x-bg';
                break;
            case 'telegram':
                url = `https://t.me/${cleanValue}`;
                icon = 'fa-telegram';
                bg = 'telegram-bg';
                break;
            case 'snapchat':
                url = `https://snapchat.com/add/${cleanValue}`;
                icon = 'fa-snapchat';
                bg = 'snapchat-bg';
                break;
            case 'tiktok':
                url = `https://tiktok.com/@${cleanValue}`;
                icon = 'fa-tiktok';
                bg = 'tiktok-bg';
                break;
            case 'facebook':
                url = `https://facebook.com/${cleanValue}`;
                icon = 'fa-facebook';
                bg = 'facebook-bg';
                break;
            case 'website':
                url = value.startsWith('http') ? value : `https://${value}`;
                icon = 'fas fa-globe';
                bg = 'website-bg';
                break;
            default:
                url = value;
                icon = 'fas fa-globe';
                bg = 'website-bg';
        }
        return { url, icon, bg, type };
    }).filter(Boolean);
}

// ==================== Navigation ====================
function navigateTo(path) {
    saveScrollBeforeNavigate();
    showLoader();
    window.location.hash = path;
}

// زر الرجوع: يرجع للصفحة السابقة داخل الموقع،
// ولو الزائر دخل الصفحة مباشرة من رابط خارجي يرجعه للرئيسية بدل ما يطلع من الموقع
let inSiteSteps = 0;
let goingBack = false;
window.addEventListener('hashchange', () => {
    if (goingBack) goingBack = false;
    else inSiteSteps++;
});

function goBack() {
    saveScrollBeforeNavigate();
    if (inSiteSteps > 0) {
        inSiteSteps--;
        goingBack = true;
        window.history.back();
    } else {
        window.location.hash = '/';
    }
}

function scrollToTop() {
    const menu = document.getElementById('navMenu');
    if (menu) menu.classList.remove('active');
    window.scrollTo({ top: 0, behavior: 'smooth' });
    hideLoader();
}

function toggleMenu() {
    const menu = document.getElementById('navMenu');
    if (menu) menu.classList.toggle('active');
}

function showPage(pageId) {
    document.querySelectorAll('.page').forEach(p => p.style.display = 'none');
    const pageElement = document.getElementById(pageId + '-page');
    if (pageElement) pageElement.style.display = 'block';
    appState.currentPage = pageId;
}

// ==================== Filters ====================
function initEmiratesChips() {
    const container = document.getElementById('emiratesScroll');
    if (!container) return;
    const t = translations[appState.currentLanguage];
    const emirates = [
        { id: 'all', name: t.emirates.all, icon: 'fas fa-flag' },
        { id: 'أبوظبي', name: t.emirates.أبوظبي, icon: 'fas fa-city' },
        { id: 'دبي', name: t.emirates.دبي, icon: 'fas fa-city' },
        { id: 'الشارقة', name: t.emirates.الشارقة, icon: 'fas fa-city' },
        { id: 'عجمان', name: t.emirates.عجمان, icon: 'fas fa-city' },
        { id: 'رأس الخيمة', name: t.emirates["رأس الخيمة"], icon: 'fas fa-city' },
        { id: 'الفجيرة', name: t.emirates.الفجيرة, icon: 'fas fa-city' },
        { id: 'أم القيوين', name: t.emirates["أم القيوين"], icon: 'fas fa-city' }
    ];
    container.innerHTML = emirates.map(e => `
        <div class="emirate-chip ${e.id === appState.currentEmirate ? 'active' : ''}" onclick="filterByEmirate('${e.id}')">
            <i class="${e.icon}"></i><span>${e.name}</span>
        </div>
    `).join('');
}

function updateActiveEmirateChip(emirateId) {
    document.querySelectorAll('.emirate-chip').forEach(chip => chip.classList.remove('active'));
    document.querySelectorAll('.emirate-chip').forEach(chip => {
        const span = chip.querySelector('span');
        if (span) {
            const t = translations[appState.currentLanguage];
            if (emirateId === 'all' && span.innerText === t.emirates.all) chip.classList.add('active');
            else if (span.innerText === t.emirates[emirateId]) chip.classList.add('active');
        }
    });
}

function initCategoriesChips() {
    const container = document.getElementById('categoriesScroll');
    if (!container) return;
    const t = translations[appState.currentLanguage];
    const categories = [
        { id: 'all', name: t.categories.all, icon: 'fas fa-th-large' },
        { id: 'أطعمة ومشروبات', name: t.categories["أطعمة ومشروبات"], icon: 'fas fa-utensils' },
        { id: 'الرقميات', name: t.categories["الرقميات"], icon: 'fas fa-laptop-code' },
        { id: 'روائح وعطور', name: t.categories["روائح وعطور"], icon: 'fas fa-wind' },
        { id: 'عناية', name: t.categories.عناية, icon: 'fas fa-spa' },
        { id: 'حلويات', name: t.categories.حلويات, icon: 'fas fa-cookie-bite' },
        { id: 'تجميل', name: t.categories.تجميل, icon: 'fas fa-magic' },
        { id: 'ملابس', name: t.categories.ملابس, icon: 'fas fa-tshirt' },
        { id: 'يدويات', name: t.categories.يدويات, icon: 'fas fa-cut' },
        { id: 'هدايا', name: t.categories.هدايا, icon: 'fas fa-gift' },
        { id: 'عطارة', name: t.categories.عطارة, icon: 'fa-solid fa-mortar-pestle' },
        { id: 'فنون', name: t.categories.فنون, icon: 'fas fa-paint-brush' },
        { id: 'نباتات', name: t.categories.نباتات, icon: 'fas fa-seedling' },
        { id: 'ترفيه', name: t.categories.ترفيه, icon: 'fas fa-gamepad' }
    ];
    container.innerHTML = categories.map(c => `
        <div class="category-chip ${c.id === appState.currentCategory ? 'active' : ''}" onclick="filterByCategory('${c.id}')">
            <i class="${c.icon}"></i><span>${c.name}</span>
        </div>
    `).join('');
}

function updateActiveCategoryChip(categoryId) {
    document.querySelectorAll('.category-chip').forEach(chip => {
        chip.classList.remove('active');
        const span = chip.querySelector('span');
        if (span) {
            const t = translations[appState.currentLanguage];
            if (categoryId === 'all' && span.innerText === t.categories.all) chip.classList.add('active');
            else if (span.innerText === t.categories[categoryId]) chip.classList.add('active');
        }
    });
}

function filterByEmirate(emirateId) {
    showLoader();
    appState.currentEmirate = emirateId;
    appState.currentCategory = 'all';
    appState.searchQuery = '';
    updateActiveEmirateChip(emirateId);
    updateActiveCategoryChip('all');
    const searchInput = document.getElementById('familiesSearch');
    if (searchInput) searchInput.value = '';
    navigateTo(`/projects/emirate/${encodeURIComponent(emirateId)}`);
    hideLoader();
}

function filterByCategory(id) {
    showLoader();
    appState.currentCategory = id;
    updateActiveCategoryChip(id);
    renderFamilies();
    hideLoader();
}

// ==================== Search ====================
function performHomeSearch() {
    showLoader();
    const query = document.getElementById('homeSearch').value.trim();
    appState.searchQuery = query;
    navigateTo('/projects/emirate/all');
    setTimeout(() => {
        const searchInput = document.getElementById('familiesSearch');
        if (searchInput) searchInput.value = query;
        renderFamilies();
        hideLoader();
    }, 50);
}

function performFamiliesSearch() {
    showLoader();
    const input = document.getElementById('familiesSearch');
    if (!input) return;
    appState.searchQuery = input.value.trim();
    renderFamilies();
    hideLoader();
}

// ==================== Render Families ====================
function renderFamilies() {
    let filtered = [...projectsData];
    const t = translations[appState.currentLanguage];

    // ------ التصفية (نفس الكود السابق) ------
    if (appState.currentEmirate !== 'all') filtered = filtered.filter(f => f.emirate === appState.currentEmirate);
    if (appState.currentCategory !== 'all') filtered = filtered.filter(f => f.category === appState.currentCategory);
    if (appState.searchQuery) {
        const query = appState.searchQuery.trim().toLowerCase();
        if (query !== '') {
            filtered = filtered.filter(family => {
                const nameAr = (family.name || '').toLowerCase();
                const nameEn = (family.nameEn || '').toLowerCase();
                const descAr = (family.description || '').toLowerCase();
                const descEn = (family.descriptionEn || '').toLowerCase();
                const longDescAr = (family.longDescription || '').toLowerCase();
                const longDescEn = (family.longDescriptionEn || '').toLowerCase();
                const productMatch = family.products.some(p => {
                    const pNameAr = (p.name || '').toLowerCase();
                    const pNameEn = (p.nameEn || '').toLowerCase();
                    const pDescAr = (p.description || '').toLowerCase();
                    const pDescEn = (p.descriptionEn || '').toLowerCase();
                    const pLongDescAr = (p.longDescription || '').toLowerCase();
                    const pLongDescEn = (p.longDescriptionEn || '').toLowerCase();
                    const pDetails = (p.details || []).join(' ').toLowerCase();
                    const pDetailsEn = (p.detailsEn || []).join(' ').toLowerCase();
                    return pNameAr.includes(query) || pNameEn.includes(query) ||
                        pDescAr.includes(query) || pDescEn.includes(query) ||
                        pLongDescAr.includes(query) || pLongDescEn.includes(query) ||
                        pDetails.includes(query) || pDetailsEn.includes(query);
                });
                return nameAr.includes(query) || nameEn.includes(query) ||
                    descAr.includes(query) || descEn.includes(query) ||
                    longDescAr.includes(query) || longDescEn.includes(query) ||
                    productMatch;
            });
        }
    }

    // ====== الترتيب الجديد ======
    // 1. فصل المميز عن العادي
    const paidProjects = filtered.filter(f => f.is_paid === true);
    const regularProjects = filtered.filter(f => f.is_paid !== true);

    // 2. ترتيب المميز حسب display_order (أو أي ترتيب تفضله)
    paidProjects.sort((a, b) => (a.display_order ?? 0) - (b.display_order ?? 0));

    // 3. ترتيب العادي عشوائياً مع ثبات لمدة 24 ساعة
    const today = new Date().toISOString().slice(0, 10); // YYYY-MM-DD
    const storageKey = `projectRandomOrder_${today}`;
    let randomOrderMap = JSON.parse(localStorage.getItem(storageKey));

    // إذا لم يكن هناك خريطة عشوائية محفوظة لليوم، ننشئها
    if (!randomOrderMap || typeof randomOrderMap !== 'object') {
        randomOrderMap = {};
        regularProjects.forEach(p => {
            randomOrderMap[p.id] = Math.random();
        });
        localStorage.setItem(storageKey, JSON.stringify(randomOrderMap));
    } else {
        // إذا كانت الخريطة موجودة لكن بعض المشاريع جديدة (أضيفت خلال اليوم)، نضيفها
        let needsUpdate = false;
        regularProjects.forEach(p => {
            if (!(p.id in randomOrderMap)) {
                randomOrderMap[p.id] = Math.random();
                needsUpdate = true;
            }
        });
        if (needsUpdate) {
            localStorage.setItem(storageKey, JSON.stringify(randomOrderMap));
        }
    }

    // ترتيب المشاريع العادية حسب القيم العشوائية
    regularProjects.sort((a, b) => (randomOrderMap[a.id] ?? 0) - (randomOrderMap[b.id] ?? 0));

    // 4. دمج القائمتين: المميز أولاً ثم العادي
    const sortedProjects = [...paidProjects, ...regularProjects];

    // ------ عرض المشاريع (نفس الكود السابق مع استخدام sortedProjects) ------
    const grid = document.getElementById('familiesGrid');
    if (sortedProjects.length === 0) {
        const noProjectsText =
            (t && t.noProjects) ?
            t.noProjects :
            (appState.currentLanguage === 'ar' ?
                'لا توجد مشاريع حالياً. أخبر من تعرفهم وسجّل مشروعك.' :
                'No projects available right now. Tell others and register your project.');
        grid.innerHTML = `<div style="grid-column: span 2; text-align: center; padding: 30px;">${noProjectsText}</div>`;
        return;
    }

    grid.innerHTML = sortedProjects.map(family => {
        const familyName = appState.currentLanguage === 'ar' ? family.name : family.nameEn;
        const familyDesc = appState.currentLanguage === 'ar' ? family.description : family.descriptionEn;
        const licenseBadge = family.adra_license === 'نعم' ? `<div class="license-badge-card"><i class="fas fa-check-circle"></i>${t.licensed}</div>` :
            '';
        const paidBadge = family.is_paid ? `<div class="paid-badge-red"><i class="fas fa-fire"></i><span>${t.paidBadge}</span></div>` : '';
        return `
            <div class="family-card" onclick="navigateTo('/family/${family.id}')">
                ${paidBadge}
                ${licenseBadge}
                <div class="family-image"><img src="${family.image}" alt="${familyName}" loading="lazy"></div>
                <div class="family-content">
                    <h3 class="family-name">${familyName}</h3>
                    <div class="family-location"><i class="fas fa-map-marker-alt"></i> ${t.emirates[family.emirate] || family.emirate}</div>
                    <div class="family-description">${familyDesc}</div>
                </div>
            </div>
        `;
    }).join('');
}

// ==================== Offers ====================
function showOffersPage() { navigateTo('/offers'); }

function renderOffers() {
    const container = document.getElementById('offersContent');
    const t = translations[appState.currentLanguage];
    let allOffers = [];
    projectsData.forEach(family => {
        if (family.deals && family.deals.length > 0) {
            family.deals.forEach(deal => {
                allOffers.push({
                    ...deal,
                    familyId: family.id,
                    familyName: appState.currentLanguage === 'ar' ? family.name : family.nameEn,
                    familyImage: family.image
                });
            });
        }
    });
    if (allOffers.length === 0) {
        container.innerHTML =
            `<div class="empty-favorites"><i class="fas fa-tags"></i><p>${appState.currentLanguage === 'ar' ? 'لا توجد عروض حالياً' : 'No offers available'}</p></div>`;
        return;
    }
    let html = '<div class="favorites-list">';
    allOffers.forEach(offer => {
        const offerTitle = appState.currentLanguage === 'ar' ? offer.title : (offer.titleEn || offer.title);
        const offerDesc = appState.currentLanguage === 'ar' ? offer.description : (offer.descriptionEn || offer.description);
        const offerBadge = appState.currentLanguage === 'ar' ? (offer.badge || 'عرض') : (offer.badgeEn || offer.badge || 'Offer');
        html += `
            <div class="favorite-list-item" onclick="navigateTo('/family/${offer.familyId}')">
                <div class="favorite-item-image"><img src="${offer.image}" alt="${offerTitle}" loading="lazy"></div>
                <div class="favorite-item-info">
                    <div class="favorite-item-title">${offerTitle}</div>
                    <div class="favorite-item-meta">
                        <i class="fas fa-store"></i> <span>${offer.familyName}</span>
                        <span class="project-badge" style="background: #C41E3A; color: white; border: none;">${offerBadge}</span>
                    </div>
                    <div style="font-size: 11px; color: var(--gray); margin-top: 5px;">${offerDesc}</div>
                </div>
            </div>
        `;
    });
    html += '</div>';
    container.innerHTML = html;
}

function renderFamilyDeals(family) {
    const dealsSection = document.getElementById('dealsSection');
    const dealsGrid = document.getElementById('dealsGrid');
    if (!family.deals || family.deals.length === 0) {
        if (dealsSection) dealsSection.style.display = 'none';
        return;
    }
    if (dealsSection) dealsSection.style.display = 'block';
    const t = translations[appState.currentLanguage];
    if (dealsGrid) {
        dealsGrid.innerHTML = family.deals.map(deal => {
            const dealTitle = appState.currentLanguage === 'ar' ? deal.title : (deal.titleEn || deal.title);
            const dealDesc = appState.currentLanguage === 'ar' ? deal.description : (deal.descriptionEn || deal.description);
            const dealBadge = appState.currentLanguage === 'ar' ? (deal.badge || 'عرض') : (deal.badgeEn || deal.badge || 'Offer');
            return `
                <div class="deal-card" onclick="showDealDetails(${family.id}, '${deal.id}')">
                    <div class="deal-badge">${dealBadge}</div>
                    <div class="deal-image"><img src="${deal.image}" alt="${dealTitle}" loading="lazy"></div>
                    <div class="deal-content">
                        <h4 class="deal-title">${dealTitle}</h4>
                        <p class="deal-description">${dealDesc}</p>
                    </div>
                </div>
            `;
        }).join('');
    }
}

function showDealDetails(familyId, dealId) {
    const family = projectsData.find(f => f.id == familyId);
    if (!family) return;
    const deal = family.deals?.find(d => d.id === dealId);
    if (!deal) return;
    const images = deal.images && deal.images.length > 0 ? deal.images : [deal.image];
    openZoomGallery(images, 0);
    const t = translations[appState.currentLanguage];
    showToast(t.viewingDeal);
}

// ==================== Show Family Products ====================
function showFamilyProducts(id, updateHash = true) {
    appState.currentProductType = 'all';
    hideLoader();

    const family = projectsData.find(f => f.id == id);
    if (!family) return;

    const contactInfo = contactsData[id] || {};
    family.whatsapp = contactInfo.whatsapp || null;
    family.phone = contactInfo.phone || null;
    family.email = contactInfo.email || null;
    family.sell_points = contactInfo.sell_points || [];
    appState.currentFamilyId = id;

    if (updateHash) {
        navigateTo(`/family/${id}`);
        return;
    }

    const t = translations[appState.currentLanguage];
    const familyName = appState.currentLanguage === 'ar' ? family.name : family.nameEn;
    const longDescription = appState.currentLanguage === 'ar' ? (family.longDescription || family.description) : (family
        .longDescriptionEn || family.descriptionEn);

    // ===== تحديث Meta Tags للمشروع =====
    const metaTitle = appState.currentLanguage === 'ar' ? family.name : family.nameEn;
    const metaDesc = appState.currentLanguage === 'ar' ?
        (family.longDescription || family.description || family.name) :
        (family.longDescriptionEn || family.descriptionEn || family.nameEn);
    updateMetaTags(metaTitle, metaDesc);

    let coverageText = "";
    if (family.coverage) {
        coverageText = t.coverageOptions[family.coverage] || family.coverage;
    }
    const licenseBadgeHtml = family.adra_license === 'نعم' ?
        `<div class="license-badge-large"><i class="fas fa-check-circle"></i> ${t.licensed}</div>` : '';
    const feedbackButtonHtml =
        `<div class="action-btn feedback-btn" onclick="event.stopPropagation(); openFeedbackModal(${family.id}, '${familyName}')" title="شكوى أو اقتراح"><i class="fas fa-comment-dots"></i></div>`;
    const shareButtonHtml =
        `<div class="action-btn share-btn" onclick="event.stopPropagation(); showProfileSharePopup(event, ${family.id})" title="${t.shareProfile}"><i class="fas fa-share-alt"></i></div>`;

    const profileContainer = document.getElementById('familyProfileContainer');
    if (profileContainer) {
        profileContainer.innerHTML = `
            <div class="family-profile">
                <div class="profile-header">
                    ${shareButtonHtml}
                    ${feedbackButtonHtml}
                    <div class="profile-avatar" style="background-image: url('${family.image}');"></div>
                    <div>
                        <h2 class="profile-name">${familyName}</h2>
                        ${licenseBadgeHtml}
                        <div class="profile-location"><i class="fas fa-map-marker-alt"></i> ${t.emirates[family.emirate] || family.emirate}</div>
                    </div>
                </div>
                <div class="profile-body">
                    <div class="profile-info-grid">
                        <div class="profile-info-row">
                            <i class="fas fa-align-right"></i>
                            <strong>${t.descriptionLabel || "نبذة عن المشروع"}:</strong>
                            <span>${longDescription || "لا يوجد وصف"}</span>
                        </div>
                        <div class="profile-info-row">
                            <i class="fas fa-globe"></i>
                            <strong>${t.coverage || "التغطية"}:</strong>
                            <span>${coverageText || "غير محدد"}</span>
                        </div>
                    </div>
                </div>
            </div>
        `;
    }

    if (!document.getElementById('productTypeFilterContainer')) {
        const productsHeader = document.querySelector('#products-page .products-header');
        if (productsHeader) {
            const div = document.createElement('div');
            div.id = 'productTypeFilterContainer';
            productsHeader.after(div);
        }
    }

    const isFoodOrBeverages = (family.category === 'أطعمة ومشروبات') || (family.categoryEn === 'Food & Beverages');
    if (isFoodOrBeverages) {
        renderProductTypeFilter(family.id);
    } else {
        const filterContainer = document.getElementById('productTypeFilterContainer');
        if (filterContainer) filterContainer.innerHTML = '';
    }

    renderFamilyDeals(family);
    renderProductsByType(family);

    let contactHtml = '';
    if (family.whatsapp) {
        const whatsappUrl = `https://wa.me/${String(family.whatsapp).replace(/[^0-9]/g, '')}`;
        contactHtml +=
            `<a href="#" onclick="handleContact(event, '${whatsappUrl}', 'whatsapp'); return false;" class="contact-item"><div class="contact-icon whatsapp-bg"><i class="fab fa-whatsapp"></i></div></a>`;
    }
    if (family.phone) {
        const phoneUrl = `tel:${family.phone}`;
        contactHtml +=
            `<a href="#" onclick="handleContact(event, '${phoneUrl}', 'phone'); return false;" class="contact-item"><div class="contact-icon phone-bg"><i class="fas fa-phone"></i></div></a>`;
    }
    if (family.email) {
        const emailUrl = `mailto:${family.email}`;
        contactHtml +=
            `<a href="#" onclick="handleContact(event, '${emailUrl}', 'email'); return false;" class="contact-item"><div class="contact-icon email-bg"><i class="fas fa-envelope"></i></div></a>`;
    }
    if (family.sell_points && Array.isArray(family.sell_points)) {
        const parsed = parseSellPoints(family.sell_points);
        parsed.forEach(p => {
            contactHtml +=
                `<a href="#" onclick="handleContact(event, '${p.url}', '${p.type}'); return false;" class="contact-item"><div class="contact-icon ${p.bg}"><i class="fab ${p.icon}"></i></div></a>`;
        });
    }
    const contactSection = document.getElementById('contactSectionBottom');
    if (contactSection) {
        contactSection.innerHTML =
            `<h3 class="contact-title"><i class="fas fa-phone-alt"></i> ${t.contactSeller}</h3><div class="contact-grid">${contactHtml || `<p>${t.noContact}</p>`}</div>`
            + (t.orderNote ? `<p class="order-note"><i class="fas fa-info-circle"></i> ${t.orderNote}</p>` : '');
    }

    showPage('products');
    showInstructionPopupOnce();
    setTimeout(() => restoreScrollPosition(), 200);
    setTimeout(() => ensureLoaderHidden(), 100);
}

function renderProductsByType(family) {
    const productsGrid = document.getElementById('productsGrid');
    if (!productsGrid) return;

    let filteredProducts = [...family.products];
    const currentLang = appState.currentLanguage;

    if (appState.currentProductType !== 'all') {
        if (appState.currentProductType === 'main') {
            filteredProducts = filteredProducts.filter(p => {
                const typeVal = currentLang === 'ar' ? p.type : p.typeEn;
                const target = currentLang === 'ar' ? 'أطباق رئيسية' : 'Main Dishes';
                return typeVal === target;
            });
        } else if (appState.currentProductType === 'drinks') {
            filteredProducts = filteredProducts.filter(p => {
                const typeVal = currentLang === 'ar' ? p.type : p.typeEn;
                const target = currentLang === 'ar' ? 'مشروبات' : 'Drinks';
                return typeVal === target;
            });
        } else if (appState.currentProductType === 'desserts') {
            filteredProducts = filteredProducts.filter(p => {
                const typeVal = currentLang === 'ar' ? p.type : p.typeEn;
                const target = currentLang === 'ar' ? 'حلويات' : 'Desserts';
                return typeVal === target;
            });
        } else if (appState.currentProductType === 'other') {
            filteredProducts = filteredProducts.filter(p => {
                const typeAr = p.type;
                const typeEn = p.typeEn;
                const isMain = (typeAr === 'أطباق رئيسية' || typeEn === 'Main Dishes');
                const isDrinks = (typeAr === 'مشروبات' || typeEn === 'Drinks');
                const isDesserts = (typeAr === 'حلويات' || typeEn === 'Desserts');
                return !isMain && !isDrinks && !isDesserts;
            });
        }
    }

    const t = translations[appState.currentLanguage];
    productsGrid.innerHTML = filteredProducts.map(p => {
        const productName = currentLang === 'ar' ? p.name : p.nameEn;
        const productDesc = currentLang === 'ar' ? p.description : p.descriptionEn;
        const isFav = isFavorite(p.id, 'product');
        const priceText = getPriceDisplay(p);
        const priceHtml = priceText ? `<div class="product-price">${priceText}</div>` : '';

        const addToCartBtn =
            `<button class="add-to-cart-btn" onclick="event.stopPropagation(); addToCartById('${family.id}', '${p.id}')"> ${appState.currentLanguage === 'ar' ? 'أضف للسلة' : 'Add to cart'}</button>`;

        return `
            <div class="product-card ${isFav ? 'favorite-active' : ''}" data-product-id="${p.id}" onclick="navigateTo('/product/${family.id}/${p.id}')">
                <div class="product-image"><img src="${p.mainImage || p.image}" alt="${productName}" loading="lazy"></div>
                <div class="product-content">
                    <h3 class="product-name">${productName}</h3>
                    <div class="product-description">${productDesc || ''}</div>
                    ${priceHtml}
                    ${addToCartBtn}
                </div>
            </div>
        `;
    }).join('');
}

function getPriceDisplay(product) {
    const lang = appState.currentLanguage;

    if (product.variants && product.variants.length > 0) {
        let minPriceObj = null;
        for (let v of product.variants) {
            let priceStr = lang === 'ar' ? v.price_ar : v.price_en;
            if (priceStr && priceStr.trim() !== '') {
                let numeric = parseFloat(priceStr.replace(/[^0-9.-]/g, ''));
                if (!isNaN(numeric)) {
                    if (minPriceObj === null || numeric < minPriceObj.value) {
                        minPriceObj = { value: numeric, text: priceStr.trim() };
                    }
                } else if (minPriceObj === null) {
                    minPriceObj = { value: Infinity, text: priceStr.trim() };
                }
            }
        }
        if (minPriceObj && minPriceObj.value !== Infinity) {
            const prefix = lang === 'ar' ? 'يبدأ من ' : 'Starting from ';
            return prefix + minPriceObj.text;
        } else if (minPriceObj) {
            return minPriceObj.text;
        }
    }

    let price = lang === 'ar' ? product.price_ar : product.price_en;
    if (!price || String(price).trim() === '') {
        return lang === 'ar' ? 'السعر عند الطلب' : 'Price on request';
    }
    price = String(price);
    if (!price.includes('AED') && !price.includes('درهم')) {
        price += ' AED';
    }
    return price;
}

// ==================== Show Product Detail ====================
async function showProductDetail(familyId, productId, updateHash = true) {
    hideLoader();
    const family = projectsData.find(f => f.id == familyId);
    if (!family) return;
    const contactInfo = contactsData[familyId] || {};
    family.whatsapp = contactInfo.whatsapp || null;
    family.phone = contactInfo.phone || null;
    family.email = contactInfo.email || null;
    family.sell_points = contactInfo.sell_points || [];
    const product = family.products.find(p => p.id == productId);
    if (!product) return;
    appState.currentFamilyId = familyId;
    appState.currentProductId = productId;

    if (updateHash) {
        navigateTo(`/product/${familyId}/${productId}`);
        return;
    }

    const t = translations[appState.currentLanguage];
    const familyName = appState.currentLanguage === 'ar' ? family.name : family.nameEn;
    const productName = appState.currentLanguage === 'ar' ? product.name : product.nameEn;
    const productDesc = appState.currentLanguage === 'ar' ? (product.longDescription || product.description) : (product
        .longDescriptionEn || product.descriptionEn);

    // ===== تحديث Meta Tags للمنتج =====
    const metaTitle = appState.currentLanguage === 'ar' ? product.name : product.nameEn;
    const metaDesc = appState.currentLanguage === 'ar' ?
        (product.longDescription || product.description || product.name) :
        (product.longDescriptionEn || product.descriptionEn || product.nameEn);
    updateMetaTags(metaTitle, metaDesc);

    const productType = appState.currentLanguage === 'ar' ? product.type : product.typeEn;
    const typeDisplay = productType || (appState.currentLanguage === 'ar' ? 'منتج' : 'Product');

    const images = product.images && product.images.length > 0 ? product.images : [product.mainImage || product.image];
    currentProductImagesArray = images;
    currentProductImageIndex = 0;

    const thumbnailsHtml = images.map((img, index) => `
        <div class="product-thumbnail ${index === 0 ? 'active' : ''}" onclick="changeMainImage('${img}', this, ${index})">
            <img src="${img}" loading="lazy">
        </div>
    `).join('');

    const details = appState.currentLanguage === 'ar' ? product.details : product.detailsEn;
    const detailsHtml = details && details.length ? details.map(d => `<li><i class="fas fa-check-circle"></i> ${d}</li>`)
        .join('') : '';
    const specsHtml = detailsHtml ?
        `<h3 class="product-details-title"><i class="fas fa-list-ul"></i> ${t.specifications}</h3><ul class="product-details-list">${detailsHtml}</ul>` :
        '';

    const similarProducts = family.products.filter(p => p.id != productId).slice(0, 4);
    const similarHtml = similarProducts.map(p => {
        const similarName = appState.currentLanguage === 'ar' ? p.name : p.nameEn;
        return `<div class="similar-product-card" onclick="showProductDetail(${familyId}, '${p.id}')"><div class="similar-product-image"><img src="${p.mainImage || p.image}" loading="lazy"></div><div class="similar-product-info"><h4>${similarName}</h4></div></div>`;
    }).join('');

    const licenseBadgeHtml = family.adra_license === 'نعم' ?
        `<div class="license-badge-large" style="margin-right: 0; margin-bottom: 5px;"><i class="fas fa-check-circle"></i> ${t.licensed}</div>` :
        '';

    let sellerContactHtml = '';
    if (family.whatsapp) {
        const whatsappUrl = `https://wa.me/${String(family.whatsapp).replace(/[^0-9]/g, '')}`;
        sellerContactHtml +=
            `<a href="#" onclick="handleContact(event, '${whatsappUrl}', 'whatsapp'); return false;" class="seller-contact-item"><div class="seller-contact-icon whatsapp-bg"><i class="fab fa-whatsapp"></i></div></a>`;
    }
    if (family.phone) {
        const phoneUrl = `tel:${family.phone}`;
        sellerContactHtml +=
            `<a href="#" onclick="handleContact(event, '${phoneUrl}', 'phone'); return false;" class="seller-contact-item"><div class="seller-contact-icon phone-bg"><i class="fas fa-phone"></i></div></a>`;
    }
    if (family.email) {
        const emailUrl = `mailto:${family.email}`;
        sellerContactHtml +=
            `<a href="#" onclick="handleContact(event, '${emailUrl}', 'email'); return false;" class="seller-contact-item"><div class="seller-contact-icon email-bg"><i class="fas fa-envelope"></i></div></a>`;
    }
    if (family.sell_points && Array.isArray(family.sell_points)) {
        const parsed = parseSellPoints(family.sell_points);
        parsed.forEach(p => {
            sellerContactHtml +=
                `<a href="#" onclick="handleContact(event, '${p.url}', '${p.type}'); return false;" class="seller-contact-item"><div class="seller-contact-icon ${p.bg}"><i class="fab ${p.icon}"></i></div></a>`;
        });
    }

    const isFav = isFavorite(product.id, 'product');

    const { data: variants, error: varErr } = await supabase
        .from('product_variants')
        .select('*')
        .eq('product_id', product.id);

    currentVariants = sanitizeDeep(variants || []);
    const hasVariants = currentVariants.length > 0;

    let defaultVariant = null;
    if (hasVariants) {
        defaultVariant = currentVariants.find(v => v.is_default === true) || currentVariants[0];
    }

    let initialPrice = '';
    if (hasVariants && defaultVariant) {
        initialPrice = appState.currentLanguage === 'ar' ? defaultVariant.price_ar : defaultVariant.price_en;
    } else {
        initialPrice = getPriceDisplay(product);
    }

    let variantsHtml = '';
    if (hasVariants) {
        variantsHtml = `
            <div class="product-variants mt-4">
                <h3 class="product-details-title"><i class="fas fa-list-ul"></i> ${t.variantsTitle || (appState.currentLanguage === 'ar' ? 'الخيارات' : 'Options')}</h3>
                <div class="variants-selector" id="variantsSelector">
                    ${currentVariants.map(v => `
                        <div class="variant-option ${v.id === defaultVariant?.id ? 'active' : ''}" data-variant-id="${v.id}">
                            <span class="variant-label">${appState.currentLanguage === 'ar' ? v.label_ar : v.label_en}</span>
                            <span class="variant-price">${appState.currentLanguage === 'ar' ? v.price_ar : v.price_en}</span>
                        </div>
                    `).join('')}
                </div>
            </div>
        `;
    }

    const html = `
        <div class="product-gallery">
            <div class="product-main-image-container">
                <div class="main-image" onclick="openZoomFromMainImage()">
                    <img src="${images[0]}" alt="${productName}" id="currentMainImage" loading="lazy">
                </div>
                <div class="action-btn favorite-btn ${isFav ? 'active' : ''}" data-id="${product.id}" data-type="product" onclick="(function(e){ e.stopPropagation(); toggleFavorite('${product.id}', 'product'); })(event)">
                    <i class="fas fa-heart"></i>
                </div>
                <div class="action-btn share-btn" data-family-id="${familyId}" data-product-id="${productId}"><i class="fas fa-share-alt"></i></div>
            </div>
            <div class="product-thumbnails" id="productThumbnails">${thumbnailsHtml}</div>
        </div>
        <div class="product-detail-info">
            <span class="product-detail-category"><i class="fas fa-tag"></i> ${typeDisplay}</span>
            <h1 class="product-detail-name">${productName}</h1>
            <div class="product-price-display" id="dynamicPrice">${initialPrice}</div>
           <button class="add-to-cart-detail" onclick="addToCartById('${family.id}', '${product.id}')"> ${appState.currentLanguage === 'ar' ? 'أضف إلى السلة' : 'Add to cart'}</button>
            ${variantsHtml}
            <p class="product-detail-description">${productDesc}</p>
            ${specsHtml}
        </div>
        <div class="seller-info-card">
            <div class="seller-avatar-large"><img src="${family.image}" alt="${familyName}" loading="lazy"></div>
            <div class="seller-info">
                <h3>${familyName}</h3>
                ${licenseBadgeHtml}
                <div class="seller-meta"><i class="fas fa-map-marker-alt"></i> ${t.emirates[family.emirate] || family.emirate}</div>
                ${sellerContactHtml ? `<div class="seller-contact-grid">${sellerContactHtml}</div>` : ''}
            </div>
        </div>
        ${similarHtml ? `<div class="similar-products-section"><h3 class="similar-products-title"><i class="fas fa-boxes"></i> ${t.similarProducts}</h3><div class="similar-products-grid">${similarHtml}</div></div>` : ''}
    `;

    const container = document.getElementById('productDetailContainer');
    if (container) container.innerHTML = html;
    showPage('product-detail');

    if (hasVariants) {
        const variantOptions = document.querySelectorAll('.variant-option');
        variantOptions.forEach(option => {
            option.addEventListener('click', function(e) {
                e.stopPropagation();
                const variantId = this.getAttribute('data-variant-id');
                const variant = currentVariants.find(v => v.id == variantId);
                if (variant) {
                    const priceEl = document.getElementById('dynamicPrice');
                    if (priceEl) {
                        priceEl.textContent = appState.currentLanguage === 'ar' ? variant.price_ar : variant.price_en;
                    }
                    variantOptions.forEach(opt => opt.classList.remove('active'));
                    this.classList.add('active');
                }
            });
        });
    }

    requestAnimationFrame(() => {
        setTimeout(() => {
            hideLoader();
            restoreScrollPosition();
            ensureLoaderHidden();
        }, 50);
    });
}

// ==================== Variant Selector ====================
window.selectVariant = (event, variantId) => {
    event.stopPropagation();
    const variant = currentVariants.find(v => v.id == variantId);
    if (!variant) return;
    const priceEl = document.getElementById('dynamicPrice');
    if (priceEl) {
        priceEl.textContent = appState.currentLanguage === 'ar' ? variant.price_ar : variant.price_en;
    }
    document.querySelectorAll('.variant-option').forEach(el => el.classList.remove('active'));
    const targetLabel = document.querySelector(`.variant-option input[value="${variantId}"]`)?.closest('.variant-option');
    if (targetLabel) targetLabel.classList.add('active');
};

// ==================== Hash Change Handler ====================
function handleHashChange() {
    const hash = window.location.hash.slice(1) || '/';
    const parts = hash.split('/').filter(p => p !== '');

    const savedLang = localStorage.getItem('projectSouqLang') || 'ar';
    if (savedLang !== appState.currentLanguage) {
        applyLanguage(savedLang);
    }

    showLoader();

    if (parts.length === 0 || parts[0] === '') {
        showPage('home');
        ensureLoaderHidden();
    } else if (parts[0] === 'projects' && parts[1] === 'emirate' && parts[2]) {
        appState.currentEmirate = decodeURIComponent(parts[2]);
        appState.currentCategory = 'all';

        updateActiveEmirateChip(appState.currentEmirate);
        updateActiveCategoryChip('all');

        showPage('families');
        renderFamilies();

        const searchInput = document.getElementById('familiesSearch');
        if (searchInput && appState.searchQuery) searchInput.value = appState.searchQuery;

        setTimeout(() => restoreScrollPosition(), 200);
        ensureLoaderHidden();
    } else if (parts[0] === 'family' && parts[1]) {
        showFamilyProducts(parseInt(parts[1]), false);
    } else if (parts[0] === 'product' && parts[1] && parts[2]) {
        showProductDetail(parseInt(parts[1]), parts[2], false);
    } else if (parts[0] === 'favorites') {
        showPage('favorites');
        renderFavorites();
        setTimeout(() => restoreScrollPosition(), 100);
        ensureLoaderHidden();
    } else if (parts[0] === 'offers') {
        showPage('offers');
        renderOffers();
        setTimeout(() => restoreScrollPosition(), 100);
        ensureLoaderHidden();
    } else {
        showPage('home');
        ensureLoaderHidden();
    }
}


// ترميز آمن للروابط داخل onclick (encodeURIComponent ما يرمّز ' ولا الأقواس)
function encAttr(value) {
    return encodeURIComponent(String(value)).replace(/['()*!]/g, c => '%' + c.charCodeAt(0).toString(16).toUpperCase());
}

// ==================== Share Popups ====================
function showSharePopup(event, familyId, productId) {
    if (event) event.stopPropagation();

    if (!projectsData || projectsData.length === 0) {
        console.warn('projectsData not loaded yet');
        showToast('يرجى الانتظار قليلاً ثم المحاولة مرة أخرى');
        return;
    }

    const family = projectsData.find(f => f.id == familyId);
    if (!family) {
        console.error('Family not found', familyId);
        return;
    }
    const product = family.products.find(p => p.id == productId);
    if (!product) {
        console.error('Product not found', productId);
        return;
    }

    const t = translations[appState.currentLanguage];
    const url = window.location.href;
    const text = encAttr(`${product.name} - ${family.name}`);
    const popup = document.getElementById('sharePopup');
    if (!popup) {
        console.error('sharePopup element not found');
        return;
    }

    popup.classList.remove('show');
    popup.innerHTML = `
        <h3>${t.shareTitle}</h3>
        <div class="share-options">
            <div class="share-option" onclick="window.open('https://wa.me/?text=${text} ${encAttr(url)}', '_blank'); closeSharePopup();">
                <i class="fab fa-whatsapp whatsapp-bg"></i><span>WhatsApp</span>
            </div>
            <div class="share-option" onclick="window.open('https://www.facebook.com/sharer/sharer.php?u=${encAttr(url)}', '_blank'); closeSharePopup();">
                <i class="fab fa-facebook-f facebook-bg"></i><span>Facebook</span>
            </div>
            <div class="share-option" onclick="window.open('https://twitter.com/intent/tweet?text=${text}&url=${encAttr(url)}', '_blank'); closeSharePopup();">
                <i class="fa-x x-bg"></i><span>X</span>
            </div>
            <div class="share-option" onclick="window.open('https://t.me/share/url?url=${encAttr(url)}&text=${text}', '_blank'); closeSharePopup();">
                <i class="fab fa-telegram-plane telegram-bg"></i><span>Telegram</span>
            </div>
            <div class="share-option" onclick="copyShareLink(decodeURIComponent('${encAttr(url)}')); closeSharePopup();">
                <i class="fas fa-link copy-link-bg"></i><span>${t.copyLinkText}</span>
            </div>
        </div>
        <button class="share-close" onclick="closeSharePopup()">${t.closeShareBtn}</button>
    `;
    popup.classList.add('show');
}

function showProfileSharePopup(event, familyId) {
    if (event) event.stopPropagation();
    const family = projectsData.find(f => f.id == familyId);
    if (!family) return;
    const t = translations[appState.currentLanguage];
    const url = window.location.href;
    const text = encAttr(family.name);
    const popup = document.getElementById('shareProfilePopup');
    if (!popup) return;
    popup.classList.remove('show');
    popup.innerHTML = `
        <h3>${t.shareProfile}</h3>
        <div class="share-options">
            <div class="share-option" onclick="window.open('https://wa.me/?text=${text} ${encAttr(url)}', '_blank'); closeShareProfilePopup();">
                <i class="fab fa-whatsapp whatsapp-bg"></i><span>WhatsApp</span>
            </div>
            <div class="share-option" onclick="window.open('https://www.facebook.com/sharer/sharer.php?u=${encAttr(url)}', '_blank'); closeShareProfilePopup();">
                <i class="fab fa-facebook-f facebook-bg"></i><span>Facebook</span>
            </div>
            <div class="share-option" onclick="window.open('https://twitter.com/intent/tweet?text=${text}&url=${encAttr(url)}', '_blank'); closeShareProfilePopup();">
                <i class="fa-x x-bg"></i><span>X</span>
            </div>
            <div class="share-option" onclick="window.open('https://t.me/share/url?url=${encAttr(url)}&text=${text}', '_blank'); closeShareProfilePopup();">
                <i class="fab fa-telegram-plane telegram-bg"></i><span>Telegram</span>
            </div>
            <div class="share-option" onclick="copyShareLink(decodeURIComponent('${encAttr(url)}')); closeShareProfilePopup();">
                <i class="fas fa-link copy-link-bg"></i><span>${t.copyLinkText}</span>
            </div>
        </div>
        <button class="share-close" onclick="closeShareProfilePopup()">${t.closeShareBtn}</button>
    `;
    popup.classList.add('show');
}

function closeSharePopup() {
    const popup = document.getElementById('sharePopup');
    if (popup) popup.classList.remove('show');
}

function closeShareProfilePopup() {
    const popup = document.getElementById('shareProfilePopup');
    if (popup) popup.classList.remove('show');
}

function copyShareLink(url) {
    navigator.clipboard.writeText(url).then(() => {
        showToast(translations[appState.currentLanguage].linkCopied);
    });
}

function copyLink() {
    navigator.clipboard.writeText(window.location.href).then(() => {
        showToast(translations[appState.currentLanguage].linkCopied);
        closeSharePopup();
    });
}

function copyProfileLink() {
    navigator.clipboard.writeText(window.location.href).then(() => {
        showToast(translations[appState.currentLanguage].linkCopied);
        closeShareProfilePopup();
    });
}

function shareVia(platform) {}

function shareProfileVia(platform) {}

// ==================== Contact Confirmation Modal ====================
let contactPendingUrl = null;

function handleContact(e, url, type) {
    if (e) e.preventDefault();
    const modal = document.getElementById('contactConfirmModal');
    if (!modal) {
        console.error('Modal not found');
        window.open(url, '_blank');
        return;
    }
    contactPendingUrl = url;
    const t = translations[appState.currentLanguage];
    const modalHtml = `
        <div class="contact-confirm-content">
            <div class="contact-confirm-header">
                <i class="fas fa-external-link-alt"></i>
                <h3>${t.confirmTitle}</h3>
            </div>
            <div class="contact-confirm-body">
                <p>${t.confirmMessage}</p>
            </div>
            <div class="contact-confirm-buttons">
                <button class="confirm-cancel" onclick="closeContactConfirmModal()">${t.cancelBtn}</button>
                <button class="confirm-proceed" onclick="proceedToContact()">${t.proceedBtn}</button>
            </div>
        </div>
    `;
    modal.innerHTML = modalHtml;
    modal.classList.add('show');
    document.body.style.overflow = 'hidden';
}

function closeContactConfirmModal() {
    const modal = document.getElementById('contactConfirmModal');
    if (modal) modal.classList.remove('show');
    document.body.style.overflow = '';
    contactPendingUrl = null;
}

function proceedToContact() {
    if (contactPendingUrl) {
        window.open(contactPendingUrl, '_blank');
    }
    closeContactConfirmModal();
}

// ==================== Social Contact Popup ====================
function showSocialContact() {
    const currentLang = appState.currentLanguage || 'ar';
    const t = translations[currentLang];
    let popup = document.getElementById('socialContactPopup');
    if (!popup) {
        popup = document.createElement('div');
        popup.id = 'socialContactPopup';
        popup.className = 'instruction-popup';
        document.body.appendChild(popup);
    }
    const registerUrl = 'project-register.html';
    popup.innerHTML = `
        <div class="popup-header">
            <i class="fas fa-hands-helping"></i>
            <h3>${t.registerTitle || (currentLang === 'ar' ? 'سجل مشروعك الآن' : 'Register Your Project Now')}</h3>
        </div>
        <div class="steps" style="margin-bottom: 15px;">
            <div class="step">
                <div class="step-icon"><i class="fab fa-x-twitter"></i></div>
                <span>${t.registerViaX || (currentLang === 'ar' ? 'راسلنا على منصة X' : 'Message us on X')}</span>
            </div>
            <div class="step">
                <div class="step-icon"><i class="fab fa-instagram"></i></div>
                <span>${t.registerViaInstagram || (currentLang === 'ar' ? 'راسلنا على انستغرام' : 'Message us on Instagram')}</span>
            </div>
            <div class="step">
                <div class="step-icon"><i class="fab fa-tiktok"></i></div>
                <span>${t.registerViaTikTok || (currentLang === 'ar' ? 'راسلنا على تيك توك' : 'Message us on TikTok')}</span>
            </div>
        </div>
        <div class="contact-buttons" style="display: flex; gap: 20px; justify-content: center; margin: 20px 0;">
            <a href="https://x.com/souqalmasharie" target="_blank" class="social-contact-btn" style="background: #000000; color: white; width: 55px; height: 55px; border-radius: 50%; display: flex; align-items: center; justify-content: center; text-decoration: none; transition: all 0.3s ease; font-size: 24px; box-shadow: 0 4px 12px rgba(0,0,0,0.15);">
                <i class="fa-x"></i>
            </a>
            <a href="https://instagram.com/souqalmasharie" target="_blank" class="social-contact-btn" style="background: linear-gradient(45deg, #405DE6, #5851DB, #833AB4, #C13584, #E1306C, #FD1D1D); color: white; width: 55px; height: 55px; border-radius: 50%; display: flex; align-items: center; justify-content: center; text-decoration: none; transition: all 0.3s ease; font-size: 24px; box-shadow: 0 4px 12px rgba(0,0,0,0.15);">
                <i class="fab fa-instagram</i>
            </a>
            <a href="https://tiktok.com/@souqalmsharie" target="_blank" class="social-contact-btn" style="background: #000000; color: white; width: 55px; height: 55px; border-radius: 50%; display: flex; align-items: center; justify-content: center; text-decoration: none; transition: all 0.3s ease; font-size: 24px; box-shadow: 0 4px 12px rgba(0,0,0,0.15);">
                <i class="fab fa-tiktok"></i>
            </a>
        </div>
        <button onclick="closeSocialContactPopup(); window.location.href='${registerUrl}';" style="background: linear-gradient(135deg, #0F3D2E, #1A5F44); color: white; border: 1px solid #D4AF37; padding: 12px 25px; border-radius: 40px; font-size: 16px; font-weight: 700; cursor: pointer; width: 100%; display: flex; align-items: center; justify-content: center; gap: 10px; margin-bottom: 12px;">
            <i class="fas fa-file-alt"></i>
            <span>${currentLang === 'ar' ? 'سجل مشروعك الآن' : 'Register Your Project Now'}</span>
        </button>
        <button class="close-btn" onclick="closeSocialContactPopup()">
            <i class="fas fa-check-circle"></i> 
            <span>${t.gotItBtn || (currentLang === 'ar' ? 'إغلاق' : 'Close')}</span>
        </button>
    `;
    popup.classList.add('show');
}

function closeSocialContactPopup() {
    const popup = document.getElementById('socialContactPopup');
    if (popup) popup.classList.remove('show');
}

// ==================== Toast & Instruction Popup ====================
function showToast(msg) {
    const toast = document.getElementById('toastMessage');
    toast.textContent = msg;
    toast.classList.add('show');
    setTimeout(() => toast.classList.remove('show'), 2500);
}

function closeInstructionPopup() {
    const popup = document.getElementById('instructionPopup');
    if (popup) popup.classList.remove('show');
}

// تنبيه "كيف تطلب؟": يطلع مرة وحدة لكل زائر (مو كل ما يفتح الموقع).
// والتنبيه المختصر يظهر دايماً تحت أزرار التواصل في صفحة المشروع.
function showInstructionPopupOnce() {
    try {
        if (localStorage.getItem('orderNoticeSeen')) return;
        localStorage.setItem('orderNoticeSeen', '1');
    } catch (e) {
        if (sessionStorage.getItem('instructionPopupShown')) return;
        sessionStorage.setItem('instructionPopupShown', 'true');
    }
    const popup = document.getElementById('instructionPopup');
    if (popup) popup.classList.add('show');
}

function applyLanguage(lang) {
    const safeLang = (lang === 'en') ? 'en' : 'ar';

    setLanguage(safeLang);
    appState.currentLanguage = safeLang;

    const t = translations[safeLang];

    const textElements = {
        siteTitle: 'siteTitle',
        siteSubtitle: 'siteSubtitle',
        langBtn: 'langBtn',
        navHome: 'navHome',
        navMarket: 'navMarket',
        navFavorites: 'navFavorites',
        navCart: 'navCart',
        navServices: 'navServices',
        navLogin: 'navLogin',
        navSignup: 'navSignup',
        heroTitle: 'heroTitle',
        heroSubtitle: 'heroSubtitle',
        discoverBtn: 'discoverBtn',
        servicesBtn: 'servicesBtn',
        loginBtn: 'loginBtn',
        signupBtn: 'signupBtn',
        aboutTitle: 'aboutTitle',
        forShopperTitle: 'forShopperTitle',
        forShopperDesc: 'forShopperDesc',
        forProjectOwnerTitle: 'forProjectOwnerTitle',
        forProjectOwnerDesc: 'forProjectOwnerDesc',
        stat1: 'stat1',
        stat2: 'stat2',
        stat3: 'stat3',
        stat4: 'stat4',
        badge1: 'badge1',
        badge2: 'badge2',
        badge3: 'badge3',
        badge4: 'badge4',
        contactTitleHome: 'contactTitleHome',
        contactHomeDesc: 'contactHomeDesc',
        contactHomeNote: 'contactHomeNote',
        familiesPageTitle: 'familiesPageTitle',
        familiesPageSubtitle: 'familiesPageSubtitle',
        productsTitle: 'productsTitle',
        favoritesPageTitle: 'favoritesPageTitle',
        favoritesPageSubtitle: 'favoritesPageSubtitle',
        offersBtnText: 'offersBtnText',
        offersPageTitle: 'offersPageTitle',
        offersPageSubtitle: 'offersPageSubtitle',
        dealsTitle: 'dealsTitle',
        popupTitle: 'popupTitle',
        step1: 'step1',
        step2: 'step2',
        step3: 'step3',
        gotItBtn: 'gotItBtn',
        popupNote: 'popupNote',
        shareTitle: 'shareTitle',
        copyLinkText: 'copyLinkText',
        closeShareBtn: 'closeShareBtn',
        footerLogo: 'footerLogo',
        footerText: 'footerText',
        footerKeywords: 'footerKeywords',
        copyright: 'copyright',
        privacyLink: 'privacyLink',
        termsLink: 'termsLink'
    };

    for (const [id, key] of Object.entries(textElements)) {
        const el = document.getElementById(id);
        if (el && t[key] !== undefined && t[key] !== null) {
            el.textContent = t[key];
        }
    }

    const homeSearch = document.getElementById('homeSearch');
    if (homeSearch) homeSearch.placeholder = t.homeSearchPlaceholder || '';

    const familiesSearch = document.getElementById('familiesSearch');
    if (familiesSearch) familiesSearch.placeholder = t.familiesSearchPlaceholder || '';

    initEmiratesChips();
    initCategoriesChips();
}

// ==================== Language Toggle ====================
function toggleLanguage() {
    const newLang = (appState.currentLanguage === 'ar') ? 'en' : 'ar';
    applyLanguage(newLang);

    if (appState.currentPage === 'families') renderFamilies();
    else if (appState.currentPage === 'products' && appState.currentFamilyId) showFamilyProducts(appState.currentFamilyId,
        false);
    else if (appState.currentPage === 'product-detail' && appState.currentFamilyId && appState.currentProductId)
        showProductDetail(appState.currentFamilyId, appState.currentProductId, false);
    else if (appState.currentPage === 'favorites') renderFavorites();
    else if (appState.currentPage === 'offers') renderOffers();
}

// ==================== Initialization ====================
window.addEventListener('load', async function() {
    setupScrollSaveOnUnload();

    const savedLang = localStorage.getItem('projectSouqLang');
    appState.currentLanguage = (savedLang === 'en') ? 'en' : 'ar';

    applyLanguage(appState.currentLanguage);

    const langToggleBtn = document.getElementById('langToggleBtn');
    if (langToggleBtn) {
        langToggleBtn.addEventListener('click', function(e) {
            e.stopPropagation();
            toggleLanguage();
        });
    }

    await loadProjectsFromSupabase();
    handleHashChange();

    setTimeout(() => hideLoader(), 100);
    updateCartCount();

    const feedbackForm = document.getElementById('feedbackFormModal');
    if (feedbackForm) {
        feedbackForm.removeEventListener('submit', submitFeedback);
        feedbackForm.addEventListener('submit', submitFeedback);
    }
});

window.addEventListener('pageshow', function(event) {
    if (!event.persisted) return;

    const savedLang = localStorage.getItem('projectSouqLang') || 'ar';
    applyLanguage(savedLang);

    if (appState.currentPage === 'families') renderFamilies();
    else if (appState.currentPage === 'products' && appState.currentFamilyId) showFamilyProducts(appState.currentFamilyId,
        false);
    else if (appState.currentPage === 'product-detail' && appState.currentFamilyId && appState.currentProductId)
        showProductDetail(appState.currentFamilyId, appState.currentProductId, false);
    else if (appState.currentPage === 'favorites') renderFavorites();
    else if (appState.currentPage === 'offers') renderOffers();

    hideLoader();
    ensureLoaderHidden();
    updateCartCount();
});

window.addEventListener('hashchange', handleHashChange);

// ==================== Expose Global Functions ====================
window.toggleMenu = toggleMenu;
window.showOffersPage = showOffersPage;
window.renderOffers = renderOffers;
window.navigateTo = navigateTo;
window.goBack = goBack;
window.scrollToTop = scrollToTop;
window.showPrivacyModal = function() { window.open('privacy.html',
        '_blank'); };
window.showTermsModal = function() { window.open('terms.html',
        '_blank'); };
window.filterByCategory = filterByCategory;
window.filterByEmirate = filterByEmirate;
window.showFamilyProducts = showFamilyProducts;
window.showProductDetail = showProductDetail;
window.performHomeSearch = performHomeSearch;
window.performFamiliesSearch = performFamiliesSearch;
window.closeInstructionPopup = closeInstructionPopup;
window.scrollToContact = function() { const section = document.getElementById('contactSectionBottom'); if (section) section
        .scrollIntoView({ behavior: 'smooth' }); };
window.openZoomGallery = openZoomGallery;
window.closeZoomModal = closeZoomModal;
window.scrollToZoomImage = scrollToZoomImage;
window.toggleLanguage = toggleLanguage;
window.showSharePopup = showSharePopup;
window.showProfileSharePopup = showProfileSharePopup;
window.closeSharePopup = closeSharePopup;
window.closeShareProfilePopup = closeShareProfilePopup;
window.shareVia = shareVia;
window.shareProfileVia = shareProfileVia;
window.copyLink = copyLink;
window.copyProfileLink = copyProfileLink;
window.toggleFavorite = toggleFavorite;
window.showFavorites = showFavorites;
window.renderFamilyDeals = renderFamilyDeals;
window.showDealDetails = showDealDetails;
window.handleContact = handleContact;
window.showSocialContact = showSocialContact;
window.closeSocialContactPopup = closeSocialContactPopup;
window.closeContactConfirmModal = closeContactConfirmModal;
window.proceedToContact = proceedToContact;
window.openZoomFromMainImage = openZoomFromMainImage;
window.changeMainImage = changeMainImage;
window.openFeedbackModal = openFeedbackModal;
window.closeFeedbackModal = closeFeedbackModal;
window.submitFeedback = submitFeedback;
window.filterProductsByType = filterProductsByType;

// ==================== Feedback Modal Functions ====================
function openFeedbackModal(projectId, projectName) {
    document.getElementById('feedbackTargetIdModal').value = projectId;
    document.getElementById('feedbackTargetNameModal').value = projectName;
    document.getElementById('feedbackModal').classList.add('active');
    document.body.style.overflow = 'hidden';
}

function closeFeedbackModal() {
    document.getElementById('feedbackModal').classList.remove('active');
    document.body.style.overflow = '';
}

async function submitFeedback(event) {
    event.preventDefault();
    const type = document.getElementById('feedbackTypeModal').value;
    const reporter_email = document.getElementById('feedbackEmailModal').value || null;
    const message = document.getElementById('feedbackMessageModal').value;
    const target_id = document.getElementById('feedbackTargetIdModal').value;
    const target_type = 'project';

    const { data, error } = await supabase.from('feedbacks').insert([{
        type,
        target_type,
        target_id,
        reporter_email,
        message,
        status: 'pending'
    }]);

    const resultDiv = document.getElementById('feedbackResultModal');
    if (error) {
        resultDiv.innerHTML = `<span style="color:red;">❌ حدث خطأ: ${safeText(error.message)}</span>`;
    } else {
        resultDiv.innerHTML = '<span style="color:green;">✅ تم إرسال رسالتك بنجاح. شكراً لك.</span>';
        document.getElementById('feedbackFormModal').reset();
        setTimeout(() => closeFeedbackModal(), 2000);
    }
}

// ==================== Analytics Tracking ====================
function trackPageView() {
    if (typeof gtag !== 'undefined') {
        gtag('event', 'page_view', {
            page_title: document.title,
            page_location: window.location.href,
            page_path: window.location.pathname + window.location.hash
        });
    } else {
        console.warn("GA4 not loaded yet");
    }
}

function trackViewItem(product, family) {
    if (typeof gtag === 'undefined') return;
    const price = parseFloat(product.price_ar?.replace(/[^0-9.-]/g, '')) ||
        parseFloat(product.price_en?.replace(/[^0-9.-]/g, '')) || 0;
    gtag('event', 'view_item', {
        currency: 'AED',
        value: price,
        items: [{
            item_id: product.id,
            item_name: product.name,
            item_category: product.category_ar || product.category,
            affiliation: family.name
        }]
    });
}

function trackContact(method, projectName) {
    if (typeof gtag === 'undefined') return;
    gtag('event', 'contact', {
        event_category: 'engagement',
        event_label: method,
        project_name: projectName
    });
}

function trackBeginCheckout(product, family) {
    if (typeof gtag === 'undefined') return;
    const price = parseFloat(product.price_ar?.replace(/[^0-9.-]/g, '')) ||
        parseFloat(product.price_en?.replace(/[^0-9.-]/g, '')) || 0;
    gtag('event', 'begin_checkout', {
        currency: 'AED',
        value: price,
        items: [{
            item_id: product.id,
            item_name: product.name,
            item_category: product.category_ar || product.category,
            item_brand: family.name
        }]
    });
}

window.addEventListener('load', () => setTimeout(trackPageView, 100));
window.addEventListener('hashchange', () => setTimeout(trackPageView, 100));
