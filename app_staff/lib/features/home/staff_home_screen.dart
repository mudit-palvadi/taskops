import 'package:flutter/material.dart';

import '../../staff_app.dart';

/// Placeholder for both staff surfaces. Screen design arrives in Phase 1.
class StaffHomeScreen extends StatelessWidget {
  const StaffHomeScreen({super.key, required this.role});

  final StaffRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAdmin = role == StaffRole.admin;

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdmin ? 'Admin console' : 'Volunteer scanner'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isAdmin ? Icons.dashboard_customize : Icons.qr_code_scanner,
                size: 56,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text('Phase 0 scaffold', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                isAdmin
                    ? 'Admin entrypoint is wired to the router and theme.'
                    : 'Volunteer entrypoint is wired to the router and theme.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
