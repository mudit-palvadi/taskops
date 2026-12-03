import 'package:flutter_test/flutter_test.dart';
import 'package:player/core/ids.dart';

void main() {
  test('an idempotency key has the ULID shape', () {
    final key = newIdempotencyKey();

    expect(key.length, 26);
    expect(RegExp(r'^[0-9A-HJKMNP-TV-Z]{26}$').hasMatch(key), isTrue);
    // ULID timestamps are 48 bits, so the first character stays below 8.
    expect(key[0].compareTo('8') < 0, isTrue);
  });

  test('idempotency keys do not repeat', () {
    final keys = {for (var i = 0; i < 1000; i++) newIdempotencyKey()};

    expect(keys.length, 1000);
  });
}
