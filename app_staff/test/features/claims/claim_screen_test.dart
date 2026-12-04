import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/claims/claim_models.dart';
import 'package:staff/features/claims/claim_screen.dart';
import 'package:staff/ui/theme.dart';

import '../../support/fake_claims_repository.dart';

Future<void> pumpClaim(
  WidgetTester tester,
  FakeClaimsRepository repository,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildStaffTheme(),
      home: ClaimScreen(
        repository: repository,
        initialMode: ClaimEntryMode.code,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('typed code shows the team then awards points', (tester) async {
    final repository = FakeClaimsRepository();
    await pumpClaim(tester, repository);

    await tester.enterText(find.byKey(const Key('claim_code')), 'abcdef1234');
    await tester.pump();
    await tester.tap(find.byKey(const Key('claim_lookup')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('claim_preview')), findsOneWidget);
    expect(find.text('Demo Team'), findsOneWidget);
    expect(find.textContaining('Zone A1'), findsOneWidget);
    expect(find.textContaining('10m 20s'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('volunteer_points')), '20');
    await tester.pump();
    expect(find.text('Estimated total: 100 points'), findsOneWidget);

    await tester.tap(find.byKey(const Key('claim_redeem')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('claim_award')), findsOneWidget);
    expect(find.byKey(const Key('award_total')), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(repository.lastPoints, 20);
  });

  testWidgets('a cancelled claim cannot be scored', (tester) async {
    final repository = FakeClaimsRepository()
      ..preview = samplePreview(state: 'voided');
    await pumpClaim(tester, repository);

    await tester.enterText(find.byKey(const Key('claim_code')), 'abcdef1234');
    await tester.pump();
    await tester.tap(find.byKey(const Key('claim_lookup')));
    await tester.pumpAndSettle();

    expect(find.text('This claim was cancelled.'), findsOneWidget);
    expect(find.byKey(const Key('claim_redeem')), findsNothing);
  });

  testWidgets('a lookup failure is shown without leaving entry', (
    tester,
  ) async {
    final repository = FakeClaimsRepository()
      ..lookupError = const ClaimFailure('No claim found for that code.');
    await pumpClaim(tester, repository);

    await tester.enterText(find.byKey(const Key('claim_code')), 'deadbeef00');
    await tester.pump();
    await tester.tap(find.byKey(const Key('claim_lookup')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('claim_error')), findsOneWidget);
    expect(find.text('No claim found for that code.'), findsOneWidget);
    expect(find.byKey(const Key('claim_code')), findsOneWidget);
  });

  testWidgets('points outside the range are rejected locally', (tester) async {
    final repository = FakeClaimsRepository();
    await pumpClaim(tester, repository);

    await tester.enterText(find.byKey(const Key('claim_code')), 'abcdef1234');
    await tester.pump();
    await tester.tap(find.byKey(const Key('claim_lookup')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('volunteer_points')), '101');
    await tester.pump();
    await tester.tap(find.byKey(const Key('claim_redeem')));
    await tester.pump();

    expect(
      find.text('Enter volunteer points between 0 and 100.'),
      findsOneWidget,
    );
    expect(repository.redeemCalls, 0);
  });
}
