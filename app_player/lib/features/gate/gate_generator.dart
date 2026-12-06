import 'dart:math' as math;

import 'gate_models.dart';

/// Builds a deterministic, always-solvable gate puzzle for [args].
///
/// The same seed always produces the same kind and the same puzzle content.
/// No Flutter or platform random APIs are used, so Android, iOS, and web agree.
class GateGenerator {
  const GateGenerator();

  GatePuzzle generate(GateArgs args) {
    final random = _SeededRandom(args.seed);
    return switch (gateKindFor(args.seed)) {
      GateKind.codeDebug => _codeDebug(random),
      GateKind.wireRouting => _wireRouting(random),
      GateKind.terminal => _terminal(random),
    };
  }
}

/// A generated gate puzzle. Use a type check or [kind] to reach its details.
sealed class GatePuzzle {
  const GatePuzzle();

  GateKind get kind;

  /// The short challenge title shown in the puzzle card.
  String get headline;

  /// One sentence explaining what the player has to do.
  String get summary;

  /// A short nudge, revealed after the first wrong attempt.
  String get hint;

  /// Stable identity of the generated content. Useful in tests and logs.
  String get fingerprint;
}

/// One replacement line offered by the code-debug puzzle.
class CodeFix {
  const CodeFix(this.code, {this.isCorrect = false});

  final String code;
  final bool isCorrect;
}

/// The code-debug puzzle: find the broken line, then apply the right fix.
class CodeDebugPuzzle extends GatePuzzle {
  CodeDebugPuzzle({
    required this.headline,
    required this.summary,
    required List<String> lines,
    required this.buggyLine,
    required List<CodeFix> fixes,
    required this.hint,
  }) : lines = List.unmodifiable(lines),
       fixes = List.unmodifiable(fixes);

  @override
  final String headline;

  @override
  final String summary;

  @override
  final String hint;

  /// The snippet, one entry per line.
  final List<String> lines;

  /// Zero-based index of the line that must be tapped.
  final int buggyLine;

  /// Three replacement lines in display order. Exactly one is correct.
  final List<CodeFix> fixes;

  @override
  GateKind get kind => GateKind.codeDebug;

  CodeFix get correctFix => fixes.firstWhere((fix) => fix.isCorrect);

  @override
  String get fingerprint {
    final optionKey = fixes
        .map((fix) => '${fix.isCorrect ? 1 : 0}:${fix.code}')
        .join('|');
    return 'code|$headline|${lines.join('\n')}|$buggyLine|$optionKey';
  }
}

/// A square grid cell. Rows and columns are zero-based.
class GridCell {
  const GridCell(this.row, this.col);

  final int row;
  final int col;

  int distanceTo(GridCell other) {
    return (row - other.row).abs() + (col - other.col).abs();
  }

  bool isAdjacentTo(GridCell other) => distanceTo(other) == 1;

  String get id => '$row:$col';

  @override
  bool operator ==(Object other) {
    return other is GridCell && other.row == row && other.col == col;
  }

  @override
  int get hashCode => Object.hash(row, col);

  @override
  String toString() => '($row, $col)';
}

/// The wire-routing puzzle: draw an orthogonal path from [start] to [end].
class WireRoutingPuzzle extends GatePuzzle {
  WireRoutingPuzzle({
    required this.size,
    required this.start,
    required this.end,
    required Set<GridCell> blocked,
    required List<GridCell> solution,
    required this.hint,
  }) : blocked = Set.unmodifiable(blocked),
       solution = List.unmodifiable(solution);

  /// Width and height of the square grid.
  final int size;

  final GridCell start;
  final GridCell end;
  final Set<GridCell> blocked;

  /// One valid route, stored start-to-end. The player may find another.
  final List<GridCell> solution;

  @override
  final String hint;

  @override
  GateKind get kind => GateKind.wireRouting;

  @override
  String get headline => 'Route the signal';

  @override
  String get summary =>
      'Draw a path from IN to OUT. Move one cell at a time, never diagonally, '
      'and stay off locked cells.';

  bool contains(GridCell cell) {
    return cell.row >= 0 && cell.row < size && cell.col >= 0 && cell.col < size;
  }

