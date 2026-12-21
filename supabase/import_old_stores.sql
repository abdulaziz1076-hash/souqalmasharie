-- =====================================================================
--  نقل متاجر النسخة الأولى إلى النسخة الجديدة (5 متاجر + منتجاتهم وعروضهم)
--  شغّله مرة وحدة بعد schema.sql. الصور موجودة داخل الموقع في assets/legacy
--  المتاجر تنضاف بدون صاحب حساب. من لوحة الإدارة › المتاجر اضغط "رابط التسليم"
--  وأرسله لصاحب المتجر، يسجل فيه ويستلم متجره.
-- =====================================================================
begin;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('sushi-crave', 'رغبة السوشي', 'أطباق يابانية مبتكرة بطابع عصري ونكهات غنية', 'أطباق يابانية مبتكرة بطابع عصري ونكهات غنية. نهتم بأدق التفاصيل في التحضير، ونستخدم مكونات مختارة بعناية لنقدم تجربة طعام مختلفة تجمع بين الجودة والطعم المميز.', 'food', 'أبوظبي', 'uae', 'assets/legacy/p11-sq.webp', 'assets/legacy/p11-6-1.webp', '971507657056', 'scrave.ae', null,
  'active', 'approved', '2026-06-16T16:12:06+00', null, true, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('motcha', 'موتشا - Motcha', 'نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.', 'اول براند ماتشا صينية في الامارات، نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.', 'drinks', 'دبي', 'uae', 'assets/legacy/p2-sq.webp', 'assets/legacy/p2-6-1.webp', '971555307912', 'motcha.ae', 'https://motcha.ae/',
  'active', 'approved', '2026-06-16T16:12:09+00', null, true, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('dukhon-hajar', 'دخون هاجر', 'دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة', 'دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة. نوفر لعملائنا تشكيلة راقية من دهن العود، البخور المعمول، والعطور التقليدية التي تمزج بين الأصالة والجودة العالية', 'perfume', 'الشارقة', 'uae', 'assets/legacy/p6-sq.webp', 'assets/legacy/p6-1-1.webp', '971569066061', 'dukhon.hajar', null,
  'active', 'approved', '2026-05-15T00:13:05+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('glow-tan', 'قلو تان', 'نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس', 'نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس، باستخدام منتجات عالية الجودة تناسب جميع ألوان البشرة مع نتائج تدوم لفترة طويلة.', 'care', 'أبوظبي', 'uae', 'assets/legacy/p8-sq.webp', 'assets/legacy/p8-1.webp', null, 'glowtan.ae', null,
  'active', 'approved', '2026-05-15T00:13:07+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.stores (slug, name, tagline, about, category, emirate, coverage, logo_url, cover_url, whatsapp, instagram, website,
  status, license_status, approved_at, trial_ends_at, is_featured, plan, plan_until, created_at)
values ('cards-play-qs', 'ورقة لعب قص', 'أوراق لعب فاخرة - تجربة احترافية في كل لعبة', 'اوراق لعب فاخرة - تجربة احترافية في كل لعبة.', 'kids', 'أبوظبي', 'emirate', 'assets/legacy/p1-sq.webp', 'assets/legacy/p1-1.webp', '971504730573', 'cardsplayuae', null,
  'active', 'approved', '2026-04-18T13:24:05+00', null, false, 'founder', (now() + interval '3 months')::date, '2026-04-18T13:24:05+00')
on conflict (slug) do nothing;

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا 5 جم', 'مسحوق ماتشا عضوي من الدرجة 6A ذو لون نابض بالحياة، ومذاق ناعم، ورائحة تشبه الشوكولاتة البيضاء، وطاقة طبيعية لمنحك دفعة هادئة ومتوازنة.

• خالي من المواد المضافة
• مثالي للمبتدئين والخبراء
• يمكن استخدامه في وصفات الحلويات والمشروبات
• عبوة عملية مناسبة للسفر', 15, 'مشروبات', array['assets/legacy/p2-6-1.webp','assets/legacy/p2-6-2.webp']::text[], 0 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ماتشا 5 جم');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا', 'تجربة النكهة والجودة الصينية الأصيلة مع ماتشا الدرجة الاحتفالية العضوية، يتم حصد أوراق الشاي بعناية من الظل للحفاظ على اللون الأخضر الزمردي والمذاق الغني والقوام الكريمي.

• الوزن: 50 جرام (تكفي لتحضير 25-30 كوب)
• الجودة: عضوية 100%، خالية من الإضافات والمواد الحافظة.
• النكهة: تمتاز بحلاوة طبيعية خفيفة وبدون مرارة تماماً.', 129, 'مشروبات', array['assets/legacy/p2-5.webp','assets/legacy/p2-5-1.webp','assets/legacy/p2-5-2.webp','assets/legacy/p2-5-3.webp']::text[], 1 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ملعقة ماتشا', 'ملعقة ماتشا حديد مقاوم للصدأ بلونين ذهبي و فضي', 39, 'أدوات', array['assets/legacy/p2-1.webp','assets/legacy/p2-1-1.webp','assets/legacy/p2-1-2.webp','assets/legacy/p2-1-3.webp']::text[], 2 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'ملعقة ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كوب ماتشا', 'كوب ماتشا مميز

• تصميم مريح وأنيق: الشكل المتموج يوفر راحة أثناء الإمساك به ويمنع انزلاقه.
• زجاج بوروسيليكات متين وآمن غذائياً، لا يمتص الروائح أو النكهات.
• يتحمل المشروبات الساخنة والباردة دون أن يتصدع.
• هدية مميزة وأنيقة لعشاق الماتشا.', 49, 'أدوات', array['assets/legacy/p2-2.webp']::text[], 3 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'كوب ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عدة ماتشا', 'عدة الماتشا المتكاملة تجربة النكهة والجودة الصينية الأصيلة، لتحضير كوب مثالي من الماتشا في منزلك، صممت مجموعتنا بعناية فائقة لتأخذك في رحلة تبدأ من لحظة فتح العلبة وحتى آخر رشفة.', 139, 'أدوات', array['assets/legacy/p2-3-1.webp','assets/legacy/p2-3-2.webp']::text[], 4 from public.stores where slug = 'motcha'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'motcha' and p.name = 'عدة ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ورقة لعب قص', 'بطاقات لعب احترافية فاخرة مصنوعة من أجود أنواع الورق المقوى، مقاومة للثني والتمزق. مناسبة للمحترفين والهواة على حد سواء. تصميم كلاسيكي أنيق مع لمسات عصرية. تأتي في علبة هدايا فاخرة.

• مكونة من 52 بطاقة + 2 بطاقة جوكر
• ورق فاخر مقاوم للماء
• تغليف جيد
• جودة عالية', 29, null, array['assets/legacy/p1-1.webp','assets/legacy/p1-2.webp','assets/legacy/p1-3.webp']::text[], 5 from public.stores where slug = 'cards-play-qs'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'cards-play-qs' and p.name = 'ورقة لعب قص');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون شوق', 'دخون شوق هو بخور تقليدي مميز يجمع بين العود والعنبر ليمنحك تجربة عطرية غنية. مصنوع بعناية من أجود المكونات الطبيعية، ليدوم طويلاً وينشر أجواء من الفخامة والدفء في المكان.

• بخور عربي فاخر
• مزيج العود والعنبر
• رائحة دافئة وجذابة
• يدوم طويلاً
• مكونات طبيعية 100%', null, 'بخور', array['assets/legacy/p6-1-1.webp','assets/legacy/p6-1-2.webp']::text[], 6 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون شوق');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون ميره', 'دخون ميره يجمع بين نفحات العود والورد ليمنحك تجربة عطرية راقية. يتميز بتركيز عالٍ يدوم طويلاً، ويضفي لمسة من الأناقة على المجالس.

