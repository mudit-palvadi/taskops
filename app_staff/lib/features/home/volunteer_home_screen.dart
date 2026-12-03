import 'package:flutter/material.dart';

/// Volunteer scanner shell. The claim flow and the rotating passcode arrive in
/// their feature slices; the role gate already keeps volunteers out of admin.
class VolunteerHomeScreen extends StatelessWidget {
  const VolunteerHomeScreen({
    super.key,
    required this.displayName,
    this.stationName,
    this.onSignOut,
  });

  final String displayName;
  final String? stationName;
  final VoidCallback? onSignOut;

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
          Card(
            child: ListTile(
              leading: const Icon(Icons.password_outlined),
              title: const Text('Your staff passcode'),
              subtitle: const Text('Personal, rotates every 5 minutes.'),
              trailing: const Text('Unavailable'),
            ),
          ),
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
            onPressed: null,
            icon: const Icon(Icons.qr_code_scanner),
            label: const Text('Scan claim QR'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('type_claim'),
            onPressed: null,
            icon: const Icon(Icons.keyboard_outlined),
            label: const Text('Enter claim code'),
          ),
          const SizedBox(height: 8),
          Text(
            'Scanning and scoring arrive with the volunteer claim flow. '
            'The passcode needs 1A.12.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
