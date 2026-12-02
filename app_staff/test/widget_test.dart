import 'package:flutter_test/flutter_test.dart';
import 'package:staff/staff_app.dart';

void main() {
  testWidgets('admin entrypoint renders the admin shell', (tester) async {
    await tester.pumpWidget(const StaffApp(role: StaffRole.admin));

    expect(find.text('Admin console'), findsOneWidget);
    expect(find.text('Phase 0 scaffold'), findsOneWidget);
  });

  testWidgets('volunteer entrypoint renders the volunteer shell', (
    tester,
  ) async {
    await tester.pumpWidget(const StaffApp(role: StaffRole.volunteer));

    expect(find.text('Volunteer scanner'), findsOneWidget);
  });
}
