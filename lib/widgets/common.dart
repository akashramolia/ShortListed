import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../screens/product_screen.dart';
import '../state/app_state.dart';
import '../theme.dart';

String inr(double v) {
  final whole = v.round() == v;
  final s = whole ? v.round().toString() : v.toStringAsFixed(2);
  final parts = s.split('.');
  var n = parts[0];
  final neg = n.startsWith('-');
  if (neg) n = n.substring(1);
  // Indian grouping: 12,34,567
  String grouped;
  if (n.length <= 3) {
    grouped = n;
  } else {
    final last3 = n.substring(n.length - 3);
    var rest = n.substring(0, n.length - 3);
    final buf = <String>[];
    while (rest.length > 2) {
      buf.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) buf.insert(0, rest);
    grouped = '${buf.join(',')},$last3';
  }
  return '${neg ? '-' : ''}₹$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

class NetImage extends StatelessWidget {
  final String? url;
  final BoxFit fit;
  const NetImage(this.url, {super.key, this.fit = BoxFit.cover});

  @override
  Widget build(BuildContext context) {
    if (url == null || url!.isEmpty) {
      return Container(
          color: Brand.blush,
          child: const Center(child: Icon(Icons.diamond_outlined, color: Brand.gold)));
    }
    return CachedNetworkImage(
      imageUrl: url!,
      fit: fit,
      placeholder: (_, _) => Container(color: Brand.blush),
      errorWidget: (_, _, _) => Container(
          color: Brand.blush,
          child: const Icon(Icons.image_not_supported_outlined, color: Brand.muted)),
    );
  }
}

class PriceText extends StatelessWidget {
  final Prices prices;
  final double size;
  const PriceText(this.prices, {super.key, this.size = 14});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Text(inr(prices.price),
            style: TextStyle(fontSize: size, fontWeight: FontWeight.w700, color: Brand.ink)),
        if (prices.onSale)
          Text(inr(prices.regular),
              style: TextStyle(
                  fontSize: size - 2,
                  color: Brand.muted,
                  decoration: TextDecoration.lineThrough)),
        if (prices.discountPct > 0)
          Text('${prices.discountPct}% OFF',
              style: TextStyle(
                  fontSize: size - 3, color: Brand.green, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class ProductCard extends StatelessWidget {
  final Product product;
  const ProductCard(this.product, {super.key});

  @override
  Widget build(BuildContext context) {
    final shortlisted = context.watch<ShortlistState>().has(product.id);
    return GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => ProductScreen(productId: product.id, initial: product))),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Brand.line),
          borderRadius: BorderRadius.circular(6),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Stack(fit: StackFit.expand, children: [
                NetImage(product.image),
                if (product.prices.discountPct > 0)
                  Positioned(
                    left: 0,
                    top: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      color: Brand.plum,
                      child: Text('${product.prices.discountPct}% OFF',
                          style: const TextStyle(
                              color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                    ),
                  ),
                if (!product.inStock)
                  Container(
                    color: Colors.white54,
                    alignment: Alignment.center,
                    child: const Text('SOLD OUT',
                        style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
                  ),
                Positioned(
                  right: 4,
                  top: 4,
                  child: IconButton(
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(backgroundColor: Colors.white70),
                    icon: Icon(shortlisted ? Icons.favorite : Icons.favorite_border,
                        size: 18, color: shortlisted ? Brand.red : Brand.ink),
                    onPressed: () => context.read<ShortlistState>().toggle(product.id),
                  ),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.25)),
                  const SizedBox(height: 6),
                  PriceText(product.prices, size: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProductGrid extends StatelessWidget {
  final List<Product> products;
  final bool shrinkWrap;
  const ProductGrid(this.products, {super.key, this.shrinkWrap = false});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      shrinkWrap: shrinkWrap,
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: .62,
      ),
      itemCount: products.length,
      itemBuilder: (_, i) => ProductCard(products[i]),
    );
  }
}

class SectionTitle extends StatelessWidget {
  final String title;
  final VoidCallback? onMore;
  const SectionTitle(this.title, {super.key, this.onMore});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 8, 4),
      child: Row(children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.headlineSmall)),
        if (onMore != null)
          TextButton(onPressed: onMore, child: const Text('View all')),
      ]),
    );
  }
}

class ErrorRetry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const ErrorRetry(this.message, this.onRetry, {super.key});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.cloud_off_outlined, size: 40, color: Brand.muted),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ]),
        ),
      );
}

void toast(BuildContext context, String msg, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: error ? Brand.red : Brand.ink,
      behavior: SnackBarBehavior.floating,
    ));
}

/// Progress bar toward the bag rewards (free shipping, % off, free gift).
class RewardsBar extends StatelessWidget {
  final double subtotal;
  final List<RewardTier> tiers;
  const RewardsBar({super.key, required this.subtotal, required this.tiers});

  @override
  Widget build(BuildContext context) {
    if (tiers.isEmpty) return const SizedBox.shrink();
    final sorted = [...tiers]..sort((a, b) => a.min.compareTo(b.min));
    final max = sorted.last.min;
    final next = sorted.where((t) => subtotal < t.min).toList();
    final msg = next.isEmpty
        ? 'You have unlocked every reward!'
        : 'Add ${inr(next.first.min - subtotal)} more to unlock ${next.first.label}';
    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
          color: Brand.blush, borderRadius: BorderRadius.circular(6)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(msg, style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.plum)),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: max <= 0 ? 1 : (subtotal / max).clamp(0, 1).toDouble(),
            minHeight: 6,
            backgroundColor: Colors.white,
            color: Brand.gold,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (final t in sorted)
              Column(children: [
                Icon(subtotal >= t.min ? Icons.check_circle : Icons.lock_outline,
                    size: 16, color: subtotal >= t.min ? Brand.green : Brand.muted),
                Text(t.label, style: const TextStyle(fontSize: 11)),
                Text(inr(t.min), style: const TextStyle(fontSize: 10, color: Brand.muted)),
              ]),
          ],
        ),
      ]),
    );
  }
}
