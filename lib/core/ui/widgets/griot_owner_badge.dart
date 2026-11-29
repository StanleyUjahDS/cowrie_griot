import 'package:flutter/material.dart';

/// Backend-verified badge for the Griot platform owner.
class GriotOwnerBadge extends StatelessWidget {
  const GriotOwnerBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 16.0 : 24.0;
    return Semantics(
      label: 'Griot Owner',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: [Color(0xFFFFE08A), Color(0xFFB96B16)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: const Color(0xFFFFF4C2), width: 1),
        ),
        child: Icon(
          Icons.workspace_premium_rounded,
          size: size * .62,
          color: const Color(0xFF5C3508),
        ),
      ),
    );
  }
}