  bool isBlocked(GridCell cell) => blocked.contains(cell);

  /// True when [path] is a legal start-to-end route: in bounds, orthogonal,
  /// free of repeats, not blocked, and starting/ending on the markers.
  bool isValidPath(List<GridCell> path) {
    if (path.length < 2) return false;
    if (path.first != start || path.last != end) return false;

    final seen = <GridCell>{};
    for (var index = 0; index < path.length; index++) {
      final cell = path[index];
      if (!contains(cell) || isBlocked(cell)) return false;
      if (!seen.add(cell)) return false;
      if (index > 0 && !path[index - 1].isAdjacentTo(cell)) return false;
    }
    return true;
  }

  @override
  String get fingerprint {
    final blockedIds = blocked.map((cell) => cell.id).toList()..sort();
    final route = solution.map((cell) => cell.id).join(',');
    return 'wire|$size|${start.id}|${end.id}|$route|${blockedIds.join(',')}';
  }
}

/// The terminal puzzle: assemble three commands in the right order.
class TerminalPuzzle extends GatePuzzle {
  TerminalPuzzle({
    required this.goal,
    required List<String> solution,
    required List<String> bank,
    required this.hint,
  }) : solution = List.unmodifiable(solution),
       bank = List.unmodifiable(bank);

  /// The objective, written as the problem rather than the answer.
  final String goal;

  /// The three commands, in the only accepted order.
  final List<String> solution;

  /// Shuffled commands shown to the player: the solution plus distractors.
  final List<String> bank;

  @override
  final String hint;

  @override
  GateKind get kind => GateKind.terminal;

  @override
  String get headline => 'Restore the terminal';

  @override
  String get summary => goal;

  @override
  String get fingerprint => 'terminal|$goal|${bank.join('|')}';
}

// --- Code-debug templates -------------------------------------------------

CodeDebugPuzzle _codeDebug(_SeededRandom random) {
  return switch (random.nextInt(7)) {
    0 => _loopBoundsCode(random),
    1 => _missingAwaitCode(random),
    2 => _nullableAccessCode(random),
    3 => _assignmentConditionCode(random),
    4 => _sublistCode(random),
    5 => _removeWhileLoopingCode(random),
    _ => _wrongAccumulatorCode(random),
  };
}

CodeDebugPuzzle _loopBoundsCode(_SeededRandom random) {
  final listName = random.pick(const ['scores', 'points', 'steps']);
  final sumName = random.pick(const ['total', 'tally', 'running']);
  return _codePuzzle(
    random: random,
    headline: 'The tally breaks',
    summary:
        'This routine should add every value, but it fails on the last one.',
    lines: [
      'int $sumName(List<int> $listName) {',
      '  var $sumName = 0;',
      '  for (var i = 0; i <= $listName.length; i++) {',
      '    $sumName += $listName[i];',
      '  }',
      '  return $sumName;',
      '}',
    ],
    buggyLine: 2,
    fixes: [
      CodeFix('for (var i = 0; i < $listName.length; i++) {', isCorrect: true),
      CodeFix('for (var i = 1; i < $listName.length; i++) {'),
      CodeFix('for (var i = 0; i < $listName.length - 1; i++) {'),
    ],
    hint: 'The loop stops one index too late. Check the comparison.',
  );
}

CodeDebugPuzzle _missingAwaitCode(_SeededRandom random) {
  final valueName = random.pick(const ['score', 'points', 'total']);
  final readerName = random.pick(const [
    'fetchScore',
    'readPoints',
    'loadTotal',
  ]);
  return _codePuzzle(
    random: random,
    headline: 'The result is a Future',
    summary:
        'This routine should return a score, but it finishes with a Future.',
    lines: [
      'Future<int> loadResult() async {',
      '  final $valueName = $readerName();',
      '  return $valueName + 10;',
      '}',
    ],
    buggyLine: 1,
    fixes: [
      CodeFix('final $valueName = await $readerName();', isCorrect: true),
      CodeFix('final $valueName = $readerName().value;'),
      CodeFix('final $valueName = $readerName() as int;'),
    ],
    hint: 'The reader returns a Future. Wait for it before adding.',
  );
}

