import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'checkout_screen.dart';
import 'product_screen.dart';

class BagScreen extends StatefulWidget {
  const BagScreen({super.key});
  @override
  State<BagScreen> createState() => _BagScreenState();
}

class _BagScreenState extends State<BagScreen> {
  final _coupon = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance
        .addPostFrameCallback((_) => context.read<CartState>().refresh());
  }

  @override
  void dispose() {
    _coupon.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    if (_coupon.text.trim().isEmpty) return;
    final cart = context.read<CartState>();
    final ok = await cart.applyCoupon(_coupon.text);
    if (!mounted) return;
    if (ok) {
      _coupon.clear();
      toast(context, 'Coupon applied');
    } else {
      toast(context, cart.error ?? 'Coupon could not be applied', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<CartState>();
    final cfg = context.watch<ConfigState>().config;
    final cart = state.cart;
    return Scaffold(
      appBar: AppBar(title: Text('Shopping Bag${state.count > 0 ? ' (${state.count})' : ''}')),
      body: cart.items.isEmpty
          ? Center(
              child: state.busy
                  ? const CircularProgressIndicator()
                  : Column(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.shopping_bag_outlined, size: 56, color: Brand.gold),
                      const SizedBox(height: 12),
                      const Text('Your bag is empty'),
                      if (state.error != null)
                        Padding(
                          padding: const EdgeInsets.all(12),
                          child: Text(state.error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Brand.red)),
                        ),
                    ]),
            )
          : RefreshIndicator(
              onRefresh: state.refresh,
              child: ListView(children: [
                RewardsBar(subtotal: cart.subtotal, tiers: cfg.tiers),
                for (final e in cart.errors)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Text(e, style: const TextStyle(color: Brand.red)),
                  ),
                for (final item in cart.items) _line(item, state),
                const SizedBox(height: 8),
                _couponBox(cart, state, cfg),
                _totals(cart),
                const SizedBox(height: 100),
              ]),
            ),
      bottomNavigationBar: cart.items.isEmpty
          ? null
          : SafeArea(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                decoration: const BoxDecoration(
                    color: Colors.white, border: Border(top: BorderSide(color: Brand.line))),
                child: Row(children: [
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(inr(cart.total),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                      const Text('Total', style: TextStyle(fontSize: 11, color: Brand.muted)),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: FilledButton(
                      onPressed: state.busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const CheckoutScreen())),
                      child: const Text('CHECKOUT'),
                    ),
                  ),
                ]),
              ),
            ),
    );
  }

  Widget _line(CartItem item, CartState state) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Brand.line),
            borderRadius: BorderRadius.circular(6)),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          GestureDetector(
            onTap: item.isGift
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ProductScreen(productId: item.id))),
            child: SizedBox(
                width: 80,
                height: 80,
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(4), child: NetImage(item.image))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                    child: Text(item.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500))),
                if (!item.isGift)
                  InkWell(
                    onTap: state.busy ? null : () => state.remove(item),
                    child: const Icon(Icons.close, size: 18, color: Brand.muted),
                  ),
              ]),
              if (item.variationText.isNotEmpty)
                Text(item.variationText,
                    style: const TextStyle(fontSize: 12, color: Brand.muted)),
              if (item.isGift)
                const Text('FREE GIFT',
                    style: TextStyle(
                        fontSize: 11, color: Brand.green, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Row(children: [
                if (!item.isGift)
                  QtyStepper(
                    value: item.quantity,
                    onChanged: (v) {
                      if (state.busy || v > item.maxQty) return;
                      state.setQty(item, v);
                    },
                  ),
                const Spacer(),
                Text(item.isGift ? inr(0) : inr(item.lineTotal),
                    style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ]),
          ),
        ]),
      );

  Widget _couponBox(Cart cart, CartState state, StoreConfig cfg) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: TextField(
                controller: _coupon,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(hintText: 'Coupon code', isDense: true),
                onSubmitted: (_) => _apply(),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 96,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(96, 46)),
                onPressed: state.busy ? null : _apply,
                child: const Text('APPLY'),
              ),
            ),
          ]),
          if (cart.coupons.isEmpty && cfg.welcomeCoupon.isNotEmpty)
            TextButton(
              onPressed: () {
                _coupon.text = cfg.welcomeCoupon;
                _apply();
              },
              child: Text('First order? Tap to use ${cfg.welcomeCoupon}'),
            ),
          Wrap(spacing: 8, children: [
            for (final c in cart.coupons)
              InputChip(
                label: Text(c.toUpperCase()),
                onDeleted: state.busy ? null : () => state.removeCoupon(c),
              ),
          ]),
        ]),
      );

  Widget _totals(Cart cart) {
    Widget row(String l, String v, {Color? color, bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            Expanded(child: Text(l, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))),
            Text(v,
                style: TextStyle(
                    color: color, fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          ]),
        );
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Brand.line),
          borderRadius: BorderRadius.circular(6)),
      child: Column(children: [
        row('Subtotal', inr(cart.subtotal)),
        if (cart.discount > 0) row('Coupon discount', '- ${inr(cart.discount)}', color: Brand.green),
        for (final f in cart.fees)
          row(f.name, f.total < 0 ? '- ${inr(-f.total)}' : inr(f.total),
              color: f.total < 0 ? Brand.green : null),
        row('Shipping',
            cart.shippingRates.isEmpty
                ? 'Calculated at checkout'
                : cart.shipping == 0
                    ? 'FREE'
                    : inr(cart.shipping),
            color: cart.shippingRates.isNotEmpty && cart.shipping == 0 ? Brand.green : null),
        const Divider(height: 20),
        row('Total', inr(cart.total), bold: true),
      ]),
    );
  }
}
