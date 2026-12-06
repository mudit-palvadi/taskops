import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../auth/auth_cubit.dart';
import '../home/snapshot_repository.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const ListTile(
            leading: Icon(Icons.flag_outlined),
            title: Text('Task Ops 5'),
            subtitle: Text('Campus treasure hunt'),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.privacy_tip_outlined),
            title: Text('Privacy policy'),
            subtitle: Text('sites.google.com/view/taskops-privacy-policy'),
          ),
          const Divider(),
          ListTile(
            leading: Icon(Icons.logout, color: theme.colorScheme.error),
            title: Text(
              'Sign out',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            onTap: () async {
              final auth = context.read<AuthCubit>();
              final snapshots = context.read<SnapshotRepository>();
              await auth.signOut();
              await snapshots.clearSnapshotCache();
              if (context.mounted) context.go('/');
            },
          ),
        ],
      ),
    );
  }
}