CodeDebugPuzzle _nullableAccessCode(_SeededRandom random) {
  final typeName = random.pick(const ['User', 'Player', 'Member']);
  final field = random.pick(const ['name', 'handle', 'nickname']);
  return _codePuzzle(
    random: random,
    headline: 'The guest greeting crashes',
    summary: 'This greeting must survive a missing user.',
    lines: [
      'String greet($typeName? user) {',
      '  final $field = user.$field;',
      "  if (user == null) return 'guest';",
      "  return 'Hi \$$field';",
      '}',
    ],
    buggyLine: 1,
    fixes: [
      CodeFix('final $field = user?.$field ?? \'guest\';', isCorrect: true),
      CodeFix('final $field = user!.$field;'),
      CodeFix('final $field = user.$field!;'),
    ],
    hint: 'The nullable user is read before the guard. Make that line safe.',
  );
}

CodeDebugPuzzle _assignmentConditionCode(_SeededRandom random) {
  final functionName = random.pick(const ['canEnter', 'isAllowed', 'canBoard']);
  final variable = random.pick(const ['isReady', 'isVerified', 'isCleared']);
  return _codePuzzle(
    random: random,
    headline: 'The guard ignores the flag',
    summary: 'This guard should let a ready user through.',
    lines: [
      'bool $functionName(bool $variable) {',
      '  if ($variable = true) {',
      '    return true;',
      '  }',
      '  return false;',
      '}',
    ],
    buggyLine: 1,
    fixes: [
      CodeFix('if ($variable) {', isCorrect: true),
      CodeFix('if ($variable != true) {'),
      CodeFix('if ($variable = false) {'),
    ],
    hint: 'The condition assigns a value instead of testing it.',
  );
}

CodeDebugPuzzle _sublistCode(_SeededRandom random) {
  final functionName = random.pick(const [
    'firstThree',
    'topThree',
    'firstPage',
  ]);
  final listName = random.pick(const ['items', 'entries', 'rows']);
  return _codePuzzle(
    random: random,
    headline: 'The short list crashes',
    summary: 'This helper should return up to three items without crashing.',
    lines: [
      'List<String> $functionName(List<String> $listName) {',
      '  return $listName.sublist(0, 3);',
      '}',
    ],
    buggyLine: 1,
    fixes: [
      CodeFix('return $listName.take(3).toList();', isCorrect: true),
      CodeFix('return $listName.sublist(0, 2);'),
      CodeFix('return $listName.sublist(1, 3);'),
    ],
    hint:
        'The list may hold fewer than three entries. Take only what is there.',
  );
}

CodeDebugPuzzle _removeWhileLoopingCode(_SeededRandom random) {
  final functionName = random.pick(const [
    'removeZeroes',
    'dropZeroes',
    'clearZeroes',
  ]);
  final listName = random.pick(const ['values', 'nums', 'scores']);
  return _codePuzzle(
    random: random,
    headline: 'The cleanup throws',
    summary: 'This routine should drop every zero, but it fails halfway.',
    lines: [
      'void $functionName(List<int> $listName) {',
      '  for (final n in $listName) {',
      '    if (n == 0) $listName.remove(n);',
      '  }',
      '}',
    ],
    buggyLine: 2,
    fixes: [
      CodeFix('  $listName.removeWhere((n) => n == 0);', isCorrect: true),
      CodeFix('  $listName.remove(0);'),
      CodeFix('  $listName.clear();'),
    ],
    hint: 'The loop edits the list it is walking. Filter the list instead.',
  );
}

CodeDebugPuzzle _wrongAccumulatorCode(_SeededRandom random) {
  final functionName = random.pick(const ['average', 'mean', 'avgScore']);
  final listName = random.pick(const ['scores', 'values', 'points']);
  final sumName = random.pick(const ['total', 'sum', 'running']);
  return _codePuzzle(
    random: random,
    headline: 'The average is wrong',
    summary: 'This average returns the wrong number.',
    lines: [
      'double $functionName(List<int> $listName) {',
      '  var $sumName = 0;',
      '  for (final value in $listName) {',
      '    $sumName += $listName.length;',
      '  }',
      '  return $sumName / $listName.length;',
      '}',
    ],
    buggyLine: 3,
    fixes: [
      CodeFix('    $sumName += value;', isCorrect: true),
      CodeFix('    $sumName = value;'),
      CodeFix('    $sumName += $listName.length - 1;'),
    ],
    hint: 'The loop adds the list length on every pass. Add the value instead.',
  );
}

