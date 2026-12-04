import 'package:flutter/material.dart';

import '../passcode/passcode_card.dart';
import '../passcode/passcode_repository.dart';

class AdminPasscodeScreen extends StatelessWidget {
  const AdminPasscodeScreen({
    super.key,
    this.repository,
    this.enableTicker = true,
  });

  final PasscodeRepository? repository;
  final bool enableTicker;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Staff passcode')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          PasscodeCard(
            repository: repository,
            canRotate: true,
            enableTicker: enableTicker,
          ),
          const SizedBox(height: 12),
          const Text(
            'The code rotates every five minutes. A force rotation invalidates '
            'the code shown on every volunteer device immediately.',
          ),
        ],
      ),
    );
  }
}
