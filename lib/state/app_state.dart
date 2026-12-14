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

/// The customer's shortlist (wishlist), saved on the phone.
class ShortlistState extends ChangeNotifier {
  final Set<int> ids = {};
  static const _k = 'shortlist';

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    ids.addAll((p.getStringList(_k) ?? []).map(int.parse));
    notifyListeners();
  }

  bool has(int id) => ids.contains(id);

  Future<void> toggle(int id) async {
    ids.contains(id) ? ids.remove(id) : ids.add(id);
    notifyListeners();
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_k, ids.map((e) => e.toString()).toList());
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
