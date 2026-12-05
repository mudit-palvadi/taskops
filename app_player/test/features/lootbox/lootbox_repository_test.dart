import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/lootbox/lootbox_repository.dart';

void main() {
  test('maps every known lootbox error to a sentence', () {
    expect(
      lootboxFailureMessage('lootbox_unavailable'),
      'This lootbox is no longer available.',
    );
    expect(
      lootboxFailureMessage('already_looted'),
      'Another team opened this lootbox first.',
    );
    expect(
      lootboxFailureMessage('arrival_required'),
      'Move to the lootbox to open it.',
    );
    expect(
      lootboxFailureMessage('lootbox_too_far'),
      'Move closer to the lootbox.',
    );
    expect(
      lootboxFailureMessage('gate_required'),
      'Pass the mini-game gate first.',
    );
    expect(
      lootboxFailureMessage('event_not_live'),
      'The event is not open right now.',
    );
    expect(
      lootboxFailureMessage('not_authenticated'),
      'Your session expired. Sign in again.',
    );
    expect(
      lootboxFailureMessage('team_not_found'),
      'This account is not linked to a team.',
    );
    expect(
      lootboxFailureMessage('idempotency_key_required'),
      'Could not confirm that. Try again.',
    );
    expect(
      lootboxFailureMessage('lootbox_config'),
      'Lootboxes are not configured for this event.',
    );
  });

  test('falls back for an unknown error code', () {
    expect(
      lootboxFailureMessage('unknown_code'),
      'Something went wrong. Try again.',
    );
  });

  test('parses the open result', () {
    final result = LootboxOpenResult.fromJson({
      'lootbox_id': 'loot-1',
      'reward': {'kind': 'energy', 'amount': 50},
      'energy': 150,
      'points': 430,
      'is_imposter': false,
      'claimed_at': '2026-12-02T09:10:00Z',
    });

    expect(result.lootboxId, 'loot-1');
    expect(result.rewardKind, 'energy');
    expect(result.rewardAmount, 50);
    expect(result.isEnergy, isTrue);
    expect(result.energy, 150);
    expect(result.points, 430);
    expect(result.isImposter, isFalse);
    expect(result.claimedAt, DateTime.utc(2026, 12, 2, 9, 10));
  });

  test('parses an imposter reward without a claim time', () {
    final result = LootboxOpenResult.fromJson({
      'lootbox_id': 'loot-2',
      'reward': {'kind': 'imposter', 'amount': 1},
      'energy': 100,
      'points': 10,
      'is_imposter': true,
    });

    expect(result.isImposterReward, isTrue);
    expect(result.isImposter, isTrue);
    expect(result.claimedAt, isNull);
  });
}
