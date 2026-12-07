import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/format.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/console_panel.dart';
import 'gate_generator.dart';
import 'gate_models.dart';
import 'gate_repository.dart';

/// The full-screen security gate.
///
/// Pick the game from [GateArgs.seed] with [gateKindFor]; solve it, then the
/// screen records the pass through the [GateRepository] from the widget tree.
/// Pops `true` from "Continue", or `false` when closed without a pass.
class GateScreen extends StatefulWidget {
  const GateScreen({
    super.key,
    required this.args,
    this.tickInterval = const Duration(seconds: 1),
  });

  final GateArgs args;

  /// The informational timer tick. Tests can pass `null` for a static screen.
  final Duration? tickInterval;

  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  late final GateRepository _repository;
  late final GatePuzzle _puzzle;
  final Stopwatch _stopwatch = Stopwatch();
  Timer? _ticker;

  double _progress = 0;
  bool _solved = false;
  bool _recording = false;
  bool _passed = false;
  String? _passError;
  int _solvedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _repository = context.read<GateRepository>();
    _puzzle = const GateGenerator().generate(widget.args);
    _stopwatch.start();

    final interval = widget.tickInterval;
    if (interval != null) {
      _ticker = Timer.periodic(interval, (_) {
        if (!mounted || _solved) return;
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  int get _elapsedSeconds {
    return _solved ? _solvedSeconds : _stopwatch.elapsed.inSeconds;
  }

  void _setProgress(double value) {
    final next = value < 0 ? 0.0 : (value > 1 ? 1.0 : value);
    if ((next - _progress).abs() < 0.01) return;
    setState(() => _progress = next);
  }

  void _solve() {
    if (_solved) return;
    final seconds = _stopwatch.elapsed.inSeconds;
    _stopwatch.stop();
    _ticker?.cancel();
    setState(() {
      _solved = true;
      _solvedSeconds = seconds;
      _progress = 1;
    });
    unawaited(HapticFeedback.heavyImpact());
    unawaited(_recordPass());
  }

  Future<void> _recordPass() async {
    if (_recording || _passed) return;
    setState(() {
      _recording = true;
      _passError = null;
    });

    try {
      await _repository.pass(
        targetType: widget.args.targetType,
        targetId: widget.args.targetId,
        elapsedSeconds: _solvedSeconds,
      );
      if (!mounted) return;
      setState(() {
        _recording = false;
        _passed = true;
      });
      unawaited(HapticFeedback.mediumImpact());
    } on GateFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _passError = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _recording = false;
        _passError = 'Could not record the gate pass. Try again.';
      });
    }
  }

  void _close() => Navigator.of(context).pop(false);

  void _continue() => Navigator.of(context).pop(true);

  Widget _puzzleView() {
    return switch (_puzzle) {
      CodeDebugPuzzle puzzle => _CodeDebugView(
        puzzle: puzzle,
        onSolved: _solve,
        onProgress: _setProgress,
      ),
      WireRoutingPuzzle puzzle => _WireRoutingView(
        puzzle: puzzle,
        onSolved: _solve,
        onProgress: _setProgress,
      ),
      TerminalPuzzle puzzle => _TerminalView(
        puzzle: puzzle,
        onSolved: _solve,
        onProgress: _setProgress,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              scheme.primary.withValues(alpha: 0.10),
              scheme.surface,
              scheme.surface,
            ],
            stops: const [0, 0.32, 1],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _GateHeader(
                args: widget.args,
                elapsedSeconds: _elapsedSeconds,
                solved: _solved,
                onClose: _close,
              ),
              _GateProgressPanel(
                kind: _puzzle.kind,
                progress: _progress,
                solved: _solved,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    final offset = Tween<Offset>(
                      begin: const Offset(0, 0.035),
                      end: Offset.zero,
                    ).animate(animation);
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(position: offset, child: child),
                    );
                  },
                  child: _solved
                      ? _SuccessView(
                          key: const ValueKey('gate-success'),
                          args: widget.args,
                          elapsedSeconds: _solvedSeconds,
                          recording: _recording,
                          passed: _passed,
                          error: _passError,
                          onRetry: _recordPass,
                          onContinue: _continue,
                        )
                      : _GateEntry(
                          key: ValueKey('gate-${_puzzle.kind.name}'),
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            child: _puzzleView(),
                          ),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GateHeader extends StatelessWidget {
  const _GateHeader({
    required this.args,
    required this.elapsedSeconds,
    required this.solved,
    required this.onClose,
  });

  final GateArgs args;
  final int elapsedSeconds;
  final bool solved;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = solved ? OpsColors.lime : OpsColors.cyan;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  OpsColors.cyanDim,
                  OpsColors.cyan.withValues(alpha: 0.18),
                ],
              ),
              border: Border.all(color: OpsColors.cyan.withValues(alpha: 0.35)),
            ),
            child: Icon(
              solved ? Icons.verified_user_rounded : Icons.shield_outlined,
              color: OpsColors.text,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  args.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        solved ? 'SECURITY GATE CLEARED' : 'SECURITY GATE',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          letterSpacing: 1.2,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _TimerPill(seconds: elapsedSeconds, stopped: solved),
          IconButton(
            key: const ValueKey('gate-close'),
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, color: OpsColors.muted),
          ),
        ],
      ),
    );
  }
}

