import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:player/ui/theme.dart';
import 'package:player/ui/tokens.dart';
import 'package:player/ui/widgets/console_nav_bar.dart';

Widget _host(ConsoleNavBar nav) {
  return MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(
      body: const Center(child: Text('page')),
      bottomNavigationBar: nav,
    ),
  );
}

void main() {
  testWidgets('builds without a router and keeps tooltips unique', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const ConsoleNavBar()));

    expect(find.text('HOME'), findsOneWidget);
    expect(find.text('MAP'), findsOneWidget);
    expect(find.text('SHOP'), findsOneWidget);
    expect(find.text('RANKS'), findsOneWidget);

    expect(find.byTooltip('Home'), findsOneWidget);
    expect(find.byTooltip('Map'), findsOneWidget);
    expect(find.byTooltip('Shop'), findsOneWidget);
    expect(find.byTooltip('Leaderboard'), findsOneWidget);

    for (final label in ['HOME', 'MAP', 'SHOP', 'RANKS']) {
      expect(
        tester.widget<Text>(find.text(label)).style?.color,
        OpsColors.muted,
      );
    }
  });

  testWidgets('selected item is cyan on the active route', (tester) async {
    final router = GoRouter(
      initialLocation: '/map',
      routes: [
        for (final path in ['/', '/map', '/shop', '/leaderboard'])
          GoRoute(
            path: path,
            builder: (context, state) => const Scaffold(
              body: Center(child: Text('page')),
              bottomNavigationBar: ConsoleNavBar(),
            ),
          ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
    );

    expect(tester.widget<Text>(find.text('MAP')).style?.color, OpsColors.cyan);
    expect(
      tester.widget<Text>(find.text('HOME')).style?.color,
      OpsColors.muted,
    );
  });

  testWidgets('taps call the injected callbacks', (tester) async {
    var home = 0;
    var map = 0;
    var shop = 0;
    var ranks = 0;

    await tester.pumpWidget(
      _host(
        ConsoleNavBar(
          onHome: () => home++,
          onMap: () => map++,
          onShop: () => shop++,
          onRanks: () => ranks++,
        ),
      ),
    );

    await tester.tap(find.byTooltip('Home'));
    await tester.tap(find.byTooltip('Map'));
    await tester.tap(find.byTooltip('Shop'));
    await tester.tap(find.byTooltip('Leaderboard'));

    expect(home, 1);
    expect(map, 1);
    expect(shop, 1);
    expect(ranks, 1);
  });
}
