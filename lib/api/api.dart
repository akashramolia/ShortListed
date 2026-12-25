import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../models.dart';

class ApiException implements Exception {
  final String message;
  final String? code;
  final int status;
  ApiException(this.message, {this.code, this.status = 0});
  @override
  String toString() => message;
}

/// One client for both APIs the app uses:
/// * the WooCommerce Store API (`/wp-json/wc/store/v1`) for products, the bag
///   and checkout. It needs no API keys, so no secret ships inside the app,
///   and it runs the store's own rules (COD by state, bag rewards, coupons).
/// * the companion plugin (`/wp-json/sl-app/v1`) for sign-in, orders and
///   store settings such as reward tiers.
class Api {
  Api._();
  static final Api instance = Api._();

  final http.Client _http = http.Client();
  String? _cartToken;
  String? _authToken; // base64("login:application-password")

  static const _kCartToken = 'cart_token';
  static const _kAuth = 'auth_token';

  Future<void> init() async {
    final p = await SharedPreferences.getInstance();
    _cartToken = p.getString(_kCartToken);
    _authToken = p.getString(_kAuth);
  }

  bool get isSignedIn => _authToken != null;

  Future<void> setAuth(String? token) async {
    _authToken = token;
    final p = await SharedPreferences.getInstance();
    token == null ? await p.remove(_kAuth) : await p.setString(_kAuth, token);
  }