CodeDebugPuzzle _codePuzzle({
  required _SeededRandom random,
  required String headline,
  required String summary,
  required List<String> lines,
  required int buggyLine,
  required List<CodeFix> fixes,
  required String hint,
}) {
  return CodeDebugPuzzle(
    headline: headline,
    summary: summary,
    lines: lines,
    buggyLine: buggyLine,
    fixes: random.shuffled(fixes),
    hint: hint,
  );
}

// --- Wire-routing generation ---------------------------------------------

WireRoutingPuzzle _wireRouting(_SeededRandom random) {
  const size = 5;
  final start = random.pick(const [
    GridCell(0, 0),
    GridCell(0, 4),
    GridCell(4, 0),
    GridCell(4, 4),
  ]);
  final possibleEnds = <GridCell>[
    for (var row = 0; row < size; row++)
      for (var col = 0; col < size; col++)
        if (start.distanceTo(GridCell(row, col)) >= 7) GridCell(row, col),
  ];
  final end = random.pick(possibleEnds);
  final solution = _findWireSolution(random, start, end, size);

  final free = <GridCell>[
    for (var row = 0; row < size; row++)
      for (var col = 0; col < size; col++)
        if (!solution.contains(GridCell(row, col))) GridCell(row, col),
  ];
  final blockCount = math.min(random.range(7, 9), free.length);
  final blocked = random.shuffled(free).take(blockCount).toSet();

  return WireRoutingPuzzle(
    size: size,
    start: start,
    end: end,
    blocked: blocked,
    solution: solution,
    hint: 'Locked cells never open. The route may bend as often as it needs.',
  );
}

List<GridCell> _findWireSolution(
  _SeededRandom random,
  GridCell start,
  GridCell end,
  int size,
) {
  // Prefer a winding route so the grid does not give itself away immediately.
  for (final minLength in const [10, 2]) {
    final path = _searchWirePath(
      random,
      start,
      end,
      size,
      minLength: minLength,
    );
    if (path != null) return path;
  }
  return _shortestWirePath(start, end, size);
}

List<GridCell>? _searchWirePath(
  _SeededRandom random,
  GridCell start,
  GridCell end,
  int size, {
  required int minLength,
}) {
  final path = <GridCell>[start];
  final visited = <GridCell>{start};
  var budget = 40000;

  List<GridCell>? visit(GridCell current) {
    if (budget <= 0) return null;
    budget -= 1;
    if (current == end) {
      return path.length >= minLength
          ? List<GridCell>.unmodifiable(path)
          : null;
    }

    final neighbours = <GridCell>[
      for (final cell in _neighbours(current, size))
        if (!visited.contains(cell)) cell,
    ];
    random.shuffle(neighbours);

    for (final next in neighbours) {
      visited.add(next);
      path.add(next);
      final found = visit(next);
      if (found != null) return found;
      path.removeLast();
      visited.remove(next);
    }
    return null;
  }

  return visit(start);
}

List<GridCell> _shortestWirePath(GridCell start, GridCell end, int size) {
  final previous = <GridCell, GridCell?>{start: null};
  final queue = <GridCell>[start];
  var head = 0;

  while (head < queue.length) {
    final current = queue[head++];
    if (current == end) break;
    for (final next in _neighbours(current, size)) {
      if (!previous.containsKey(next)) {
        previous[next] = current;
        queue.add(next);
      }
    }
  }

  final path = <GridCell>[];
  GridCell? step = end;
  while (step != null) {
    path.add(step);
    step = previous[step];
  }
  return path.reversed.toList();
}

Iterable<GridCell> _neighbours(GridCell cell, int size) sync* {
  if (cell.row > 0) yield GridCell(cell.row - 1, cell.col);
  if (cell.row + 1 < size) yield GridCell(cell.row + 1, cell.col);
  if (cell.col > 0) yield GridCell(cell.row, cell.col - 1);
  if (cell.col + 1 < size) yield GridCell(cell.row, cell.col + 1);
}

