import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../main.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import 'common.dart';
import 'shortlist_sheets.dart';

/// Reviews on the product page. The store decides who may write one and sends
/// a waiting review only to its author.
class ReviewsSection extends StatefulWidget {
  final Product product;
  const ReviewsSection(this.product, {super.key});

  @override
  State<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends State<ReviewsSection> {
  ReviewPage? _first;
  final List<Review> _reviews = [];
  int _page = 0;
  bool _loading = false;
  String? _error;
  int? _userId;
  int _run = 0; // Drops answers that belong to an earlier customer.

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = context.watch<AuthState>().user?.id;
    if (_run == 0 || userId != _userId) {
      _userId = userId;
      _reload();
    }
  }

  Future<void> _reload() {
    _first = null;
    _reviews.clear();
    _page = 0;
    return _loadMore();
  }

  Future<void> _loadMore() async {
    final run = ++_run;
    _loading = true;
    _error = null;
    if (mounted) setState(() {});
    try {
      final r = await Api.instance.reviews(widget.product, page: _page + 1);
      if (!mounted || run != _run) return;
      setState(() {
        _page++;
        if (_page == 1) _first = r;
        // A review approved meanwhile shifts the pages, so skip repeats.
        final seen = {for (final x in _reviews) x.id};
        _reviews.addAll(r.reviews.where((x) => !seen.contains(x.id)));
        _loading = false;
      });
    } catch (e) {
      if (!mounted || run != _run) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _write() async {
    final sent = await showAppSheet<bool>(context, (_) => _ReviewForm(widget.product));
    if (sent != true || !mounted) return;
    toast(context, 'Thank you! Your review will appear for everyone once we approve it.');
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final first = _first;
    if (first != null && first.state == ReviewState.closed && _reviews.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Reviews', style: Theme.of(context).textTheme.headlineSmall),
        if (first != null) ...[
          if (first.count > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [
                Stars(first.average.round()),
                Text('  ${first.average.toStringAsFixed(1)} (${first.count})',
                    style: const TextStyle(color: Brand.muted)),
              ]),
            )
          else if (_reviews.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('No reviews yet.', style: TextStyle(color: Brand.muted)),
            ),
          const SizedBox(height: 12),
          _action(first.state),
          for (final r in _reviews) _ReviewTile(r),
        ],
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Brand.muted)),
          TextButton(onPressed: _loadMore, child: const Text('Try again')),
        ] else if (first != null && _page < first.pages)
          Center(
              child:
                  TextButton(onPressed: _loadMore, child: const Text('Show more reviews'))),
      ]),
    );
  }

  Widget _action(ReviewState state) => switch (state) {
        ReviewState.ok =>
          OutlinedButton(onPressed: _write, child: const Text('WRITE A REVIEW')),
        ReviewState.signIn => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Bought this piece? Sign in to review it.',
                style: TextStyle(color: Brand.muted)),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => RootShell.goTo(context, 4),
              child: const Text('Sign in'),
            ),
          ]),
        ReviewState.notBought => const Text(
            'Only customers who have bought this piece can review it.',
            style: TextStyle(color: Brand.muted)),
        ReviewState.alreadyReviewed ||
        ReviewState.closed ||
        ReviewState.unavailable =>
          const SizedBox.shrink(),
      };
}

class Stars extends StatelessWidget {
  final int rating;
  const Stars(this.rating, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$rating out of 5 stars',
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= rating ? Icons.star : Icons.star_border, size: 16, color: Brand.gold),
        ]),
      );
}

class _ReviewTile extends StatelessWidget {
  final Review review;
  const _ReviewTile(this.review);

  @override
  Widget build(BuildContext context) {
    final r = review;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: r.pending ? Brand.blush : Colors.white,
        border: Border.all(color: Brand.line),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Stars(r.rating),
          const Spacer(),
          Text(r.date, style: const TextStyle(fontSize: 12, color: Brand.muted)),
        ]),
        const SizedBox(height: 6),
        Text(r.mine ? '${r.author} (you)' : r.author,
            style: const TextStyle(fontWeight: FontWeight.w600)),
        if (r.verified)
          const Text('Verified buyer', style: TextStyle(fontSize: 12, color: Brand.green)),
        const SizedBox(height: 6),
        Text(r.text, style: const TextStyle(height: 1.4)),
        if (r.pending) ...[
          const SizedBox(height: 10),
          const Row(children: [
            Icon(Icons.hourglass_top, size: 16, color: Brand.plum),
            SizedBox(width: 6),
            Expanded(
              child: Text('Waiting for approval. Only you can see it for now.',
                  style: TextStyle(fontSize: 12, color: Brand.plum)),
            ),
          ]),
        ],
      ]),
    );
  }
}

/// Stars and text. Closes with true once the store has the review.
class _ReviewForm extends StatefulWidget {
  final Product product;
  const _ReviewForm(this.product);

  @override
  State<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends State<_ReviewForm> {
  final _text = TextEditingController();
  int _rating = 0;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (_rating == 0 || text.isEmpty) {
      setState(() => _error = _rating == 0
          ? 'Please choose a star rating.'
          : 'Please write a few words about the piece.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.addReview(widget.product.id, _rating, text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Review this piece', style: Theme.of(context).textTheme.headlineSmall),
          Text(widget.product.name, style: const TextStyle(color: Brand.muted)),
          const SizedBox(height: 8),
          Row(children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: i == 1 ? '1 star' : '$i stars',
                onPressed: _busy ? null : () => setState(() => _rating = i),
                icon: Icon(i <= _rating ? Icons.star : Icons.star_border,
                    size: 32, color: Brand.gold),
              ),
          ]),
          const SizedBox(height: 8),
          TextField(
            controller: _text,
            enabled: !_busy,
            minLines: 3,
            maxLines: 6,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
                labelText: 'Your review', alignLabelWithHint: true),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, style: const TextStyle(color: Brand.red)),
            ),
          const SizedBox(height: 8),
          const Text('We check every review before it appears for other shoppers.',
              style: TextStyle(fontSize: 12, color: Brand.muted)),
          const SizedBox(height: 12),
          FilledButton(
              onPressed: _busy ? null : _send,
              child: Text(_busy ? 'SENDING…' : 'SEND REVIEW')),
        ],
      );
}
