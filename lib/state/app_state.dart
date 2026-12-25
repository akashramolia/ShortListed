import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api.dart';
import '../models.dart';

/// The bag, kept in sync with the store's Store API cart.
class CartState extends ChangeNotifier {
  Cart cart = Cart.empty();
  bool busy = false;
  String? error;

  int get count => cart.items.fold(0, (s, i) => s + i.quantity);

  Future<void> refresh() => _run(() => Api.instance.cart());

  Future<bool> add(int id, {int qty = 1}) => _run(() => Api.instance.addItem(id, qty));

  Future<bool> setQty(CartItem item, int qty) => qty <= 0
      ? _run(() => Api.instance.removeItem(item.key))
      : _run(() => Api.instance.updateItem(item.key, qty));

  Future<bool> remove(CartItem item) => _run(() => Api.instance.removeItem(item.key));

  Future<bool> applyCoupon(String code) =>
      _run(() => Api.instance.applyCoupon(code.trim()));

  Future<bool> removeCoupon(String code) => _run(() => Api.instance.removeCoupon(code));

  Future<bool> updateCustomer(Address billing, Address shipping) =>
      _run(() => Api.instance.updateCustomer(billing, shipping));

  Future<bool> selectRate(ShippingRate r) =>
      _run(() => Api.instance.selectShippingRate(r.packageId, r.rateId));

  /// Moves the current bag to a fresh cart session (after sign-in/out), so
  /// the order is saved against the right customer.
  Future<void> moveToNewSession() async {
    final old = List<CartItem>.from(cart.items);
    final coupons = List<String>.from(cart.coupons);
    await Api.instance.resetCartToken();
    cart = Cart.empty();
    notifyListeners();
    for (final i in old.where((i) => !i.isGift)) {
      try {
        cart = await Api.instance.addItem(i.id, i.quantity);
      } catch (_) {}
    }
    for (final c in coupons) {
      try {
        cart = await Api.instance.applyCoupon(c);
      } catch (_) {}
    }
    await refresh();
  }

  void clearLocal() {
    cart = Cart.empty();
    notifyListeners();
  }

  Future<bool> _run(Future<Cart> Function() op) async {
    busy = true;
    error = null;
    notifyListeners();
    try {
      cart = await op();
      return true;
    } catch (e) {
      error = e.toString();
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }
}

class AuthState extends ChangeNotifier {
  AppUser? user;
  bool busy = false;

  bool get signedIn => user != null;

  Future<void> restore() async {
    if (!Api.instance.isSignedIn) return;
    try {
      user = await Api.instance.me();
    } on ApiException catch (e) {
      if (e.status == 401 || e.status == 403) await Api.instance.setAuth(null);
    } catch (_) {}
    notifyListeners();
  }

  Future<void> login(String login, String password) async {
    busy = true;
    notifyListeners();
    try {
      final r = await Api.instance.login(login, password);
      await Api.instance.setAuth(r.token);
      user = r.user;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> register(String email, String password, String name, String phone) async {
    busy = true;
    notifyListeners();
    try {
      final r = await Api.instance.register(email, password, name, phone);
      await Api.instance.setAuth(r.token);
      user = r.user;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> logout() async {
    await Api.instance.logout();
    await Api.instance.setAuth(null);
    user = null;
    notifyListeners();
  }
}

/// The customer's shortlist (wishlist) and its categories, saved on the phone.
/// A saved product without a category shows under "Other saved items".
class ShortlistState extends ChangeNotifier {
  final Set<int> ids = {}; // Oldest saved first.
  final List<ShortlistCategory> categories = [];
  final Map<int, String> _categoryOf = {}; // product id -> category id

  static const _k = 'shortlist';
  static const _kCats = 'shortlist_categories';
  static const nameMax = 40;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    ids.addAll((p.getStringList(_k) ?? []).map(int.parse));
    final raw = p.getString(_kCats);
    if (raw != null) {
      final d = jsonDecode(raw) as Map<String, dynamic>;
      categories.addAll([
        for (final c in d['cats'] as List) ShortlistCategory(c['id'] as String, c['name'] as String)
      ]);
      (d['items'] as Map<String, dynamic>)
          .forEach((id, cat) => _categoryOf[int.parse(id)] = cat as String);
    }
    notifyListeners();
  }

  bool has(int id) => ids.contains(id);

  ShortlistCategory? categoryOf(int productId) {
    final id = _categoryOf[productId];
    return categories.where((c) => c.id == id).firstOrNull;
  }

  /// Saved product ids in a category (null: without one), newest first.
  List<int> idsIn(ShortlistCategory? category) =>
      ids.toList().reversed.where((id) => categoryOf(id)?.id == category?.id).toList();

  /// Saves or removes a product. Returns true when it is now saved.
  Future<bool> toggle(int id) async {
    final saved = !ids.remove(id);
    saved ? ids.add(id) : _categoryOf.remove(id);
    await _changed();
    return saved;
  }

  Future<void> move(int productId, ShortlistCategory? category) {
    category == null ? _categoryOf.remove(productId) : _categoryOf[productId] = category.id;
    return _changed();
  }

  static String cleanName(String s) {
    final n = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return n.characters.take(nameMax).toString();
  }

  ShortlistCategory? named(String name) {
    final n = cleanName(name).toLowerCase();
    return categories.where((c) => c.name.toLowerCase() == n).firstOrNull;
  }

  /// Creates a category, or returns the existing one with the same name.
  Future<ShortlistCategory> create(String name) async {
    final existing = named(name);
    if (existing != null) return existing;
    final c = ShortlistCategory(
        'c${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}', cleanName(name));
    categories.add(c);
    await _changed();
    return c;
  }

  Future<void> rename(ShortlistCategory category, String name) async {
    final i = categories.indexWhere((c) => c.id == category.id);
    if (i < 0) return;
    categories[i] = ShortlistCategory(category.id, cleanName(name));
    await _changed();
  }

  /// Deletes a category. Its products stay saved.
  Future<void> delete(ShortlistCategory category) {
    categories.removeWhere((c) => c.id == category.id);
    _categoryOf.removeWhere((_, cat) => cat == category.id);
    return _changed();
  }

  Future<void> _changed() async {
    notifyListeners();
    final list = [for (final id in ids) '$id'];
    final cats = jsonEncode({
      'cats': [for (final c in categories) {'id': c.id, 'name': c.name}],
      'items': {for (final e in _categoryOf.entries) '${e.key}': e.value},
    });
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_k, list);
    await p.setString(_kCats, cats);
  }
}

class ConfigState extends ChangeNotifier {
  StoreConfig config = StoreConfig.fallback();
  List<Category> categories = [];

  Future<void> load() async {
    config = await Api.instance.config();
    try {
      categories = await Api.instance.categories();
    } catch (_) {}
    notifyListeners();
  }

  List<Category> get topCategories =>
      categories.where((c) => c.parent == 0 && c.count > 0).toList();
}
