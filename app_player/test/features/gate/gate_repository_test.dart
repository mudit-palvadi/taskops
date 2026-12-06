import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/gate/gate_repository.dart';

void main() {
  group('gateFailureMessage', () {
    test('maps the gate RPC errors to player-facing text', () {
      expect(
        gateFailureMessage('gate_not_required'),
        contains('no longer required'),
      );
      expect(
        gateFailureMessage('lootbox_gate_not_required'),
        contains('does not need a gate pass'),
      );
      expect(gateFailureMessage('task_not_revealed'), contains('not visible'));
      expect(
        gateFailureMessage('lootbox_not_found'),
        contains('no longer exists'),
      );
      expect(
        gateFailureMessage('not_authenticated'),
        contains('session expired'),
      );
      expect(
        gateFailureMessage('team_not_found'),
        contains('not linked to a team'),
      );
    });

    test('never leaks a raw code in the fallback message', () {
      final message = gateFailureMessage('surprising_server_code');

      expect(message, contains('Try again'));
      expect(message, isNot(contains('surprising_server_code')));
    });
  });
}
