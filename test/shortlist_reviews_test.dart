import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shortlisted/api/api.dart';
import 'package:shortlisted/models.dart';
import 'package:shortlisted/screens/shortlist_screen.dart';
import 'package:shortlisted/state/app_state.dart';
import 'package:shortlisted/widgets/common.dart';
import 'package:shortlisted/widgets/reviews_section.dart';

Map<String, dynamic> productJson(int id) => {
      'id': id,
      'name': 'Piece $id',
      'prices': {'price': '129900', 'regular_price': '159900', 'currency_minor_unit': 2},
    };

Map<String, dynamic> reviewJson(int id, {bool pending = false}) => {
      'id': id,
      'author': 'Asha',
      'date': 'December 25, 2026',
      'rating': 5,
      'text': 'Lovely piece $id',
      'verified': true,
      'pending': pending,
      'mine': pending,
    };

/// The fake store: set per test.
late http.Response Function(http.Request) store;

http.Response json(Object data, [int status = 200]) =>
    http.Response(jsonEncode(data), status, headers: {'content-type': 'application/json'});

Future<ShortlistState> loaded() async {
  final s = ShortlistState();
  await s.load();
  return s;
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    // Api keeps the client it is first created with.
    http.runWithClient(() => Api.instance, () => MockClient((r) async => store(r)));
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, Widget child,
      {ShortlistState? shortlist, AuthState? auth}) async {
    // A normal phone.
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider.value(value: shortlist ?? ShortlistState()),
      ChangeNotifierProvider.value(value: auth ?? AuthState()),
    ], child: MaterialApp(home: child)));
    await tester.pumpAndSettle();
  }

  group('shortlist categories', () {
    test('items saved by an older app version load without a category', () async {
      SharedPreferences.setMockInitialValues({
        'shortlist': ['3', '7']
      });
      final s = await loaded();
      expect(s.idsIn(null), [7, 3]);
      expect(s.categories, isEmpty);
    });

    test('categories survive a restart; delete keeps the items', () async {
      final a = await loaded();
      await a.toggle(3);
      await a.toggle(7);
      final wedding = await a.create('  Wedding   set ');
      expect(wedding.name, 'Wedding set');
      expect((await a.create('wedding SET')).id, wedding.id);
      await a.move(3, wedding);

      final b = await loaded();
      expect(b.idsIn(b.categories.single), [3]);
      expect(b.idsIn(null), [7]);
      await b.rename(b.categories.single, 'Bridal');
      expect(b.categoryOf(3)!.name, 'Bridal');
      await b.delete(b.categories.single);

      final c = await loaded();
      expect(c.categories, isEmpty);
      expect(c.idsIn(null), [7, 3]);
    });

    test('an item removed and saved again starts without a category', () async {
      final s = await loaded();
      await s.toggle(3);
      await s.move(3, await s.create('Gifts'));
      expect(await s.toggle(3), isFalse);
      expect(await s.toggle(3), isTrue);
      expect(s.categoryOf(3), isNull);
    });

    testWidgets('the heart asks for a category and saves into a new one', (tester) async {
      final s = ShortlistState();
      await pump(
          tester,
          Scaffold(
              body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                      width: 170,
                      height: 290,
                      child: ProductCard(Product.fromJson(productJson(3)))))),
          shortlist: s);
      await tester.tap(find.byIcon(Icons.favorite_border));
      await tester.pumpAndSettle();
      expect(find.text('Saved to your shortlist'), findsOneWidget);
      await tester.tap(find.text('CREATE & SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter a name.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Wedding');
      await tester.tap(find.text('CREATE & SAVE'));
      await tester.pumpAndSettle();
      expect(find.text('Saved to your shortlist'), findsNothing);
      expect(s.categoryOf(3)!.name, 'Wedding');
    });

    testWidgets('the shortlist page groups items and moves them', (tester) async {
      store = (r) => json([
            for (final id in r.url.queryParameters['include']!.split(',')) productJson(int.parse(id))
          ]);
      final s = ShortlistState();
      await s.toggle(3);
      await s.toggle(7);
      await s.move(3, await s.create('Wedding'));
      await s.create('Gifts');
      await pump(tester, const ShortlistScreen(), shortlist: s);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('Wedding') < y('Piece 3'), isTrue);
      expect(y('Piece 3') < y('Gifts'), isTrue);
      expect(find.textContaining('Nothing here yet'), findsOneWidget);
      expect(find.text('Other saved items'), findsOneWidget);

      await tester.tap(find.text('Move').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Gifts'));
      await tester.pumpAndSettle();
      expect(s.categoryOf(3)!.name, 'Gifts');

      await tester.tap(find.byTooltip('Options for Gifts'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Its 1 item will stay'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(s.idsIn(null), [7, 3]);
    });
  });

  group('reviews', () {
    final product = Product.fromJson({
      ...productJson(3),
      'average_rating': '5',
      'review_count': 1,
    });
    final page = Scaffold(body: ListView(children: [ReviewsSection(product)]));

    Map<String, dynamic> answer(String state, List<Object> reviews) =>
        {'state': state, 'average': 5, 'count': 1, 'pages': 1, 'reviews': reviews};

    testWidgets('a guest is asked to sign in, then the page follows the sign-in',
        (tester) async {
      var state = 'sign_in';
      store = (_) => json(answer(state, [reviewJson(1)]));
      final auth = AuthState();
      await pump(tester, page, auth: auth);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Lovely piece 1'), findsOneWidget);
      expect(find.text('WRITE A REVIEW'), findsNothing);

      state = 'not_bought';
      auth.user = AppUser(9, 'a@example.com', 'Asha', '', Address(), Address());
      auth.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.textContaining('Only customers who have bought'), findsOneWidget);
      expect(find.text('WRITE A REVIEW'), findsNothing);
      expect(find.text('Lovely piece 1'), findsOneWidget);
    });

    testWidgets('a buyer sends a review and sees it waiting for approval', (tester) async {
      Object? sent;
      store = (r) {
        if (r.method == 'POST') {
          sent = jsonDecode(r.body);
          return json(reviewJson(2, pending: true), 201);
        }
        return json(sent == null
            ? answer('ok', [reviewJson(1)])
            : answer('already_reviewed', [reviewJson(2, pending: true), reviewJson(1)]));
      };
      await pump(tester, page);
      await tester.tap(find.text('WRITE A REVIEW'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SEND REVIEW'));
      await tester.pumpAndSettle();
      expect(find.text('Please choose a star rating.'), findsOneWidget);
      await tester.tap(find.byTooltip('4 stars'));
      await tester.enterText(find.byType(TextField), 'So pretty');
      await tester.tap(find.text('SEND REVIEW'));
      await tester.pumpAndSettle();
      expect(sent, {'rating': 4, 'text': 'So pretty'});
      expect(find.text('Waiting for approval. Only you can see it for now.'), findsOneWidget);
      expect(find.text('WRITE A REVIEW'), findsNothing);
    });

    testWidgets("the store's refusal is shown in the form", (tester) async {
      store = (r) => r.method == 'POST'
          ? json({'code': 'x', 'message': 'You are posting too quickly.'}, 429)
          : json(answer('ok', []));
      await pump(tester, page);
      await tester.tap(find.text('WRITE A REVIEW'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('1 star'));
      await tester.enterText(find.byType(TextField), 'Nice');
      await tester.tap(find.text('SEND REVIEW'));
      await tester.pumpAndSettle();
      expect(find.text('You are posting too quickly.'), findsOneWidget);
      expect(find.text('Nice'), findsOneWidget);
    });

    testWidgets('an older store plugin still shows approved reviews', (tester) async {
      store = (r) => r.url.path.contains('sl-app')
          ? json({'code': 'rest_no_route', 'message': 'No route'}, 404)
          : json([
              {
                'id': 1,
                'reviewer': 'Asha',
                'review': '<p>Good</p>',
                'rating': 5,
                'verified': true,
                'formatted_date_created': 'December 25, 2026'
              }
            ]);
      await pump(tester, page);
      expect(find.text('Good'), findsOneWidget);
      expect(find.text('WRITE A REVIEW'), findsNothing);
      expect(find.text('Sign in'), findsNothing);
    });
  });
}
