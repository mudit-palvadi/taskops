import 'package:flutter/material.dart';

import '../../core/position/location_permissions.dart';
import '../../ui/tokens.dart';

/// P-03: explain why location is needed and route the team to the right
/// Android action when it is denied.
class LocationPermissionScreen extends StatelessWidget {
  const LocationPermissionScreen({
    super.key,
    required this.access,
    required this.onRequest,
    required this.onOpenSettings,
  });

  final LocationAccess access;
  final Future<void> Function() onRequest;
  final Future<void> Function() onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final blockedForever = access == LocationAccess.deniedForever;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.place, size: 64, color: OpsColors.cyan),
                const SizedBox(height: 20),
                Text(
                  'Location is required',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineMedium,
                ),
                const SizedBox(height: 12),
                Text(
                  'Task Ops uses your location during the event to reveal '
                  'nearby riddles, confirm arrivals, and keep the map current. '
                  'It is sent only while the app is open.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Without location, riddles and arrivals cannot be verified.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                if (blockedForever) ...[
                  Text(
                    'Location is blocked. Open Android settings and allow it '
                    'for Task Ops.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: OpsColors.redText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: OpsColors.raised,
                      foregroundColor: OpsColors.text,
                      side: const BorderSide(
                        color: OpsColors.bevel,
                        width: 2.5,
                      ),
                    ),
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open settings'),
                  ),
                ] else ...[
                  FilledButton.icon(
                    onPressed: onRequest,
                    icon: const Icon(Icons.my_location),
                    label: const Text('Allow location'),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'You can change this later in Android settings.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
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