• بخور فاخر
• مزيج العود والورد
• رائحة زكية
• تركيز عالٍ
• يدوم طويلاً', null, 'بخور', array['assets/legacy/p6-2-1.webp','assets/legacy/p6-2-2.webp']::text[], 7 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون ميره');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون العنود', 'دخون العنود هو بخور عربي أصيل يعبق برائحة العود والعنبر والمسك. يمنح المكان جوًا من الدفء والروحانية، مثالي للمناسبات الخاصة والاسترخاء.

• بخور عربي أصيل
• مزيج العود والعنبر والمسك
• رائحة شرقية
• يدوم طويلاً
• مناسب للمجالس', null, 'بخور', array['assets/legacy/p6-3-1.webp','assets/legacy/p6-3-2.webp']::text[], 8 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون العنود');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون العين', 'دخون العين يجمع بين العود الفاخر ولمسات من الزعفران والعنبر ليقدم تجربة عطرية فريدة تعبق بالأصالة. مثالي لإضفاء أجواء تراثية عربية.

• بخور فاخر
• مزيج العود والزعفران والعنبر
• رائحة تراثية
• يدوم طويلاً
• إطلالة عربية أصيلة', null, 'بخور', array['assets/legacy/p6-4-1.webp','assets/legacy/p6-4-3.webp','assets/legacy/p6-4-4.webp']::text[], 9 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون العين');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون سوسن', 'دخون سوسن يمزج بين العود الدافئ وزهور الياسمين ليمنحك رائحة منعشة وجذابة. مناسب للاستخدام اليومي ولمن يحب العطور الخفيفة.

