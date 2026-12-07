import 'package:flutter/material.dart';

import '../../core/ids.dart';
import '../../ui/tokens.dart';
import '../shop/shop_repository.dart';

/// Confirmation sheet for a radar scan. The map owns the actual overlay so the
/// sheet only returns the server result after a successful use.
class RadarSheet extends StatefulWidget {
  const RadarSheet({
    super.key,
    required this.repository,
    required this.cost,
    required this.owned,
    required this.energy,
  });

  final ShopRepository repository;
  final int? cost;
  final int owned;
  final int energy;

  @override
  State<RadarSheet> createState() => _RadarSheetState();
}

class _RadarSheetState extends State<RadarSheet> {
  // One key for the whole attempt. Retries reuse it so a dropped response can
  // never buy or consume a second radar.
  late final String _attemptKey = newIdempotencyKey();
  bool _submitting = false;
  String? _error;

  bool get _needsPurchase => widget.owned <= 0;
  bool get _unavailable => _needsPurchase && widget.cost == null;
  bool get _insufficient =>
      _needsPurchase && widget.cost != null && widget.energy < widget.cost!;

  Future<void> _confirm() async {
    if (_submitting || _unavailable || _insufficient) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      if (_needsPurchase) {
        await widget.repository.purchase('radar', idempotencyKey: _attemptKey);
      }
      final result = await widget.repository.useItem(
        'radar',
        idempotencyKey: _attemptKey,
      );
      if (result.expiresAt == null) {
        _fail(null, 'Radar expired. Try again.');
        return;
      }
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on ShopFailure catch (error) {
      _fail(error.code, error.message);
    } catch (_) {
      _fail(null, 'Could not use the radar. Try again.');
    }
  }

  void _fail(String? code, String fallback) {
    if (!mounted) return;
    final message = code == null ? fallback : shopFailureMessage(code);
    setState(() {
      _submitting = false;
      _error = message;
    });
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cost = widget.cost;

    return SafeArea(
      key: const ValueKey('radar-sheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Radar', style: OpsType.headlineSmall),
            const SizedBox(height: 8),
            Text(
              "Reveal every team's position for 30 seconds. Unlimited uses.",
              style: theme.textTheme.bodyMedium?.copyWith(
                color: OpsColors.muted,
              ),
            ),
            const SizedBox(height: 20),
            _RadarRow(
              label: 'Cost',
              value: cost == null ? 'Not priced' : '$cost energy',
            ),
            const SizedBox(height: 8),
            _RadarRow(label: 'Owned', value: '${widget.owned}'),
            const SizedBox(height: 8),
            _RadarRow(label: 'Your energy', value: '${widget.energy} energy'),
            if (_insufficient) ...[
              const SizedBox(height: 12),
              Text(
                'You need ${cost! - widget.energy} more energy.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: OpsColors.redText,
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              key: const ValueKey('radar-confirm'),
              onPressed: _submitting || _unavailable || _insufficient
                  ? null
                  : _confirm,
              child: _submitting
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      _unavailable
                          ? 'Not available'
                          : _needsPurchase
                          ? 'Buy and use radar'
                          : 'Use radar',
                    ),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: _submitting ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

class _RadarRow extends StatelessWidget {
  const _RadarRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(color: OpsColors.muted),
        ),
        const Spacer(),
        Text(
          value,
          style: OpsType.code.copyWith(fontSize: 14, letterSpacing: 0.5),
        ),
      ],
    );
  }
}
