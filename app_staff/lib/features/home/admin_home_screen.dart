import 'package:flutter/material.dart';

/// Admin dashboard shell. Sections without a callback are still placeholders
/// for their later feature slices; the role gate keeps volunteers out.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({
    super.key,
    required this.displayName,
    this.onSignOut,
    this.onEventPhase,
    this.onClaimScan,
    this.onPasscode,
    this.onTeams,
    this.onStaff,
    this.onStations,
    this.onLiveMap,
    this.onSabotage,
    this.onCorrections,
    this.onAudit,
  });

  final String displayName;
  final VoidCallback? onSignOut;
  final VoidCallback? onEventPhase;
  final VoidCallback? onClaimScan;
  final VoidCallback? onPasscode;
  final VoidCallback? onTeams;
  final VoidCallback? onStaff;
  final VoidCallback? onStations;
  final VoidCallback? onLiveMap;
  final VoidCallback? onSabotage;
  final VoidCallback? onCorrections;
  final VoidCallback? onAudit;

  List<_Section> get _sections => [
    _Section(
      icon: Icons.tune,
      title: 'Event phase',
      subtitle: 'Start, pause, rush, freeze, publish',
      onTap: onEventPhase,
      keyName: 'event_phase',
    ),
    _Section(
      icon: Icons.map_outlined,
      title: 'Live map',
      subtitle: 'Teams, lootboxes, riddles, stations, zones',
      onTap: onLiveMap,
      keyName: 'live_map',
    ),
    _Section(
      icon: Icons.groups_outlined,
      title: 'Teams',
      subtitle: 'Register and reset team passwords',
      onTap: onTeams,
      keyName: 'teams',
    ),
    _Section(
      icon: Icons.badge_outlined,
      title: 'Volunteers',
      subtitle: 'Create, assign, deactivate',
      onTap: onStaff,
      keyName: 'volunteers',
    ),
    _Section(
      icon: Icons.place_outlined,
      title: 'Stations',
      subtitle: 'Create and edit stations',
      onTap: onStations,
      keyName: 'stations',
    ),
    _Section(
      icon: Icons.qr_code_scanner,
      title: 'Claim scan / score',
      subtitle: 'Any station',
      onTap: onClaimScan,
      keyName: 'claim_scan',
    ),
    _Section(
      icon: Icons.password_outlined,
      title: 'Staff passcode',
      subtitle: 'Your code and force rotation',
      onTap: onPasscode,
      keyName: 'staff_passcode',
    ),
    _Section(
      icon: Icons.warning_amber_outlined,
      title: 'Sabotage / meltdown',
      subtitle: 'Inject, cancel, resolve',
      onTap: onSabotage,
      keyName: 'sabotage',
    ),
    _Section(
      icon: Icons.edit_note_outlined,
      title: 'Corrections',
      subtitle: 'Adjust points and void awards',
      onTap: onCorrections,
      keyName: 'corrections',
    ),
    _Section(
      icon: Icons.receipt_long_outlined,
      title: 'Audit / export',
      subtitle: 'Review and export standings',
      onTap: onAudit,
      keyName: 'audit',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sections = _sections;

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
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          final header = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Full control', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Signed in as $displayName.',
                style: theme.textTheme.bodyMedium,
              ),
            ],
          );

          if (!wide) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                header,
                const SizedBox(height: 16),
                for (final section in sections) _SectionTile(section),
              ],
            );
          }

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              header,
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                childAspectRatio: 4.4,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: [
                  for (final section in sections) _SectionTile(section),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Section {
  const _Section({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.keyName,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final String? keyName;
}

class _SectionTile extends StatelessWidget {
  const _SectionTile(this.section);

  final _Section section;

  @override
  Widget build(BuildContext context) {
    final enabled = section.onTap != null;

    return Card(
      key: section.keyName == null
          ? null
          : Key('admin_section_${section.keyName}'),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        enabled: enabled,
        onTap: section.onTap,
        leading: Icon(section.icon),
        title: Text(section.title),
        subtitle: Text(section.subtitle),
        trailing: Icon(
          enabled ? Icons.chevron_right : Icons.lock_outline,
          size: 18,
        ),
      ),
    );
  }
}
