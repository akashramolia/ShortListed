import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/shortlist_sheets.dart';

/// Saved products, grouped by the customer's own categories.
class ShortlistScreen extends StatefulWidget {
  const ShortlistScreen({super.key});
  @override
  State<ShortlistScreen> createState() => _ShortlistScreenState();
}

class _ShortlistScreenState extends State<ShortlistScreen> {
  static const _batch = 100; // The Store API's page limit.
  Map<int, Product> _products = {};
  Set<int> _loadedIds = {};
  bool _loading = false;
  String? _error;

  Future<void> _load() async {
    if (_loading) return;
    final ids = context.read<ShortlistState>().ids.toList();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final found = <int, Product>{};
      for (var i = 0; i < ids.length; i += _batch) {
        final part = ids.skip(i).take(_batch).toList();
        for (final p in await Api.instance.products(include: part, perPage: _batch)) {
          found[p.id] = p;
        }
      }
      if (mounted) {
        setState(() {
          _products = found;
          _loadedIds = ids.toSet();
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = context.watch<ShortlistState>();
    final missing = list.ids.difference(_loadedIds).isNotEmpty;
    if (missing && !_loading && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _load();
      });
    }
    final empty = list.ids.isEmpty && list.categories.isEmpty;
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Shortlist'),
        actions: [
          if (!empty)
            IconButton(
              tooltip: 'New category',
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: () => editCategory(context),
            ),
        ],
      ),
      body: empty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Tap the heart on any piece you love and it will be saved here.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : missing && _error != null
              ? ErrorRetry(_error!, _load)
              : missing && _products.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          for (final c in list.categories) ..._section(list, c),
                          ..._section(list, null),
                          const SliverToBoxAdapter(child: SizedBox(height: 24)),
                        ],
                      ),
                    ),
    );
  }

  List<Widget> _section(ShortlistState list, ShortlistCategory? category) {
    // Products the store no longer sells are left out.
    final items = [for (final id in list.idsIn(category)) ?_products[id]];
    if (category == null && items.isEmpty) return const [];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 4, 0),
          child: Row(children: [
            Expanded(
              child: Row(children: [
                Flexible(
                  child: Text(category?.name ?? otherSaved,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall),
                ),
                const SizedBox(width: 10),
                Text(itemCount(items.length),
                    style: const TextStyle(fontSize: 12, color: Brand.muted)),
              ]),
            ),
            if (category != null)
              PopupMenuButton<void>(
                tooltip: 'Options for ${category.name}',
                itemBuilder: (_) => [
                  PopupMenuItem(
                      onTap: () => editCategory(context, category),
                      child: const Text('Rename')),
                  PopupMenuItem(
                      onTap: () => deleteCategory(context, category),
                      child: const Text('Delete')),
                ],
              ),
          ]),
        ),
      ),
      if (items.isEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(
                'Nothing here yet. Save a piece to this category, or move one into it.',
                style: TextStyle(color: Brand.muted)),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.all(12),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              // Square photo, then name and price at the phone's text size, then Move.
              mainAxisExtent: (MediaQuery.sizeOf(context).width - 36) / 2 +
                  MediaQuery.textScalerOf(context).scale(82) +
                  66,
            ),
            itemCount: items.length,
            itemBuilder: (_, i) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: ProductCard(items[i])),
                TextButton.icon(
                  onPressed: () => pickCategory(context, items[i].id),
                  icon: const Icon(Icons.drive_file_move_outline, size: 18),
                  label: const Text('Move'),
                ),
              ],
            ),
          ),
        ),
    ];
  }
}
