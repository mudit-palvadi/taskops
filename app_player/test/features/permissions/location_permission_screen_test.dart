import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/position/location_permissions.dart';
import 'package:player/features/permissions/location_permission_screen.dart';
import 'package:player/ui/theme.dart';

void main() {
  testWidgets('denied asks to allow location', (tester) async {
    var requests = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LocationPermissionScreen(
          access: LocationAccess.denied,
          onRequest: () async {
            requests += 1;
          },
          onOpenSettings: () async {},
        ),
      ),
    );

    expect(find.text('Location is required'), findsOneWidget);
    expect(
      find.textContaining('It is sent only while the app is open'),
      findsOneWidget,
    );
    expect(find.text('Open settings'), findsNothing);

    await tester.tap(find.text('Allow location'));
    expect(requests, 1);
  });

  testWidgets('permanently denied routes to settings', (tester) async {
    var opens = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(),
        home: LocationPermissionScreen(
          access: LocationAccess.deniedForever,
          onRequest: () async {},
          onOpenSettings: () async {
            opens += 1;
          },
        ),
      ),
    );

    expect(find.textContaining('Location is blocked'), findsOneWidget);
    expect(find.text('Allow location'), findsNothing);

    await tester.tap(find.text('Open settings'));
    expect(opens, 1);
  });
}