• بخور ناعم
• مزيج العود والياسمين
• رائحة منعشة
• مناسب للاستخدام اليومي
• عطر خفيف وجذاب', null, 'بخور', array['assets/legacy/p6-5-1.webp','assets/legacy/p6-5-2.webp']::text[], 10 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون سوسن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'دخون مارية', 'دخون مارية هو بخور مميز يجمع بين العود الهندي والعنبر الفاخر ليمنحك تجربة عطرية غامرة. يدوم طويلاً وينشر الفخامة في المكان.

• بخور فاخر
• عود هندي وعنبر
• رائحة غامرة
• يدوم طويلاً
• فخامة عالية', null, 'بخور', array['assets/legacy/p6-6-1.webp','assets/legacy/p6-6-2.webp']::text[], 11 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'دخون مارية');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود شمس المعطر', 'عود شمس المعطر هو عود طبيعي ممتاز يتميز برائحة خشبية عميقة مع لمسات حلوة. يحضر بعناية فائقة ليمنحك تجربة عطرية أصيلة تعبق بالفخامة.

• عود طبيعي فاخر
• رائحة خشبية دافئة
• يدوم طويلاً
• مناسب للمناسبات
• فخامة وأصالة', null, 'عود', array['assets/legacy/p6-7-1.webp','assets/legacy/p6-7-2.webp']::text[], 12 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود شمس المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود الشيخ محمد', 'عود الشيخ محمد هو عود طبيعي من أجود الأنواع، يتميز برائحة خشبية نقية وقوية. يعبق المكان بأجواء أصيلة تليق بالمجالس الراقية.

• عود طبيعي فاخر
• رائحة خشبية نقية
• قوي ويدوم طويلاً
• مناسب للمجالس الراقية
• أصالة عربية', null, 'عود', array['assets/legacy/p6-8-1.webp','assets/legacy/p6-8-2.webp']::text[], 13 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود الشيخ محمد');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود سيف الامارات', 'عود سيف الامارات هو عود طبيعي يجمع بين الفخامة والقوة، برائحة خشبية غنية تعكس روح الأصالة الإماراتية. مثالي للمناسبات الوطنية والخاصة.

