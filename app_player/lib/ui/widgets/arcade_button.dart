import 'package:flutter/material.dart';

import '../tokens.dart';

/// Adds arcade-style press travel and a hard shadow to an existing
/// [FilledButton] or [OutlinedButton] without changing its type.
class ArcadeButton extends StatefulWidget {
  const ArcadeButton({super.key, required this.child, this.enabled = true});

  final Widget child;
  final bool enabled;

  @override
  State<ArcadeButton> createState() => _ArcadeButtonState();
}

class _ArcadeButtonState extends State<ArcadeButton> {
  bool _pressed = false;

  void _setPressed(bool pressed) {
    if (!widget.enabled || pressed == _pressed) return;
    setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        decoration: const BoxDecoration(
          borderRadius: BorderRadius.all(Radius.circular(OpsRadii.button)),
          boxShadow: OpsShadows.hard,
        ),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          transform: Matrix4.translationValues(
            0,
            _pressed ? OpsRadii.pressedTravel : 0,
            0,
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
