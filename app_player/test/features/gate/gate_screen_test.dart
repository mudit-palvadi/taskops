import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:player/features/gate/gate_generator.dart';
import 'package:player/features/gate/gate_models.dart';
import 'package:player/features/gate/gate_repository.dart';
import 'package:player/features/gate/gate_screen.dart';
import 'package:player/ui/theme.dart';

typedef _PassCall = ({
  GateTargetType targetType,
  String targetId,
  int elapsedSeconds,
});

class _FakeGateRepository implements GateRepository {
  final calls = <_PassCall>[];
  int failuresRemaining = 0;
  Completer<void>? pending;

  @override
  Future<void> pass({
    required GateTargetType targetType,
    required String targetId,
    required int elapsedSeconds,
  }) async {
    calls.add((
      targetType: targetType,
      targetId: targetId,
      elapsedSeconds: elapsedSeconds,
    ));
    final blocker = pending;
    if (blocker != null) await blocker.future;
    if (failuresRemaining > 0) {
      failuresRemaining -= 1;
      throw const GateFailure('The gate service is offline.');
    }
  }
}

String _seedFor(GateKind kind, String prefix) {
  for (var index = 0; index < 500; index++) {
    final seed = '$prefix-$index';
    if (gateKindFor(seed) == kind) return seed;
  }
  throw StateError('Could not find a seed for $kind');
}

GateArgs _argsFor(
  GateKind kind, {
  GateTargetType targetType = GateTargetType.task,
  String targetId = 'target-1',
  String title = 'Relay station',
}) {
  return GateArgs(
    targetType: targetType,
    targetId: targetId,
    title: title,
    seed: _seedFor(kind, '$targetId-${kind.name}'),
  );
}