• عود إماراتي فاخر
• رائحة خشبية غنية
• قوي وفخم
• يدوم طويلاً
• روح الأصالة', null, 'عود', array['assets/legacy/p6.webp']::text[], 14 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود سيف الامارات');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'عود الشيخ منصور', 'عود الشيخ منصور يتميز برائحة خشبية ناعمة مع لمسات من العنبر، ليمنحك تجربة عطرية هادئة ومريحة. مناسب للاسترخاء والتأمل.

• عود فاخر
• رائحة خشبية ناعمة
• لمسات عنبر
• يدوم طويلاً
• مناسب للاسترخاء', null, 'عود', array['assets/legacy/p6-9-1.webp','assets/legacy/p6-9-2.webp']::text[], 15 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'عود الشيخ منصور');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'لبان الصفوة المعطر', 'لبان الصفوة المعطر هو أجود أنواع اللبان العماني المضاف إليه عطور العود الفاخرة، ليمنحك تجربة تبخير فريدة. ينعش المكان ويهدئ النفس.

• لبان عماني فاخر
• معطر بروائح العود
• ينعش المكان
• يهدئ النفس
• جودة عالية', null, 'لبان', array['assets/legacy/p6-910-1.webp']::text[], 16 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'لبان الصفوة المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'لبان بالعود المعطر', 'لبان بالعود المعطر يجمع بين نقاء اللبان العماني ودهن العود الفاخر، ليمنحك رائحة مميزة تجمع بين العطور الشرقية الأصيلة. مثالي للتبخير اليومي.

• لبان عماني طبيعي
• ممزوج بدهن العود
• رائحة شرقية أصيلة
• مناسب للاستخدام اليومي
• ينعش الأجواء', null, 'لبان', array['assets/legacy/p6-910-1.webp']::text[], 17 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'لبان بالعود المعطر');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'باقة المحبة المصغرة', 'للهدايا وللي يحبون ينوعون', null, 'عروض', array['assets/legacy/p6-d-1.webp','assets/legacy/p6-d-2.webp']::text[], 18 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'باقة المحبة المصغرة');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'الدلع ما يليق إلا فيكم', 'هدية مدخن مع كل طلب - حتى نفاذ الكمية', null, 'عروض', array['assets/legacy/p6-d-3.webp']::text[], 19 from public.stores where slug = 'dukhon-hajar'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'dukhon-hajar' and p.name = 'الدلع ما يليق إلا فيكم');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'قلو تان', 'جلسة تان احترافية تمنحك لون برونزي متناسق وطبيعي باستخدام منتجات آمنة تدوم نتائجها لعدة أيام، مثالية للمناسبات والإطلالات اليومية.

• نتيجة طبيعية
• مناسب لجميع البشرة
• يدوم 5-10 أيام', 55, null, array['assets/legacy/p8-1.webp']::text[], 20 from public.stores where slug = 'glow-tan'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'glow-tan' and p.name = 'قلو تان');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سوب رامن', 'شوربة رامن دافئة ولذيذة، تحتوي على نودلز طازجة في مرق غني ومتبل. وجبة خفيفة ومريحة في أي وقت.

• نودلز طازجة
• مرق غني
• طعم تقليدي', 30, 'أطباق رئيسية', array['assets/legacy/p11-6-1.webp','assets/legacy/p11-6-2.webp']::text[], 21 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سوب رامن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تمبورا باك', 'باك يجمع بين قطع التيمبورا المقرمشة والصوص الكريمي، مغطى بطبقة من الجبن المحمر. وجبة مشبعة بنكهة مدخنة.

• تيمبورا مقرمش
• صوص كريمي حار/عادي
• جبنة محمرة
• حجم كبير', 45, 'أطباق رئيسية', array['assets/legacy/p11-2-1.webp','assets/legacy/p11-2-2.webp']::text[], 22 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تمبورا باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تونة باك', 'باك لذيذ بحشوة التونة الطازجة الممزوجة بالمايونيز والخضروات، مغطاة بطبقة من الجبن الذائب ومخبوزة حتى تصبح ذهبية.

