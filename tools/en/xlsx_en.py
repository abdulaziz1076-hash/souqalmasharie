"""نموذج المنتجات بالإنجليزي من النموذج العربي"""
import openpyxl,os,sys
D=os.path.join(sys.argv[1] if len(sys.argv)>1 else os.path.join(os.path.dirname(__file__),'../../site'),'assets/templates/')
w=openpyxl.load_workbook(D+'products.xlsx'); a,b=w.worksheets
T={'الاسم *':'Name *','السعر (درهم) *':'Price (AED) *','السعر قبل الخصم':'Price before discount','الوصف':'Description','القسم':'Section','المكونات أو الخامات':'Ingredients or materials','مسببات الحساسية':'Allergens','الكمية المتوفرة':'Quantity in stock','أيام التجهيز':'Preparation days','الخيار 1':'Option 1','اختيارات الخيار 1':'Option 1 choices','الخيار 2':'Option 2','اختيارات الخيار 2':'Option 2 choices',
'كيكة شوكولاتة':'Chocolate cake','كيكة شوكولاتة بلجيكية طرية، تكفي 8 أشخاص، تنحفظ في الثلاجة يومين':'Soft Belgian chocolate cake, serves 8, keeps two days in the fridge','كيك':'Cakes','طحين، كاكاو، زبدة، بيض، سكر':'Flour, cocoa, butter, eggs, sugar','حليب، قمح، بيض':'Milk, wheat, egg','الحجم':'Size','صغير، وسط، كبير':'Small, medium, large','دهن عود ملكي':'Royal oud oil','دهن عود ثابت وفواح، 12 مل، مناسب للمناسبات':'Long-lasting, rich oud oil, 12 ml, good for special occasions','دهن عود':'Oud oil','دهن عود كمبودي':'Cambodian oud oil','6 مل، 12 مل':'6 ml, 12 ml'}
for r in a.iter_rows():
    for c in r:
        if isinstance(c.value,str): c.value=T[c.value]
        if c.alignment and c.alignment.horizontal=='right': c.alignment=c.alignment.copy(horizontal='left')
G=['How to fill in the products file (Souq Almasharie)',None,'1. Write each product on its own row in the “Products” sheet. The two yellow rows are examples: delete them or write over them.','2. Required: name and price. The rest is optional, but the more you fill in, the clearer the product is to customers.','3. Description: 20 characters or more (size, how many people it serves, how to store it…).','4. Ingredients: required to publish food, perfume and care products. For handmade products, write the materials.','5. Allergens (for food): nuts, milk, wheat, egg, sesame, seafood, soy. Separate them with commas.','6. Quantity in stock: empty = no limit. Preparation days: 0 = ready today.','7. Options: for example Option 1 = Size, and its choices = Small, medium, large (separated by commas).','8. Save the file and upload it from the store dashboard › Products › “Upload from Excel”. You see the products before they are added.','9. Products are added as draft. Add a photo to each one and turn on “Available to order”, and customers will see it.','10. A product whose name is already in your store is not added again. The limit is 200 products per file.']
for i,(r,v) in enumerate(zip(b.iter_rows(max_col=1),G)):
    r[0].value=v
    if r[0].alignment and r[0].alignment.horizontal=='right': r[0].alignment=r[0].alignment.copy(horizontal='left')
E=['The price must be a number above zero','Preparation days from 0 to 30','The quantity must be a whole number']
for d,e in zip(a.data_validations.dataValidation,E): d.error=e
a.title='Products'; b.title='How to fill it in'
for s in (a,b): s.sheet_view.rightToLeft=False
w.save(D+'products-en.xlsx')
