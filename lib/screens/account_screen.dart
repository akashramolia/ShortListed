import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../api/api.dart';
import '../config.dart';
import '../models.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'payment_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthState>();
    return Scaffold(
      appBar: AppBar(title: const Text('My Account')),
      body: auth.signedIn ? const _Signedin() : const _SignIn(),
    );
  }
}

class _Signedin extends StatelessWidget {
  const _Signedin();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthState>().user!;
    return ListView(children: [
      Container(
        color: Brand.plum,
        padding: const EdgeInsets.all(20),
        child: Row(children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: Brand.gold,
            child: Text(user.displayName.isEmpty ? '?' : user.displayName[0].toUpperCase(),
                style: const TextStyle(fontSize: 22, color: Colors.white)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Hello, ${user.displayName}',
                  style: const TextStyle(
                      color: Colors.white, fontSize: 18, fontWeight: FontWeight.w600)),
              Text(user.email, style: const TextStyle(color: Brand.sand)),
            ]),
          ),
        ]),
      ),
      ListTile(
        leading: const Icon(Icons.receipt_long_outlined),
        title: const Text('My Orders'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const OrdersScreen())),
      ),
      const Divider(),
      if (user.billing.address1.isNotEmpty) ...[
        ListTile(
          leading: const Icon(Icons.location_on_outlined),
          title: const Text('Saved address'),
          subtitle: Text([
            user.billing.address1,
            user.billing.city,
            indianStates[user.billing.state] ?? user.billing.state,
            user.billing.postcode
          ].where((s) => s.isNotEmpty).join(', ')),
        ),
        const Divider(),
      ],
      ListTile(
        leading: const Icon(Icons.logout),
        title: const Text('Sign out'),
        onTap: () async {
          await context.read<AuthState>().logout();
          if (context.mounted) await context.read<CartState>().moveToNewSession();
        },
      ),
    ]);
  }
}

class _SignIn extends StatefulWidget {
  const _SignIn();
  @override
  State<_SignIn> createState() => _SignInState();
}

class _SignInState extends State<_SignIn> {
  bool _register = false;
  bool _hide = true;
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    for (final c in [_email, _password, _name, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final auth = context.read<AuthState>();
    try {
      if (_register) {
        await auth.register(
            _email.text.trim(), _password.text, _name.text.trim(), _phone.text.trim());
      } else {
        await auth.login(_email.text.trim(), _password.text);
      }
      if (mounted) await context.read<CartState>().moveToNewSession();
    } catch (e) {
      if (mounted) {
        final msg = e is ApiException && e.status == 404
            ? 'Sign-in is not set up on the store yet. Please install the ShortListed App API plugin.'
            : e.toString();
        toast(context, msg, error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.watch<AuthState>().busy;
    return Form(
      key: _form,
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Text(_register ? 'Create your account' : 'Welcome back',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 4),
        Text(
            _register
                ? 'Track orders and check out faster.'
                : 'Sign in to see your orders and saved address.',
            style: const TextStyle(color: Brand.muted)),
        const SizedBox(height: 20),
        if (_register) ...[
          TextFormField(
            controller: _name,
            decoration: const InputDecoration(labelText: 'First name'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Mobile number'),
            validator: (v) =>
                RegExp(r'^[6-9]\d{9}$').hasMatch((v ?? '').trim()) ? null : 'Enter a 10-digit mobile number',
          ),
          const SizedBox(height: 12),
        ],
        TextFormField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: InputDecoration(labelText: _register ? 'Email' : 'Email or username'),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Required' : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _password,
          obscureText: _hide,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(
            labelText: 'Password',
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
          validator: (v) => (v ?? '').length < (_register ? 8 : 1)
              ? (_register ? 'At least 8 characters' : 'Required')
              : null,
        ),
        if (!_register)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => _WebPage(
                      title: 'Reset password',
                      url: '${AppConfig.storeUrl}/my-account/lost-password/'))),
              child: const Text('Forgot password?'),
            ),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text(_register ? 'CREATE ACCOUNT' : 'SIGN IN'),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: () => setState(() => _register = !_register),
          child: Text(_register
              ? 'Already have an account? Sign in'
              : 'New here? Create an account'),
        ),
      ]),
    );
  }
}

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});
  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Future<List<OrderSummary>> _f = Api.instance.orders();

  static const _statusColors = {
    'completed': Brand.green,
    'processing': Brand.gold,
    'on-hold': Brand.gold,
    'pending': Brand.muted,
    'cancelled': Brand.red,
    'failed': Brand.red,
    'refunded': Brand.muted,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('My Orders')),
        body: FutureBuilder<List<OrderSummary>>(
          future: _f,
          builder: (_, s) {
            if (s.hasError) {
              return ErrorRetry(
                  s.error.toString(), () => setState(() => _f = Api.instance.orders()));
            }
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            if (s.data!.isEmpty) return const Center(child: Text('No orders yet.'));
            return RefreshIndicator(
              onRefresh: () async {
                setState(() => _f = Api.instance.orders());
                await _f;
              },
              child: ListView.separated(
                padding: const EdgeInsets.all(12),
                itemCount: s.data!.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final o = s.data![i];
                  final color = _statusColors[o.status] ?? Brand.muted;
                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: Brand.line),
                        borderRadius: BorderRadius.circular(6)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Text('Order #${o.number}',
                            style: const TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                              color: color.withValues(alpha: .12),
                              borderRadius: BorderRadius.circular(10)),
                          child: Text(o.status.replaceAll('-', ' ').toUpperCase(),
                              style: TextStyle(
                                  fontSize: 10, color: color, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Text(o.date, style: const TextStyle(fontSize: 12, color: Brand.muted)),
                      const SizedBox(height: 8),
                      for (final l in o.lines) Text(l, style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Text(inr(o.total), style: const TextStyle(fontWeight: FontWeight.w700)),
                        const Spacer(),
                        if (o.payUrl != null)
                          SizedBox(
                            width: 110,
                            child: FilledButton(
                              style: FilledButton.styleFrom(minimumSize: const Size(110, 36)),
                              onPressed: () async {
                                final url = await Api.instance.payLink(o.id, o.payUrl!);
                                if (!context.mounted) return;
                                await Navigator.of(context).push<bool>(MaterialPageRoute(
                                    builder: (_) =>
                                        PaymentScreen(url: url, orderId: o.id)));
                                if (mounted) setState(() => _f = Api.instance.orders());
                              },
                              child: const Text('PAY NOW'),
                            ),
                          ),
                      ]),
                    ]),
                  );
                },
              ),
            );
          },
        ),
      );
}

class _WebPage extends StatelessWidget {
  final String title;
  final String url;
  const _WebPage({required this.title, required this.url});

  @override
  Widget build(BuildContext context) => PaymentScreen(url: url, orderId: 0, title: title);
}
