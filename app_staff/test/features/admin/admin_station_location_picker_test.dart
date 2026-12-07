import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_campus.dart';
import 'package:staff/features/admin/admin_station_location_picker.dart';
import 'package:staff/ui/theme.dart';

void main() {
  testWidgets('the fallback picker returns a tapped campus point', (
    tester,
  ) async {
    StationLocation? result;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildStaffTheme(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                key: const Key('open_picker'),
                onPressed: () async {
                  result = await Navigator.of(context).push<StationLocation>(
                    MaterialPageRoute(
                      builder: (_) => const StationLocationPickerScreen(
                        initial: StationLocation(
                          lat: adminCampusCenterLat,
                          lng: adminCampusCenterLng,
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('open_picker')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('station_picker_canvas')), findsOneWidget);
    final canvas = tester.getRect(
      find.byKey(const Key('station_picker_canvas')),
    );
    await tester.tapAt(
      canvas.topLeft + Offset(canvas.width * 0.25, canvas.height * 0.25),
    );
    await tester.pumpAndSettle();

    final selected = tester
        .widget<Text>(find.byKey(const Key('station_picker_value')))
        .data!;
    expect(selected, isNot('12.842882, 80.154544'));

    await tester.tap(find.byKey(const Key('station_picker_confirm')));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.lat, isNot(adminCampusCenterLat));
    expect(result!.lng, isNot(adminCampusCenterLng));
  });
}
