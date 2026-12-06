import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/meltdown/meltdown_repository.dart';

void main() {
  test('parses a site fix and the meltdown state', () {
    final result = MeltdownFixResult.fromJson({
      'site_id': 'site-1',
      'state': 'green',
      'meltdown_state': 'active',
    });

    expect(result.siteId, 'site-1');
    expect(result.state, 'green');
    expect(result.meltdownState, 'active');
    expect(result.resolved, isFalse);

    final resolved = MeltdownFixResult.fromJson({
      'site_id': 'site-2',
      'state': 'green',
      'meltdown_state': 'resolved',
    });
    expect(resolved.resolved, isTrue);
  });

  test('maps every known reactor error to a sentence', () {
    expect(
      meltdownFailureMessage('site_not_found'),
      'That code is not for a reactor site.',
    );
    expect(
      meltdownFailureMessage('meltdown_not_active'),
      'The reactor meltdown has already ended.',
    );
    expect(
      meltdownFailureMessage('site_already_green'),
      'Another team already fixed this site.',
    );
    expect(
      meltdownFailureMessage('team_already_fixed'),
      'Your team already fixed a reactor site.',
    );
    expect(
      meltdownFailureMessage('site_too_far'),
      'Move closer to the site and try again.',
    );
    expect(
      meltdownFailureMessage('imposter_cannot_fix'),
      'The imposter team cannot fix reactor sites.',
    );
    expect(
      meltdownFailureMessage('meltdown_config'),
      'The reactor sites are not configured for this event.',
    );
    expect(
      meltdownFailureMessage('not_authenticated'),
      'Your session expired. Sign in again.',
    );
    expect(
      meltdownFailureMessage('team_not_found'),
      'This account is not linked to a team.',
    );
  });

  test('falls back for an unknown error code', () {
    expect(
      meltdownFailureMessage('unknown_code'),
      'Could not clear the reactor site. Try again.',
    );
  });
}
