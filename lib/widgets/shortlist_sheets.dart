import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'common.dart';

const otherSaved = 'Other saved items';

/// Heart button: removes a saved product, or saves it and asks for a category.
Future<void> toggleShortlist(BuildContext context, int productId) async {
  final saved = await context.read<ShortlistState>().toggle(productId);
  if (saved && context.mounted) await pickCategory(context, productId, justSaved: true);
}

/// Asks which category a saved product belongs to.
Future<void> pickCategory(BuildContext context, int productId, {bool justSaved = false}) =>
    showAppSheet(context, (_) => _CategoryPicker(productId, justSaved));

/// Bottom sheet above the tab bar that moves up with the keyboard.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) =>
    showModalBottomSheet<T>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (c) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: builder(c),
          ),
        ),
      ),
    );

class _CategoryPicker extends StatelessWidget {
  final int productId;
  final bool justSaved;
  const _CategoryPicker(this.productId, this.justSaved);

  Future<void> _choose(BuildContext context, ShortlistCategory? c) async {
    await context.read<ShortlistState>().move(productId, c);
    if (!context.mounted) return;
    toast(context, c == null ? 'Moved to $otherSaved' : 'Saved to ${c.name}');
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final list = context.watch<ShortlistState>();
    final current = list.categoryOf(productId);
    Widget option(ShortlistCategory? c) => ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(c == null ? Icons.favorite_border : Icons.folder_outlined,
              color: Brand.gold),
          title: Text(c?.name ?? otherSaved),
          trailing:
              c?.id == current?.id ? const Icon(Icons.check, color: Brand.plum) : null,
          onTap: () => _choose(context, c),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(justSaved ? 'Saved to your shortlist' : 'Move to a category',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
            list.categories.isEmpty
                ? 'Create a category to keep similar pieces together.'
                : 'Choose a category, or create a new one.',
            style: const TextStyle(color: Brand.muted)),
        const SizedBox(height: 8),
        for (final c in list.categories) option(c),
        if (!justSaved && current != null) option(null),
        const SizedBox(height: 12),
        _NameForm(
          label: 'New category',
          button: 'CREATE & SAVE',
          onSubmit: (name) async {
            final c = await context.read<ShortlistState>().create(name);
            if (context.mounted) await _choose(context, c);
            return null;
          },
        ),
        if (justSaved)
          Center(
            child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Skip for now')),
          ),
      ],
    );
  }
}

/// Creates a category, or renames [category] when given.
Future<void> editCategory(BuildContext context, [ShortlistCategory? category]) =>
    showAppSheet(
      context,
      (c) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(category == null ? 'New category' : 'Rename category',
              style: Theme.of(c).textTheme.headlineSmall),
          const SizedBox(height: 16),
          _NameForm(
            label: 'Category name',
            button: category == null ? 'CREATE' : 'SAVE',
            initial: category?.name ?? '',
            onSubmit: (name) async {
              final list = c.read<ShortlistState>();
              final same = list.named(name);
              if (same != null && same.id != category?.id) {
                return 'You already have a category with this name.';
              }
              category == null ? await list.create(name) : await list.rename(category, name);
              if (c.mounted) Navigator.of(c).pop();
              return null;
            },
          ),
        ],
      ),
    );

Future<void> deleteCategory(BuildContext context, ShortlistCategory category) async {
  final list = context.read<ShortlistState>();
  final n = list.idsIn(category).length;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Delete “${category.name}”?'),
      content: Text(n == 0
          ? 'This category is empty.'
          : 'Its ${itemCount(n)} will stay in your shortlist, under $otherSaved.'),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancel')),
        TextButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete')),
      ],
    ),
  );
  if (ok == true) await list.delete(category);
}

String itemCount(int n) => n == 1 ? '1 item' : '$n items';

/// One text field and a button. [onSubmit] may return an error message.
class _NameForm extends StatefulWidget {
  final String label;
  final String button;
  final String initial;
  final Future<String?> Function(String name) onSubmit;
  const _NameForm(
      {required this.label, required this.button, required this.onSubmit, this.initial = ''});

  @override
  State<_NameForm> createState() => _NameFormState();
}

class _NameFormState extends State<_NameForm> {
  late final _name = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = ShortlistState.cleanName(_name.text);
    final error = name.isEmpty ? 'Please enter a name.' : await widget.onSubmit(name);
    if (mounted) setState(() => _error = error);
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        TextField(
          controller: _name,
          maxLength: ShortlistState.nameMax,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'e.g. Wedding, Gifts',
            errorText: _error,
            counterText: '',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: _submit, child: Text(widget.button)),
      ]);
}
