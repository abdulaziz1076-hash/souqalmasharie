-- ============================================================
-- سوق المشاريع · تعبية الإنجليزي للمتاجر الحالية (الجدول اللي اعتمده المدير العام 30 ديسمبر 2026)
-- يتشغل بعد تحديث 59. يعبي الخانات الإنجليزية الفاضية بس، وما يلمس أي نص عربي ولا أي شي كتبه صاحب المتجر. آمن تشغله أكثر من مرة.
-- النتيجة في الآخر: كم خانة مترجمة عند كل متجر، وبعدها كل نص عربي باقي بدون ترجمة.
-- ============================================================
begin;
do $$ begin
  if (select count(*) from information_schema.columns where table_schema = 'public' and table_name in ('stores', 'products') and column_name = 'en') < 2 then raise exception 'شغّل تحديث 59 أول، وبعده هذا الملف. ما تغير شي'; end if;
end $$;
set local lock_timeout = '15s';
lock table public.stores, public.products in share row exclusive mode;

-- نسخة من المتاجر والمنتجات قبل أول تشغيل، ونسخة ثانية نقارن فيها في الآخر
insert into backup.pre (ver, tbl, n, data) select 'endata', 'stores', count(*), coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.stores x on conflict do nothing;
insert into backup.pre (ver, tbl, n, data) select 'endata', 'products', count(*), coalesce(jsonb_agg(to_jsonb(x)), '[]') from public.products x on conflict do nothing;
delete from backup.pre where ver = 'endata-chk';
insert into backup.pre (ver, tbl, n, data)
  select 'endata-chk', 'stores', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(s)), '{}') from public.stores s
  union all select 'endata-chk', 'products', count(*), coalesce(jsonb_object_agg(id::text, to_jsonb(p)), '{}') from public.products p;

-- المقارنة تتجاهل المسافات الزايدة والحروف المخفية بس. أي حرف ثاني يختلف، يتخطاه
create or replace function backup.en_norm(t text) returns text language sql immutable as $$
  select btrim(regexp_replace(regexp_replace(translate(coalesce(t, ''), chr(13) || chr(8206) || chr(8207) || chr(8203) || chr(65279), ''), '[ \t' || chr(160) || ']+', ' ', 'g'), ' ?\n ?', E'\n', 'g'), E' \n') $$;