• تونة طازجة
• مايونيز
• خضروات
• جبنة ذائبة', 36, 'أطباق رئيسية', array['assets/legacy/p11-3-1.webp','assets/legacy/p11-3-2.webp']::text[], 23 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تونة باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'فيج نودلز', 'نودلز مقلية مع تشكيلة من الخضروات الطازجة والصلصة الآسيوية المميزة. طبق نباتي شهي ومشبع.

• نودلز مقلية
• خضروات طازجة
• صلصة آسيوية
• طبق نباتي', 35, 'أطباق رئيسية', array['assets/legacy/p11-5-1.webp','assets/legacy/p11-5-2.webp']::text[], 24 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'فيج نودلز');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كريزي كراب باك', 'باك شهي بحشوة كابوريا طازجة مع صوص كريمي وجبنة ذائبة، يقدم ساخناً مع طبقة مقرمشة. طبق غني ومثالي لمحبي الكابوريا.

• باك كابوريا
• صوص كريمي
• جبنة ذائبة
• طبقة مقرمشة', 37, 'أطباق رئيسية', array['assets/legacy/p11-1-2.webp','assets/legacy/p11-1-1.webp']::text[], 25 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كريزي كراب باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'هاف آند هاف باك', 'أفضل خيار لمحبي التنوع! نصف باك بالتيمبورا الحار/العادي ونصف بكرياب الكابوريا الكريمي، مغطى بالجبن. يجمع بين النكهتين في طبق واحد.

• نصف تيمبورا حار/عادي
• نصف كابوريا
• صوص كريمي
• جبنة ذائبة', 42, 'أطباق رئيسية', array['assets/legacy/p11-4-1.webp','assets/legacy/p11-4-2.webp']::text[], 26 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'هاف آند هاف باك');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تشيزي رامن', 'تجربة فريدة لمحبي الجبن! رامن كريمي غني يقدم مع طبقة من الجبن الذائب، يخلق مزيجاً لا يقاوم بين النكهات الآسيوية والجبن.

• رامن كريمي
• جبن ذائب
• نكهة غنية
• لمحبي الجبن', 33, 'أطباق رئيسية', array['assets/legacy/p11-9-2.webp','assets/legacy/p11-9-1.webp']::text[], 27 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تشيزي رامن');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'تيمبورا بول', 'وعاء مميز يجمع بين الأرز الياباني الطري وشرائح اللحم أو الدجاج مع الخضروات والصلصة الخاصة. وجبة متكاملة ومشبعة.

• أرز ياباني
• شرائح لحم أو دجاج
• خضروات طازجة
• صلصة خاصة
• وجبة متكاملة', 39, 'أطباق رئيسية', array['assets/legacy/p11-15-1.webp']::text[], 28 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'تيمبورا بول');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'إدامامي حار', 'فول الصويا الأخضر (الإدامامي) مسلوق ومتبل بخلطة حارة مميزة. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• سبايسي - حار
• مقبلات صحية
• يفتح الشهية', 27, 'مقبلات', array['assets/legacy/p11-7-1.webp']::text[], 29 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'إدامامي حار');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'إدامامي', 'فول الصويا الأخضر (الإدامامي) مسلوق. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• مقبلات صحية
• يفتح الشهية', 20, 'مقبلات', array['assets/legacy/p11-7-2.webp']::text[], 30 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'إدامامي');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سلطة خيار - كبير', 'سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم كبير
• طبق جانبي', 22, 'مقبلات', array['assets/legacy/p11-8-2.webp','assets/legacy/p11-8-1.webp']::text[], 31 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سلطة خيار - كبير');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سلطة خيار', 'سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم صغير
• طبق جانبي', 15, 'مقبلات', array['assets/legacy/p11-8-1.webp','assets/legacy/p11-8-2.webp']::text[], 32 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سلطة خيار');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كيكة سوشي', 'استمتع بتجربة فريدة مع كيكة السوشي، حيث يتم ترتيب طبقات من الأرز الياباني بالخل، وشرائح السمك الطازج، والأفوكادو، والخيار، مع صوص المايونيز الحار وصلصة الصويا. تقدم باردة ومقطعة مثل الكيكة.

