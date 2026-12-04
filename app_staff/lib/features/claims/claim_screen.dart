import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'claim_cubit.dart';
import 'claim_models.dart';
import 'claims_repository.dart';
import 'qr_scan_view.dart';

enum ClaimEntryMode { scan, code }

typedef ScannerBuilder = Widget Function(
  BuildContext context,
  ValueChanged<String> onClaimId,
  VoidCallback onManualEntry,
);

/// Scan or type a team claim, review the team/task, then award points.
class ClaimScreen extends StatelessWidget {
  const ClaimScreen({
    super.key,
    this.repository,
    this.initialMode = ClaimEntryMode.scan,
    this.scannerBuilder,
  });

  final ClaimsRepository? repository;
  final ClaimEntryMode initialMode;
  final ScannerBuilder? scannerBuilder;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ClaimCubit(repository ?? const SupabaseClaimsRepository()),
      child: _ClaimView(
        initialMode: initialMode,
        scannerBuilder: scannerBuilder,
      ),
    );
  }
}

class _ClaimView extends StatefulWidget {
  const _ClaimView({required this.initialMode, this.scannerBuilder});

  final ClaimEntryMode initialMode;
  final ScannerBuilder? scannerBuilder;

  @override
  State<_ClaimView> createState() => _ClaimViewState();
}

class _ClaimViewState extends State<_ClaimView> {
  final _code = TextEditingController();
  late ClaimEntryMode _mode = widget.initialMode;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Score claim')),
      body: SafeArea(
        child: BlocBuilder<ClaimCubit, ClaimState>(
          builder: (context, state) {
            if (state is ClaimAwarded) {
              return _AwardView(award: state.award, preview: state.preview);
            }
            if (state is ClaimPreviewReady ||
                state is ClaimRedeeming ||
                (state is ClaimFailed && state.preview != null)) {
              final preview = switch (state) {
                ClaimPreviewReady(:final preview) => preview,
                ClaimRedeeming(:final preview) => preview,
                ClaimFailed(:final preview?) => preview,
                _ => null,
              };
              if (preview != null) {
                return _ScoreForm(
                  key: ValueKey(preview.claimId),
                  preview: preview,
                  busy: state is ClaimRedeeming,
                  error: state is ClaimFailed ? state.message : null,
                );
              }
            }

            final error = state is ClaimFailed ? state.message : null;
            return _EntryView(
              mode: _mode,
              codeController: _code,
              error: error,
              loading: state is ClaimLoading,
              scannerBuilder: widget.scannerBuilder,
              onModeChanged: (mode) => setState(() => _mode = mode),
              onCodeChanged: (code) {
                setState(() {});
              },
              onLookupCode: () {
                FocusScope.of(context).unfocus();
                context.read<ClaimCubit>().lookupCode(_code.text);
              },
              onClaimId: (claimId) {
                context.read<ClaimCubit>().lookupClaimId(claimId);
              },
            );
          },
        ),
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({
    required this.mode,
    required this.codeController,
    required this.error,
    required this.loading,
    required this.onModeChanged,
    required this.onCodeChanged,
    required this.onLookupCode,
    required this.onClaimId,
    this.scannerBuilder,
  });

  final ClaimEntryMode mode;
  final TextEditingController codeController;
  final String? error;
  final bool loading;
  final ValueChanged<ClaimEntryMode> onModeChanged;
  final ValueChanged<String> onCodeChanged;
  final VoidCallback onLookupCode;
  final ValueChanged<String> onClaimId;
  final ScannerBuilder? scannerBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scanner =
        scannerBuilder?.call(
          context,
          onClaimId,
          () => onModeChanged(ClaimEntryMode.code),
        ) ??
        QrScanView(
          onClaimId: onClaimId,
          onManualEntry: () => onModeChanged(ClaimEntryMode.code),
        );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<ClaimEntryMode>(
          segments: const [
            ButtonSegment(
              value: ClaimEntryMode.scan,
              icon: Icon(Icons.qr_code_scanner),
              label: Text('Scan QR'),
            ),
            ButtonSegment(
              value: ClaimEntryMode.code,
              icon: Icon(Icons.keyboard_outlined),
              label: Text('Enter code'),
            ),
          ],
          selected: {mode},
          onSelectionChanged: (selection) {
            onModeChanged(selection.first);
          },
        ),
        const SizedBox(height: 16),
        if (error != null) ...[_ErrorText(error!), const SizedBox(height: 12)],
        if (mode == ClaimEntryMode.scan)
          KeyedSubtree(key: ValueKey(error ?? 'scanner'), child: scanner)
        else
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('claim_code'),
                controller: codeController,
                autofocus: true,
                textCapitalization: TextCapitalization.characters,
                onChanged: onCodeChanged,
                onSubmitted: (_) => onLookupCode(),
                decoration: const InputDecoration(
                  labelText: 'Claim code',
                  hintText: '10-character code under the QR',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('claim_lookup'),
                onPressed: loading || codeController.text.trim().isEmpty
                    ? null
                    : onLookupCode,
                icon: loading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: const Text('Look up claim'),
              ),
              const SizedBox(height: 8),
              Text(
                'The code is shown below the QR on the team device.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
      ],
    );
  }
}

