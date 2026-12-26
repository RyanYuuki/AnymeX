import 'package:anymex/widgets/common/tile_icon_shapes.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:material_3_expressive/material_3_expressive.dart';

class AnymeXShape extends StatelessWidget {
  final M3EShapeKind? kind;
  final double? width;
  final double? height;
  final double? size;
  final Color? color;
  final Gradient? gradient;
  final Widget? child;
  final VoidCallback? onTap;
  final Clip clipBehavior;

  const AnymeXShape({
    super.key,
    this.kind,
    this.width,
    this.height,
    this.size,
    this.color,
    this.gradient,
    this.child,
    this.onTap,
    this.clipBehavior = Clip.antiAlias,
  });

  Widget _buildContainer(M3EShapeKind resolvedKind) {
    final content = onTap != null
        ? Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              child: child,
            ),
          )
        : child;

    return M3EShapeContainer(
      kind: resolvedKind,
      width: size ?? width,
      height: size ?? height,
      color: color,
      gradient: gradient,
      clipBehavior: clipBehavior,
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (kind != null) {
      return _buildContainer(kind!);
    }
    return Obx(() => _buildContainer(getAppAccentShapeKind()));
  }
}