class _TimerPill extends StatelessWidget {
  const _TimerPill({required this.seconds, required this.stopped});

  final int seconds;
  final bool stopped;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
      decoration: BoxDecoration(
        color: OpsColors.raised,
        borderRadius: BorderRadius.circular(OpsRadii.pill),
        border: Border.all(color: OpsColors.outline, width: 2.5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            stopped ? Icons.lock_clock : Icons.timer_outlined,
            size: 14,
            color: OpsColors.yellow,
          ),
          const SizedBox(width: 4),
          Text(
            formatElapsed(seconds),
            style: OpsType.timer.copyWith(fontSize: 14, letterSpacing: 0.5),
          ),
        ],
      ),
    );
  }
}

class _GateProgressPanel extends StatelessWidget {
  const _GateProgressPanel({
    required this.kind,
    required this.progress,
    required this.solved,
  });

  final GateKind kind;
  final double progress;
  final bool solved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = solved ? OpsColors.lime : OpsColors.cyan;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      child: ConsolePanel(
        accent: accent,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(
          children: [
            Row(
              children: [
                Icon(_kindIcon(kind), size: 14, color: accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    gateKindLabel(kind).toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: OpsColors.muted,
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Text(
                  solved ? 'CLEARED' : '${(progress * 100).round()}%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: progress),
                duration: const Duration(milliseconds: 350),
                curve: Curves.easeOutCubic,
                builder: (context, value, child) {
                  return LinearProgressIndicator(
                    value: value,
                    minHeight: 6,
                    backgroundColor: OpsColors.raised,
                    color: accent,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GateEntry extends StatelessWidget {
  const _GateEntry({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) {
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, 14 * (1 - value)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

class _ChallengeIntro extends StatelessWidget {
  const _ChallengeIntro({
    required this.icon,
    required this.label,
    required this.headline,
    required this.summary,
  });

  final IconData icon;
  final String label;
  final String headline;
  final String summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: scheme.onPrimaryContainer, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  headline,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  summary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Shake extends StatefulWidget {
  const _Shake({required this.tick, required this.child});

  final int tick;
  final Widget child;

  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final Animation<double> _offset = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 0, end: -9), weight: 1),
    TweenSequenceItem(tween: Tween<double>(begin: -9, end: 8), weight: 1),
    TweenSequenceItem(tween: Tween<double>(begin: 8, end: -5), weight: 1),
    TweenSequenceItem(tween: Tween<double>(begin: -5, end: 0), weight: 1),
  ]).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));

  @override
  void didUpdateWidget(covariant _Shake oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tick != widget.tick) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Transform.translate(
          offset: Offset(_offset.value, 0),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

class _GateErrorBanner extends StatelessWidget {
  const _GateErrorBanner({super.key, required this.message, this.onDismiss});

  final String message;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: EdgeInsets.fromLTRB(14, 10, onDismiss == null ? 14 : 4, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 20,
            color: scheme.onErrorContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onErrorContainer,
                height: 1.3,
              ),
            ),
          ),
          if (onDismiss != null)
            IconButton(
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              onPressed: onDismiss,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: scheme.onErrorContainer,
              ),
            ),
        ],
      ),
    );
  }
}

class _GateErrorReveal extends StatelessWidget {
  const _GateErrorReveal({required this.message, required this.onDismiss});

  final String? message;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: message == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _GateErrorBanner(
                key: const ValueKey('gate-error'),
                message: message!,
                onDismiss: onDismiss,
              ),
            ),
    );
  }
}

