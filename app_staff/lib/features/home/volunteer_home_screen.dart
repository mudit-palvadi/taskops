import 'package:flutter/material.dart';

import '../passcode/passcode_card.dart';
import '../passcode/passcode_repository.dart';

/// Volunteer scanner shell: personal rotating passcode and claim scoring.
class VolunteerHomeScreen extends StatelessWidget {
  const VolunteerHomeScreen({
    super.key,
    required this.displayName,
    this.stationName,
    this.onSignOut,
    this.onScanClaim,
    this.onTypeClaim,
    this.passcodeRepository,
    this.passcodeTicker = true,
  });

  final String displayName;
  final String? stationName;
  final VoidCallback? onSignOut;
  final VoidCallback? onScanClaim;
  final VoidCallback? onTypeClaim;
  final PasscodeRepository? passcodeRepository;
  final bool passcodeTicker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      key: const Key('volunteer_home'),
      appBar: AppBar(
        title: const Text('Volunteer scanner'),
        actions: [
          if (onSignOut != null)
            IconButton(
              key: const Key('staff_sign_out'),
              tooltip: 'Sign out',
              icon: const Icon(Icons.logout),
              onPressed: onSignOut,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Signed in as $displayName.', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          PasscodeCard(
            repository: passcodeRepository,
            enableTicker: passcodeTicker,
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.place_outlined),
              title: const Text('Your station'),
              subtitle: Text(
                stationName ??
                    'Assigned by an admin; the server enforces station scope.',
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('scan_claim'),
            onPressed: onScanClaim,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan claim QR'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('type_claim'),
            onPressed: onTypeClaim,
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('Enter claim code'),
          ),
          const SizedBox(height: 8),
          Text(
            'Show the team the points after checking their team, task, and '
            'elapsed time. The server computes the final score.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
