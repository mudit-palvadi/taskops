import 'package:flutter_test/flutter_test.dart';
import 'package:player/domain/finish_claim.dart';
import 'package:player/domain/riddle_session.dart';

void main() {
  test('parses a riddle session', () {
    final session = RiddleSession.fromJson({
      'session_id': 's1',
      'task_id': 't1',
      'state': 'active',
      'entered_at': '2026-12-02T09:00:00Z',
      'elapsed_seconds': 93,
    });

    expect(session.sessionId, 's1');
    expect(session.taskId, 't1');
    expect(session.state, 'active');
    expect(session.elapsedSeconds, 93);
  });

  test('parses a finish claim', () {
    final claim = FinishClaim.fromJson({
      'claim_id': 'c1',
      'code': 'ABC123',
      'qr_payload': 'TO5|c1|team|task|660',
      'created_at': '2026-12-02T09:11:00Z',
      'elapsed_seconds': 660,
    });

    expect(claim.claimId, 'c1');
    expect(claim.code, 'ABC123');
    expect(claim.qrPayload, 'TO5|c1|team|task|660');
    expect(claim.elapsedSeconds, 660);
  });
}