class _GateHintReveal extends StatelessWidget {
  const _GateHintReveal({required this.visible, required this.hint});

  final bool visible;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !visible
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 12),
              child: _GateHint(hint: hint),
            ),
    );
  }
}

class _GateHint extends StatelessWidget {
  const _GateHint({required this.hint});

  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      key: const ValueKey('gate-hint'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.secondaryContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.secondary.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline_rounded,
            size: 20,
            color: scheme.onSecondaryContainer,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Hint',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSecondaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  hint,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSecondaryContainer,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// --- Code debug -----------------------------------------------------------

class _CodeDebugView extends StatefulWidget {
  const _CodeDebugView({
    required this.puzzle,
    required this.onSolved,
    required this.onProgress,
  });

  final CodeDebugPuzzle puzzle;
  final VoidCallback onSolved;
  final ValueChanged<double> onProgress;

  @override
  State<_CodeDebugView> createState() => _CodeDebugViewState();
}

class _CodeDebugViewState extends State<_CodeDebugView> {
  int? _selectedLine;
  int? _selectedFix;
  bool _lineConfirmed = false;
  bool _hintVisible = false;
  String? _error;
  int _shakeTick = 0;

  void _tapLine(int index) {
    if (_lineConfirmed) return;

    if (index == widget.puzzle.buggyLine) {
      unawaited(HapticFeedback.selectionClick());
      setState(() {
        _selectedLine = index;
        _lineConfirmed = true;
        _selectedFix = null;
        _error = null;
      });
      widget.onProgress(0.45);
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _selectedLine = index;
      _error = 'That line runs clean. Look for the line that breaks.';
      _hintVisible = true;
      _shakeTick += 1;
    });
  }

  void _selectFix(int index) {
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _selectedFix = index;
      _error = null;
    });
  }

  void _applyFix() {
    final index = _selectedFix;
    if (index == null) return;

    if (widget.puzzle.fixes[index].isCorrect) {
      widget.onSolved();
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _selectedFix = null;
      _error = 'That change leaves the routine broken. Try another fix.';
      _hintVisible = true;
      _shakeTick += 1;
    });
  }

  void _dismissError() => setState(() => _error = null);

  @override
  Widget build(BuildContext context) {
    final puzzle = widget.puzzle;

    return _Shake(
      tick: _shakeTick,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ChallengeIntro(
            icon: Icons.code_rounded,
            label: 'CODE DEBUG',
            headline: puzzle.headline,
            summary: puzzle.summary,
          ),
          const SizedBox(height: 14),
          _CodeCard(
            puzzle: puzzle,
            selectedLine: _selectedLine,
            lineConfirmed: _lineConfirmed,
            onLineTap: _tapLine,
          ),
          const SizedBox(height: 12),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _lineConfirmed
                ? _FixCard(
                    key: const ValueKey('gate-code-fixes'),
                    puzzle: puzzle,
                    selectedFix: _selectedFix,
                    onSelect: _selectFix,
                    onApply: _applyFix,
                  )
                : _CodeTip(key: const ValueKey('gate-code-tip')),
          ),
          _GateErrorReveal(message: _error, onDismiss: _dismissError),
          _GateHintReveal(visible: _hintVisible, hint: puzzle.hint),
        ],
      ),
    );
  }
}

class _CodeCard extends StatelessWidget {
  const _CodeCard({
    required this.puzzle,
    required this.selectedLine,
    required this.lineConfirmed,
    required this.onLineTap,
  });

