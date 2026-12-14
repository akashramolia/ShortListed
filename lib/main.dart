import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'api/api.dart';
import 'config.dart';
import 'screens/account_screen.dart';
import 'screens/bag_screen.dart';
import 'screens/home_screen.dart';
import 'screens/shop_screen.dart';
import 'screens/shortlist_screen.dart';
import 'state/app_state.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.instance.init();
  final cart = CartState();
  final auth = AuthState();
  final shortlist = ShortlistState();
  final config = ConfigState();
  // Load in the background so the first screen appears straight away.
  cart.refresh();
  auth.restore();
  shortlist.load();
  config.load();
  runApp(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: cart),
      ChangeNotifierProvider.value(value: auth),
      ChangeNotifierProvider.value(value: shortlist),
      ChangeNotifierProvider.value(value: config),
    ],
    child: const ShortListedApp(),
  ));
}

class ShortListedApp extends StatelessWidget {
  const ShortListedApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: AppConfig.storeName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: const RootShell(),
      );
}

/// Bottom navigation: Home, Shop, Shortlist, Bag, Account.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  static void goTo(BuildContext context, int tab) =>
      context.findAncestorStateOfType<_RootShellState>()?.select(tab);

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int index = 0;
  final _navKeys = List.generate(5, (_) => GlobalKey<NavigatorState>());

  void select(int i) {
    if (i == index) {
      _navKeys[i].currentState?.popUntil((r) => r.isFirst);
    }
    setState(() => index = i);
  }

  Widget _tab(int i, Widget child) => Navigator(
        key: _navKeys[i],
        onGenerateRoute: (_) => MaterialPageRoute(builder: (_) => child),
      );

  @override
  Widget build(BuildContext context) {
    final count = context.watch<CartState>().count;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        final nav = _navKeys[index].currentState;
        if (nav != null && nav.canPop()) {
          nav.pop();
        } else if (index != 0) {
          setState(() => index = 0);
        }
      },
      child: Scaffold(
        body: IndexedStack(index: index, children: [
          _tab(0, const HomeScreen()),
          _tab(1, const ShopScreen()),
          _tab(2, const ShortlistScreen()),
          _tab(3, const BagScreen()),
          _tab(4, const AccountScreen()),
        ]),
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: select,
          height: 64,
          destinations: [
            const NavigationDestination(
                icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
            const NavigationDestination(
                icon: Icon(Icons.grid_view_outlined),
                selectedIcon: Icon(Icons.grid_view),
                label: 'Shop'),
            const NavigationDestination(
                icon: Icon(Icons.favorite_border),
                selectedIcon: Icon(Icons.favorite),
                label: 'Shortlist'),
            NavigationDestination(
                icon: Badge(
                    isLabelVisible: count > 0,
                    label: Text('$count'),
                    child: const Icon(Icons.shopping_bag_outlined)),
                selectedIcon: Badge(
                    isLabelVisible: count > 0,
                    label: Text('$count'),
                    child: const Icon(Icons.shopping_bag)),
                label: 'Bag'),
            const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Account'),
          ],
        ),
      ),
    );
  }
}