class _ScoreForm extends StatefulWidget {
  const _ScoreForm({
    super.key,
    required this.preview,
    required this.busy,
    this.error,
  });

  final ClaimPreview preview;
  final bool busy;
  final String? error;

  @override
  State<_ScoreForm> createState() => _ScoreFormState();
}

class _ScoreFormState extends State<_ScoreForm> {
  final _points = TextEditingController(text: '0');
  final _quality = TextEditingController();
  String? _validation;

  @override
  void dispose() {
    _points.dispose();
    _quality.dispose();
    super.dispose();
  }

  int get _pointsValue => int.tryParse(_points.text.trim()) ?? 0;

  void _redeem() {
    final points = int.tryParse(_points.text.trim());
    if (points == null || points < 0 || points > 100) {
      setState(() {
        _validation = 'Enter volunteer points between 0 and 100.';
      });
      return;
    }
    setState(() => _validation = null);
    context.read<ClaimCubit>().redeem(
      volunteerPoints: points,
      quality: _quality.text,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = widget.preview;
    final estimated = preview.estimatedTotal(_pointsValue);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          key: const Key('claim_preview'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: _hexColor(preview.teamColor),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        preview.teamName,
                        key: const Key('claim_team'),
                        style: theme.textTheme.titleLarge,
                      ),
                    ),
                    Chip(label: Text(preview.stateLabel)),
                  ],
                ),
                const SizedBox(height: 12),
                _Fact(
                  label: 'Task',
                  value:
                      'Zone ${preview.zoneLabel} · '
                      '${preview.basePoints} base points',
                ),
                _Fact(
                  label: 'Elapsed',
                  value: _elapsed(preview.elapsedSeconds),
                ),
                _Fact(
                  label: 'Multipliers',
                  value:
                      '${preview.timeMult.toStringAsFixed(2)} time × '
                      '${preview.rushMult.toStringAsFixed(2)} rush',
                ),
                _Fact(label: 'Event', value: preview.eventPhase),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (!preview.isLive)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    preview.state == 'redeemed'
                        ? 'This claim was already scored.'
                        : 'This claim was cancelled.',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'No second award can be made. Ask the team to complete '
                    'the task again if they need a new claim.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('score_another'),
                    onPressed: () => context.read<ClaimCubit>().reset(),
                    child: const Text('Score another claim'),
                  ),
                ],
              ),
            ),
          )
        else ...[
          if (widget.error != null) ...[
            _ErrorText(widget.error!),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const Key('volunteer_points'),
            controller: _points,
            enabled: !widget.busy,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: 'Volunteer points (0–100)',
              helperText: 'Added on top of the decayed task score.',
              errorText: _validation,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const Key('claim_quality'),
            controller: _quality,
            enabled: !widget.busy,
            maxLength: 120,
            decoration: const InputDecoration(
              labelText: 'Quality note (optional)',
              hintText: 'Anything the admin should know',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Estimated total: $estimated points',
            key: const Key('estimated_total'),
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'The server recalculates the final score when you confirm.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('claim_redeem'),
            onPressed: widget.busy ? null : _redeem,
            icon: widget.busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_circle_outline),
            label: const Text('Award points'),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('claim_cancel'),
            onPressed: widget.busy
                ? null
                : () => context.read<ClaimCubit>().reset(),
            child: const Text('Cancel'),
          ),
        ],
      ],
    );
  }
}

class _AwardView extends StatelessWidget {
  const _AwardView({required this.award, required this.preview});

  final ClaimAward award;
  final ClaimPreview preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          key: const Key('claim_award'),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  Icons.check_circle,
                  size: 56,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text('Points awarded', style: theme.textTheme.headlineSmall),
                const SizedBox(height: 4),
                Text(preview.teamName, style: theme.textTheme.titleMedium),
                const SizedBox(height: 16),
                Text(
                  '${award.total}',
                  key: const Key('award_total'),
                  style: theme.textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text('points for this task', style: theme.textTheme.bodyMedium),
                const SizedBox(height: 16),
                _Fact(
                  label: 'Base × time × rush',
                  value:
                      '${award.basePoints} × '
                      '${award.timeMult.toStringAsFixed(2)} × '
                      '${award.rushMult.toStringAsFixed(2)}',
                ),
                _Fact(
                  label: 'Volunteer points',
                  value: '${award.volunteerPoints}',
                ),
                _Fact(label: 'Team total', value: '${award.teamTotal}'),
                _Fact(
                  label: 'Energy',
                  value: '+${award.energyAwarded} now · ${award.energy} total',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          key: const Key('score_another'),
          onPressed: () => context.read<ClaimCubit>().reset(),
          icon: const Icon(Icons.qr_code_scanner),
          label: const Text('Score another claim'),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(label, style: theme.textTheme.bodySmall),
          ),
          Expanded(child: Text(value, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.message);

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Text(
      message,
      key: const Key('claim_error'),
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.error,
      ),
    );
  }
}

Color _hexColor(String value) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse('FF$hex', radix: 16);
  return Color(parsed ?? 0xFFF5A623);
}

String _elapsed(int seconds) {
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  if (minutes == 0) return '${rest}s';
  return '${minutes}m ${rest}s';
}