// --- Terminal templates ---------------------------------------------------

class _TerminalTemplate {
  const _TerminalTemplate({
    required this.goal,
    required this.solution,
    required this.distractors,
    required this.hint,
  });

  final String goal;
  final List<String> solution;
  final List<String> distractors;
  final String hint;
}

const _terminalTemplates = <_TerminalTemplate>[
  _TerminalTemplate(
    goal:
        'Restore the uplink: check the link, arm the relay, open the channel.',
    solution: ['link --check', 'relay --arm', 'uplink --open'],
    distractors: ['link --reset', 'relay --purge', 'uplink --seal'],
    hint: 'Check first, arm second, open last.',
  ),
  _TerminalTemplate(
    goal: 'Recover the node: scan for it, flush stale cache, boot it.',
    solution: ['node --scan', 'cache --flush', 'node --boot'],
    distractors: ['node --halt', 'cache --fill', 'node --wipe'],
    hint: 'Scan before flushing, and boot only once the cache is clean.',
  ),
  _TerminalTemplate(
    goal: 'Rotate the key: generate a key, swap the vault, sync clients.',
    solution: ['key --generate', 'vault --swap', 'clients --sync'],
    distractors: ['key --revoke', 'vault --lock', 'clients --drop'],
    hint: 'Generate, swap, sync.',
  ),
  _TerminalTemplate(
    goal: 'Clear the trace: snapshot the log, scrub the trace, verify the log.',
    solution: ['log --snapshot', 'trace --scrub', 'log --verify'],
    distractors: ['log --purge', 'trace --dump', 'log --rotate'],
    hint: 'Keep a snapshot before scrubbing; verify afterwards.',
  ),
  _TerminalTemplate(
    goal: 'Restart the mesh: drain traffic, restart sensors, rejoin the mesh.',
    solution: ['mesh --drain', 'sensor --restart', 'mesh --join'],
    distractors: ['mesh --drop', 'sensor --calibrate', 'mesh --seal'],
    hint: 'Drain, restart, rejoin.',
  ),
  _TerminalTemplate(
    goal: 'Seal the breach: isolate the port, rotate credentials, raise the shield.',
    solution: ['port --isolate', 'cred --rotate', 'shield --raise'],
    distractors: ['port --open', 'cred --export', 'shield --lower'],
    hint: 'Isolate the port first; raise the shield last.',
  ),
];

TerminalPuzzle _terminal(_SeededRandom random) {
  final template = random.pick(_terminalTemplates);
  final bank = random.shuffled([...template.solution, ...template.distractors]);
  return TerminalPuzzle(
    goal: template.goal,
    solution: template.solution,
    bank: bank,
    hint: template.hint,
  );
}

// --- Stable seeded random -------------------------------------------------

/// A tiny xorshift32 generator. Unlike `dart:math`'s Random, its sequence is
/// fully specified here and does not depend on the platform or SDK version.
class _SeededRandom {
  _SeededRandom(String seed) : _state = _initialState(seed);

  int _state;

  static int _initialState(String seed) {
    var value = (gateStableHash(seed) ^ 0x9E3779B9) & 0xFFFFFFFF;
    if (value == 0) value = 0x6D2B79F5;
    return value;
  }

  int _next() {
    var value = _state;
    value ^= (value << 13) & 0xFFFFFFFF;
    value ^= value >> 17;
    value ^= (value << 5) & 0xFFFFFFFF;
    value &= 0xFFFFFFFF;
    _state = value;
    return value;
  }

  int nextInt(int max) {
    assert(max > 0, 'nextInt needs a positive bound');
    return _next() % max;
  }

  int range(int min, int max) => min + nextInt(max - min + 1);

  T pick<T>(List<T> items) => items[nextInt(items.length)];

  List<T> shuffled<T>(List<T> items) {
    final copy = List<T>.of(items);
    shuffle(copy);
    return copy;
  }

  void shuffle<T>(List<T> items) {
    for (var index = items.length - 1; index > 0; index--) {
      final swapWith = nextInt(index + 1);
      final value = items[index];
      items[index] = items[swapWith];
      items[swapWith] = value;
    }
  }
}