  final CodeDebugPuzzle puzzle;
  final int? selectedLine;
  final bool lineConfirmed;
  final ValueChanged<int> onLineTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerHighest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  lineConfirmed ? Icons.build_rounded : Icons.touch_app,
                  size: 16,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    lineConfirmed
                        ? 'Bug found. Choose the corrected line.'
                        : 'Tap the line that breaks.',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  lineConfirmed ? '2 / 2' : '1 / 2',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (var index = 0; index < puzzle.lines.length; index++)
                  _CodeLine(
                    key: ValueKey('gate-code-line-$index'),
                    number: index + 1,
                    code: puzzle.lines[index],
                    selected: selectedLine == index,
                    confirmed: lineConfirmed && selectedLine == index,
                    onTap: () => onLineTap(index),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CodeLine extends StatelessWidget {
  const _CodeLine({
    super.key,
    required this.number,
    required this.code,
    required this.selected,
    required this.confirmed,
    required this.onTap,
  });

  final int number;
  final String code;
  final bool selected;
  final bool confirmed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = confirmed
        ? scheme.primaryContainer.withValues(alpha: 0.8)
        : selected
        ? scheme.errorContainer.withValues(alpha: 0.65)
        : Colors.transparent;
    final foreground = confirmed
        ? scheme.onPrimaryContainer
        : selected
        ? scheme.onErrorContainer
        : scheme.onSurface;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          color: background,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 18,
                child: Text(
                  '$number',
                  style: _codeStyle(
                    theme,
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  code,
                  style: _codeStyle(
                    theme,
                    fontSize: 12.5,
                    color: foreground,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (confirmed) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.check_circle_rounded,
                    size: 15,
                    color: scheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CodeTip extends StatelessWidget {
  const _CodeTip({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Icon(Icons.ads_click_rounded, size: 18, color: scheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              'The fixes unlock once you find the faulty line.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FixCard extends StatelessWidget {
  const _FixCard({
    super.key,
    required this.puzzle,
    required this.selectedFix,
    required this.onSelect,
    required this.onApply,
  });

  final CodeDebugPuzzle puzzle;
  final int? selectedFix;
  final ValueChanged<int> onSelect;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_fix_high_rounded,
                  size: 18,
                  color: scheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Choose the corrected line',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var index = 0; index < puzzle.fixes.length; index++) ...[
              if (index > 0) const SizedBox(height: 8),
              _FixOption(
                key: ValueKey('gate-code-fix-$index'),
                letter: String.fromCharCode(65 + index),
                code: puzzle.fixes[index].code,
                selected: selectedFix == index,
                onTap: () => onSelect(index),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const ValueKey('gate-code-apply'),
              onPressed: selectedFix == null ? null : onApply,
              child: const Text('Apply fix'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FixOption extends StatelessWidget {
  const _FixOption({
    super.key,
    required this.letter,
    required this.code,
    required this.selected,
    required this.onTap,
  });

  final String letter;
  final String code;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: 0.75)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected
              ? scheme.primary
              : scheme.outlineVariant.withValues(alpha: 0.55),
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 26,
                  height: 26,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary
                        : scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    letter,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: selected
                          ? scheme.onPrimary
                          : scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      code,
                      style: _codeStyle(
                        theme,
                        fontSize: 11.5,
                        color: selected
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                      ),
                    ),
                  ),
                ),
                if (selected) ...[
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// --- Wire routing ---------------------------------------------------------

class _WireRoutingView extends StatefulWidget {
  const _WireRoutingView({
    required this.puzzle,
    required this.onSolved,
    required this.onProgress,
  });

  final WireRoutingPuzzle puzzle;
  final VoidCallback onSolved;
  final ValueChanged<double> onProgress;

  @override
  State<_WireRoutingView> createState() => _WireRoutingViewState();
}

class _WireRoutingViewState extends State<_WireRoutingView> {
  late List<GridCell> _path;
  String? _error;
  bool _hintVisible = false;
  int _shakeTick = 0;

  @override
  void initState() {
    super.initState();
    _path = [widget.puzzle.start];
  }

  bool get _atEnd => _path.last == widget.puzzle.end;

  void _reportProgress() {
    final reached = _path.last == widget.puzzle.end;
    final base = 0.12 + (_path.length - 1) * 0.045;
    widget.onProgress(
      reached
          ? 0.85
          : base > 0.7
          ? 0.7
          : base,
    );
  }

  void _tapCell(GridCell cell) {
    final puzzle = widget.puzzle;

    if (_path.contains(cell)) {
      if (cell == _path.last && _path.length > 1) {
        unawaited(HapticFeedback.selectionClick());
        setState(() {
          _path.removeLast();
          _error = null;
        });
        _reportProgress();
      } else if (cell != puzzle.start) {
        final index = _path.indexOf(cell);
        unawaited(HapticFeedback.selectionClick());
        setState(() {
          _path.removeRange(index + 1, _path.length);
          _error = null;
        });
        _reportProgress();
      }
      return;
    }

    if (puzzle.isBlocked(cell)) {
      _fail('That cell is locked. Pick an open neighbour.');
      return;
    }

    if (!cell.isAdjacentTo(_path.last)) {
      _fail('Pick a cell next to the end of your route.');
      return;
    }

    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _path.add(cell);
      _error = null;
    });
    _reportProgress();
  }

  void _fail(String message) {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _error = message;
      _hintVisible = true;
      _shakeTick += 1;
    });
  }

  void _undo() {
    if (_path.length <= 1) return;
    setState(() {
      _path.removeLast();
      _error = null;
    });
    _reportProgress();
  }

  void _reset() {
    if (_path.length == 1) return;
    setState(() {
      _path = [widget.puzzle.start];
      _error = null;
    });
    _reportProgress();
  }

  void _submit() {
    if (!_atEnd) return;
    if (!widget.puzzle.isValidPath(_path)) {
      _fail('That route does not connect IN to OUT. Reset and try again.');
      return;
    }
    unawaited(HapticFeedback.heavyImpact());
    widget.onSolved();
  }

  void _dismissError() => setState(() => _error = null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final puzzle = widget.puzzle;

    return _Shake(
      tick: _shakeTick,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ChallengeIntro(
            icon: Icons.route_rounded,
            label: 'WIRE ROUTING',
            headline: puzzle.headline,
            summary: puzzle.summary,
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 14,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _LegendDot(color: scheme.primary, label: 'IN'),
                      _LegendDot(color: scheme.tertiary, label: 'OUT'),
                      _LegendDot(color: scheme.errorContainer, label: 'LOCKED'),
                      Text(
                        '${_path.length} cells',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AspectRatio(
                    aspectRatio: 1,
                    child: _WireGrid(
                      puzzle: puzzle,
                      path: _path,
                      onTap: _tapCell,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('gate-wire-undo'),
                          onPressed: _path.length > 1 ? _undo : null,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          icon: const Icon(Icons.undo_rounded, size: 18),
                          label: const Text('Undo'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('gate-wire-reset'),
                          onPressed: _path.length > 1 ? _reset : null,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          icon: const Icon(Icons.restart_alt_rounded, size: 18),
                          label: const Text('Reset'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            key: const ValueKey('gate-wire-submit'),
            onPressed: _atEnd ? _submit : null,
            icon: const Icon(Icons.check_rounded),
            label: Text(_atEnd ? 'Validate route' : 'Reach OUT to continue'),
          ),
          _GateErrorReveal(message: _error, onDismiss: _dismissError),
          _GateHintReveal(visible: _hintVisible, hint: puzzle.hint),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }
}

class _WireGrid extends StatelessWidget {
  const _WireGrid({
    required this.puzzle,
    required this.path,
    required this.onTap,
  });

  final WireRoutingPuzzle puzzle;
  final List<GridCell> path;
  final ValueChanged<GridCell> onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return GridView.builder(
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: puzzle.size,
        mainAxisSpacing: 5,
        crossAxisSpacing: 5,
      ),
      itemCount: puzzle.size * puzzle.size,
      itemBuilder: (context, index) {
        final cell = GridCell(index ~/ puzzle.size, index % puzzle.size);
        final pathIndex = path.indexOf(cell);
        final inPath = pathIndex >= 0;
        final isStart = cell == puzzle.start;
        final isEnd = cell == puzzle.end;
        final blocked = puzzle.isBlocked(cell);
        final isCurrent = inPath && pathIndex == path.length - 1;

        Color background;
        Color foreground;
        if (blocked) {
          background = scheme.errorContainer.withValues(alpha: 0.55);
          foreground = scheme.onErrorContainer;
        } else if (isStart) {
          background = scheme.primary;
          foreground = scheme.onPrimary;
        } else if (isEnd) {
          background = scheme.tertiary;
          foreground = scheme.onTertiary;
        } else if (inPath) {
          background = scheme.primary.withValues(alpha: 0.62);
          foreground = scheme.onPrimary;
        } else {
          background = scheme.surfaceContainerHighest;
          foreground = scheme.onSurfaceVariant;
        }

        final borderColor = isCurrent
            ? scheme.onSurface.withValues(alpha: 0.55)
            : inPath || blocked
            ? scheme.onSurface.withValues(alpha: 0.10)
            : scheme.outlineVariant.withValues(alpha: 0.55);

        Widget content;
        if (blocked) {
          content = Icon(
            Icons.lock_outline_rounded,
            size: 17,
            color: foreground,
          );
        } else if (isStart) {
          content = Text(
            'IN',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
            ),
          );
        } else if (isEnd) {
          content = Text(
            'OUT',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          );
        } else if (inPath) {
          content = Text(
            '${pathIndex + 1}',
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
          );
        } else {
          content = Container(
            width: 4,
            height: 4,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: scheme.outline.withValues(alpha: 0.55),
            ),
          );
        }

        return AnimatedContainer(
          key: ValueKey('gate-wire-cell-${cell.row}-${cell.col}'),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: borderColor, width: isCurrent ? 2 : 1),
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(11),
              onTap: () => onTap(cell),
              child: Center(child: content),
            ),
          ),
        );
      },
    );
  }
}

// --- Terminal -------------------------------------------------------------

class _TerminalView extends StatefulWidget {
  const _TerminalView({
    required this.puzzle,
    required this.onSolved,
    required this.onProgress,
  });

  final TerminalPuzzle puzzle;
  final VoidCallback onSolved;
  final ValueChanged<double> onProgress;

  @override
  State<_TerminalView> createState() => _TerminalViewState();
}

class _TerminalViewState extends State<_TerminalView> {
  final List<String> _selected = [];
  String? _error;
  bool _hintVisible = false;
  int _shakeTick = 0;

  void _pick(String command) {
    if (_selected.length >= 3 || _selected.contains(command)) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _selected.add(command);
      _error = null;
    });
    widget.onProgress(_selected.length / 3 * 0.8);
  }

  void _removeFrom(int index) {
    if (index < 0 || index >= _selected.length) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _selected.removeRange(index, _selected.length);
      _error = null;
    });
    widget.onProgress(_selected.length / 3 * 0.8);
  }

  void _clear() {
    if (_selected.isEmpty) return;
    setState(() {
      _selected.clear();
      _error = null;
    });
    widget.onProgress(0);
  }

  void _submit() {
    if (_selected.length != 3) return;
    if (listEquals(_selected, widget.puzzle.solution)) {
      unawaited(HapticFeedback.heavyImpact());
      widget.onSolved();
      return;
    }

    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _selected.clear();
      _error = 'The terminal rejects that order. The sequence was cleared.';
      _hintVisible = true;
      _shakeTick += 1;
    });
    widget.onProgress(0);
  }

  void _dismissError() => setState(() => _error = null);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final puzzle = widget.puzzle;
    final available = <({int index, String command})>[
      for (var index = 0; index < puzzle.bank.length; index++)
        if (!_selected.contains(puzzle.bank[index]))
          (index: index, command: puzzle.bank[index]),
    ];

    return _Shake(
      tick: _shakeTick,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ChallengeIntro(
            icon: Icons.terminal_rounded,
            label: 'TERMINAL',
            headline: puzzle.headline,
            summary: puzzle.summary,
          ),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: scheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.keyboard_alt_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Sequence',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (_selected.isNotEmpty)
                        TextButton(
                          key: const ValueKey('gate-terminal-clear'),
                          onPressed: _clear,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('Clear'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var index = 0; index < 3; index++) ...[
                        if (index > 0) const SizedBox(width: 6),
                        Expanded(
                          child: _SequenceSlot(
                            key: ValueKey('gate-terminal-slot-$index'),
                            index: index,
                            command: index < _selected.length
                                ? _selected[index]
                                : null,
                            onTap: index < _selected.length
                                ? () => _removeFrom(index)
                                : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      'COMMAND BANK',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${available.length} left',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry in available)
                      _CommandChip(
                        key: ValueKey('gate-terminal-command-${entry.index}'),
                        command: entry.command,
                        onTap: () => _pick(entry.command),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('gate-terminal-submit'),
            onPressed: _selected.length == 3 ? _submit : null,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              _selected.length == 3 ? 'Run sequence' : 'Select 3 commands',
            ),
          ),
          _GateErrorReveal(message: _error, onDismiss: _dismissError),
          _GateHintReveal(visible: _hintVisible, hint: puzzle.hint),
        ],
      ),
    );
  }
}

