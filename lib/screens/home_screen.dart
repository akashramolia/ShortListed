import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'shop_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<List<Product>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<List<Product>>> _load() async {
    final r = await Future.wait([
      Api.instance.products(featured: true, perPage: 8),
      Api.instance.products(perPage: 8),
      Api.instance.products(onSale: true, perPage: 8),
    ]);
    return r;
  }

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await context.read<ConfigState>().load();
    await _future;
  }

  void _openShop({Category? category, String? title, bool onSale = false, bool featured = false}) {
    Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ShopScreen(
            category: category, title: title, onSale: onSale, featured: featured)));
  }

  @override
  Widget build(BuildContext context) {
    final cfg = context.watch<ConfigState>();
    return Scaffold(
      appBar: AppBar(
        title: const Text(AppConfig.storeName),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ShopScreen(autofocusSearch: true))),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: FutureBuilder<List<List<Product>>>(
          future: _future,
          builder: (context, snap) {
            return ListView(
              children: [
                _hero(cfg),
                if (cfg.config.welcomeCoupon.isNotEmpty) _welcome(cfg.config),
                if (cfg.topCategories.isNotEmpty) ...[
                  const SectionTitle('Shop by category'),
                  SizedBox(
                    height: 116,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: cfg.topCategories.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (_, i) {
                        final c = cfg.topCategories[i];
                        return GestureDetector(
                          onTap: () => _openShop(category: c),
                          child: SizedBox(
                            width: 78,
                            child: Column(children: [
                              ClipOval(
                                  child: SizedBox(
                                      width: 72, height: 72, child: NetImage(c.image))),
                              const SizedBox(height: 6),
                              Text(c.name,
                                  maxLines: 2,
                                  textAlign: TextAlign.center,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12)),
                            ]),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                if (snap.hasError)
                  SizedBox(
                      height: 300,
                      child: ErrorRetry(snap.error.toString(), _refresh))
                else if (!snap.hasData)
                  const Padding(
                    padding: EdgeInsets.all(48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else ...[
                  if (snap.data![0].isNotEmpty) ...[
                    SectionTitle('Bestsellers',
                        onMore: () => _openShop(title: 'Bestsellers', featured: true)),
                    _strip(snap.data![0]),
                  ],
                  SectionTitle('New arrivals', onMore: () => _openShop(title: 'New arrivals')),
                  _strip(snap.data![1]),
                  if (snap.data![2].isNotEmpty) ...[
                    SectionTitle('On sale',
                        onMore: () => _openShop(title: 'On sale', onSale: true)),
                    _strip(snap.data![2]),
                  ],
                ],
                _promises(),
                const SizedBox(height: 24),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _hero(ConfigState cfg) {
    final banners = cfg.config.banners;
    if (banners.isEmpty) {
      return Container(
        constraints: const BoxConstraints(minHeight: 180),
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          gradient: const LinearGradient(colors: [Brand.plum, Brand.plumDark]),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Jewellery, shortlisted for you',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall!
                    .copyWith(color: Colors.white)),
            const SizedBox(height: 6),
            const Text('Handpicked earrings, necklaces and more',
                style: TextStyle(color: Brand.sand)),
            const SizedBox(height: 14),
            SizedBox(
              width: 140,
              child: FilledButton(
                style: FilledButton.styleFrom(
                    backgroundColor: Brand.gold, minimumSize: const Size(140, 40)),
                onPressed: () => _openShop(title: 'All jewellery'),
                child: const Text('SHOP NOW'),
              ),
            ),
          ],
        ),
      );
    }
    return SizedBox(
      height: 200,
      child: PageView.builder(
        controller: PageController(viewportFraction: .92),
        itemCount: banners.length,
        itemBuilder: (_, i) {
          final b = banners[i];
          final cat = cfg.categories.where((c) => c.id == b.categoryId).firstOrNull;
          return GestureDetector(
            onTap: () => _openShop(category: cat, title: cat == null ? b.title : null),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(6)),
              child: Stack(fit: StackFit.expand, children: [
                NetImage(b.image),
                if (b.title.isNotEmpty)
                  Container(
                    alignment: Alignment.bottomLeft,
                    padding: const EdgeInsets.all(16),
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black54]),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(b.title,
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w700)),
                        if (b.subtitle.isNotEmpty)
                          Text(b.subtitle, style: const TextStyle(color: Colors.white70)),
                      ],
                    ),
                  ),
              ]),
            ),
          );
        },
      ),
    );
  }

  Widget _welcome(StoreConfig c) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: Brand.gold, style: BorderStyle.solid),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(children: [
          const Icon(Icons.card_giftcard, color: Brand.gold),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(
                  text: '${c.welcomePct}% off your first order. ',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const TextSpan(text: 'Use code '),
              TextSpan(
                  text: c.welcomeCoupon,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.plum)),
            ])),
          ),
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: c.welcomeCoupon));
              toast(context, 'Code ${c.welcomeCoupon} copied');
            },
            child: const Text('COPY'),
          ),
        ]),
      );

  Widget _strip(List<Product> products) => SizedBox(
        height: 290,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: products.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 164, child: ProductCard(products[i])),
        ),
      );

  Widget _promises() {
    const items = [
      (Icons.local_shipping_outlined, 'Free shipping', 'on eligible orders'),
      (Icons.verified_outlined, 'Quality checked', 'before dispatch'),
      (Icons.lock_outline, 'Secure payments', 'UPI, cards, COD'),
    ];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 20, 12, 0),
      padding: const EdgeInsets.symmetric(vertical: 16),
      color: Brand.blush,
      child: Row(
        children: [
          for (final i in items)
            Expanded(
              child: Column(children: [
                Icon(i.$1, color: Brand.plum),
                const SizedBox(height: 6),
                Text(i.$2,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                Text(i.$3, style: const TextStyle(fontSize: 11, color: Brand.muted)),
              ]),
            ),
        ],
      ),
    );
  }
}
