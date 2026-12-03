import 'package:flutter/material.dart';

/// Admin dashboard shell. The sections are placeholders until their feature
/// slices land; the role gate already prevents a volunteer from reaching it.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key, required this.displayName, this.onSignOut});

  final String displayName;
  final VoidCallback? onSignOut;

  static const _sections = <(IconData, String, String)>[
    (Icons.tune, 'Event phase', 'Start, pause, rush, freeze, publish'),
    (Icons.map_outlined, 'Live map', 'All team positions'),
    (Icons.groups_outlined, 'Teams', 'Register and reset team passwords'),
    (Icons.badge_outlined, 'Volunteers', 'Create, assign, deactivate'),
    (Icons.place_outlined, 'Stations', 'Create and assign tasks'),
    (Icons.qr_code_scanner, 'Claim scan / score', 'Any station'),
    (Icons.password_outlined, 'Staff passcode', 'Your code and force rotation'),
    (
      Icons.warning_amber_outlined,
      'Sabotage / meltdown',
      'Inject, cancel, resolve',
    ),
    (Icons.edit_note_outlined, 'Corrections', 'Points and award voids'),
    (
      Icons.receipt_long_outlined,
      'Audit / export',
      'Review and export standings',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      key: const Key('admin_home'),
      appBar: AppBar(
        title: const Text('Admin console'),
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
          Text('Full control', style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text('Signed in as $displayName.', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          for (final (icon, title, subtitle) in _sections)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                enabled: false,
                leading: Icon(icon),
                title: Text(title),
                subtitle: Text(subtitle),
                trailing: const Icon(Icons.chevron_right),
              ),
            ),
        ],
      ),
    );
  }
}
