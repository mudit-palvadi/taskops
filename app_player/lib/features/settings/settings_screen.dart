import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../ui/tokens.dart';
import '../auth/auth_cubit.dart';
import '../home/snapshot_repository.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          const ListTile(
            leading: Icon(Icons.flag_outlined, color: OpsColors.gold),
            title: Text('Task Ops 5'),
            subtitle: Text('Campus treasure hunt'),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.privacy_tip_outlined, color: OpsColors.muted),
            title: Text('Privacy policy'),
            subtitle: Text('sites.google.com/view/taskops-privacy-policy'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout, color: OpsColors.red),
            title: const Text(
              'Sign out',
              style: TextStyle(color: OpsColors.red),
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
