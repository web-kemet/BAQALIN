/* Static design preview only: swaps language, direction and stylesheet. */
(function () {
  var T = {
    en: { title:'Register', scan:'Find or scan item or receipt', newItem:'New Item', item:'Item', qty:'Qty', price:'Price', disc:'Discount', total:'Total',
      sub:'Subtotal', tax:'Tax', amountDue:'Amount Due', pay:'Payment', cash:'Cash', debit:'Debit', credit:'Credit', tender:'Amount tendered',
      finish:'Complete Sale', suspend:'Suspend', cancel:'Cancel', cdTitle:'Customer Display', items:'Items', unit:'Unit Price', due:'Total Due',
      change:'Change Due', welcome:'Welcome', thanks:'Thank you for your purchase!', live:'LIVE', empty:'There are no Items in the cart.', lang:'Language' },
    tr: { title:'Kasa', scan:'Ürün bul veya okut', newItem:'Yeni Ürün', item:'Ürün', qty:'Adet', price:'Fiyat', disc:'İndirim', total:'Toplam',
      sub:'Ara Toplam', tax:'KDV', amountDue:'Ödenecek Tutar', pay:'Ödeme', cash:'Nakit', debit:'Banka Kartı', credit:'Kredi Kartı', tender:'Alınan tutar',
      finish:'Satışı Tamamla', suspend:'Askıya Al', cancel:'İptal', cdTitle:'Müşteri Ekranı', items:'Ürünler', unit:'Birim Fiyat', due:'Toplam Ödenecek',
      change:'Para Üstü', welcome:'Hoş geldiniz', thanks:'Alışverişiniz için teşekkürler!', live:'CANLI', empty:'Sepette ürün yok.', lang:'Dil' },
    ar: { title:'نقطة البيع', scan:'ابحث عن منتج أو امسح الباركود', newItem:'منتج جديد', item:'المنتج', qty:'الكمية', price:'السعر', disc:'الخصم', total:'الإجمالي',
      sub:'المجموع الفرعي', tax:'الضريبة', amountDue:'المبلغ المستحق', pay:'الدفع', cash:'نقدًا', debit:'بطاقة مدين', credit:'بطاقة ائتمان', tender:'المبلغ المدفوع',
      finish:'إتمام البيع', suspend:'تعليق', cancel:'إلغاء', cdTitle:'شاشة العميل', items:'المنتجات', unit:'سعر الوحدة', due:'إجمالي المستحق',
      change:'الباقي', welcome:'أهلاً بك', thanks:'شكرًا لتسوقكم معنا!', live:'مباشر', empty:'لا توجد منتجات في السلة.', lang:'اللغة' }
  };
  var params = new URLSearchParams(location.search);
  var lang = params.get('lang') || 'en';
  if (!T[lang]) lang = 'en';
  var t = T[lang];
  var rtl = lang === 'ar';
  document.documentElement.lang = rtl ? 'ar' : lang;
  document.documentElement.dir = rtl ? 'rtl' : 'ltr';
  var link = document.getElementById('pos-theme');
  if (link) link.href = rtl ? '../public/css/custom-pos-rtl.css' : '../public/css/custom-pos.css';
  document.querySelectorAll('[data-i18n]').forEach(function (n) {
    var k = n.getAttribute('data-i18n');
    if (t[k] !== undefined) n.textContent = t[k];
  });
  document.querySelectorAll('[data-i18n-ph]').forEach(function (n) {
    var k = n.getAttribute('data-i18n-ph');
    if (t[k] !== undefined) n.setAttribute('placeholder', t[k]);
  });
  document.querySelectorAll('.pos-lang-btn').forEach(function (b) {
    b.classList.toggle('active', b.getAttribute('data-lang') === lang);
    b.href = '?lang=' + b.getAttribute('data-lang') + (location.pathname.indexOf('customer') >= 0 ? '' : '') ;
  });
  var page = location.pathname.indexOf('customer') >= 0 ? 'customer.html' : 'index.html';
  document.querySelectorAll('.pos-lang-btn').forEach(function (b) {
    b.href = page + '?lang=' + b.getAttribute('data-lang');
  });
  document.querySelectorAll('.pv-page-link').forEach(function (a) {
    a.href = a.getAttribute('data-page') + '?lang=' + lang;
  });
})();
