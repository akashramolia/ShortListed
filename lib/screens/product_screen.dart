import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/reviews_section.dart';
import '../widgets/shortlist_sheets.dart';
import 'bag_screen.dart';

class ProductScreen extends StatefulWidget {
  final int productId;
  final Product? initial;
  const ProductScreen({super.key, required this.productId, this.initial});

  @override
  State<ProductScreen> createState() => _ProductScreenState();
}

class _ProductScreenState extends State<ProductScreen> {
  Product? _p;
  Product? _variation;
  String? _error;
  int _qty = 1;
  int _image = 0;
  final Map<String, String> _selected = {};
  List<Product> _related = [];

  @override
  void initState() {
    super.initState();
    _p = widget.initial;
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await Api.instance.product(widget.productId);
      if (!mounted) return;
      setState(() {
        _p = p;
        _error = null;
      });
      if (p.categories.isNotEmpty) {
        final r = await Api.instance.products(category: p.categories.first.id, perPage: 9);
        if (mounted) {
          setState(() => _related = r.where((x) => x.id != p.id).take(8).toList());
        }
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  /// Variation matching the chosen options. Store API variation attribute
  /// names are the attribute labels; an empty value means "any".
  VariationRef? _matchVariation() {
    final p = _p!;
    final varAttrs = p.attributes.where((a) => a.forVariations).toList();
    if (varAttrs.any((a) => !_selected.containsKey(a.name))) return null;
    for (final v in p.variations) {
      var ok = true;
      for (final a in varAttrs) {
        final want = _selected[a.name]!;
        final have = v.attributes[a.name] ?? v.attributes[a.taxonomy] ?? '';
        if (have.isNotEmpty && have != want) {
          ok = false;
          break;
        }
      }
      if (ok) return v;
    }
    return null;
  }

  Future<void> _onSelect(String attr, String slug) async {
    setState(() => _selected[attr] = slug);
    final v = _matchVariation();
    if (v == null) {
      setState(() => _variation = null);
      return;
    }
    try {
      final vp = await Api.instance.product(v.id);
      if (mounted) setState(() => _variation = vp);
    } catch (_) {}
  }

  Future<void> _add({bool buyNow = false}) async {
    final p = _p!;
    int id = p.id;
    if (p.isVariable) {
      final v = _matchVariation();
      if (v == null) {
        toast(context, 'Please choose ${p.attributes.where((a) => a.forVariations).map((a) => a.name.toLowerCase()).join(' and ')}',
            error: true);
        return;
      }
      id = v.id;
    }
    final cart = context.read<CartState>();
    final ok = await cart.add(id, qty: _qty);
    if (!mounted) return;
    if (!ok) {
      toast(context, cart.error ?? 'Could not add to bag', error: true);
      return;
    }
    if (buyNow) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BagScreen()));
    } else {
      toast(context, 'Added to bag');
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error != null
            ? ErrorRetry(_error!, _load)
            : const Center(child: CircularProgressIndicator()),
      );
    }
    final shown = _variation ?? p;
    final images = (_variation?.images.isNotEmpty ?? false)
        ? [..._variation!.images, ...p.images.where((i) => !_variation!.images.contains(i))]
        : p.images;
    final shortlisted = context.watch<ShortlistState>().has(p.id);
    final busy = context.watch<CartState>().busy;
    final canBuy = shown.inStock && shown.purchasable;

    return Scaffold(
      appBar: AppBar(
        title: const Text(''),
        actions: [
          IconButton(
            icon: Icon(shortlisted ? Icons.favorite : Icons.favorite_border,
                color: shortlisted ? Brand.red : null),
            onPressed: () => toggleShortlist(context, p.id),
          ),
        ],
      ),
      body: ListView(children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(children: [
            PageView.builder(
              itemCount: images.isEmpty ? 1 : images.length,
              onPageChanged: (i) => setState(() => _image = i),
              itemBuilder: (_, i) => GestureDetector(
                onTap: images.isEmpty ? null : () => _zoom(images, i),
                child: NetImage(images.isEmpty ? null : images[i]),
              ),
            ),
            if (images.length > 1)
              Positioned(
                bottom: 10,
                left: 0,
                right: 0,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < images.length; i++)
                      Container(
                        width: i == _image ? 16 : 6,
                        height: 6,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: i == _image ? Brand.plum : Colors.white,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name, style: Theme.of(context).textTheme.headlineSmall),
            if (p.reviewCount > 0) ...[
              const SizedBox(height: 4),
              Row(children: [
                const Icon(Icons.star, size: 16, color: Brand.gold),
                Text(' ${p.rating.toStringAsFixed(1)} (${p.reviewCount} ${p.reviewCount == 1 ? 'review' : 'reviews'})',
                    style: const TextStyle(fontSize: 12, color: Brand.muted)),
              ]),
            ],
            const SizedBox(height: 8),
            PriceText(shown.prices, size: 20),
            const Text('Inclusive of all taxes',
                style: TextStyle(fontSize: 11, color: Brand.muted)),
            if (!shown.inStock)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('Out of stock',
                    style: TextStyle(color: Brand.red, fontWeight: FontWeight.w600)),
              ),
            if (p.shortDescription.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(p.shortDescription, style: const TextStyle(height: 1.4)),
            ],
            for (final a in p.attributes.where((a) => a.forVariations)) ...[
              const SizedBox(height: 16),
              Text(a.name.toUpperCase(),
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: 1)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final t in a.terms)
                  ChoiceChip(
                    label: Text(t.name),
                    showCheckmark: false,
                    selected: _selected[a.name] == t.slug,
                    labelStyle: TextStyle(
                        color: _selected[a.name] == t.slug ? Colors.white : Brand.ink),
                    onSelected: (_) => _onSelect(a.name, t.slug),
                  ),
              ]),
            ],
            const SizedBox(height: 16),
            Row(children: [
              const Text('Quantity', style: TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(width: 16),
              _QtyStepper(
                value: _qty,
                onChanged: (v) => setState(() => _qty = v.clamp(1, 20)),
              ),
            ]),
          ]),
        ),
        if (p.description.isNotEmpty)
          ExpansionTile(
            title: const Text('Product details',
                style: TextStyle(fontWeight: FontWeight.w600)),
            initiallyExpanded: true,
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [Text(p.description, style: const TextStyle(height: 1.5))],
          ),
        const ExpansionTile(
          title: Text('Shipping & returns', style: TextStyle(fontWeight: FontWeight.w600)),
          childrenPadding: EdgeInsets.fromLTRB(16, 0, 16, 16),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                'Dispatched within 1–2 working days. Cash on Delivery is available in most states; '
                'you will see the payment options for your address at checkout.',
                style: TextStyle(height: 1.5)),
          ],
        ),
        ReviewsSection(p),
        if (_related.isNotEmpty) ...[
          const SectionTitle('You may also like'),
          SizedBox(
            height: 290,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              itemCount: _related.length,
              separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => SizedBox(width: 164, child: ProductCard(_related[i])),
            ),
          ),
        ],
        const SizedBox(height: 24),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          decoration: const BoxDecoration(
              color: Colors.white, border: Border(top: BorderSide(color: Brand.line))),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: canBuy && !busy ? () => _add() : null,
                child: const Text('ADD TO BAG'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton(
                onPressed: canBuy && !busy ? () => _add(buyNow: true) : null,
                child: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(canBuy ? 'BUY NOW' : 'SOLD OUT'),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  void _zoom(List<String> images, int start) {
    Navigator.of(context).push(MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: PageView.builder(
          controller: PageController(initialPage: start),
          itemCount: images.length,
          itemBuilder: (_, i) => InteractiveViewer(
            maxScale: 4,
            child: Center(child: NetImage(images[i], fit: BoxFit.contain)),
          ),
        ),
      ),
    ));
  }
}

class _QtyStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _QtyStepper({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
            border: Border.all(color: Brand.line), borderRadius: BorderRadius.circular(4)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.remove, size: 18),
              onPressed: () => onChanged(value - 1)),
          Text('$value', style: const TextStyle(fontWeight: FontWeight.w600)),
          IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.add, size: 18),
              onPressed: () => onChanged(value + 1)),
        ]),
      );
}

class QtyStepper extends _QtyStepper {
  const QtyStepper({required super.value, required super.onChanged});
}
