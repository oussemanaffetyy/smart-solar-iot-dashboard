import 'dart:ui';
import 'package:flutter/material.dart';

class GlassContainer extends StatelessWidget {
  final Widget child;
  final double? width;
  final double? height;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final BorderRadiusGeometry? borderRadius;
  final VoidCallback? onTap;
  final BoxShape shape;
  final List<BoxShadow>? boxShadow;
  final Color? color;
  final BoxBorder? border;
  final double blurSigmaX;
  final double blurSigmaY;

  const GlassContainer({
    super.key,
    required this.child,
    this.width,
    this.height,
    this.padding,
    this.margin,
    this.borderRadius,
    this.onTap,
    this.shape = BoxShape.rectangle,
    this.boxShadow,
    this.color,
    this.border,
    this.blurSigmaX = 20.0,
    this.blurSigmaY = 20.0,
  });

  @override
  Widget build(BuildContext context) {
    final defaultBorder = shape == BoxShape.circle ? null : (borderRadius ?? BorderRadius.circular(25.0));

    Widget container = Container(
      width: width,
      height: height,
      padding: padding,
      margin: margin,
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: 0.6),
        borderRadius: defaultBorder,
        shape: shape,
        border: border ?? Border.all(
          color: Colors.white,
          width: 1.0,
        ),
        boxShadow: boxShadow ?? [
          BoxShadow(
            blurRadius: 10,
            color: Colors.black.withValues(alpha: 0.05),
          ),
        ],
      ),
      child: child,
    );

    if (onTap != null) {
      container = InkWell(
        onTap: onTap,
        borderRadius: defaultBorder as BorderRadius?,
        customBorder: shape == BoxShape.circle ? const CircleBorder() : null,
        child: container,
      );
    }

    return ClipRRect(
      borderRadius: defaultBorder ?? BorderRadius.circular(1000), // pour le clipping circulaire
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigmaX, sigmaY: blurSigmaY),
        child: container,
      ),
    );
  }
}
