/// What the security gate unlocks.
enum GateTargetType { task, lootbox }

/// Everything the gate screen needs to know about its target.
///
/// The caller supplies the [seed] explicitly so every device and every retry
/// shows the same puzzle. Callers normally use the target id as the seed.
class GateArgs {
  const GateArgs({
    required this.targetType,
    required this.targetId,
    required this.title,
    required this.seed,
  });

  final GateTargetType targetType;
  final String targetId;

  /// The task or lootbox title shown in the gate header.
  final String title;

  /// Stable puzzle seed. Keep it the same when reopening the same gate.
  final String seed;
}

/// The three client-side mini-games a gate can use.
enum GateKind { codeDebug, wireRouting, terminal }

/// A small, platform-independent 32-bit FNV-1a hash.
///
/// [String.hashCode] is deliberately not used: it is not guaranteed to be the
/// same between runs or platforms. This implementation only relies on 16-bit
/// code units and 32-bit-safe arithmetic, so Android, iOS, and web agree.
int gateStableHash(String value) {
  var hash = 0x811C9DC5;
  for (final unit in value.codeUnits) {
    hash ^= unit;
    // multiply by the FNV prime (16,777,619) using shifts, keeping the
    // intermediate value safely below 2^53 for web compilers.
    hash =
        (hash +
            ((hash << 1) +
                (hash << 4) +
                (hash << 7) +
                (hash << 8) +
                (hash << 24))) &
        0xFFFFFFFF;
  }
  return hash;
}

/// Picks the mini-game for a gate. The same seed always picks the same game.
GateKind gateKindFor(String seed) {
  return GateKind.values[gateStableHash(seed) % GateKind.values.length];
}

/// A short label for the gate kind, used in the screen header.
String gateKindLabel(GateKind kind) {
  return switch (kind) {
    GateKind.codeDebug => 'Code debug',
    GateKind.wireRouting => 'Wire routing',
    GateKind.terminal => 'Terminal',
  };
}

/// A short label for the kind of target behind the gate.
String gateTargetLabel(GateTargetType type) {
  return switch (type) {
    GateTargetType.task => 'Task',
    GateTargetType.lootbox => 'Lootbox',
  };
}
