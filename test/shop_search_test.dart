import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlisted/api/api.dart';
import 'package:shortlisted/screens/shop_screen.dart';
import 'package:shortlisted/state/app_state.dart';

void main() {
  final asked = <String, Completer<http.Response>>{};

  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    // Every answer waits until the test sends it.
    http.runWithClient(
        () => Api.instance,
        () => MockClient((r) =>
            (asked[r.url.queryParameters['search'] ?? ''] = Completer<http.Response>()).future));
  });

  void answer(String search, String name) => asked[search]!.complete(http.Response(
      jsonEncode([
        {
          'id': name.hashCode,
          'name': name,
          'prices': {'price': '129900', 'regular_price': '129900', 'currency_minor_unit': 2},
        }
      ]),
      200,
      headers: {'content-type': 'application/json'}));

  for (final lateFirst in [true, false]) {
    testWidgets(
        'a search typed while products load shows only its own results '
        '(old answer ${lateFirst ? 'first' : 'last'})', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 844 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      asked.clear();
      await tester.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider(create: (_) => ShortlistState()),
        ChangeNotifierProvider(create: (_) => ConfigState()),
      ], child: const MaterialApp(home: ShopScreen())));
      await tester.pump();
      expect(asked.keys, ['']);

      await tester.enterText(find.byType(TextField), 'ring');
      await tester.pump(const Duration(milliseconds: 500));
      expect(asked.keys, ['', 'ring']);

      if (lateFirst) {
        answer('', 'Old necklace');
        await tester.pump();
        await tester.pump();
        expect(find.text('Old necklace'), findsNothing);
        answer('ring', 'Tide ring');
      } else {
        answer('ring', 'Tide ring');
        await tester.pump();
        await tester.pump();
        answer('', 'Old necklace');
      }
      await tester.pumpAndSettle();
      expect(find.text('Tide ring'), findsOneWidget);
      expect(find.text('Old necklace'), findsNothing);
    });
  }
}