-- ---------- الجدول المعتمد: s متجر برابطه، p منتج برقمه ----------
create table if not exists backup.en_src (n int primary key, t text not null, k text not null, f text not null, a text not null, e text not null);
alter table backup.en_src enable row level security;
revoke all on backup.en_src from public, anon, authenticated;
delete from backup.en_src;
insert into backup.en_src (n, t, k, f, a, e) values
(1,'s','sushi-crave','name','رغبة السوشي','Sushi Crave'),
(2,'s','sushi-crave','tagline','أطباق يابانية مبتكرة بطابع عصري ونكهات غنية','Creative Japanese dishes with a modern character and rich flavours'),
(3,'s','sushi-crave','about','أطباق يابانية مبتكرة بطابع عصري ونكهات غنية. نهتم بأدق التفاصيل في التحضير، ونستخدم مكونات مختارة بعناية لنقدم تجربة طعام مختلفة تجمع بين الجودة والطعم المميز.','Creative Japanese dishes with a modern character and rich flavours. We pay attention to the finest details in preparation and use carefully selected ingredients to offer a different food experience that combines quality and distinctive taste.'),
(4,'s','motcha','name','موتشا - Motcha','Motcha'),
(5,'s','motcha','tagline','نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.','We offer a truly excellent variety and supply large quantities to cafés.'),
(6,'s','motcha','about','اول براند ماتشا صينية في الامارات، نقدم نوع ممتاز جداً و نوفر كميات كبيرة للكوفيات.','The first Chinese matcha brand in the UAE. We offer a truly excellent variety and supply large quantities to cafés.'),
(7,'s','dukhon-hajar','name','دخون هاجر','Dukhon Hajar'),
(8,'s','dukhon-hajar','tagline','دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة','Dukhon Hajar is an Emirati business specialising in the finest incense and luxury oriental perfumes'),
(9,'s','dukhon-hajar','about','دخون هاجر مشروع إماراتي متخصص في تقديم أجود أنواع البخور والعطور الشرقية الفاخرة. نوفر لعملائنا تشكيلة راقية من دهن العود، البخور المعمول، والعطور التقليدية التي تمزج بين الأصالة والجودة العالية','Dukhon Hajar is an Emirati business specialising in the finest incense and luxury oriental perfumes. We offer our customers a refined selection of oud oil, maamoul incense and traditional perfumes that blend authenticity and high quality'),
(10,'s','glow-tan','name','قلو تان','Glow Tan'),
(11,'s','glow-tan','tagline','نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس','Professional tanning services for natural, safe bronze skin without sun exposure'),
(12,'s','glow-tan','about','نقدم خدمات التان الاحترافية للحصول على بشرة برونزية طبيعية وآمنة بدون التعرض للشمس، باستخدام منتجات عالية الجودة تناسب جميع ألوان البشرة مع نتائج تدوم لفترة طويلة.','We offer professional tanning services for natural, safe bronze skin without sun exposure, using high-quality products that suit all skin colours, with results that last a long time.'),
(13,'s','cards-play-qs','name','ورقة لعب قص','Cards Play UAE'),
(14,'s','cards-play-qs','tagline','أوراق لعب فاخرة - تجربة احترافية في كل لعبة','Premium playing cards - a professional experience in every game'),
(15,'s','cards-play-qs','about','اوراق لعب فاخرة - تجربة احترافية في كل لعبة.','Premium playing cards - a professional experience in every game.'),
(16,'p','534b7a0c-de7f-410e-bb30-94a91692c12c','name','سوب رامن','Ramen Soup'),
(17,'p','534b7a0c-de7f-410e-bb30-94a91692c12c','description','شوربة رامن دافئة ولذيذة، تحتوي على نودلز طازجة في مرق غني ومتبل. وجبة خفيفة ومريحة في أي وقت.

• نودلز طازجة
• مرق غني
• طعم تقليدي','Warm, delicious ramen soup with fresh noodles in a rich, seasoned broth. A light, comforting meal at any time.

• Fresh noodles
• Rich broth
• Traditional taste'),
(18,'p','534b7a0c-de7f-410e-bb30-94a91692c12c','section','أطباق رئيسية','Main dishes'),
(19,'p','ef49b28f-eeea-4767-b94d-5f3d45f7407c','name','تمبورا باك','Tempura Pack'),
(20,'p','ef49b28f-eeea-4767-b94d-5f3d45f7407c','description','باك يجمع بين قطع التيمبورا المقرمشة والصوص الكريمي، مغطى بطبقة من الجبن المحمر. وجبة مشبعة بنكهة مدخنة.

• تيمبورا مقرمش
• صوص كريمي حار/عادي
• جبنة محمرة
• حجم كبير','A pack that combines crispy tempura pieces and creamy sauce, covered with a layer of browned cheese. A filling meal with a smoky flavour.

• Crispy tempura
• Creamy sauce, spicy/regular
• Browned cheese
• Large size'),
(21,'p','ef49b28f-eeea-4767-b94d-5f3d45f7407c','section','أطباق رئيسية','Main dishes'),
(22,'p','a668ff83-77e4-4949-8bef-12398e702844','name','تونة باك','Tuna Pack'),
(23,'p','a668ff83-77e4-4949-8bef-12398e702844','description','باك لذيذ بحشوة التونة الطازجة الممزوجة بالمايونيز والخضروات، مغطاة بطبقة من الجبن الذائب ومخبوزة حتى تصبح ذهبية.

• تونة طازجة
• مايونيز
• خضروات
• جبنة ذائبة','A delicious pack filled with fresh tuna mixed with mayonnaise and vegetables, covered with a layer of melted cheese and baked until golden.

• Fresh tuna
• Mayonnaise
• Vegetables
• Melted cheese'),
(24,'p','a668ff83-77e4-4949-8bef-12398e702844','section','أطباق رئيسية','Main dishes'),
(25,'p','10db2b6a-158e-4e5c-b180-5006d5d39035','name','فيج نودلز','Veg Noodles'),
(26,'p','10db2b6a-158e-4e5c-b180-5006d5d39035','description','نودلز مقلية مع تشكيلة من الخضروات الطازجة والصلصة الآسيوية المميزة. طبق نباتي شهي ومشبع.

• نودلز مقلية
• خضروات طازجة
• صلصة آسيوية
• طبق نباتي','Fried noodles with a selection of fresh vegetables and a distinctive Asian sauce. A tasty, filling vegetarian dish.

• Fried noodles
• Fresh vegetables
• Asian sauce
• Vegetarian dish'),
(27,'p','10db2b6a-158e-4e5c-b180-5006d5d39035','section','أطباق رئيسية','Main dishes'),
(28,'p','ad5e2245-4e26-40e6-88b9-88434f3907ec','name','كريزي كراب باك','Crazy Crab Pack'),
(29,'p','ad5e2245-4e26-40e6-88b9-88434f3907ec','description','باك شهي بحشوة كابوريا طازجة مع صوص كريمي وجبنة ذائبة، يقدم ساخناً مع طبقة مقرمشة. طبق غني ومثالي لمحبي الكابوريا.

• باك كابوريا
• صوص كريمي
• جبنة ذائبة
• طبقة مقرمشة','A tasty pack filled with fresh crab, with creamy sauce and melted cheese, served hot with a crispy layer. A rich dish, ideal for crab lovers.

• Crab pack
• Creamy sauce
• Melted cheese
• Crispy layer'),
(30,'p','ad5e2245-4e26-40e6-88b9-88434f3907ec','section','أطباق رئيسية','Main dishes'),
(31,'p','14f56412-71fd-4f0c-a0e3-1de2b806de9c','name','هاف آند هاف باك','Half & Half Pack'),
(32,'p','14f56412-71fd-4f0c-a0e3-1de2b806de9c','description','أفضل خيار لمحبي التنوع! نصف باك بالتيمبورا الحار/العادي ونصف بكرياب الكابوريا الكريمي، مغطى بالجبن. يجمع بين النكهتين في طبق واحد.

• نصف تيمبورا حار/عادي
• نصف كابوريا
• صوص كريمي
• جبنة ذائبة','The best choice for those who like variety! Half a pack with spicy/regular tempura and half with creamy crab, covered with cheese. Both flavours in one dish.

• Half tempura, spicy/regular
• Half crab
• Creamy sauce
• Melted cheese'),
(33,'p','14f56412-71fd-4f0c-a0e3-1de2b806de9c','section','أطباق رئيسية','Main dishes'),
(34,'p','5889e906-d42e-4499-b478-1c42bba0e99e','name','تشيزي رامن','Cheesy Ramen'),
(35,'p','5889e906-d42e-4499-b478-1c42bba0e99e','description','تجربة فريدة لمحبي الجبن! رامن كريمي غني يقدم مع طبقة من الجبن الذائب، يخلق مزيجاً لا يقاوم بين النكهات الآسيوية والجبن.

• رامن كريمي
• جبن ذائب
• نكهة غنية
• لمحبي الجبن','A unique experience for cheese lovers! Rich, creamy ramen served with a layer of melted cheese, creating an irresistible mix of Asian flavours and cheese.

• Creamy ramen
• Melted cheese
• Rich flavour
• For cheese lovers'),
(36,'p','5889e906-d42e-4499-b478-1c42bba0e99e','section','أطباق رئيسية','Main dishes'),
(37,'p','8a92ec14-9ee4-4506-9ac3-fa0db9292c7e','name','تيمبورا بول','Tempura Bowl'),
(38,'p','8a92ec14-9ee4-4506-9ac3-fa0db9292c7e','description','وعاء مميز يجمع بين الأرز الياباني الطري وشرائح اللحم أو الدجاج مع الخضروات والصلصة الخاصة. وجبة متكاملة ومشبعة.

• أرز ياباني
• شرائح لحم أو دجاج
• خضروات طازجة
• صلصة خاصة
• وجبة متكاملة','A distinctive bowl that combines soft Japanese rice and slices of meat or chicken with vegetables and the special sauce. A complete, filling meal.

• Japanese rice
• Slices of meat or chicken
• Fresh vegetables
• Special sauce
• A complete meal'),
(39,'p','8a92ec14-9ee4-4506-9ac3-fa0db9292c7e','section','أطباق رئيسية','Main dishes'),
(40,'p','3725a69b-16e7-4e8f-9084-2d77318ea785','name','إدامامي حار','Spicy Edamame'),
(41,'p','3725a69b-16e7-4e8f-9084-2d77318ea785','description','فول الصويا الأخضر (الإدامامي) مسلوق ومتبل بخلطة حارة مميزة. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• سبايسي - حار
• مقبلات صحية
• يفتح الشهية','Boiled green soybeans (edamame) seasoned with a distinctive spicy mix. A healthy, delicious starter that whets the appetite.

• Edamame
• Spicy
• Healthy starter
• Whets the appetite'),
(42,'p','3725a69b-16e7-4e8f-9084-2d77318ea785','section','مقبلات','Starters'),
(43,'p','89a71e3c-3e45-4c71-a946-fb11101836d7','name','إدامامي','Edamame'),
(44,'p','89a71e3c-3e45-4c71-a946-fb11101836d7','description','فول الصويا الأخضر (الإدامامي) مسلوق. مقبلات صحية ولذيذة تفتح الشهية.

• إدامامي
• مقبلات صحية
• يفتح الشهية','Boiled green soybeans (edamame). A healthy, delicious starter that whets the appetite.

• Edamame
• Healthy starter
• Whets the appetite'),
(45,'p','89a71e3c-3e45-4c71-a946-fb11101836d7','section','مقبلات','Starters'),
(46,'p','9d6b964d-1b5a-42f0-b5ee-96001a826222','name','سلطة خيار - كبير','Cucumber Salad - Large'),
(47,'p','9d6b964d-1b5a-42f0-b5ee-96001a826222','description','سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم كبير
• طبق جانبي','Sliced cucumber salad with a refreshing, slightly sour sauce. A light side dish served with main meals.

• Fresh cucumber
• Refreshing sauce
• Large size
• Side dish'),
(48,'p','9d6b964d-1b5a-42f0-b5ee-96001a826222','section','مقبلات','Starters'),
(49,'p','97f40450-faed-4dca-8636-0c53cb7fb351','name','سلطة خيار','Cucumber Salad'),
(50,'p','97f40450-faed-4dca-8636-0c53cb7fb351','description','سلطة خيار مقطعة مع صلصة منعشة وحامضة قليلاً. طبق جانبي خفيف يقدم مع الوجبات الرئيسية.

• خيار طازج
• صلصة منعشة
• حجم صغير
• طبق جانبي','Sliced cucumber salad with a refreshing, slightly sour sauce. A light side dish served with main meals.

• Fresh cucumber
• Refreshing sauce
• Small size
• Side dish'),
(51,'p','97f40450-faed-4dca-8636-0c53cb7fb351','section','مقبلات','Starters'),
(52,'p','7ae5d82c-1755-4bcf-b298-745a1fc3f0e1','name','كيكة سوشي','Sushi Cake'),
(53,'p','7ae5d82c-1755-4bcf-b298-745a1fc3f0e1','description','استمتع بتجربة فريدة مع كيكة السوشي، حيث يتم ترتيب طبقات من الأرز الياباني بالخل، وشرائح السمك الطازج، والأفوكادو، والخيار، مع صوص المايونيز الحار وصلصة الصويا. تقدم باردة ومقطعة مثل الكيكة.

• أرز سوشي
• سمك سلمون طازج
• أفوكادو
• خيار
• مايونيز حار
• صلصة صويا
• طحينة سمسم
• أعشاب بحرية','Enjoy a unique experience with the sushi cake: layers of Japanese rice with vinegar, slices of fresh fish, avocado and cucumber, with spicy mayonnaise and soy sauce. Served cold and sliced like a cake.

• Sushi rice
• Fresh salmon
• Avocado
• Cucumber
• Spicy mayonnaise
• Soy sauce
• Sesame tahini
• Seaweed'),
(54,'p','7ae5d82c-1755-4bcf-b298-745a1fc3f0e1','section','حلويات','Sweets'),
(55,'p','b864de96-9e32-4cfa-84a4-142ec69ea885','name','ماتشا','Matcha'),
(56,'p','b864de96-9e32-4cfa-84a4-142ec69ea885','description','ماتشا هو شاي أخضر ياباني ناعم ومطحون، يُخفق مع الماء الساخن حتى يصبح رغويًا. يتميز بنكهته الغنية ومضادات الأكسدة العالية. يقدم باردًا أو ساخنًا حسب الرغبة.

• شاي أخضر ياباني
• غني بمضادات الأكسدة
• يقدم بارد أو ساخن
• قليل السكر
• طعم غني وكريمي','Matcha is a fine, ground Japanese green tea, whisked with hot water until frothy. It has a rich flavour and is high in antioxidants. Served cold or hot, as you like.

• Japanese green tea
• Rich in antioxidants
• Served cold or hot
• Low in sugar
• Rich, creamy taste'),
(57,'p','b864de96-9e32-4cfa-84a4-142ec69ea885','section','مشروبات','Drinks'),
(58,'p','e21b63b2-925a-4e9e-a7aa-01e3b79d00c5','name','ماتشا الفراولة','Strawberry Matcha'),
(59,'p','e21b63b2-925a-4e9e-a7aa-01e3b79d00c5','description','مزيج منعش وخفيف يجمع بين جودة الماتشا وحلاوة الفراولة الطبيعية. تتركز الماتشا بلونها الأخضر العشبي المركز فوق طبقة من الفراولة، مما يوفر طاقة طبيعية ونكهة قوية.

• الماتشا: درجة ممتازة، بلون أخضر عشبي داكن وقوام صافي.
• الفراولة: طبقة سفلية كثيفة من الفراولة الطبيعية.
• سعرات حرارية: منخفضة مقارنة بماتشا الحليب.','A refreshing, light blend that combines the quality of matcha with the natural sweetness of strawberry. The matcha, with its deep grassy green colour, sits on top of a layer of strawberry, giving natural energy and a strong flavour.

• Matcha: excellent grade, with a dark grassy green colour and a clear texture.
• Strawberry: a thick bottom layer of natural strawberry.
• Calories: low compared with milk matcha.'),
(60,'p','e21b63b2-925a-4e9e-a7aa-01e3b79d00c5','section','مشروبات','Drinks'),
(61,'p','acb3e368-e37a-4dff-9835-9777683d21e3','name','سبرايت - Sprite','Sprite'),
(62,'p','acb3e368-e37a-4dff-9835-9777683d21e3','description','سبرايت المنعش بطعم الليمون الحامض والبارد، الخيار الأمثل ليوم دافئ.','Refreshing Sprite with a cold, sour lemon taste, the best choice for a warm day.'),
(63,'p','acb3e368-e37a-4dff-9835-9777683d21e3','section','مشروبات','Drinks'),
(64,'p','97a96ab0-c923-4b37-a177-6cb6b30e4114','name','جينجر أيل - Ginger Ale','Ginger Ale'),
(65,'p','97a96ab0-c923-4b37-a177-6cb6b30e4114','description','مشروب جينجر أيل الخفيف بنكهة الزنجبيل المميزة، مثالي لإنعاش الحلق بعد الوجبة.','Light ginger ale with a distinctive ginger flavour, ideal for refreshing the throat after a meal.'),
(66,'p','97a96ab0-c923-4b37-a177-6cb6b30e4114','section','مشروبات','Drinks'),
(67,'p','9cb2614b-c156-44ea-8e30-b0fe538f6fad','name','فانتا فراولة - Strawberry Fanta','Strawberry Fanta'),
(68,'p','9cb2614b-c156-44ea-8e30-b0fe538f6fad','description','فانتا بنكهة الفراولة الحلوة والمنعشة، لمحبي المشروبات الغازية بالفواكه.','Fanta with a sweet, refreshing strawberry flavour, for those who like fruity fizzy drinks.'),
(69,'p','9cb2614b-c156-44ea-8e30-b0fe538f6fad','section','مشروبات','Drinks'),
(70,'p','009596c5-2953-443d-b662-562b7934509f','name','كوكاكولا - Coke','Coke'),
(71,'p','009596c5-2953-443d-b662-562b7934509f','description','مشروب الكوكاكولا الكلاسيكي، بارد ومنعش، الرفيق المثالي لوجبتك.','The classic Coca-Cola drink, cold and refreshing, the ideal companion for your meal.'),
(72,'p','009596c5-2953-443d-b662-562b7934509f','section','مشروبات','Drinks'),
(73,'p','61e84bb9-6884-4ff5-b74f-51af74089121','name','ماتشا 5 جم','Matcha 5 g'),
(74,'p','61e84bb9-6884-4ff5-b74f-51af74089121','description','مسحوق ماتشا عضوي من الدرجة 6A ذو لون نابض بالحياة، ومذاق ناعم، ورائحة تشبه الشوكولاتة البيضاء، وطاقة طبيعية لمنحك دفعة هادئة ومتوازنة.

• خالي من المواد المضافة
• مثالي للمبتدئين والخبراء
• يمكن استخدامه في وصفات الحلويات والمشروبات
• عبوة عملية مناسبة للسفر','Organic 6A grade matcha powder with a vibrant colour, a smooth taste, an aroma like white chocolate, and natural energy to give you a calm, balanced boost.

• Free from additives
• Ideal for beginners and experts
• Can be used in dessert and drink recipes
• Practical pack, suitable for travel'),
(75,'p','61e84bb9-6884-4ff5-b74f-51af74089121','section','مشروبات','Drinks'),
(76,'p','753e6520-b44c-4d56-97b9-4ffabc681d7e','name','ماتشا','Matcha'),
(77,'p','753e6520-b44c-4d56-97b9-4ffabc681d7e','description','تجربة النكهة والجودة الصينية الأصيلة مع ماتشا الدرجة الاحتفالية العضوية، يتم حصد أوراق الشاي بعناية من الظل للحفاظ على اللون الأخضر الزمردي والمذاق الغني والقوام الكريمي.

• الوزن: 50 جرام (تكفي لتحضير 25-30 كوب)
• الجودة: عضوية 100%، خالية من الإضافات والمواد الحافظة.
• النكهة: تمتاز بحلاوة طبيعية خفيفة وبدون مرارة تماماً.','An authentic Chinese flavour and quality experience with organic ceremonial grade matcha. The tea leaves are carefully harvested from the shade to preserve the emerald green colour, rich taste and creamy texture.

• Weight: 50 g (enough to make 25-30 cups)
• Quality: 100% organic, free from additives and preservatives.
• Flavour: a light natural sweetness with no bitterness at all.'),
(78,'p','753e6520-b44c-4d56-97b9-4ffabc681d7e','section','مشروبات','Drinks'),
(79,'p','d4281c9d-0ee6-44b9-870c-ff47457f6d91','name','ملعقة ماتشا','Matcha Spoon'),
(80,'p','d4281c9d-0ee6-44b9-870c-ff47457f6d91','description','ملعقة ماتشا حديد مقاوم للصدأ بلونين ذهبي و فضي','Stainless steel matcha spoon in two colours, gold and silver'),
(81,'p','d4281c9d-0ee6-44b9-870c-ff47457f6d91','section','أدوات','Tools'),
(82,'p','96454ea6-588d-45c5-95c7-d746e8b2cbad','name','كوب ماتشا','Matcha Cup'),
(83,'p','96454ea6-588d-45c5-95c7-d746e8b2cbad','description','كوب ماتشا مميز

• تصميم مريح وأنيق: الشكل المتموج يوفر راحة أثناء الإمساك به ويمنع انزلاقه.
• زجاج بوروسيليكات متين وآمن غذائياً، لا يمتص الروائح أو النكهات.
• يتحمل المشروبات الساخنة والباردة دون أن يتصدع.
• هدية مميزة وأنيقة لعشاق الماتشا.','A distinctive matcha cup

• Comfortable, elegant design: the wavy shape is comfortable to hold and stops it from slipping.
• Durable, food-safe borosilicate glass that doesn’t absorb smells or flavours.
• Withstands hot and cold drinks without cracking.
• A special, elegant gift for matcha lovers.'),
(84,'p','96454ea6-588d-45c5-95c7-d746e8b2cbad','section','أدوات','Tools'),
(85,'p','230be128-514d-44c6-b529-c219008a7189','name','عدة ماتشا','Matcha Set'),
(86,'p','230be128-514d-44c6-b529-c219008a7189','description','عدة الماتشا المتكاملة تجربة النكهة والجودة الصينية الأصيلة، لتحضير كوب مثالي من الماتشا في منزلك، صممت مجموعتنا بعناية فائقة لتأخذك في رحلة تبدأ من لحظة فتح العلبة وحتى آخر رشفة.','The complete matcha set: an authentic Chinese flavour and quality experience for making a perfect cup of matcha at home. Our set was designed with great care to take you on a journey from the moment you open the box to the last sip.'),
(87,'p','230be128-514d-44c6-b529-c219008a7189','section','أدوات','Tools'),
(88,'p','9e996374-6ff3-4c3c-a6a1-05f0c39da3e5','name','دخون شوق','Dukhon Shouq'),
(89,'p','9e996374-6ff3-4c3c-a6a1-05f0c39da3e5','description','دخون شوق هو بخور تقليدي مميز يجمع بين العود والعنبر ليمنحك تجربة عطرية غنية. مصنوع بعناية من أجود المكونات الطبيعية، ليدوم طويلاً وينشر أجواء من الفخامة والدفء في المكان.

• بخور عربي فاخر
• مزيج العود والعنبر
• رائحة دافئة وجذابة
• يدوم طويلاً
• مكونات طبيعية 100%','Dukhon Shouq is a distinctive traditional incense that combines oud and amber to give you a rich fragrance experience. Carefully made from the finest natural ingredients to last long and spread an atmosphere of luxury and warmth.

• Luxury Arabian incense
• A blend of oud and amber
• A warm, attractive scent
• Long-lasting
• 100% natural ingredients'),
(90,'p','9e996374-6ff3-4c3c-a6a1-05f0c39da3e5','section','بخور','Incense'),
(91,'p','cdc23f77-6e4c-4769-a85d-5830cd86cde7','name','دخون ميره','Dukhon Meera'),
(92,'p','cdc23f77-6e4c-4769-a85d-5830cd86cde7','description','دخون ميره يجمع بين نفحات العود والورد ليمنحك تجربة عطرية راقية. يتميز بتركيز عالٍ يدوم طويلاً، ويضفي لمسة من الأناقة على المجالس.

• بخور فاخر
• مزيج العود والورد
• رائحة زكية
• تركيز عالٍ
• يدوم طويلاً','Dukhon Meera combines notes of oud and rose to give you a refined fragrance experience. It has a high, long-lasting concentration and adds a touch of elegance to the majlis.

• Luxury incense
• A blend of oud and rose
• A pleasant scent
• High concentration
• Long-lasting'),
(93,'p','cdc23f77-6e4c-4769-a85d-5830cd86cde7','section','بخور','Incense'),
(94,'p','8438797f-0a74-40d3-8351-5b4f3e83d912','name','دخون العنود','Dukhon Al Anoud'),
(95,'p','8438797f-0a74-40d3-8351-5b4f3e83d912','description','دخون العنود هو بخور عربي أصيل يعبق برائحة العود والعنبر والمسك. يمنح المكان جوًا من الدفء والروحانية، مثالي للمناسبات الخاصة والاسترخاء.

• بخور عربي أصيل
• مزيج العود والعنبر والمسك
• رائحة شرقية
• يدوم طويلاً
• مناسب للمجالس','Dukhon Al Anoud is an authentic Arabian incense, rich with the scent of oud, amber and musk. It gives the place an atmosphere of warmth and spirituality, ideal for special occasions and relaxation.

• Authentic Arabian incense
• A blend of oud, amber and musk
• An oriental scent
• Long-lasting
• Suitable for the majlis'),
(96,'p','8438797f-0a74-40d3-8351-5b4f3e83d912','section','بخور','Incense'),
(97,'p','28ed6dd0-6104-4c4b-9a96-9465e355c12d','name','دخون العين','Dukhon Al Ain'),
(98,'p','28ed6dd0-6104-4c4b-9a96-9465e355c12d','description','دخون العين يجمع بين العود الفاخر ولمسات من الزعفران والعنبر ليقدم تجربة عطرية فريدة تعبق بالأصالة. مثالي لإضفاء أجواء تراثية عربية.

• بخور فاخر
• مزيج العود والزعفران والعنبر
• رائحة تراثية
• يدوم طويلاً
• إطلالة عربية أصيلة','Dukhon Al Ain combines luxury oud with touches of saffron and amber to offer a unique fragrance experience full of authenticity. Ideal for creating a traditional Arabian atmosphere.

• Luxury incense
• A blend of oud, saffron and amber
• A traditional scent
• Long-lasting
• An authentic Arabian look'),
(99,'p','28ed6dd0-6104-4c4b-9a96-9465e355c12d','section','بخور','Incense'),
(100,'p','2e2d38b0-bbdb-4915-af57-86e132edd4de','name','دخون سوسن','Dukhon Sawsan'),
(101,'p','2e2d38b0-bbdb-4915-af57-86e132edd4de','description','دخون سوسن يمزج بين العود الدافئ وزهور الياسمين ليمنحك رائحة منعشة وجذابة. مناسب للاستخدام اليومي ولمن يحب العطور الخفيفة.

• بخور ناعم
• مزيج العود والياسمين
• رائحة منعشة
• مناسب للاستخدام اليومي
• عطر خفيف وجذاب','Dukhon Sawsan blends warm oud with jasmine flowers to give you a refreshing, attractive scent. Suitable for daily use and for those who like light perfumes.

• Soft incense
• A blend of oud and jasmine
• A refreshing scent
• Suitable for daily use
• A light, attractive fragrance'),
(102,'p','2e2d38b0-bbdb-4915-af57-86e132edd4de','section','بخور','Incense'),
(103,'p','8e02820e-8699-4f05-93d4-bdd542a8193c','name','دخون مارية','Dukhon Maria'),
(104,'p','8e02820e-8699-4f05-93d4-bdd542a8193c','description','دخون مارية هو بخور مميز يجمع بين العود الهندي والعنبر الفاخر ليمنحك تجربة عطرية غامرة. يدوم طويلاً وينشر الفخامة في المكان.

• بخور فاخر
• عود هندي وعنبر
• رائحة غامرة
• يدوم طويلاً
• فخامة عالية','Dukhon Maria is a distinctive incense that combines Indian oud and luxury amber to give you an immersive fragrance experience. It lasts long and spreads luxury through the place.

• Luxury incense
• Indian oud and amber
• An immersive scent
• Long-lasting
• High luxury'),
(105,'p','8e02820e-8699-4f05-93d4-bdd542a8193c','section','بخور','Incense'),
(106,'p','9931eb49-042d-41e3-8f60-79af6f6bc820','name','عود شمس المعطر','Oud Shams, Scented'),
(107,'p','9931eb49-042d-41e3-8f60-79af6f6bc820','description','عود شمس المعطر هو عود طبيعي ممتاز يتميز برائحة خشبية عميقة مع لمسات حلوة. يحضر بعناية فائقة ليمنحك تجربة عطرية أصيلة تعبق بالفخامة.

• عود طبيعي فاخر
• رائحة خشبية دافئة
• يدوم طويلاً
• مناسب للمناسبات
• فخامة وأصالة','Oud Shams, Scented is an excellent natural oud with a deep woody scent and sweet touches. It is prepared with great care to give you an authentic fragrance experience full of luxury.

• Luxury natural oud
• A warm woody scent
• Long-lasting
• Suitable for occasions
• Luxury and authenticity'),
(108,'p','9931eb49-042d-41e3-8f60-79af6f6bc820','section','عود','Oud'),
(109,'p','3c7ec2f8-f00e-4d16-8a37-0f5d08578515','name','عود الشيخ محمد','Oud Al Sheikh Mohammed'),
(110,'p','3c7ec2f8-f00e-4d16-8a37-0f5d08578515','description','عود الشيخ محمد هو عود طبيعي من أجود الأنواع، يتميز برائحة خشبية نقية وقوية. يعبق المكان بأجواء أصيلة تليق بالمجالس الراقية.

• عود طبيعي فاخر
• رائحة خشبية نقية
• قوي ويدوم طويلاً
• مناسب للمجالس الراقية
• أصالة عربية','Oud Al Sheikh Mohammed is a natural oud of the finest kind, with a pure, strong woody scent. It fills the place with an authentic atmosphere worthy of a refined majlis.

• Luxury natural oud
• A pure woody scent
• Strong and long-lasting
• Suitable for a refined majlis
• Arabian authenticity'),
(111,'p','3c7ec2f8-f00e-4d16-8a37-0f5d08578515','section','عود','Oud'),
(112,'p','e04be9ad-ac66-4b21-b788-6f037de680b3','name','عود سيف الامارات','Oud Saif Al Emarat'),
(113,'p','e04be9ad-ac66-4b21-b788-6f037de680b3','description','عود سيف الامارات هو عود طبيعي يجمع بين الفخامة والقوة، برائحة خشبية غنية تعكس روح الأصالة الإماراتية. مثالي للمناسبات الوطنية والخاصة.

• عود إماراتي فاخر
• رائحة خشبية غنية
• قوي وفخم
• يدوم طويلاً
• روح الأصالة','Oud Saif Al Emarat is a natural oud that combines luxury and strength, with a rich woody scent that reflects the spirit of Emirati authenticity. Ideal for national and special occasions.

• Luxury Emirati oud
• A rich woody scent
• Strong and luxurious
• Long-lasting
• The spirit of authenticity'),
(114,'p','e04be9ad-ac66-4b21-b788-6f037de680b3','section','عود','Oud'),
(115,'p','42aeb8e0-d60b-4847-bc8a-d42bc5c15094','name','عود الشيخ منصور','Oud Al Sheikh Mansour'),
(116,'p','42aeb8e0-d60b-4847-bc8a-d42bc5c15094','description','عود الشيخ منصور يتميز برائحة خشبية ناعمة مع لمسات من العنبر، ليمنحك تجربة عطرية هادئة ومريحة. مناسب للاسترخاء والتأمل.

• عود فاخر
• رائحة خشبية ناعمة
• لمسات عنبر
• يدوم طويلاً
• مناسب للاسترخاء','Oud Al Sheikh Mansour has a soft woody scent with touches of amber, to give you a calm, comforting fragrance experience. Suitable for relaxation and meditation.

• Luxury oud
• A soft woody scent
• Touches of amber
• Long-lasting
• Suitable for relaxation'),
(117,'p','42aeb8e0-d60b-4847-bc8a-d42bc5c15094','section','عود','Oud'),
(118,'p','c2a3f3c7-0282-49d2-8bd8-308b5617149a','name','لبان الصفوة المعطر','Al Safwa Scented Frankincense'),
(119,'p','c2a3f3c7-0282-49d2-8bd8-308b5617149a','description','لبان الصفوة المعطر هو أجود أنواع اللبان العماني المضاف إليه عطور العود الفاخرة، ليمنحك تجربة تبخير فريدة. ينعش المكان ويهدئ النفس.

• لبان عماني فاخر
• معطر بروائح العود
• ينعش المكان
• يهدئ النفس
• جودة عالية','Al Safwa Scented Frankincense is the finest Omani frankincense with added luxury oud perfumes, to give you a unique incense-burning experience. It refreshes the place and calms the soul.

• Luxury Omani frankincense
• Scented with oud fragrances
• Refreshes the place
• Calms the soul
• High quality'),
(120,'p','c2a3f3c7-0282-49d2-8bd8-308b5617149a','section','لبان','Frankincense'),
(121,'p','4453c0cb-7c76-4eb3-8aae-dea3ba9828d4','name','لبان بالعود المعطر','Scented Frankincense with Oud'),
(122,'p','4453c0cb-7c76-4eb3-8aae-dea3ba9828d4','description','لبان بالعود المعطر يجمع بين نقاء اللبان العماني ودهن العود الفاخر، ليمنحك رائحة مميزة تجمع بين العطور الشرقية الأصيلة. مثالي للتبخير اليومي.

• لبان عماني طبيعي
• ممزوج بدهن العود
• رائحة شرقية أصيلة
• مناسب للاستخدام اليومي
• ينعش الأجواء','Scented Frankincense with Oud combines the purity of Omani frankincense with luxury oud oil, to give you a distinctive scent that brings together authentic oriental perfumes. Ideal for daily incense burning.

• Natural Omani frankincense
• Blended with oud oil
• An authentic oriental scent
• Suitable for daily use
• Refreshes the atmosphere'),
(123,'p','4453c0cb-7c76-4eb3-8aae-dea3ba9828d4','section','لبان','Frankincense'),
(124,'p','f64e13e6-d5d8-4e2f-8fff-bba5066cf4f2','name','باقة المحبة المصغرة','Mini Love Set'),
(125,'p','f64e13e6-d5d8-4e2f-8fff-bba5066cf4f2','description','للهدايا وللي يحبون ينوعون','For gifts and for those who like variety'),
(126,'p','f64e13e6-d5d8-4e2f-8fff-bba5066cf4f2','section','عروض','Offers'),
(127,'p','b77c5df1-c6a6-449f-8f20-115cce281597','name','الدلع ما يليق إلا فيكم','Pampering Suits Only You'),
(128,'p','b77c5df1-c6a6-449f-8f20-115cce281597','description','هدية مدخن مع كل طلب - حتى نفاذ الكمية','A gift incense burner with every order - while stocks last'),
(129,'p','b77c5df1-c6a6-449f-8f20-115cce281597','section','عروض','Offers'),
(130,'p','fbef630b-fba2-4ddf-a24f-b3ecedafff6d','name','قلو تان','Glow Tan'),
(131,'p','fbef630b-fba2-4ddf-a24f-b3ecedafff6d','description','جلسة تان احترافية تمنحك لون برونزي متناسق وطبيعي باستخدام منتجات آمنة تدوم نتائجها لعدة أيام، مثالية للمناسبات والإطلالات اليومية.

• نتيجة طبيعية
• مناسب لجميع البشرة
• يدوم 5-10 أيام','A professional tanning session that gives you an even, natural bronze colour using safe products. Results last for several days, ideal for occasions and everyday looks.

• Natural result
• Suitable for all skin
• Lasts 5-10 days'),
(132,'p','076d9cba-010a-45b9-a5d1-23361ee57035','name','ورقة لعب قص','Qas Playing Cards'),
(133,'p','076d9cba-010a-45b9-a5d1-23361ee57035','description','بطاقات لعب احترافية فاخرة مصنوعة من أجود أنواع الورق المقوى، مقاومة للثني والتمزق. مناسبة للمحترفين والهواة على حد سواء. تصميم كلاسيكي أنيق مع لمسات عصرية. تأتي في علبة هدايا فاخرة.

• مكونة من 52 بطاقة + 2 بطاقة جوكر
• ورق فاخر مقاوم للماء
• تغليف جيد
• جودة عالية','Premium professional playing cards made from the finest cardstock, resistant to bending and tearing. Suitable for professionals and amateurs alike. An elegant classic design with modern touches. Comes in a premium gift box.

• 52 cards + 2 jokers
• Premium water-resistant paper
• Good packaging
• High quality'),
(134,'p','076d9cba-010a-45b9-a5d1-23361ee57035','ingredients','الورق المقوى','Cardstock');

-- ---------- التعبية: الخانة الإنجليزية فاضية، والعربي نفس الجدول ----------
select set_config('souq.sys', 'on', true);
with m as (
  select s.id, r.f, r.e from public.stores s join backup.en_src r on r.t = 's' and (r.k = s.slug or exists (select 1 from public.store_slugs o where o.slug = r.k and o.store_id = s.id))
  where s.status <> 'deleted' and backup.en_norm(to_jsonb(s)->>r.f) = backup.en_norm(r.a)
    and coalesce(trim(case when r.f in ('name', 'tagline') then to_jsonb(s)->>(r.f || '_en') else s.en->>r.f end), '') = ''),
g as (select id, max(e) filter (where f = 'name') nm, max(e) filter (where f = 'tagline') tg, coalesce(jsonb_object_agg(f, e) filter (where f not in ('name', 'tagline')), '{}') en from m group by id)
update public.stores s set name_en = coalesce(g.nm, s.name_en), tagline_en = coalesce(g.tg, s.tagline_en), en = s.en || g.en from g where g.id = s.id;
with m as (
  select p.id, r.f, r.e from public.products p join backup.en_src r on r.t = 'p' and r.k = p.id::text
  where backup.en_norm(to_jsonb(p)->>r.f) = backup.en_norm(r.a)
    and coalesce(trim(case when r.f in ('name', 'description') then to_jsonb(p)->>(r.f || '_en') else p.en->>r.f end), '') = ''),
g as (select id, max(e) filter (where f = 'name') nm, max(e) filter (where f = 'description') ds, coalesce(jsonb_object_agg(f, e) filter (where f not in ('name', 'description')), '{}') en from m group by id)
update public.products p set name_en = coalesce(g.nm, p.name_en), description_en = coalesce(g.ds, p.description_en), en = p.en || g.en from g where g.id = p.id;
select set_config('souq.sys', '', true);

-- ---------- الفحص: أي خانة ثانية تغيرت، أو نص إنجليزي كان مكتوب وتغير، يلغي كل شي ----------
do $$ declare bad int; begin
  select count(*) into bad from (
    select 'stores' tbl, id::text id, to_jsonb(s) j from public.stores s union all select 'products', id::text, to_jsonb(p) from public.products p) a
  full join (select b.tbl, e.key id, e.value j from backup.pre b cross join lateral jsonb_each(b.data) e where b.ver = 'endata-chk') c using (tbl, id)
  where (a.j - array['name_en','tagline_en','description_en','en','updated_at']) is distinct from (c.j - array['name_en','tagline_en','description_en','en','updated_at'])
     or exists (select 1 from unnest(array['name_en','tagline_en','description_en']) k where coalesce(trim(c.j->>k), '') <> '' and a.j->>k is distinct from c.j->>k)
     or exists (select 1 from jsonb_each(c.j->'en') k where a.j->'en'->k.key is distinct from k.value);
  if bad > 0 then raise exception 'وقفنا وما تغير شي: % سجل تغير فيه شي ثاني. أرسل هالرسالة لمهندس البرمجيات', bad; end if;
  delete from backup.pre where ver = 'endata-chk';
end $$;
commit;

-- ---------- النتيجة ----------
with lbl(f, ar) as (values ('name','الاسم'),('tagline','الوصف القصير'),('about','النبذة'),('area','المنطقة'),('notice','رسالة العملاء'),('prep_time','مدة التجهيز'),('pickup_note','ملاحظة الاستلام'),
  ('delivery_note','ملاحظة التوصيل'),('pay_note','ملاحظة الدفع'),('deposit_note','العربون'),('return_terms','شروط الإرجاع'),('policy_cancel','سياسة الإلغاء'),('policy_return','إذا وصل تالف'),
  ('co','شركة التوصيل'),('note','وصف المكان'),('description','الوصف'),('section','القسم'),('ingredients','المكونات'),('opt','الخيارات')),
x as (   -- كل نص عربي يكتبه المتجر، ومقابله الإنجليزي
  select s.id sid, 's' t, s.slug k, null::text pn, l.f, to_jsonb(s)->>l.f a, case when l.f in ('name', 'tagline') then to_jsonb(s)->>(l.f || '_en') else s.en->>l.f end e
    from public.stores s join lbl l on l.f in ('name','tagline','about','area','notice','prep_time','pickup_note','delivery_note','pay_note','deposit_note','return_terms','policy_cancel','policy_return')
  union all select s.id, 's', s.slug, null, 'co', c.co, s.en->'co'->>c.co from public.stores s cross join lateral (select distinct v.value->>'co' co from jsonb_each(case when jsonb_typeof(s.delivery_plan) = 'object' then s.delivery_plan else '{}' end) v where jsonb_typeof(v.value) = 'object') c
  union all select s.id, 's', s.slug, null, 'note', o.note, o.note_en from public.store_locations o join public.stores s on s.id = o.store_id
  union all select p.store_id, 'p', p.id::text, p.name, l.f, to_jsonb(p)->>l.f, case when l.f in ('name', 'description') then to_jsonb(p)->>(l.f || '_en') else p.en->>l.f end
    from public.products p join lbl l on l.f in ('name','description','section','ingredients')
  union all select p.store_id, 'p', p.id::text, p.name, 'opt', o.w, p.en->'opts'->>o.w from public.products p
    cross join lateral (select distinct w from jsonb_array_elements(case when jsonb_typeof(p.option_groups) = 'array' then p.option_groups else '[]' end) g cross join lateral (select g->>'n' w union all select jsonb_array_elements_text(g->'v')) z) o),
y as (select x.*, coalesce(trim(x.e), '') <> '' done, r.n is not null in_src from x left join backup.en_src r on r.t = x.t and r.k = x.k and r.f = x.f where x.a ~ '[ء-ي]'),
old as (   -- كم خانة إنجليزي كانت مكتوبة قبل أول تشغيل
  select sid, sum(c) c from (
    select (j->>'id')::bigint sid, (coalesce(j->>'name_en', '') <> '')::int + (coalesce(j->>'tagline_en', '') <> '')::int + (coalesce(j->'en'->>'about', '') <> '')::int c from backup.pre b cross join lateral jsonb_array_elements(b.data) j where b.ver = 'endata' and b.tbl = 'stores'
    union all select (j->>'store_id')::bigint, (coalesce(j->>'name_en', '') <> '')::int + (coalesce(j->>'description_en', '') <> '')::int + (coalesce(j->'en'->>'section', '') <> '')::int + (coalesce(j->'en'->>'ingredients', '') <> '')::int from backup.pre b cross join lateral jsonb_array_elements(b.data) j where b.ver = 'endata' and b.tbl = 'products') q group by sid),
now_ as (select sid, sum(c) c from (
    select s.id sid, (coalesce(s.name_en, '') <> '')::int + (coalesce(s.tagline_en, '') <> '')::int + (coalesce(s.en->>'about', '') <> '')::int c from public.stores s
    union all select p.store_id, (coalesce(p.name_en, '') <> '')::int + (coalesce(p.description_en, '') <> '')::int + (coalesce(p.en->>'section', '') <> '')::int + (coalesce(p.en->>'ingredients', '') <> '')::int from public.products p) q group by sid),
res as (
  select 1 o, s.id sid, 'خانات تعبت: ' || (coalesce(n.c, 0) - coalesce(o.c, 0)) r, null::text pn, null::text f, case when z.c > 0 then 'نصوص عربية باقية: ' || z.c || ' (تحت)' else 'كل شي مترجم ✓' end a, null::text k
    from public.stores s left join now_ n on n.sid = s.id left join old o on o.sid = s.id cross join lateral (select count(*) c from y where y.sid = s.id and not y.done) z where s.status <> 'deleted'
  union all select 2, y.sid, case when y.in_src then 'تخطيناه: العربي تغير عن الجدول' else 'ما له ترجمة' end, y.pn, l.ar, y.a, case when y.t = 'p' then y.k end from y join lbl l using (f) join public.stores s on s.id = y.sid and s.status <> 'deleted' where not y.done
  union all select 3, null, 'في الجدول ومب موجود في الموقع', null, null, r.a, r.k from backup.en_src r where r.f = 'name' and not exists (select 1 from x where x.t = r.t and x.k = r.k)
    and not (r.t = 's' and exists (select 1 from public.store_slugs o where o.slug = r.k)))
select s.name as "المتجر", res.r as "النتيجة", res.pn as "المنتج", res.f as "الخانة", res.a as "النص العربي", res.k as "رقم المنتج"
from res left join public.stores s on s.id = res.sid order by res.o, res.sid, res.r desc, res.pn, res.f;
