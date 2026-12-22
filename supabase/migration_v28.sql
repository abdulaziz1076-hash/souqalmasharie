-- =====================================================================
-- سوق المشاريع v2.8: تصنيف "أدوات ومستلزمات" للمنتجات غير الغذائية (آمن تعيده)
-- =====================================================================
insert into public.categories (slug, name, sort) values ('tools', 'أدوات ومستلزمات', 13)
on conflict (slug) do update set name = excluded.name;

-- أدوات موتشا (كوب، ملعقة، عدة) مو مشروبات: ما يطلع عليها تنبيه المكونات والحساسية
update public.products p set category = 'tools'
from public.stores s
where s.id = p.store_id and s.slug = 'motcha' and p.section = 'أدوات' and p.category is distinct from 'tools';

notify pgrst, 'reload schema';
select p.name, p.section, p.category from public.products p join public.stores s on s.id = p.store_id where s.slug = 'motcha' order by p.section;
