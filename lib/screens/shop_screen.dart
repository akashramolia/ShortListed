import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Product listing with category chips, search, sort and endless scroll.
class ShopScreen extends StatefulWidget {
  final Category? category;
  final String? title;
  final bool onSale;
  final bool featured;
  final bool autofocusSearch;
  const ShopScreen({
    super.key,
    this.category,
    this.title,
    this.onSale = false,
    this.featured = false,
    this.autofocusSearch = false,
  });

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

const _sorts = {
  'Newest': ('date', 'desc'),
  'Popular': ('popularity', 'desc'),
  'Price: low to high': ('price', 'asc'),
  'Price: high to low': ('price', 'desc'),
  'Top rated': ('rating', 'desc'),
};

class _ShopScreenState extends State<ShopScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;
  final List<Product> _items = [];
  Category? _category;
  String _sort = 'Newest';
  int _page = 1;
  bool _loading = false;
  bool _done = false;
  String? _error;
  int _run = 0; // Drops answers that belong to an earlier search, category or sort.

  @override
  void initState() {
    super.initState();
    _category = widget.category;
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _reload();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  void _reload() {
    _items.clear();
    _page = 1;
    _done = false;
    _error = null;
    _loading = false;
    _run++;
    _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final run = _run;
    setState(() => _loading = true);
    final s = _sorts[_sort]!;
    try {
      final batch = await Api.instance.products(
        page: _page,
        perPage: 20,
        category: _category?.id,
        search: _search.text.trim(),
        orderby: s.$1,
        order: s.$2,
        onSale: widget.onSale,
        featured: widget.featured,
      );
      if (!mounted || run != _run) return;
      setState(() {
        _items.addAll(batch);
        _page++;
        _done = batch.length < 20;
      });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e.toString());
    } finally {
      if (mounted && run == _run) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cats = context.watch<ConfigState>().topCategories;
    return Scaffold(
      appBar: AppBar(
        title: Text(_category?.name ?? widget.title ?? 'Shop'),
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (v) {
              setState(() => _sort = v);
              _reload();
            },
            itemBuilder: (_) => [
              for (final k in _sorts.keys) PopupMenuItem(value: k, child: Text(k))
            ],
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: TextField(
            controller: _search,
            autofocus: widget.autofocusSearch,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search earrings, necklaces…',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        _search.clear();
                        _reload();
                      }),
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 450), _reload);
            },
          ),
        ),
        if (widget.category == null && cats.isNotEmpty)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              children: [
                _chip('All', _category == null, () {
                  setState(() => _category = null);
                  _reload();
                }),
                for (final c in cats)
                  _chip(c.name, _category?.id == c.id, () {
                    setState(() => _category = c);
                    _reload();
                  }),
              ],
            ),
          ),
        Expanded(child: _body()),
      ]),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          showCheckmark: false,
          labelStyle: TextStyle(color: selected ? Colors.white : Brand.ink, fontSize: 12),
          onSelected: (_) => onTap(),
        ),
      );

  Widget _body() {
    if (_items.isEmpty && _error != null) return ErrorRetry(_error!, _reload);
    if (_items.isEmpty && _loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_items.isEmpty) {
      return const Center(child: Text('No products found.'));
    }
    return RefreshIndicator(
      onRefresh: () async => _reload(),
      child: CustomScrollView(controller: _scroll, slivers: [
        SliverPadding(
          padding: const EdgeInsets.all(12),
          sliver: SliverGrid(
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: .62,
            ),
            delegate: SliverChildBuilderDelegate(
              (_, i) => ProductCard(_items[i]),
              childCount: _items.length,
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : _done
                      ? const SizedBox.shrink()
                      : const SizedBox(height: 24),
            ),
          ),
        ),
      ]),
    );
  }
}
