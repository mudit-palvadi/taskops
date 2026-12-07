import 'package:flutter/material.dart';

import '../../domain/game_snapshot.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets/status_pill.dart';
import 'meltdown_repository.dart';

/// P-19 fallback: the printed reactor QR code is typed or pasted on site.
class MeltdownSiteSheet extends StatefulWidget {
  const MeltdownSiteSheet({
    super.key,
    required this.site,
    required this.repository,
    this.distanceM,
  });

  final MeltdownSiteView site;
  final MeltdownRepository repository;
  final double? distanceM;

  @override
  State<MeltdownSiteSheet> createState() => _MeltdownSiteSheetState();
}

class _MeltdownSiteSheetState extends State<MeltdownSiteSheet> {
  final _controller = TextEditingController();
  bool _submitting = false;
  String? _error;

  bool get _isGreen => widget.site.state == 'green';

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_submitting || _isGreen) return;
    final code = _controller.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter the code printed at the site.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final result = await widget.repository.confirmFix(code);
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on MeltdownFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not clear the reactor site. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distance = widget.distanceM;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 24,
          right: 24,
          top: 8,
          bottom: 24 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: _isGreen
                          ? OpsColors.lime.withValues(alpha: 0.18)
                          : OpsColors.redDim,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _isGreen ? OpsColors.lime : OpsColors.red,
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      _isGreen
                          ? Icons.check_circle_outline
                          : Icons.warning_amber_rounded,
                      color: _isGreen ? OpsColors.lime : OpsColors.redText,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reactor site ${widget.site.label}',
                          style: theme.textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isGreen
                              ? 'This site is already fixed.'
                              : 'The reactor is critical.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: OpsColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              StatusPill(
                label: _isGreen ? 'Green — fixed' : 'Red — needs fixing',
                variant: _isGreen
                    ? StatusPillVariant.cleared
                    : StatusPillVariant.imposter,
              ),
              if (distance != null) ...[
                const SizedBox(height: 8),
                Text(
                  'You are ${distance.round()} m from this site.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (!_isGreen) ...[
                Text(
                  'Type the code printed under the reactor QR. The server '
                  'checks that your position is fresh and close to this site.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: OpsColors.muted,
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const ValueKey('meltdown-site-code'),
                  controller: _controller,
                  enabled: !_submitting,
                  autocorrect: false,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: 'Site code',
                    hintText: 'TO5M|…',
                    prefixIcon: const Icon(Icons.qr_code_2),
                    errorText: _error,
                  ),
                  onSubmitted: (_) => _confirm(),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  key: const ValueKey('meltdown-site-fix'),
                  style: FilledButton.styleFrom(
                    backgroundColor: OpsColors.red,
                    foregroundColor: OpsColors.text,
                    side: const BorderSide(
                      color: OpsColors.outline,
                      width: OpsRadii.outlineWidth,
                    ),
                  ),
                  onPressed: _submitting ? null : _confirm,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.build_outlined),
                  label: const Text('Clear site'),
                ),
              ] else ...[
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
              ],
              const SizedBox(height: 4),
              if (!_isGreen)
                TextButton(
                  onPressed: _submitting
                      ? null
                      : () => Navigator.of(context).pop(),
                  child: const Text('Cancel'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
