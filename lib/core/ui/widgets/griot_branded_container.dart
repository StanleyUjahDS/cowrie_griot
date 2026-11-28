import 'dart:ui';
import 'package:flutter/material.dart';

class GriotBrandedContainer extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blurSigma;
  final bool showBorder;
  final bool showShadow;
  final Gradient? borderGradient;
  final Color? backgroundColor;
  final double? width;
  final double? height;

  const GriotBrandedContainer({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin,
    // Match the app CardTheme so branded surfaces and standard cards share
    // the same edge curve unless a component deliberately opts out.
    this.borderRadius = 18,
    this.blurSigma = 15,
    this.showBorder = true,
    this.showShadow = true,
    this.borderGradient,
    this.backgroundColor,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        gradient: borderGradient,
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.16),
                  blurRadius: 14,
                  spreadRadius: 0.5,
                  offset: const Offset(0, 4),
                ),
              ]
            : const [],
      ),
      padding: borderGradient == null ? null : const EdgeInsets.all(1.5),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(
          borderGradient == null ? borderRadius : borderRadius - 1.5,
        ),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            width: width,
            height: height,
            decoration: BoxDecoration(
              color:
                  backgroundColor ??
                  colorScheme.surface.withValues(alpha: isDark ? 0.70 : 0.80),
              borderRadius: BorderRadius.circular(
                borderGradient == null ? borderRadius : borderRadius - 1.5,
              ),
              border: showBorder && borderGradient == null
                  // Rounded boxes require a uniform border color. A
                  // per-side border here throws during layout and prevents
                  // the card's contents from being painted.
                  ? Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.52),
                      width: 0.9,
                    )
                  : null,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
