import 'dart:math';

const _crockford = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

/// A ULID-shaped id: 26 Crockford base32 characters, ten for the millisecond
/// timestamp and sixteen for randomness.
///
/// Used as an idempotency key so a retried purchase or item use cannot apply
/// twice. No package is needed for the format.
String newIdempotencyKey() {
  final random = Random.secure();
  final buffer = StringBuffer();
  var timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;

  // Encode the 48-bit timestamp, most significant digit first. Division keeps
  // this safe on every platform, unlike shifting past 32 bits.
  final timeDigits = List<String>.filled(10, '0');
  for (var i = timeDigits.length - 1; i >= 0; i--) {
    timeDigits[i] = _crockford[timestamp % 32];
    timestamp ~/= 32;
  }
  buffer.writeAll(timeDigits);

  for (var i = 0; i < 16; i++) {
    buffer.write(_crockford[random.nextInt(32)]);
  }

  return buffer.toString();
}
