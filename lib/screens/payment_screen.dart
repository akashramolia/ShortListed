import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shows the store's own payment page (for example Razorpay) for an order
/// and pops with `true` once the store's "order received" page loads.
/// Works with any WooCommerce gateway that redirects to a payment page.
class PaymentScreen extends StatefulWidget {
  final String url;
  final int orderId;
  final String? title;
  const PaymentScreen({super.key, required this.url, required this.orderId, this.title});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final WebViewController _web;
  int _progress = 0;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onProgress: (p) => setState(() => _progress = p),
        onNavigationRequest: (req) {
          if (_isSuccess(req.url)) {
            _finish(true);
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
        onPageStarted: (url) {
          if (_isSuccess(url)) _finish(true);
        },
      ))
      ..loadRequest(Uri.parse(widget.url));
  }

  bool _isSuccess(String url) =>
      url.contains('/order-received/') || url.contains('order-received=');

  void _finish(bool paid) {
    if (_finished) return;
    _finished = true;
    Navigator.of(context).pop(paid);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.title ?? 'Pay for order #${widget.orderId}'),
          leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () async {
              // Other store pages, such as password reset, have no order to keep.
              if (widget.orderId == 0) return _finish(false);
              final leave = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text('Cancel payment?'),
                  content: const Text(
                      'Your order is saved. You can pay for it later from My Orders.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(c, false),
                        child: const Text('Keep paying')),
                    TextButton(
                        onPressed: () => Navigator.pop(c, true), child: const Text('Leave')),
                  ],
                ),
              );
              if (leave == true) _finish(false);
            },
          ),
          bottom: _progress < 100
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(2),
                  child: LinearProgressIndicator(value: _progress / 100, minHeight: 2))
              : null,
        ),
        body: WebViewWidget(controller: _web),
      );
}
