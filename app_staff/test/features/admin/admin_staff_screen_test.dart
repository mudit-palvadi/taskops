import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_staff_repository.dart';
import 'package:staff/features/admin/admin_staff_screen.dart';
import 'package:staff/features/admin/admin_station_location_picker.dart';
import 'package:staff/ui/theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../support/fake_admin_staff_client.dart';

Future<void> pumpStaff(
  WidgetTester tester,
  FakeAdminStaffClient client, {
  StaffTab tab = StaffTab.stations,
  StationLocationPicker? locationPicker,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: AdminStaffScreen(
        repository: AdminStaffRepository(client: client),
        initialTab: tab,
        locationPicker: locationPicker,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('lists stations with task, zone, and volunteer count', (
    tester,
  ) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client);

    expect(find.text('Station A'), findsOneWidget);
    expect(find.textContaining('Z01 · 1 volunteer(s)'), findsOneWidget);
    expect(find.textContaining('Find the old clock'), findsOneWidget);
    expect(find.text('Station B'), findsOneWidget);
    expect(find.textContaining('No zone · 0 volunteer(s)'), findsOneWidget);
  });

  testWidgets('creates and edits a station', (tester) async {
    final client = FakeAdminStaffClient();
    StationLocation? picked;
    await pumpStaff(
      tester,
      client,
      locationPicker: (context, initial) async {
        picked = initial;
        return const StationLocation(lat: 12.98, lng: 77.60);
      },
    );

    await tester.tap(find.byKey(const Key('station_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('station_name')), 'Station C');
    await tester.tap(find.byKey(const Key('station_location_choose')));
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
    expect(find.text('12.980000, 77.600000'), findsOneWidget);
    await tester.tap(find.byKey(const Key('station_submit')));
    await tester.pumpAndSettle();

    expect(client.createStationCalls, 1);
    expect(client.lastName, 'Station C');
    expect(client.lastLat, '12.98');
    expect(client.lastLng, '77.6');
    expect(find.text('Station C'), findsOneWidget);

    await tester.tap(find.byKey(const Key('station_edit_station-1')));
    await tester.pumpAndSettle();
    expect(find.text('12.971600, 77.594600'), findsOneWidget);
    await tester.enterText(find.byKey(const Key('station_name')), 'Station A2');
    await tester.tap(find.byKey(const Key('station_submit')));
    await tester.pumpAndSettle();

    expect(client.updateStationCalls, 1);
    expect(client.lastStationId, 'station-1');
    expect(client.lastName, 'Station A2');
  });

  testWidgets('deletes a station and its linked riddles', (tester) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client);

    await tester.tap(find.byKey(const Key('station_delete_station-1')));
    await tester.pumpAndSettle();
    expect(find.textContaining('linked riddles'), findsOneWidget);
    await tester.tap(find.byKey(const Key('station_delete_confirm')));
    await tester.pumpAndSettle();

    expect(client.deleteStationCalls, 1);
    expect(client.lastStationId, 'station-1');
    expect(client.lastDeleteTasks, isTrue);
    expect(find.text('Station A'), findsNothing);
  });

  testWidgets('deletes a station without tasks without a cascade', (
    tester,
  ) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client);

    await tester.tap(find.byKey(const Key('station_delete_station-2')));
    await tester.pumpAndSettle();
    expect(find.textContaining('linked riddles'), findsNothing);
    await tester.tap(find.byKey(const Key('station_delete_confirm')));
    await tester.pumpAndSettle();

    expect(client.deleteStationCalls, 1);
    expect(client.lastDeleteTasks, isFalse);
    expect(find.text('Station B'), findsNothing);
  });

  testWidgets('deletes a volunteer but not an admin', (tester) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    expect(find.byKey(const Key('staff_delete_staff-admin')), findsNothing);
    await tester.tap(find.byKey(const Key('staff_delete_staff-vol')));
    await tester.pumpAndSettle();
    expect(find.textContaining('lose their login'), findsOneWidget);
    await tester.tap(find.byKey(const Key('staff_delete_confirm')));
    await tester.pumpAndSettle();

    expect(client.deleteVolunteerCalls, 1);
    expect(client.lastStaffId, 'staff-vol');
    expect(find.text('Volunteer One'), findsNothing);
    expect(find.text('Admin One'), findsOneWidget);
  });

  testWidgets('duplicate stations surface a clear error', (tester) async {
    final client = FakeAdminStaffClient()
      ..createStationError = const PostgrestException(
        message: 'station_exists',
      );
    await pumpStaff(tester, client);

    await tester.tap(find.byKey(const Key('station_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('station_name')), 'Station A');
    await tester.tap(find.byKey(const Key('station_submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('staff_action_error')), findsOneWidget);
    expect(
      find.text('A station with that name already exists.'),
      findsOneWidget,
    );
  });

  testWidgets('lists volunteers and assigns a station', (tester) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    expect(find.text('Volunteer One'), findsOneWidget);
    expect(find.text('Admin One'), findsOneWidget);
    expect(find.text('vol@example.com'), findsOneWidget);
    expect(find.text('Active'), findsNWidgets(2));

    await tester.tap(find.byKey(const Key('staff_assign_staff-vol')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assign_submit')));
    await tester.pumpAndSettle();

    expect(client.assignCalls, 1);
    expect(client.lastStaffId, 'staff-vol');
    expect(client.lastStationId, 'station-1');
  });

  testWidgets('creates a volunteer and shows the generated password once', (
    tester,
  ) async {
    final generatedPassword = 'p-${DateTime.now().microsecondsSinceEpoch}';
    final client = FakeAdminStaffClient()
      ..generatedEmail = 'new-vol@example.com'
      ..generatedPassword = generatedPassword;
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    await tester.tap(find.byKey(const Key('volunteer_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('volunteer_name')), 'New Vol');
    await tester.tap(find.byKey(const Key('volunteer_submit')));
    await tester.pumpAndSettle();

    expect(client.createVolunteerCalls, 1);
    expect(client.lastDisplayName, 'New Vol');
    expect(find.byKey(const Key('volunteer_password')), findsOneWidget);
    expect(find.text(generatedPassword), findsOneWidget);
    expect(find.text('Login: new-vol@example.com'), findsOneWidget);

    await tester.tap(find.byKey(const Key('volunteer_password_done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('volunteer_password')), findsNothing);
    expect(find.text('New Vol'), findsOneWidget);
  });

  testWidgets('creates a volunteer with an explicit email and password', (
    tester,
  ) async {
    final client = FakeAdminStaffClient()
      ..generatedEmail = 'new-vol@example.com';
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    await tester.tap(find.byKey(const Key('volunteer_create')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('volunteer_name')), 'New Vol');
    await tester.enterText(
      find.byKey(const Key('volunteer_email')),
      'volunteer@example.com',
    );
    await tester.enterText(
      find.byKey(const Key('volunteer_password')),
      'VolPass123',
    );
    await tester.tap(find.byKey(const Key('volunteer_submit')));
    await tester.pumpAndSettle();

    expect(client.createVolunteerCalls, 1);
    expect(client.lastEmail, 'volunteer@example.com');
    expect(client.lastPassword, 'VolPass123');
    expect(find.text('VolPass123'), findsOneWidget);
    expect(find.text('Login: volunteer@example.com'), findsOneWidget);
  });

  testWidgets('resets a volunteer password after confirmation', (tester) async {
    final client = FakeAdminStaffClient()..generatedPassword = 'ResetPass9';
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    await tester.tap(find.byKey(const Key('staff_reset_staff-vol')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_staff_action')));
    await tester.pumpAndSettle();

    expect(client.resetCalls, 1);
    expect(client.lastStaffId, 'staff-vol');
    expect(find.text('ResetPass9'), findsOneWidget);
  });

  testWidgets('deactivates a volunteer after confirmation', (tester) async {
    final client = FakeAdminStaffClient();
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    await tester.tap(find.byKey(const Key('staff_toggle_staff-vol')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Deactivate staff?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('confirm_staff_action')));
    await tester.pumpAndSettle();

    expect(client.activeCalls, 1);
    expect(client.lastStaffId, 'staff-vol');
    expect(client.lastActive, false);
  });

  testWidgets('the last-admin guard is shown to the admin', (tester) async {
    final client = FakeAdminStaffClient()
      ..activeError = const PostgrestException(message: 'last_admin');
    await pumpStaff(tester, client, tab: StaffTab.volunteers);

    await tester.tap(find.byKey(const Key('staff_toggle_staff-admin')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_staff_action')));
    await tester.pumpAndSettle();

    expect(
      find.text('The last active admin cannot be deactivated.'),
      findsOneWidget,
    );
  });
}
