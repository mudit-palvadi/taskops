import 'package:flutter_test/flutter_test.dart';
import 'package:staff/features/claims/claims_repository.dart';

void main() {
  test('extracts the claim id from a finish QR payload', () {
    expect(
      claimIdFromQr(
        'TO5|11111111-1111-1111-1111-111111111111|'
        'team-1|task-1|620',
      ),
      '11111111-1111-1111-1111-111111111111',
    );
  });

  test('rejects a non-Task-Ops or malformed QR payload', () {
    expect(claimIdFromQr('https://example.com'), isNull);
    expect(claimIdFromQr('TO5|not-a-uuid|team|task|620'), isNull);
    expect(claimIdFromQr('TO5'), isNull);
  });
}
