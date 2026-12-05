import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/admin/admin_audit_repository.dart';
import 'package:staff/features/admin/admin_audit_screen.dart';
import 'package:staff/ui/theme.dart';

import '../../support/fake_admin_console_clients.dart';

void main() {
  testWidgets('shows standings, audit, and the escaped CSV export', (
    tester,
  ) async {
    final client = FakeAdminAuditClient();
    await tester.pumpWidget(
      MaterialApp(
        theme: buildStaffTheme(),
        home: AdminAuditScreen(
          repository: AdminAuditRepository(client: client),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Blue, "The" Best'), findsOneWidget);
    expect(find.text('admin.set_phase'), findsOneWidget);

    await tester.tap(find.byKey(const Key('audit_export')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('csv_preview')), findsOneWidget);
    expect(find.textContaining('"Blue, ""The"" Best"'), findsOneWidget);

    await tester.tap(find.byKey(const Key('csv_close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('csv_preview')), findsNothing);
  });
}
