import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/gate/gate_generator.dart';
import 'package:player/features/gate/gate_models.dart';

GateArgs _args(String seed, {String title = 'Test gate'}) {
  return GateArgs(
    targetType: GateTargetType.task,
    targetId: 'task-$seed',
    title: title,
    seed: seed,
  );
}

void main() {
  const generator = GateGenerator();

  group('gateKindFor', () {
    test('is stable for the same seed', () {
      expect(gateKindFor('relay-42'), gateKindFor('relay-42'));
      expect(gateKindFor(''), gateKindFor(''));
    });

    test('reaches all three games', () {
      final kinds = <GateKind>{
        for (var index = 0; index < 90; index++)
          gateKindFor('kind-seed-$index'),
      };
      expect(kinds, containsAll(GateKind.values));
    });
  });

  group('GateGenerator', () {
    test('same seed gives the exact same puzzle', () {
      for (var index = 0; index < 20; index++) {
        final first = generator.generate(_args('repeat-$index'));
        final second = generator.generate(_args('repeat-$index'));

        expect(first.kind, second.kind);
        expect(first.fingerprint, second.fingerprint);
      }
    });

    test('different seeds give different puzzles', () {
      final fingerprints = <String>{
        for (var index = 0; index < 12; index++)
          generator.generate(_args('vary-$index')).fingerprint,
      };

      expect(fingerprints.length, greaterThan(1));
    });

    test('code puzzles have one correct fix and a valid buggy line', () {
      var seen = 0;
      for (var index = 0; index < 120 && seen < 10; index++) {
        final puzzle = generator.generate(_args('code-$index'));
        if (puzzle is! CodeDebugPuzzle) continue;
        seen += 1;

        expect(puzzle.buggyLine, inInclusiveRange(0, puzzle.lines.length - 1));
        expect(puzzle.lines[puzzle.buggyLine].trim(), isNotEmpty);
        expect(puzzle.fixes.length, 3);
        expect(puzzle.fixes.where((fix) => fix.isCorrect).length, 1);
        expect(puzzle.correctFix.isCorrect, isTrue);
        expect(puzzle.hint, isNotEmpty);
      }
      expect(seen, greaterThan(0));
    });

    test('wire puzzles have a valid solution over a 5x5 grid', () {
      var seen = 0;
      for (var index = 0; index < 120 && seen < 10; index++) {
        final puzzle = generator.generate(_args('wire-$index'));
        if (puzzle is! WireRoutingPuzzle) continue;
        seen += 1;

        expect(puzzle.size, 5);
        expect(puzzle.solution.first, puzzle.start);
        expect(puzzle.solution.last, puzzle.end);
        expect(puzzle.solution.toSet().length, puzzle.solution.length);
        expect(puzzle.blocked, isNotEmpty);
        expect(puzzle.blocked.any(puzzle.solution.contains), isFalse);
        expect(puzzle.isValidPath(puzzle.solution), isTrue);

        for (var step = 1; step < puzzle.solution.length; step++) {
          expect(
            puzzle.solution[step].isAdjacentTo(puzzle.solution[step - 1]),
            isTrue,
          );
        }
      }
      expect(seen, greaterThan(0));
    });

    test('wire validation rejects short, repeated, and diagonal routes', () {
      WireRoutingPuzzle? puzzle;
      for (var index = 0; index < 40; index++) {
        final candidate = generator.generate(_args('wire-rules-$index'));
        if (candidate is WireRoutingPuzzle) {
          puzzle = candidate;
          break;
        }
      }
      expect(puzzle, isNotNull);
      final wire = puzzle!;

      expect(wire.isValidPath([wire.start]), isFalse);
      expect(wire.isValidPath([...wire.solution, wire.end]), isFalse);

      final diagonal = GridCell(
        (wire.start.row + 1).clamp(0, wire.size - 1),
        (wire.start.col + 1).clamp(0, wire.size - 1),
      );
      expect(wire.isValidPath([wire.start, diagonal, wire.end]), isFalse);
    });

    test('terminal puzzles have three ordered commands from the bank', () {
      var seen = 0;
      for (var index = 0; index < 120 && seen < 10; index++) {
        final puzzle = generator.generate(_args('terminal-$index'));
        if (puzzle is! TerminalPuzzle) continue;
        seen += 1;

        expect(puzzle.solution.length, 3);
        expect(puzzle.bank.length, 6);
        expect(puzzle.bank.toSet().length, puzzle.bank.length);
        for (final command in puzzle.solution) {
          expect(puzzle.bank, contains(command));
        }
        expect(puzzle.hint, isNotEmpty);
      }
      expect(seen, greaterThan(0));
    });
  });
}
