import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/game_snapshot.dart';
import 'package:player/ui/theme.dart';
import 'package:player/ui/tokens.dart';
import 'package:player/ui/widgets/podium.dart';

Widget _host(Widget child) {
  return MaterialApp(
    theme: buildAppTheme(),
    home: Scaffold(
      body: Padding(padding: const EdgeInsets.all(16), child: child),
    ),
  );
}

void main() {
  testWidgets('renders three entries in 2-1-3 order', (tester) async {
    await tester.pumpWidget(
      _host(
        const Podium(
          selfRank: 2,
          teamColor: OpsColors.blue,
          entries: [
            LeaderboardEntry(rank: 1, name: 'Red Comets', points: 500),
            LeaderboardEntry(rank: 2, name: 'Blue Falcons', points: 430),
            LeaderboardEntry(rank: 3, name: 'Green Giants', points: 410),
          ],
        ),
      ),
    );

    expect(find.text('Red Comets'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('Green Giants'), findsOneWidget);
    expect(find.text('500 pts'), findsOneWidget);
    expect(find.text('430 pts'), findsOneWidget);
    expect(find.text('410 pts'), findsOneWidget);

    final secondX = tester.getCenter(find.text('Blue Falcons')).dx;
    final firstX = tester.getCenter(find.text('Red Comets')).dx;
    final thirdX = tester.getCenter(find.text('Green Giants')).dx;
    expect(secondX, lessThan(firstX));
    expect(firstX, lessThan(thirdX));
  });

  testWidgets('renders masked entries as-is', (tester) async {
    await tester.pumpWidget(
      _host(
        const Podium(
          selfRank: 1,
          teamColor: OpsColors.cyan,
          entries: [LeaderboardEntry(rank: 1, name: 'Hidden', points: null)],
        ),
      ),
    );

    expect(find.text('Hidden'), findsOneWidget);
    expect(find.text('—'), findsOneWidget);
  });

  testWidgets('renders only the entries that exist', (tester) async {
    await tester.pumpWidget(
      _host(
        const Podium(
          selfRank: 1,
          teamColor: OpsColors.cyan,
          entries: [
            LeaderboardEntry(rank: 1, name: 'Red Comets', points: 500),
            LeaderboardEntry(rank: 2, name: 'Blue Falcons', points: 430),
          ],
        ),
      ),
    );

    expect(find.text('Red Comets'), findsOneWidget);
    expect(find.text('Blue Falcons'), findsOneWidget);
    expect(find.text('Green Giants'), findsNothing);
    expect(find.text('—'), findsNothing);
  });
}
