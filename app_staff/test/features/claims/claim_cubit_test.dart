import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/claims/claim_cubit.dart';
import 'package:staff/features/claims/claim_models.dart';

import '../../support/fake_claims_repository.dart';

void main() {
  test('lookup emits a preview and redeem emits the award', () async {
    final repository = FakeClaimsRepository();
    final cubit = ClaimCubit(repository);
    addTearDown(cubit.close);

    final lookup = cubit.lookupCode('abcdef1234');
    expect(cubit.state, isA<ClaimLoading>());
    await lookup;

    expect(cubit.state, isA<ClaimPreviewReady>());
    expect(repository.lastCode, 'abcdef1234');

    await cubit.redeem(volunteerPoints: 20, quality: ' good ');
    expect(cubit.state, isA<ClaimAwarded>());
    expect(repository.lastPoints, 20);
    expect(repository.lastQuality, ' good ');
  });

  test('a lookup failure keeps the entry state', () async {
    final repository = FakeClaimsRepository()
      ..lookupError = const ClaimFailure('No claim found for that code.');
    final cubit = ClaimCubit(repository);
    addTearDown(cubit.close);

    await cubit.lookupCode('deadbeef00');

    expect(cubit.state, isA<ClaimFailed>());
    expect(
      (cubit.state as ClaimFailed).message,
      'No claim found for that code.',
    );
  });

  test('a redeem failure keeps the preview for a retry', () async {
    final repository = FakeClaimsRepository()
      ..redeemError = const ClaimFailure('This zone is blocked by sabotage.');
    final cubit = ClaimCubit(repository);
    addTearDown(cubit.close);

    await cubit.lookupClaimId(samplePreview().claimId);
    await cubit.redeem(volunteerPoints: 0);

    final state = cubit.state;
    expect(state, isA<ClaimFailed>());
    expect((state as ClaimFailed).preview, isNotNull);
    expect(state.message, 'This zone is blocked by sabotage.');
  });

  test('a second redeem while one is pending is ignored', () async {
    final repository = FakeClaimsRepository();
    final cubit = ClaimCubit(repository);
    addTearDown(cubit.close);
    await cubit.lookupClaimId(samplePreview().claimId);

    final first = cubit.redeem(volunteerPoints: 20);
    final second = cubit.redeem(volunteerPoints: 20);
    await Future.wait([first, second]);

    expect(repository.redeemCalls, 1);
  });
}
