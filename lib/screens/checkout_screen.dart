import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/api.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'payment_screen.dart';

/// Address -> delivery -> payment, on one page. Every address change is sent
/// to the store, which returns the shipping rates and the payment methods
/// allowed for that address (COD is removed for UP and Bihar by the store).
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  final _form = GlobalKey<FormState>();
  final _c = <String, TextEditingController>{
    for (final k in [
      'first_name',
      'last_name',
      'email',
      'phone',
      'address_1',
      'address_2',
      'city',
      'postcode',
      'note'
    ])
      k: TextEditingController()
  };
  String _state = '';
  String? _payment;
  bool _addressSaved = false;
  bool _placing = false;

  @override
  void initState() {
    super.initState();
    _prefill();
  }

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _prefill() async {
    final cart = context.read<CartState>().cart;
    final user = context.read<AuthState>().user;
    var a = cart.billing;
    if (!a.isComplete && user != null) a = user.billing;
    if (!a.isComplete) {
      final p = await SharedPreferences.getInstance();
      a = Address(
        firstName: p.getString('addr_first_name') ?? '',
        lastName: p.getString('addr_last_name') ?? '',
        email: p.getString('addr_email') ?? '',
        phone: p.getString('addr_phone') ?? '',
        address1: p.getString('addr_address_1') ?? '',
        address2: p.getString('addr_address_2') ?? '',
        city: p.getString('addr_city') ?? '',
        postcode: p.getString('addr_postcode') ?? '',
        state: p.getString('addr_state') ?? '',
      );
    }
    if (!mounted) return;
    setState(() {
      _c['first_name']!.text = a.firstName;
      _c['last_name']!.text = a.lastName;
      _c['email']!.text = a.email.isNotEmpty ? a.email : (user?.email ?? '');
      _c['phone']!.text = a.phone;
      _c['address_1']!.text = a.address1;
      _c['address_2']!.text = a.address2;
      _c['city']!.text = a.city;
      _c['postcode']!.text = a.postcode;
      _state = indianStates.containsKey(a.state) ? a.state : '';
    });
    if (_address().isComplete && _c['email']!.text.contains('@')) _saveAddress();
  }

  Address _address() => Address(
        firstName: _c['first_name']!.text.trim(),
        lastName: _c['last_name']!.text.trim(),
        email: _c['email']!.text.trim(),
        phone: _c['phone']!.text.trim(),
        address1: _c['address_1']!.text.trim(),
        address2: _c['address_2']!.text.trim(),
        city: _c['city']!.text.trim(),
        postcode: _c['postcode']!.text.trim(),
        state: _state,
      );

  Future<void> _saveAddress() async {
    if (!(_form.currentState?.validate() ?? _address().isComplete)) return;
    FocusScope.of(context).unfocus();
    final a = _address();
    final cart = context.read<CartState>();
    final ok = await cart.updateCustomer(a, a);
    if (!mounted) return;
    if (!ok) {
      toast(context, cart.error ?? 'Could not save the address', error: true);
      return;
    }
    final p = await SharedPreferences.getInstance();
    for (final e in a.toJson(withEmail: true).entries) {
      await p.setString('addr_${e.key}', e.value.toString());
    }
    if (!mounted) return;
    final methods = cart.cart.paymentMethods;
    setState(() {
      _addressSaved = true;
      if (_payment == null || !methods.contains(_payment)) {
        _payment = methods.isEmpty ? null : methods.first;
      }
    });
  }

  Future<void> _place() async {
    if (!_addressSaved) {
      await _saveAddress();
      if (!_addressSaved || !mounted) return;
    }
    if (_payment == null) {
      toast(context, 'Please choose a payment method', error: true);
      return;
    }
    setState(() => _placing = true);
    final a = _address();
    try {
      final r = await Api.instance.checkout(
        billing: a,
        shipping: a,
        paymentMethod: _payment!,
        note: _c['note']!.text.trim(),
      );
      if (!mounted) return;
      final cart = context.read<CartState>();
      if (r.redirectUrl != null && !_isThankYou(r.redirectUrl!)) {
        // Online payment: finish on the store's payment page.
        final url = await Api.instance.payLink(r.orderId, r.redirectUrl!);
        if (!mounted) return;
        final paid = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => PaymentScreen(url: url, orderId: r.orderId)));
        if (!mounted) return;
        await cart.moveToNewSession();
        if (!mounted) return;
        if (paid == true) {
          _done(r.orderId);
        } else {
          toast(context,
              'Payment not completed. Order #${r.orderId} is saved; you can pay for it from My Orders.',
              error: true);
          Navigator.of(context).pop();
        }
      } else {
        await cart.moveToNewSession();
        if (mounted) _done(r.orderId);
      }
    } catch (e) {
      if (mounted) toast(context, e.toString(), error: true);
      if (mounted) context.read<CartState>().refresh();
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  bool _isThankYou(String url) => url.contains('order-received');

  void _done(int orderId) {
    Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => OrderPlacedScreen(orderId: orderId)));
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CartState>();
    final cfg = context.watch<ConfigState>().config;
    final cart = state.cart;
    final codBlocked = _addressSaved &&
        cfg.codBlockedStates.containsKey(_state) &&
        !cart.paymentMethods.contains('cod');

    return Scaffold(
      appBar: AppBar(title: const Text('Checkout')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(12), children: [
          _heading('1. Delivery address'),
          Row(children: [
            Expanded(child: _field('first_name', 'First name', required: true)),
            const SizedBox(width: 10),
            Expanded(child: _field('last_name', 'Last name')),
          ]),
          _field('phone', 'Mobile number', required: true, phone: true),
          _field('email', 'Email', required: true, email: true),
          _field('address_1', 'House no., street, area', required: true),
          _field('address_2', 'Landmark (optional)'),
          Row(children: [
            Expanded(child: _field('city', 'City', required: true)),
            const SizedBox(width: 10),
            Expanded(child: _field('postcode', 'PIN code', required: true, pin: true)),
          ]),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: DropdownButtonFormField<String>(
              initialValue: _state.isEmpty ? null : _state,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'State'),
              items: [
                for (final e in indianStates.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value))
              ],
              validator: (v) => v == null ? 'Choose your state' : null,
              onChanged: (v) => setState(() {
                _state = v ?? '';
                _addressSaved = false;
              }),
            ),
          ),
          OutlinedButton(
            onPressed: state.busy ? null : _saveAddress,
            child: Text(_addressSaved ? 'ADDRESS SAVED ✓' : 'SAVE ADDRESS & CONTINUE'),
          ),
          if (_addressSaved) ...[
            if (cart.needsShipping) ...[
              _heading('2. Delivery'),
              if (cart.shippingRates.isEmpty)
                const Text('We do not deliver to this address yet.',
                    style: TextStyle(color: Brand.red)),
              for (final r in cart.shippingRates)
                RadioListTile<String>(
                  value: r.rateId,
                  // ignore: deprecated_member_use
                  groupValue: cart.shippingRates.where((x) => x.selected).firstOrNull?.rateId,
                  contentPadding: EdgeInsets.zero,
                  title: Text(r.name),
                  secondary: Text(r.price == 0 ? 'FREE' : inr(r.price),
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: r.price == 0 ? Brand.green : Brand.ink)),
                  // ignore: deprecated_member_use
                  onChanged: state.busy ? null : (_) => state.selectRate(r),
                ),
            ],
            _heading('3. Payment'),
            if (codBlocked)
              Container(
                padding: const EdgeInsets.all(10),
                margin: const EdgeInsets.only(bottom: 8),
                color: Brand.blush,
                child: Text(
                    'Cash on Delivery is not available in ${cfg.codBlockedStates[_state]}. Please pay online.',
                    style: const TextStyle(fontSize: 13)),
              ),
            if (cart.paymentMethods.isEmpty)
              const Text('No payment method is available for this address.',
                  style: TextStyle(color: Brand.red)),
            for (final m in cart.paymentMethods)
              RadioListTile<String>(
                value: m,
                // ignore: deprecated_member_use
                groupValue: _payment,
                contentPadding: EdgeInsets.zero,
                title: Text(cfg.paymentTitles[m] ?? _prettyMethod(m)),
                // ignore: deprecated_member_use
                onChanged: (v) => setState(() => _payment = v),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: _c['note'],
              maxLines: 2,
              decoration: const InputDecoration(hintText: 'Order note (optional)'),
            ),
            const SizedBox(height: 16),
            _summary(cart),
          ],
          const SizedBox(height: 90),
        ]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton(
            onPressed: _placing || state.busy || cart.items.isEmpty ? null : _place,
            child: _placing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : Text(_addressSaved
                    ? (_payment == 'cod' ? 'PLACE ORDER · ${inr(cart.total)}' : 'PAY ${inr(cart.total)}')
                    : 'CONTINUE'),
          ),
        ),
      ),
    );
  }

  String _prettyMethod(String id) => switch (id) {
        'cod' => 'Cash on Delivery',
        'razorpay' => 'Pay online (UPI, cards, netbanking)',
        'bacs' => 'Bank transfer',
        _ => id[0].toUpperCase() + id.substring(1),
      };

  Widget _heading(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
        child: Text(t, style: Theme.of(context).textTheme.titleLarge),
      );

  Widget _field(String key, String label,
          {bool required = false, bool phone = false, bool email = false, bool pin = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: _c[key],
          decoration: InputDecoration(labelText: label),
          keyboardType: phone || pin
              ? TextInputType.number
              : email
                  ? TextInputType.emailAddress
                  : TextInputType.text,
          maxLength: pin ? 6 : (phone ? 10 : null),
          buildCounter: (_, {required currentLength, required isFocused, maxLength}) => null,
          onChanged: (_) {
            if (_addressSaved) setState(() => _addressSaved = false);
          },
          validator: (v) {
            v = v?.trim() ?? '';
            if (required && v.isEmpty) return 'Required';
            if (phone && !RegExp(r'^[6-9]\d{9}$').hasMatch(v)) return 'Enter a 10-digit mobile number';
            if (pin && !RegExp(r'^\d{6}$').hasMatch(v)) return 'Enter a 6-digit PIN code';
            if (email && !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) return 'Enter a valid email';
            return null;
          },
        ),
      );

  Widget _summary(Cart cart) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Brand.line),
            borderRadius: BorderRadius.circular(6)),
        child: Column(children: [
          for (final i in cart.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(children: [
                Expanded(
                    child: Text('${i.name} × ${i.quantity}',
                        maxLines: 1, overflow: TextOverflow.ellipsis)),
                Text(i.isGift ? 'FREE' : inr(i.lineTotal)),
              ]),
            ),
          const Divider(height: 18),
          _kv('Subtotal', inr(cart.subtotal)),
          if (cart.discount > 0) _kv('Discount', '- ${inr(cart.discount)}'),
          for (final f in cart.fees) _kv(f.name, inr(f.total)),
          _kv('Shipping', cart.shipping == 0 ? 'FREE' : inr(cart.shipping)),
          const Divider(height: 18),
          _kv('Total', inr(cart.total), bold: true),
        ]),
      );

  Widget _kv(String k, String v, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))),
          Text(v, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
}

class OrderPlacedScreen extends StatelessWidget {
  final int orderId;
  const OrderPlacedScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.check_circle, size: 72, color: Brand.green),
              const SizedBox(height: 16),
              Text('Thank you!', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text('Your order #$orderId has been placed. We will send updates by email and SMS.',
                  textAlign: TextAlign.center),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
                child: const Text('CONTINUE SHOPPING'),
              ),
            ]),
          ),
        ),
      );
}