Future<void> _pumpGate(
  WidgetTester tester,
  GateArgs args,
  _FakeGateRepository repository,
) async {
  await tester.pumpWidget(
    RepositoryProvider<GateRepository>.value(
      value: repository,
      child: MaterialApp(
        theme: buildAppTheme(),
        home: GateScreen(args: args, tickInterval: null),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 450));
}

Future<void> _pumpLauncher(
  WidgetTester tester,
  GateArgs args,
  _FakeGateRepository repository,
  void Function(bool?) onResult,
) async {
  await tester.pumpWidget(
    RepositoryProvider<GateRepository>.value(
      value: repository,
      child: MaterialApp(
        theme: buildAppTheme(),
        home: Builder(
          builder: (context) {
            return Scaffold(
              body: Center(
                child: FilledButton(
                  key: const ValueKey('open-gate'),
                  onPressed: () async {
                    final result = await Navigator.of(context).push<bool>(
                      MaterialPageRoute(
                        builder: (_) =>
                            GateScreen(args: args, tickInterval: null),
                      ),
                    );
                    onResult(result);
                  },
                  child: const Text('Open gate'),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open-gate')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> _solveCode(WidgetTester tester, CodeDebugPuzzle puzzle) async {
  await _tap(
    tester,
    find.byKey(ValueKey('gate-code-line-${puzzle.buggyLine}')),
  );
  await tester.pump(const Duration(milliseconds: 260));

  final correct = puzzle.fixes.indexWhere((fix) => fix.isCorrect);
  await _tap(tester, find.byKey(ValueKey('gate-code-fix-$correct')));
  await _tap(tester, find.byKey(const ValueKey('gate-code-apply')));
  await tester.pumpAndSettle();
}

Future<void> _solveWire(WidgetTester tester, WireRoutingPuzzle puzzle) async {
  for (final cell in puzzle.solution.skip(1)) {
    await _tap(
      tester,
      find.byKey(ValueKey('gate-wire-cell-${cell.row}-${cell.col}')),
    );
  }
  await _tap(tester, find.byKey(const ValueKey('gate-wire-submit')));
  await tester.pumpAndSettle();
}

Future<void> _solveTerminal(WidgetTester tester, TerminalPuzzle puzzle) async {
  for (final command in puzzle.solution) {
    final index = puzzle.bank.indexOf(command);
    await _tap(tester, find.byKey(ValueKey('gate-terminal-command-$index')));
  }
  await _tap(tester, find.byKey(const ValueKey('gate-terminal-submit')));
  await tester.pumpAndSettle();
}

void main() {
  group('GateScreen code debug', () {
    testWidgets('solves the puzzle and records a task pass', (tester) async {
      final args = _argsFor(GateKind.codeDebug, targetId: 'task-77');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as CodeDebugPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveCode(tester, puzzle);

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.targetType, GateTargetType.task);
      expect(repository.calls.single.targetId, 'task-77');
      expect(repository.calls.single.elapsedSeconds, lessThan(120));
      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('wrong line and wrong fix both allow a retry', (tester) async {
      final args = _argsFor(GateKind.codeDebug, targetId: 'task-wrong');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as CodeDebugPuzzle;

      await _pumpGate(tester, args, repository);

      final wrongLine = (puzzle.buggyLine + 1) % puzzle.lines.length;
      await _tap(tester, find.byKey(ValueKey('gate-code-line-$wrongLine')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-hint')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-code-apply')), findsNothing);

      await _tap(
        tester,
        find.byKey(ValueKey('gate-code-line-${puzzle.buggyLine}')),
      );
      await tester.pump(const Duration(milliseconds: 260));

      final wrongFix = puzzle.fixes.indexWhere((fix) => !fix.isCorrect);
      await _tap(tester, find.byKey(ValueKey('gate-code-fix-$wrongFix')));
      await _tap(tester, find.byKey(const ValueKey('gate-code-apply')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      expect(find.textContaining('Try another fix'), findsOneWidget);
      expect(repository.calls, isEmpty);

      final correct = puzzle.fixes.indexWhere((fix) => fix.isCorrect);
      await _tap(tester, find.byKey(ValueKey('gate-code-fix-$correct')));
      await _tap(tester, find.byKey(const ValueKey('gate-code-apply')));
      await tester.pumpAndSettle();

      expect(repository.calls, hasLength(1));
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('an RPC failure keeps the solved state and retries', (
      tester,
    ) async {
      final args = _argsFor(GateKind.codeDebug, targetId: 'task-fail');
      final repository = _FakeGateRepository()..failuresRemaining = 1;
      final puzzle = const GateGenerator().generate(args) as CodeDebugPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveCode(tester, puzzle);

      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-pass-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-pass-retry')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsNothing);
      expect(repository.calls, hasLength(1));

      await _tap(tester, find.byKey(const ValueKey('gate-pass-retry')));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byKey(const ValueKey('gate-pass-error')), findsNothing);
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
      expect(repository.calls, hasLength(2));
      expect(repository.calls.last, repository.calls.first);
    });
  });

  group('GateScreen wire routing', () {
    testWidgets('solves the route and records a lootbox pass', (tester) async {
      final args = _argsFor(
        GateKind.wireRouting,
        targetType: GateTargetType.lootbox,
        targetId: 'box-9',
        title: 'Supply crate',
      );
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as WireRoutingPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveWire(tester, puzzle);

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.targetType, GateTargetType.lootbox);
      expect(repository.calls.single.targetId, 'box-9');
      expect(repository.calls.single.elapsedSeconds, lessThan(120));
      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('a blocked cell shows feedback and the route can continue', (
      tester,
    ) async {
      final args = _argsFor(GateKind.wireRouting, targetId: 'box-wrong');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as WireRoutingPuzzle;

      await _pumpGate(tester, args, repository);

      final blocked = puzzle.blocked.first;
      await _tap(
        tester,
        find.byKey(ValueKey('gate-wire-cell-${blocked.row}-${blocked.col}')),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-hint')), findsOneWidget);
      expect(find.text('1 cells'), findsOneWidget);

      await _solveWire(tester, puzzle);

      expect(repository.calls, hasLength(1));
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('an RPC failure keeps the solved state and retries', (
      tester,
    ) async {
      final args = _argsFor(GateKind.wireRouting, targetId: 'box-fail');
      final repository = _FakeGateRepository()..failuresRemaining = 1;
      final puzzle = const GateGenerator().generate(args) as WireRoutingPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveWire(tester, puzzle);

      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-pass-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsNothing);

      await _tap(tester, find.byKey(const ValueKey('gate-pass-retry')));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
      expect(repository.calls, hasLength(2));
      expect(repository.calls.last, repository.calls.first);
    });
  });

  group('GateScreen terminal', () {
    testWidgets('solves the sequence and records the pass', (tester) async {
      final args = _argsFor(GateKind.terminal, targetId: 'task-term');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as TerminalPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveTerminal(tester, puzzle);

      expect(repository.calls, hasLength(1));
      expect(repository.calls.single.targetType, GateTargetType.task);
      expect(repository.calls.single.targetId, 'task-term');
      expect(repository.calls.single.elapsedSeconds, lessThan(120));
      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('a wrong order clears and allows another try', (tester) async {
      final args = _argsFor(GateKind.terminal, targetId: 'task-order');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as TerminalPuzzle;

      await _pumpGate(tester, args, repository);

      final wrongOrder = [
        puzzle.solution[1],
        puzzle.solution[0],
        puzzle.solution[2],
      ];
      for (final command in wrongOrder) {
        final index = puzzle.bank.indexOf(command);
        await _tap(
          tester,
          find.byKey(ValueKey('gate-terminal-command-$index')),
        );
      }
      await _tap(tester, find.byKey(const ValueKey('gate-terminal-submit')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byKey(const ValueKey('gate-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-hint')), findsOneWidget);
      expect(find.text('empty'), findsNWidgets(3));
      expect(repository.calls, isEmpty);

      await _solveTerminal(tester, puzzle);

      expect(repository.calls, hasLength(1));
      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
    });

    testWidgets('an RPC failure keeps the solved state and retries', (
      tester,
    ) async {
      final args = _argsFor(GateKind.terminal, targetId: 'task-term-fail');
      final repository = _FakeGateRepository()..failuresRemaining = 1;
      final puzzle = const GateGenerator().generate(args) as TerminalPuzzle;

      await _pumpGate(tester, args, repository);
      await _solveTerminal(tester, puzzle);

      expect(find.text('Gate cleared'), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-pass-error')), findsOneWidget);
      expect(find.byKey(const ValueKey('gate-continue')), findsNothing);

      await _tap(tester, find.byKey(const ValueKey('gate-pass-retry')));
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.byKey(const ValueKey('gate-continue')), findsOneWidget);
      expect(repository.calls, hasLength(2));
      expect(repository.calls.last, repository.calls.first);
    });
  });

  group('GateScreen shell', () {
    testWidgets('all three games fit a 360x640 phone', (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      for (final kind in GateKind.values) {
        final args = _argsFor(kind, targetId: 'layout-${kind.name}');
        final repository = _FakeGateRepository();
        await _pumpGate(tester, args, repository);
        await tester.pump(const Duration(milliseconds: 360));

        expect(
          tester.takeException(),
          isNull,
          reason: '${kind.name} overflowed a 360x640 phone',
        );
      }
    });

    testWidgets('continue pops true', (tester) async {
      final args = _argsFor(GateKind.codeDebug, targetId: 'task-pop');
      final repository = _FakeGateRepository();
      final puzzle = const GateGenerator().generate(args) as CodeDebugPuzzle;
      bool? result;

      await _pumpLauncher(tester, args, repository, (value) => result = value);
      await _solveCode(tester, puzzle);
      await tester.tap(find.byKey(const ValueKey('gate-continue')));
      await tester.pumpAndSettle();

      expect(result, isTrue);
      expect(repository.calls, hasLength(1));
    });

    testWidgets('closing does not record a pass', (tester) async {
      final args = _argsFor(GateKind.terminal, targetId: 'task-close');
      final repository = _FakeGateRepository();
      bool? result;

      await _pumpLauncher(tester, args, repository, (value) => result = value);
      await tester.tap(find.byKey(const ValueKey('gate-close')));
      await tester.pumpAndSettle();

      expect(result, isFalse);
      expect(repository.calls, isEmpty);
      expect(find.byKey(const ValueKey('open-gate')), findsOneWidget);
    });
  });
}