• أرز سوشي
• سمك سلمون طازج
• أفوكادو
• خيار
• مايونيز حار
• صلصة صويا
• طحينة سمسم
• أعشاب بحرية', 55, 'حلويات', array['assets/legacy/p11-14-1.webp','assets/legacy/p11-14-2.webp']::text[], 33 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كيكة سوشي');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا', 'ماتشا هو شاي أخضر ياباني ناعم ومطحون، يُخفق مع الماء الساخن حتى يصبح رغويًا. يتميز بنكهته الغنية ومضادات الأكسدة العالية. يقدم باردًا أو ساخنًا حسب الرغبة.

• شاي أخضر ياباني
• غني بمضادات الأكسدة
• يقدم بارد أو ساخن
• قليل السكر
• طعم غني وكريمي', 26, 'مشروبات', array['assets/legacy/p11-16-1.webp','assets/legacy/p11-16-2.webp','assets/legacy/p11-16-3.webp','assets/legacy/p11-16-4.webp']::text[], 34 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'ماتشا');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'ماتشا الفراولة', 'مزيج منعش وخفيف يجمع بين جودة الماتشا وحلاوة الفراولة الطبيعية. تتركز الماتشا بلونها الأخضر العشبي المركز فوق طبقة من الفراولة، مما يوفر طاقة طبيعية ونكهة قوية.

• الماتشا: درجة ممتازة، بلون أخضر عشبي داكن وقوام صافي.
• الفراولة: طبقة سفلية كثيفة من الفراولة الطبيعية.
• سعرات حرارية: منخفضة مقارنة بماتشا الحليب.', 32, 'مشروبات', array['assets/legacy/p11-16-5.webp']::text[], 35 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'ماتشا الفراولة');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'سبرايت - Sprite', 'سبرايت المنعش بطعم الليمون الحامض والبارد، الخيار الأمثل ليوم دافئ.', 5, 'مشروبات', array['assets/legacy/p11-12.webp']::text[], 36 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'سبرايت - Sprite');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'جينجر أيل - Ginger Ale', 'مشروب جينجر أيل الخفيف بنكهة الزنجبيل المميزة، مثالي لإنعاش الحلق بعد الوجبة.', 6, 'مشروبات', array['assets/legacy/p11-11.webp']::text[], 37 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'جينجر أيل - Ginger Ale');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'فانتا فراولة - Strawberry Fanta', 'فانتا بنكهة الفراولة الحلوة والمنعشة، لمحبي المشروبات الغازية بالفواكه.', 5, 'مشروبات', array['assets/legacy/p11-13.webp']::text[], 38 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'فانتا فراولة - Strawberry Fanta');

insert into public.products (store_id, name, description, price, section, images, sort)
select id, 'كوكاكولا - Coke', 'مشروب الكوكاكولا الكلاسيكي، بارد ومنعش، الرفيق المثالي لوجبتك.', 5, 'مشروبات', array['assets/legacy/p11-10-1.webp']::text[], 39 from public.stores where slug = 'sushi-crave'
  and not exists (select 1 from public.products p join public.stores s2 on s2.id = p.store_id where s2.slug = 'sushi-crave' and p.name = 'كوكاكولا - Coke');

commit;

-- للتأكد
select s.name, count(p.id) as products from public.stores s left join public.products p on p.store_id = s.id
where s.slug in ('sushi-crave','motcha','dukhon-hajar','glow-tan','cards-play-qs') group by s.name order by 2 desc;
