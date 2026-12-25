// Models for the WooCommerce Store API (wc/store/v1) responses.
// Prices from the Store API are strings in minor units (paise), so "129900"
// with currency_minor_unit 2 means ₹1,299.00.

double _money(dynamic raw, int minor) {
  if (raw == null || raw == '') return 0;
  final v = double.tryParse(raw.toString()) ?? 0;
  return v / _pow10(minor);
}

int _pow10(int n) {
  var r = 1;
  for (var i = 0; i < n; i++) {
    r *= 10;
  }
  return r;
}

String stripHtml(String? html) {
  if (html == null) return '';
  var s = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</(p|li|h\d|div)>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  const entities = {
    '&amp;': '&',
    '&nbsp;': ' ',
    '&quot;': '"',
    '&#039;': "'",
    '&#8217;': "'",
    '&#8211;': '–',
    '&#8377;': '₹',
    '&lt;': '<',
    '&gt;': '>',
    '&rsquo;': "'",
    '&ndash;': '–',
  };
  entities.forEach((k, v) => s = s.replaceAll(k, v));
  return s.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

class Prices {
  final double price;
  final double regular;
  final double sale;
  final String symbol;
  final bool onSale;
  const Prices(this.price, this.regular, this.sale, this.symbol, this.onSale);

  factory Prices.fromJson(Map<String, dynamic>? j) {
    if (j == null) return const Prices(0, 0, 0, '₹', false);
    final m = (j['currency_minor_unit'] as num?)?.toInt() ?? 2;
    final price = _money(j['price'], m);
    final regular = _money(j['regular_price'], m);
    final sale = _money(j['sale_price'], m);
    return Prices(price, regular, sale, (j['currency_symbol'] ?? '₹').toString(),
        regular > 0 && price < regular);
  }

  int get discountPct =>
      onSale && regular > 0 ? (((regular - price) / regular) * 100).round() : 0;
}

class Category {
  final int id;
  final String name;
  final String slug;
  final int parent;
  final int count;
  final String? image;
  Category(this.id, this.name, this.slug, this.parent, this.count, this.image);

  factory Category.fromJson(Map<String, dynamic> j) => Category(
        j['id'] as int,
        stripHtml(j['name']?.toString()),
        j['slug']?.toString() ?? '',
        (j['parent'] as num?)?.toInt() ?? 0,
        (j['count'] as num?)?.toInt() ?? 0,
        (j['image'] is Map) ? j['image']['src']?.toString() : null,
      );
}

class VariationRef {
  final int id;
  final Map<String, String> attributes; // attribute name -> value slug
  VariationRef(this.id, this.attributes);
}

class ProductAttribute {
  final String name;
  final String taxonomy;
  final bool forVariations;
  final List<({String name, String slug})> terms;
  ProductAttribute(this.name, this.taxonomy, this.forVariations, this.terms);
}

class Product {
  final int id;
  final String name;
  final String slug;
  final String type;
  final String permalink;
  final String shortDescription;
  final String description;
  final Prices prices;
  final List<String> images;
  final List<Category> categories;
  final bool inStock;
  final bool purchasable;
  final double rating;
  final int reviewCount;
  final List<ProductAttribute> attributes;
  final List<VariationRef> variations;
  final String? stockText;

  Product({
    required this.id,
    required this.name,
    required this.slug,
    required this.type,
    required this.permalink,
    required this.shortDescription,
    required this.description,
    required this.prices,
    required this.images,
    required this.categories,
    required this.inStock,
    required this.purchasable,
    required this.rating,
    required this.reviewCount,
    required this.attributes,
    required this.variations,
    this.stockText,
  });

  bool get isVariable => type == 'variable' && variations.isNotEmpty;
  String? get image => images.isEmpty ? null : images.first;

  factory Product.fromJson(Map<String, dynamic> j) {
    final attrs = <ProductAttribute>[];
    for (final a in (j['attributes'] as List? ?? const [])) {
      attrs.add(ProductAttribute(
        stripHtml(a['name']?.toString()),
        a['taxonomy']?.toString() ?? a['name']?.toString() ?? '',
        a['has_variations'] == true,
        [
          for (final t in (a['terms'] as List? ?? const []))
            (name: stripHtml(t['name']?.toString()), slug: t['slug']?.toString() ?? '')
        ],
      ));
    }
    final vars = <VariationRef>[];
    for (final v in (j['variations'] as List? ?? const [])) {
      vars.add(VariationRef(v['id'] as int, {
        for (final a in (v['attributes'] as List? ?? const []))
          a['name'].toString(): a['value']?.toString() ?? ''
      }));
    }
    final stock = j['stock_availability'];
    return Product(
      id: j['id'] as int,
      name: stripHtml(j['name']?.toString()),
      slug: j['slug']?.toString() ?? '',
      type: j['type']?.toString() ?? 'simple',
      permalink: j['permalink']?.toString() ?? '',
      shortDescription: stripHtml(j['short_description']?.toString()),
      description: stripHtml(j['description']?.toString()),
      prices: Prices.fromJson(j['prices'] as Map<String, dynamic>?),
      images: [
        for (final i in (j['images'] as List? ?? const [])) i['src'].toString()
      ],
      categories: [
        for (final c in (j['categories'] as List? ?? const []))
          Category(c['id'] as int, stripHtml(c['name']?.toString()),
              c['slug']?.toString() ?? '', 0, 0, null)
      ],
      inStock: j['is_in_stock'] != false,
      purchasable: j['is_purchasable'] != false,
      rating: double.tryParse(j['average_rating']?.toString() ?? '') ?? 0,
      reviewCount: (j['review_count'] as num?)?.toInt() ?? 0,
      attributes: attrs,
      variations: vars,
      stockText: stock is Map ? stripHtml(stock['text']?.toString()) : null,
    );
  }
}

class CartItem {
  final String key;
  final int id;
  final String name;
  final int quantity;
  final String? image;
  final double unitPrice;
  final double lineTotal;
  final String variationText;
  final bool isGift;
  final int maxQty;
  CartItem(this.key, this.id, this.name, this.quantity, this.image, this.unitPrice,
      this.lineTotal, this.variationText, this.isGift, this.maxQty);
}

class ShippingRate {
  final String packageId;
  final String rateId;
  final String name;
  final double price;
  final bool selected;
  ShippingRate(this.packageId, this.rateId, this.name, this.price, this.selected);
}

class Fee {
  final String name;
  final double total;
  Fee(this.name, this.total);
}

class Address {
  String firstName, lastName, address1, address2, city, state, postcode, phone, email;
  String country;
  Address({
    this.firstName = '',
    this.lastName = '',
    this.address1 = '',
    this.address2 = '',
    this.city = '',
    this.state = '',
    this.postcode = '',
    this.country = 'IN',
    this.phone = '',
    this.email = '',
  });

  factory Address.fromJson(Map<String, dynamic>? j) {
    j ??= {};
    String s(String k) => j![k]?.toString() ?? '';
    return Address(
      firstName: s('first_name'),
      lastName: s('last_name'),
      address1: s('address_1'),
      address2: s('address_2'),
      city: s('city'),
      state: s('state'),
      postcode: s('postcode'),
      country: s('country').isEmpty ? 'IN' : s('country'),
      phone: s('phone'),
      email: s('email'),
    );
  }

  Map<String, dynamic> toJson({bool withEmail = false}) => {
        'first_name': firstName,
        'last_name': lastName,
        'address_1': address1,
        'address_2': address2,
        'city': city,
        'state': state,
        'postcode': postcode,
        'country': country,
        'phone': phone,
        if (withEmail) 'email': email,
      };

  bool get isComplete =>
      firstName.isNotEmpty &&
      address1.isNotEmpty &&
      city.isNotEmpty &&
      state.isNotEmpty &&
      postcode.length == 6 &&
      phone.length >= 10;
}

class Cart {
  final List<CartItem> items;
  final List<String> coupons;
  final List<Fee> fees;
  final List<ShippingRate> shippingRates;
  final List<String> paymentMethods;
  final double subtotal;
  final double discount;
  final double shipping;
  final double tax;
  final double total;
  final bool needsShipping;
  final Address billing;
  final Address shippingAddress;
  final List<String> errors;
  final int itemsCount;

  Cart({
    required this.items,
    required this.coupons,
    required this.fees,
    required this.shippingRates,
    required this.paymentMethods,
    required this.subtotal,
    required this.discount,
    required this.shipping,
    required this.tax,
    required this.total,
    required this.needsShipping,
    required this.billing,
    required this.shippingAddress,
    required this.errors,
    required this.itemsCount,
  });

  static Cart empty() => Cart(
        items: [],
        coupons: [],
        fees: [],
        shippingRates: [],
        paymentMethods: [],
        subtotal: 0,
        discount: 0,
        shipping: 0,
        tax: 0,
        total: 0,
        needsShipping: true,
        billing: Address(),
        shippingAddress: Address(),
        errors: [],
        itemsCount: 0,
      );

  factory Cart.fromJson(Map<String, dynamic> j) {
    final t = (j['totals'] as Map<String, dynamic>?) ?? {};
    final m = (t['currency_minor_unit'] as num?)?.toInt() ?? 2;
    final items = <CartItem>[];
    for (final i in (j['items'] as List? ?? const [])) {
      final p = (i['prices'] as Map<String, dynamic>?) ?? {};
      final pm = (p['currency_minor_unit'] as num?)?.toInt() ?? m;
      final lt = (i['totals'] as Map<String, dynamic>?) ?? {};
      final variation = [
        for (final v in (i['variation'] as List? ?? const []))
          '${stripHtml(v['attribute']?.toString())}: ${stripHtml(v['value']?.toString())}'
      ].join(', ');
      final meta = (i['item_data'] as List? ?? const [])
          .map((d) => '${d['key'] ?? d['name']}: ${d['value'] ?? d['display']}')
          .join(' ');
      final images = (i['images'] as List? ?? const []);
      final qtyLimits = (i['quantity_limits'] as Map?) ?? {};
      items.add(CartItem(
        i['key'].toString(),
        i['id'] as int,
        stripHtml(i['name']?.toString()),
        (i['quantity'] as num?)?.toInt() ?? 1,
        images.isEmpty ? null : images.first['thumbnail']?.toString() ?? images.first['src']?.toString(),
        _money(p['price'], pm),
        _money(lt['line_subtotal'], m) + _money(lt['line_subtotal_tax'], m),
        variation,
        meta.toLowerCase().contains('free gift'),
        (qtyLimits['maximum'] as num?)?.toInt() ?? 99,
      ));
    }
    final rates = <ShippingRate>[];
    for (final pkg in (j['shipping_rates'] as List? ?? const [])) {
      for (final r in (pkg['shipping_rates'] as List? ?? const [])) {
        final rm = (r['currency_minor_unit'] as num?)?.toInt() ?? m;
        rates.add(ShippingRate(
          pkg['package_id'].toString(),
          r['rate_id'].toString(),
          stripHtml(r['name']?.toString()),
          _money(r['price'], rm),
          r['selected'] == true,
        ));
      }
    }
    return Cart(
      items: items,
      coupons: [for (final c in (j['coupons'] as List? ?? const [])) c['code'].toString()],
      fees: [
        for (final f in (j['fees'] as List? ?? const []))
          Fee(stripHtml(f['name']?.toString()),
              _money((f['totals'] ?? {})['total'], m))
      ],
      shippingRates: rates,
      paymentMethods: [
        for (final p in (j['payment_methods'] as List? ?? const [])) p.toString()
      ],
      subtotal: _money(t['total_items'], m) + _money(t['total_items_tax'], m),
      discount: _money(t['total_discount'], m),
      shipping: _money(t['total_shipping'], m),
      tax: _money(t['total_tax'], m),
      total: _money(t['total_price'], m),
      needsShipping: j['needs_shipping'] != false,
      billing: Address.fromJson(j['billing_address'] as Map<String, dynamic>?),
      shippingAddress: Address.fromJson(j['shipping_address'] as Map<String, dynamic>?),
      errors: [
        for (final e in (j['errors'] as List? ?? const []))
          stripHtml(e['message']?.toString())
      ],
      itemsCount: (j['items_count'] as num?)?.toInt() ?? items.length,
    );
  }
}

class RewardTier {
  final double min;
  final String label;
  RewardTier(this.min, this.label);
}

/// Settings served by the companion WordPress plugin (sl-app/v1/config).
class StoreConfig {
  final List<RewardTier> tiers;
  final String welcomeCoupon;
  final int welcomePct;
  final Map<String, String> codBlockedStates;
  final List<({String image, String title, String subtitle, int? categoryId})> banners;
  final Map<String, String> paymentTitles;
  final String supportPhone;

  StoreConfig({
    required this.tiers,
    required this.welcomeCoupon,
    required this.welcomePct,
    required this.codBlockedStates,
    required this.banners,
    required this.paymentTitles,
    required this.supportPhone,
  });

  static StoreConfig fallback() => StoreConfig(
        tiers: [
          RewardTier(999, 'Free Shipping'),
          RewardTier(2500, '15% Off'),
          RewardTier(5000, 'Free Gift'),
        ],
        welcomeCoupon: 'FANCYLA10',
        welcomePct: 10,
        codBlockedStates: {'UP': 'Uttar Pradesh', 'BR': 'Bihar'},
        banners: [],
        paymentTitles: {'cod': 'Cash on Delivery', 'razorpay': 'Pay online (UPI, cards, netbanking)'},
        supportPhone: '',
      );

  factory StoreConfig.fromJson(Map<String, dynamic> j) {
    final fb = fallback();
    return StoreConfig(
      tiers: j['rewards'] is List
          ? [
              for (final t in j['rewards'])
                RewardTier((t['min'] as num).toDouble(), t['label'].toString())
            ]
          : fb.tiers,
      welcomeCoupon: j['welcome_coupon']?.toString() ?? '',
      welcomePct: (j['welcome_pct'] as num?)?.toInt() ?? 10,
      codBlockedStates: j['cod_blocked_states'] is Map
          ? (j['cod_blocked_states'] as Map)
              .map((k, v) => MapEntry(k.toString(), v.toString()))
          : fb.codBlockedStates,
      banners: [
        for (final b in (j['banners'] as List? ?? const []))
          (
            image: b['image'].toString(),
            title: b['title']?.toString() ?? '',
            subtitle: b['subtitle']?.toString() ?? '',
            categoryId: (b['category_id'] as num?)?.toInt(),
          )
      ],
      paymentTitles: j['payment_titles'] is Map
          ? (j['payment_titles'] as Map)
              .map((k, v) => MapEntry(k.toString(), stripHtml(v.toString())))
          : fb.paymentTitles,
      supportPhone: j['support_phone']?.toString() ?? '',
    );
  }
}

class OrderSummary {
  final int id;
  final String number;
  final String status;
  final String date;
  final double total;
  final List<String> lines;
  final String? payUrl;
  OrderSummary(this.id, this.number, this.status, this.date, this.total, this.lines, this.payUrl);

  factory OrderSummary.fromJson(Map<String, dynamic> j) => OrderSummary(
        (j['id'] as num).toInt(),
        j['number']?.toString() ?? j['id'].toString(),
        j['status']?.toString() ?? '',
        j['date']?.toString() ?? '',
        double.tryParse(j['total']?.toString() ?? '') ?? 0,
        [for (final l in (j['items'] as List? ?? const [])) stripHtml(l.toString())],
        j['pay_url']?.toString(),
      );
}

class AppUser {
  final int id;
  final String email;
  final String firstName;
  final String lastName;
  final Address billing;
  final Address shipping;
  AppUser(this.id, this.email, this.firstName, this.lastName, this.billing, this.shipping);

  String get displayName => firstName.isNotEmpty ? firstName : email.split('@').first;

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        (j['id'] as num).toInt(),
        j['email']?.toString() ?? '',
        j['first_name']?.toString() ?? '',
        j['last_name']?.toString() ?? '',
        Address.fromJson(j['billing'] as Map<String, dynamic>?),
        Address.fromJson(j['shipping'] as Map<String, dynamic>?),
      );
}

