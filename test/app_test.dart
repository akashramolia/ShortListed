import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlisted/main.dart';
import 'package:shortlisted/models.dart';
import 'package:shortlisted/state/app_state.dart';
import 'package:shortlisted/widgets/common.dart';

void main() {
  test('rupee formatting uses Indian grouping', () {
    expect(inr(1299), '₹1,299');
    expect(inr(125000), '₹1,25,000');
    expect(inr(99.5), '₹99.50');
  });

  test('Store API cart parses minor-unit prices, fees and COD-free methods', () {
    final cart = Cart.fromJson({
      'items': [
        {
          'key': 'abc',
          'id': 12,
          'name': 'Kundan Jhumka',
          'quantity': 2,
          'images': [],
          'prices': {'price': '129900', 'currency_minor_unit': 2},
          'totals': {'line_subtotal': '259800', 'line_subtotal_tax': '0'},
        }
      ],
      'fees': [
        {'name': 'Bag reward: 15% off', 'totals': {'total': '-38970'}}
      ],
      'payment_methods': ['razorpay'],
      'totals': {
        'currency_minor_unit': 2,
        'total_items': '259800',
        'total_items_tax': '0',
        'total_price': '220830',
      },
    });
    expect(cart.subtotal, 2598);
    expect(cart.total, 2208.30);
    expect(cart.fees.single.total, -389.70);
    expect(cart.paymentMethods, ['razorpay']);
    expect(cart.items.single.lineTotal, 2598);
  });

  testWidgets('app opens on Home with the five tabs', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider(create: (_) => CartState()),
      ChangeNotifierProvider(create: (_) => AuthState()),
      ChangeNotifierProvider(create: (_) => ShortlistState()),
      ChangeNotifierProvider(create: (_) => ConfigState()),
    ], child: const ShortListedApp()));
    await tester.pump();
    for (final t in ['Home', 'Shop', 'Shortlist', 'Bag', 'Account']) {
      expect(find.text(t), findsWidgets);
    }
  });
}