class _SequenceSlot extends StatelessWidget {
  const _SequenceSlot({
    super.key,
    required this.index,
    required this.command,
    required this.onTap,
  });

  final int index;
  final String? command;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final filled = command != null;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      height: 80,
      decoration: BoxDecoration(
        color: filled
            ? scheme.primaryContainer.withValues(alpha: 0.75)
            : scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: filled
              ? scheme.primary.withValues(alpha: 0.55)
              : scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 7),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '0${index + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: filled
                            ? scheme.onPrimaryContainer
                            : scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (filled) ...[
                      const SizedBox(width: 3),
                      Icon(
                        Icons.close_rounded,
                        size: 11,
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.7),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  filled ? command! : 'empty',
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: _codeStyle(
                    theme,
                    fontSize: 10.5,
                    color: filled
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommandChip extends StatelessWidget {
  const _CommandChip({super.key, required this.command, required this.onTap});

  final String command;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Material(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.65),
            ),
          ),
          child: Text(
            command,
            style: _codeStyle(theme, fontSize: 11.5, color: scheme.onSurface),
          ),
        ),
      ),
    );
  }
}

// --- Success --------------------------------------------------------------

class _SuccessView extends StatelessWidget {
  const _SuccessView({
    super.key,
    required this.args,
    required this.elapsedSeconds,
    required this.recording,
    required this.passed,
    required this.error,
    required this.onRetry,
    required this.onContinue,
  });