const indianStates = <String, String>{
  'AN': 'Andaman and Nicobar Islands',
  'AP': 'Andhra Pradesh',
  'AR': 'Arunachal Pradesh',
  'AS': 'Assam',
  'BR': 'Bihar',
  'CH': 'Chandigarh',
  'CT': 'Chhattisgarh',
  'DH': 'Dadra and Nagar Haveli and Daman and Diu',
  'DL': 'Delhi',
  'GA': 'Goa',
  'GJ': 'Gujarat',
  'HR': 'Haryana',
  'HP': 'Himachal Pradesh',
  'JK': 'Jammu and Kashmir',
  'JH': 'Jharkhand',
  'KA': 'Karnataka',
  'KL': 'Kerala',
  'LA': 'Ladakh',
  'LD': 'Lakshadweep',
  'MP': 'Madhya Pradesh',
  'MH': 'Maharashtra',
  'MN': 'Manipur',
  'ML': 'Meghalaya',
  'MZ': 'Mizoram',
  'NL': 'Nagaland',
  'OR': 'Odisha',
  'PY': 'Puducherry',
  'PB': 'Punjab',
  'RJ': 'Rajasthan',
  'SK': 'Sikkim',
  'TN': 'Tamil Nadu',
  'TS': 'Telangana',
  'TR': 'Tripura',
  'UP': 'Uttar Pradesh',
  'UT': 'Uttarakhand',
  'WB': 'West Bengal',
};

