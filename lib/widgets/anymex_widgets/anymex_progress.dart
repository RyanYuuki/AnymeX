import 'package:expressive_loading_indicator/expressive_loading_indicator.dart';
import 'package:flutter/material.dart';

class AnymeXProgressIndicator extends StatelessWidget {
  final double? value;
  final double? strokeWidth;
  final Color? backgroundColor;
  final Color? color;

  const AnymeXProgressIndicator({
    super.key,
    this.value,
    this.strokeWidth,
    this.backgroundColor,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return value != null
        ? CircularProgressIndicator(
            value: value,
            year2023: false,
            strokeWidth: strokeWidth ?? 4,
            backgroundColor: backgroundColor,
            color: color,
          )
        : ExpressiveLoadingIndicator(color: color);
  }
}