  /// Starts a fresh bag. Used after sign-in/out so the bag belongs to the
  /// right customer.
  Future<void> resetCartToken() async {
    _cartToken = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_kCartToken);
  }

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = query?.map((k, v) => MapEntry(k, v.toString()));
    return Uri.parse('${AppConfig.storeUrl}/wp-json$path')
        .replace(queryParameters: (q == null || q.isEmpty) ? null : q);
  }

  Map<String, String> _headers({bool store = false}) => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        if (store && _cartToken != null) 'Cart-Token': _cartToken!,
        if (_authToken != null) 'Authorization': 'Basic $_authToken',
        // Copy for hosts that strip the Authorization header.
        'X-SL-Auth': ?_authToken,
      };

  Future<dynamic> _send(String method, String path,
      {Map<String, dynamic>? query, Object? body, bool store = false}) async {
    final req = http.Request(method, _uri(path, query))
      ..headers.addAll(_headers(store: store));
    if (body != null) req.body = jsonEncode(body);
    http.StreamedResponse streamed;
    try {
      streamed = await _http.send(req).timeout(const Duration(seconds: 30));
    } catch (_) {
      throw ApiException('Could not reach the store. Check your internet connection.');
    }
    final res = await http.Response.fromStream(streamed);
    if (store) {
      final t = res.headers['cart-token'];
      if (t != null && t.isNotEmpty && t != _cartToken) {
        _cartToken = t;
        (await SharedPreferences.getInstance()).setString(_kCartToken, t);
      }
    }
    dynamic data;
    try {
      data = res.body.isEmpty ? null : jsonDecode(res.body);
    } catch (_) {
      data = null;
    }
    if (res.statusCode >= 400) {
      final msg = data is Map && data['message'] != null
          ? stripHtml(data['message'].toString())
          : 'Something went wrong (${res.statusCode}).';
      throw ApiException(msg,
          code: data is Map ? data['code']?.toString() : null, status: res.statusCode);
    }
    return data;
  }

  // ---------------------------------------------------------------- catalogue

  Future<List<Product>> products({
    int page = 1,
    int perPage = 20,
    int? category,
    String? search,
    String orderby = 'date',
    String order = 'desc',
    bool? featured,
    bool? onSale,
    List<int>? include,
  }) async {
    final data = await _send('GET', '/wc/store/v1/products', query: {
      'page': page,
      'per_page': perPage,
      'orderby': orderby,
      'order': order,
      'category': ?category,
      if (search != null && search.isNotEmpty) 'search': search,
      if (featured == true) 'featured': 'true',
      if (onSale == true) 'on_sale': 'true',
      if (include != null && include.isNotEmpty) 'include': include.join(','),
    });
    return [for (final p in data as List) Product.fromJson(p)];
  }

  Future<Product> product(int id) async =>
      Product.fromJson(await _send('GET', '/wc/store/v1/products/$id'));

  Future<List<Category>> categories() async {
    final data = await _send('GET', '/wc/store/v1/products/categories',
        query: {'per_page': 100});
    return [
      for (final c in data as List)
        if ((c['slug'] ?? '') != 'uncategorized') Category.fromJson(c)
    ];
  }

  // --------------------------------------------------------------------- bag

  Future<Cart> cart() async =>
      Cart.fromJson(await _send('GET', '/wc/store/v1/cart', store: true));

  Future<Cart> _cartPost(String path, Map<String, dynamic> body) async =>
      Cart.fromJson(await _send('POST', '/wc/store/v1/cart/$path', body: body, store: true));

  Future<void> _ensureCartToken() async {
    if (_cartToken == null) await cart();
  }

  Future<Cart> addItem(int id, int qty) async {
    await _ensureCartToken();
    return _cartPost('add-item', {'id': id, 'quantity': qty});
  }

  Future<Cart> updateItem(String key, int qty) async =>
      _cartPost('update-item', {'key': key, 'quantity': qty});

  Future<Cart> removeItem(String key) async => _cartPost('remove-item', {'key': key});

  Future<Cart> applyCoupon(String code) async => _cartPost('apply-coupon', {'code': code});

  Future<Cart> removeCoupon(String code) async => _cartPost('remove-coupon', {'code': code});

  Future<Cart> updateCustomer(Address billing, Address shipping) async =>
      _cartPost('update-customer', {
        'billing_address': billing.toJson(withEmail: true),
        'shipping_address': shipping.toJson(),
      });

  Future<Cart> selectShippingRate(String packageId, String rateId) async =>
      _cartPost('select-shipping-rate', {'package_id': packageId, 'rate_id': rateId});

  /// Places the order. Returns the order id and, for online payment, the
  /// page where the customer pays.
  Future<({int orderId, String status, String? redirectUrl, String orderKey})> checkout({
    required Address billing,
    required Address shipping,
    required String paymentMethod,
    String note = '',
  }) async {
    final data = await _send('POST', '/wc/store/v1/checkout', store: true, body: {
      'billing_address': billing.toJson(withEmail: true),
      'shipping_address': shipping.toJson(),
      'payment_method': paymentMethod,
      'customer_note': note,
      'payment_data': <Object>[],
    });
    final pr = (data['payment_result'] as Map?) ?? {};
    final redirect = pr['redirect_url']?.toString();
    return (
      orderId: (data['order_id'] as num).toInt(),
      status: data['status']?.toString() ?? '',
      redirectUrl: (redirect == null || redirect.isEmpty) ? null : redirect,
      orderKey: data['order_key']?.toString() ?? '',
    );
  }

  // ------------------------------------------------- companion plugin (sl-app)

  Future<StoreConfig> config() async {
    try {
      return StoreConfig.fromJson(await _send('GET', '/sl-app/v1/config'));
    } catch (_) {
      return StoreConfig.fallback();
    }
  }

  Future<({String token, AppUser user})> login(String login, String password) async {
    final data = await _send('POST', '/sl-app/v1/login',
        body: {'username': login, 'password': password});
    return (token: data['token'].toString(), user: AppUser.fromJson(data['user']));
  }

  Future<({String token, AppUser user})> register(
      String email, String password, String firstName, String phone) async {
    final data = await _send('POST', '/sl-app/v1/register', body: {
      'email': email,
      'password': password,
      'first_name': firstName,
      'phone': phone,
    });
    return (token: data['token'].toString(), user: AppUser.fromJson(data['user']));
  }

  Future<AppUser> me() async => AppUser.fromJson(await _send('GET', '/sl-app/v1/me'));

  Future<void> logout() async {
    try {
      await _send('POST', '/sl-app/v1/logout');
    } catch (_) {}
  }

  /// For a signed-in customer, wraps a payment page URL in a one-time link
  /// that signs them in on the web view first (WooCommerce only lets the
  /// order's own customer pay). Guests get the URL back unchanged.
  Future<String> payLink(int orderId, String url) async {
    if (!isSignedIn) return url;
    try {
      final data = await _send('POST', '/sl-app/v1/pay-link',
          body: {'order_id': orderId, 'redirect': url});
      return data['url'].toString();
    } catch (_) {
      return url;
    }
  }

  Future<List<OrderSummary>> orders() async {
    final data = await _send('GET', '/sl-app/v1/orders');
    return [for (final o in data as List) OrderSummary.fromJson(o)];
  }

  /// Approved reviews, plus the customer's own waiting one on page 1.
  Future<ReviewPage> reviews(Product product, {int page = 1}) async {
    try {
      return ReviewPage.fromJson(await _send('GET', '/sl-app/v1/products/${product.id}/reviews',
          query: {'page': page}));
    } on ApiException catch (e) {
      if (e.code != 'rest_no_route') rethrow;
    }
    // Store plugin older than 1.1.0: show approved reviews, without writing.
    const perPage = 10;
    final data = await _send('GET', '/wc/store/v1/products/reviews',
        query: {'product_id': product.id, 'page': page, 'per_page': perPage});
    return ReviewPage(ReviewState.unavailable, product.rating, product.reviewCount,
        (product.reviewCount / perPage).ceil(), [
      for (final r in data as List) Review.fromStoreApi(r)
    ]);
  }

  Future<Review> addReview(int productId, int rating, String text) async =>
      Review.fromJson(await _send('POST', '/sl-app/v1/products/$productId/reviews',
          body: {'rating': rating, 'text': text}));
}
