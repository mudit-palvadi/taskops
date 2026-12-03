import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/riddle/riddle_repository.dart';

void main() {
  test('explains a closed event', () {
    expect(
      riddleFailureMessage('event_not_live'),
      'The event is not open for play right now.',
    );
  });

  test('keeps the known server messages', () {
    expect(riddleFailureMessage('invalid_passcode'), 'Wrong passcode.');
    expect(
      riddleFailureMessage('another_session_active'),
      'Finish or pause your current riddle first.',
    );
    expect(
      riddleFailureMessage('rate_limited'),
      'Too many attempts. Wait a minute and try again.',
    );
    expect(
      riddleFailureMessage('station_mismatch'),
      'That passcode is for another station.',
    );
  });

  test('falls back for an unknown code', () {
    expect(
      riddleFailureMessage('something_new'),
      'Something went wrong. Try again.',
    );
  });
}
