import 'package:flutter/material.dart';

import '../tokens.dart';

/// A small section label with a bevel rule underneath. The title is rendered
/// verbatim; callers pass decorative labels already in uppercase.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: OpsType.labelLarge.copyWith(
                  color: OpsColors.muted,
                  letterSpacing: 1.6,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 8),
        const Divider(height: 1.5, thickness: 1.5, color: OpsColors.bevel),
      ],
    );
  }
}
