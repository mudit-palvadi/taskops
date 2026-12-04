import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'claims_repository.dart';

/// Camera view for the team's finish QR. Falls back to typed entry when the
/// browser has no camera or the user denies permission.
class QrScanView extends StatefulWidget {
  const QrScanView({super.key, required this.onClaimId, this.onManualEntry});

  final ValueChanged<String> onClaimId;
  final VoidCallback? onManualEntry;

  @override
  State<QrScanView> createState() => _QrScanViewState();
}

class _QrScanViewState extends State<QrScanView> {
  bool _handled = false;
  String? _message;

  void _onDetect(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw == null || raw.trim().isEmpty) continue;

      final claimId = claimIdFromQr(raw);
      if (claimId != null) {
        _handled = true;
        widget.onClaimId(claimId);
        return;
      }

      setState(() {
        _message = 'That QR is not a Task Ops claim.';
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: AspectRatio(
            aspectRatio: 1,
            child: MobileScanner(
              onDetect: _onDetect,
              errorBuilder: (context, error) => _CameraFallback(
                message: switch (error.errorCode) {
                  MobileScannerErrorCode.permissionDenied =>
                    'Camera permission was denied.',
                  MobileScannerErrorCode.unsupported =>
                    'This browser cannot scan with the camera.',
                  _ => 'The camera could not be opened.',
                },
                onManualEntry: widget.onManualEntry,
              ),
            ),
          ),
        ),
        if (_message != null) ...[
          const SizedBox(height: 8),
          Text(
            _message!,
            key: const Key('scan_error'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Point the camera at the team QR. Only the claim id is used.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        if (widget.onManualEntry != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            key: const Key('manual_entry'),
            onPressed: widget.onManualEntry,
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('Enter the claim code instead'),
          ),
        ],
      ],
    );
  }
}

class _CameraFallback extends StatelessWidget {
  const _CameraFallback({required this.message, this.onManualEntry});

  final String message;
  final VoidCallback? onManualEntry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ColoredBox(
      color: theme.colorScheme.surfaceContainerHighest,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.no_photography_outlined,
                size: 40,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(height: 12),
              Text(message, textAlign: TextAlign.center),
              if (onManualEntry != null) ...[
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: onManualEntry,
                  child: const Text('Enter code instead'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