  final GateArgs args;
  final int elapsedSeconds;
  final bool recording;
  final bool passed;
  final String? error;
  final VoidCallback onRetry;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = passed
        ? 'Recorded'
        : recording
        ? 'Recording'
        : 'Not recorded';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
      child: ConsolePanel(
        accent: OpsColors.lime,
        child: Column(
          children: [
            const SizedBox(height: 8),
            TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: 1),
              duration: const Duration(milliseconds: 520),
              curve: Curves.elasticOut,
              builder: (context, value, child) {
                return Transform.scale(scale: value, child: child);
              },
              child: Container(
                width: 104,
                height: 104,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: OpsColors.lime.withValues(alpha: 0.18),
                  boxShadow: [
                    BoxShadow(
                      color: OpsColors.lime.withValues(alpha: 0.30),
                      blurRadius: 38,
                      spreadRadius: 3,
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.check_rounded,
                  size: 56,
                  color: OpsColors.lime,
                ),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'Gate cleared',
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              passed ? '${args.title} is unlocked.' : 'The puzzle is solved. Your pass still needs to be recorded.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: OpsColors.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            if (error != null) ...[
              _GateErrorBanner(
                key: const ValueKey('gate-pass-error'),
                message: error!,
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const ValueKey('gate-pass-retry'),
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
              const SizedBox(height: 16),
            ],
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: OpsColors.panel,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: OpsColors.outlineVariant.withValues(alpha: 0.45),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _ResultRow(
                      label: 'Target',
                      value: gateTargetLabel(args.targetType),
                    ),
                    const SizedBox(height: 7),
                    _ResultRow(label: 'Name', value: args.title),
                    const SizedBox(height: 7),
                    _ResultRow(
                      label: 'Time',
                      value: formatElapsed(elapsedSeconds),
                    ),
                    const SizedBox(height: 7),
                    _ResultRow(
                      label: 'Pass',
                      value: status,
                      valueColor: passed
                          ? OpsColors.lime
                          : error != null
                          ? OpsColors.redText
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            if (recording) ...[
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: OpsColors.cyan,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Recording your pass…',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: OpsColors.muted,
                    ),
                  ),
                ],
              ),
            ],
            if (passed) ...[
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('gate-continue'),
                onPressed: onContinue,
                child: const Text('Continue'),
              ),
            ],
            if (!passed) ...[
              const SizedBox(height: 14),
              Text(
                'Closing now does not record the pass.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: OpsColors.muted,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 64,
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            textAlign: TextAlign.right,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              color: valueColor ?? scheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

// --- Shared helpers -------------------------------------------------------

IconData _kindIcon(GateKind kind) {
  return switch (kind) {
    GateKind.codeDebug => Icons.code_rounded,
    GateKind.wireRouting => Icons.route_rounded,
    GateKind.terminal => Icons.terminal_rounded,
  };
}

TextStyle _codeStyle(
  ThemeData theme, {
  double fontSize = 12.5,
  Color? color,
  FontWeight fontWeight = FontWeight.w400,
}) {
  return TextStyle(
    fontFamily: 'monospace',
    fontSize: fontSize,
    height: 1.35,
    fontWeight: fontWeight,
    color: color ?? theme.colorScheme.onSurface,
  );
}
