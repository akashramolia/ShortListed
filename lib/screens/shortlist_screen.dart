import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../widgets/common.dart';

class ShortlistScreen extends StatefulWidget {
  const ShortlistScreen({super.key});
  @override
  State<ShortlistScreen> createState() => _ShortlistScreenState();
}

class _ShortlistScreenState extends State<ShortlistScreen> {
  List<Product> _products = [];
  Set<int> _loadedIds = {};
  bool _loading = false;
  String? _error;

  Future<void> _load(Set<int> ids) async {
    if (ids.isEmpty) {
      setState(() {
        _products = [];
        _loadedIds = {};
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final p = await Api.instance.products(include: ids.toList(), perPage: 100);
      if (mounted) {
        setState(() {
          _products = p;
          _loadedIds = {...ids};
          _error = null;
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
    final ids = context.watch<ShortlistState>().ids;
    final visible = _products.where((p) => ids.contains(p.id)).toList();
    if (!_loading && ids.difference(_loadedIds).isNotEmpty && _error == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _load({...ids}));
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My Shortlist')),
      body: ids.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'Tap the heart on any piece you love and it will be saved here.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : _error != null && visible.isEmpty
              ? ErrorRetry(_error!, () => _load({...ids}))
              : visible.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : RefreshIndicator(
                      onRefresh: () => _load({...ids}),
                      child: ProductGrid(visible),
                    ),
    );
  }
}
