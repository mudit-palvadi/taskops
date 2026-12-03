import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/sabotage/sabotage_repository.dart';

void main() {
  test('maps every known sabotage error to a sentence', () {
    expect(
      sabotageFailureMessage('not_imposter'),
      'Only the imposter team can use sabotage.',
    );
    expect(
      sabotageFailureMessage('imposter_locked'),
      'Sabotage unlocks later in the event.',
    );
    expect(
      sabotageFailureMessage('no_imposter_power'),
      'Your imposter power has already been used.',
    );
    expect(
      sabotageFailureMessage('event_not_live'),
      'The event is not open right now.',
    );
    expect(
      sabotageFailureMessage('meltdown_active'),
      'A meltdown is already active.',
    );
    expect(
      sabotageFailureMessage('meltdown_config'),
      'The meltdown is not available right now.',
    );
    expect(
      sabotageFailureMessage('config_not_configured'),
      'This feature is not configured for the event.',
    );
    expect(
      sabotageFailureMessage('zone_required'),
      'Choose at least one zone.',
    );
    expect(
      sabotageFailureMessage('too_many_zones'),
      'Choose at most three zones.',
    );
    expect(
      sabotageFailureMessage('zone_not_found'),
      'One of those zones is no longer available.',
    );
    expect(
      sabotageFailureMessage('not_authenticated'),
      'Your session expired. Sign in again.',
    );
    expect(
      sabotageFailureMessage('team_not_found'),
      'This account is not linked to a team.',
    );
  });

  test('falls back for an unknown error code', () {
    expect(
      sabotageFailureMessage('unknown_code'),
      'Something went wrong. Try again.',
    );
  });

  test('parses the sabotage result', () {
    final result = SabotageResult.fromJson({
      'sabotage_id': 'sb1',
      'kind': 'zone_lockout',
      'ends_at': '2026-12-02T09:10:00Z',
    });

    expect(result.sabotageId, 'sb1');
    expect(result.kind, 'zone_lockout');
    expect(result.endsAt, DateTime.utc(2026, 12, 2, 9, 10));
  });

  test('a missing end time is allowed', () {
    final result = SabotageResult.fromJson({
      'sabotage_id': 'sb1',
      'kind': 'zone_lockout',
      'ends_at': null,
    });

    expect(result.endsAt, isNull);
  });
}