/// What the signed-in customer may do in a product's reviews.
enum ReviewState {
  ok,
  closed,
  signIn,
  notBought,
  alreadyReviewed,

  /// The store's plugin is too old to take reviews from the app.
  unavailable;

  static ReviewState parse(String? s) => switch (s) {
        'ok' => ok,
        'sign_in' => signIn,
        'not_bought' => notBought,
        'already_reviewed' => alreadyReviewed,
        'closed' => closed,
        _ => unavailable,
      };
}

class Review {
  final int id;
  final String author;
  final String date;
  final int rating;
  final String text;
  final bool verified;

  /// Waiting for the store's approval. The store sends these only to their author.
  final bool pending;
  final bool mine;
  Review(this.id, this.author, this.date, this.rating, this.text,
      {this.verified = false, this.pending = false, this.mine = false});

  factory Review.fromJson(Map<String, dynamic> j) => Review(
        (j['id'] as num).toInt(),
        stripHtml(j['author']?.toString()),
        j['date']?.toString() ?? '',
        (j['rating'] as num?)?.toInt() ?? 0,
        stripHtml(j['text']?.toString()),
        verified: j['verified'] == true,
        pending: j['pending'] == true,
        mine: j['mine'] == true,
      );

  /// A review from WooCommerce's own Store API, which lists approved ones only.
  factory Review.fromStoreApi(Map<String, dynamic> j) => Review(
        (j['id'] as num).toInt(),
        stripHtml(j['reviewer']?.toString()),
        j['formatted_date_created']?.toString() ?? '',
        (j['rating'] as num?)?.toInt() ?? 0,
        stripHtml(j['review']?.toString()),
        verified: j['verified'] == true,
      );
}

class ReviewPage {
  final ReviewState state;
  final double average;
  final int count;
  final int pages;
  final List<Review> reviews;
  ReviewPage(this.state, this.average, this.count, this.pages, this.reviews);

  factory ReviewPage.fromJson(Map<String, dynamic> j) => ReviewPage(
        ReviewState.parse(j['state']?.toString()),
        (j['average'] as num?)?.toDouble() ?? 0,
        (j['count'] as num?)?.toInt() ?? 0,
        (j['pages'] as num?)?.toInt() ?? 1,
        [for (final r in (j['reviews'] as List? ?? const [])) Review.fromJson(r)],
      );
}

/// A group the customer made in their shortlist, such as "Wedding".
class ShortlistCategory {
  final String id;
  final String name;
  const ShortlistCategory(this.id, this.name);
}
