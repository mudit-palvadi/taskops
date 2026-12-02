import 'package:flutter/material.dart';

/// Route stub for the map. Dev B replaces the body with the Mapbox surface.
class MapScreen extends StatelessWidget {
  const MapScreen({super.key, this.mode});

  final String? mode;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Map')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.map_outlined, size: 56),
              const SizedBox(height: 16),
              Text(
                'Map placeholder',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (mode != null) ...[
                const SizedBox(height: 8),
                Text('Mode: $mode'),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
