import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:anymex/controllers/settings/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';
import 'package:anymex/utils/theme_extensions.dart';

enum SeasonalEffectMode {
  off('Off'),
  auto('Auto'),
  snow('Snow'),
  sakura('Sakura'),
  leaves('Leaves');

  final String label;
  const SeasonalEffectMode(this.label);

  static SeasonalEffectMode fromIndex(int index) {
    if (index < 0 || index >= values.length) return SeasonalEffectMode.auto;
    return values[index];
  }
}

const int _count = 34;
const int _variants = 4;
const double _cell = 64;
const double _margin = 24;

class SeasonalEffectsOverlay extends StatefulWidget {
  const SeasonalEffectsOverlay({super.key});

  @override
  State<SeasonalEffectsOverlay> createState() => _SeasonalEffectsOverlayState();
}

class _SeasonalEffectsOverlayState extends State<SeasonalEffectsOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _ParticleField _field = _ParticleField();
  Duration _lastElapsed = Duration.zero;

  ui.Image? _atlas;
  SeasonalEffectMode? _atlasMode;
  Color? _atlasTint;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
  }

  SeasonalEffectMode _resolveActiveMode(int modeIndex) {
    final mode = SeasonalEffectMode.fromIndex(modeIndex);
    if (mode != SeasonalEffectMode.auto) return mode;
    return switch (DateTime.now().month) {
      12 || 1 || 2 => SeasonalEffectMode.snow,
      3 || 4 || 5 => SeasonalEffectMode.sakura,
      9 || 10 || 11 => SeasonalEffectMode.leaves,
      _ => SeasonalEffectMode.off,
    };
  }

  void _onTick(Duration elapsed) {
    final dt = ((elapsed - _lastElapsed).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _lastElapsed = elapsed;
    _field.advance(dt);
  }

  void _setRunning(bool run) {
    if (run == _ticker.isActive) return;
    if (run) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    } else {
      _ticker.stop();
    }
  }

  ui.Image _atlasFor(SeasonalEffectMode mode, Color tint) {
    if (_atlas == null || mode != _atlasMode || tint != _atlasTint) {
      _atlas?.dispose();
      _atlas = _buildAtlas(mode, tint);
      _atlasMode = mode;
      _atlasTint = tint;
    }
    return _atlas!;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _field.dispose();
    _atlas?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = Get.find<Settings>();
    return Obx(() {
      final mode = _resolveActiveMode(settings.seasonalEffect);
      final visible =
          mode != SeasonalEffectMode.off && settings.enableAnimation;
      _setRunning(visible);
      if (!visible) return const SizedBox.shrink();

      _field.mode = mode;
      final tint = context.colors.tertiary;
      return IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            size: Size.infinite,
            willChange: true,
            painter: _SeasonalPainter(_field, _atlasFor(mode, tint)),
          ),
        ),
      );
    });
  }
}

class _ParticleField extends ChangeNotifier {
  final math.Random _rng = math.Random();

  SeasonalEffectMode mode = SeasonalEffectMode.snow;

  final Float32List x = Float32List(_count);
  final Float32List y = Float32List(_count);
  final Float32List depth = Float32List(_count);
  final Float32List swayAmp = Float32List(_count);
  final Float32List swayFreq = Float32List(_count);
  final Float32List phase = Float32List(_count);
  final Float32List angle = Float32List(_count);
  final Float32List spin = Float32List(_count);

  final Float32List transforms = Float32List(_count * 4);
  final Float32List rects = Float32List(_count * 4);
  final Int32List colors = Int32List(_count);

  double height = 0;

  _ParticleField() {
    for (int i = 0; i < _count; i++) {
      _spawn(i);
      y[i] = _rng.nextDouble();
    }
  }

  void _spawn(int i) {
    final d = _rng.nextDouble();
    depth[i] = d;
    x[i] = _rng.nextDouble();
    swayAmp[i] = 10 + _rng.nextDouble() * 18;
    swayFreq[i] = 0.7 + _rng.nextDouble() * 1.1;
    phase[i] = _rng.nextDouble() * math.pi * 2;
    angle[i] = _rng.nextDouble() * math.pi * 2;
    spin[i] = (_rng.nextDouble() - 0.5) * 1.4;

    final left = _rng.nextInt(_variants) * _cell;
    rects[i * 4] = left;
    rects[i * 4 + 1] = 0;
    rects[i * 4 + 2] = left + _cell;
    rects[i * 4 + 3] = _cell;

    final alpha = ((0.4 + d * 0.45) * 255).round();
    colors[i] = (alpha << 24) | 0x00FFFFFF;
  }

  void advance(double dt) {
    if (height <= 0) return;
    for (int i = 0; i < _count; i++) {
      y[i] += (22 + depth[i] * 34) * dt / height;
      phase[i] += swayFreq[i] * dt;
      angle[i] += spin[i] * dt;
      if (y[i] * height > height + _margin) {
        _spawn(i);
        y[i] = -_margin / height;
      }
    }
    notifyListeners();
  }

  void layout(Size size) {
    height = size.height;
    final (base, extra) = switch (mode) {
      SeasonalEffectMode.snow => (6.0, 9.0),
      SeasonalEffectMode.sakura => (9.0, 9.0),
      _ => (11.0, 11.0),
    };

    for (int i = 0; i < _count; i++) {
      final sway = math.sin(phase[i]);
      final a = mode == SeasonalEffectMode.snow
          ? angle[i] * 0.4
          : angle[i] + sway * 0.8;
      final scale = (base + depth[i] * extra) / _cell;
      final c = math.cos(a) * scale;
      final s = math.sin(a) * scale;
      const half = _cell / 2;

      transforms[i * 4] = c;
      transforms[i * 4 + 1] = s;
      transforms[i * 4 + 2] =
          x[i] * size.width + sway * swayAmp[i] - (c - s) * half;
      transforms[i * 4 + 3] = y[i] * size.height - (s + c) * half;
    }
  }
}

class _SeasonalPainter extends CustomPainter {
  final _ParticleField field;
  final ui.Image atlas;
  final Paint _paint = Paint()..filterQuality = FilterQuality.medium;

  _SeasonalPainter(this.field, this.atlas) : super(repaint: field);

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    field.layout(size);
    canvas.drawRawAtlas(atlas, field.transforms, field.rects, field.colors,
        BlendMode.modulate, null, _paint);
  }

  @override
  bool shouldRepaint(covariant _SeasonalPainter oldDelegate) =>
      oldDelegate.atlas != atlas || oldDelegate.field.mode != field.mode;
}

ui.Image _buildAtlas(SeasonalEffectMode mode, Color tint) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);

  for (int v = 0; v < _variants; v++) {
    canvas.save();
    canvas.translate(v * _cell, 0);
    switch (mode) {
      case SeasonalEffectMode.snow:
        _drawSnow(canvas, v);
      case SeasonalEffectMode.sakura:
        _drawPetal(canvas, v, tint);
      case SeasonalEffectMode.leaves:
        _drawLeaf(canvas, v, tint);
      case SeasonalEffectMode.off:
      case SeasonalEffectMode.auto:
        break;
    }
    canvas.restore();
  }

  final picture = recorder.endRecording();
  final image = picture.toImageSync((_cell * _variants).toInt(), _cell.toInt());
  picture.dispose();
  return image;
}

void _drawSnow(Canvas canvas, int v) {
  const center = Offset(_cell / 2, _cell / 2);
  final radius = v < 2 ? 20.0 + v * 6 : 14.0;

  canvas.drawCircle(
    center,
    radius,
    Paint()
      ..shader = ui.Gradient.radial(center, radius, const [
        Color(0xFFFFFFFF),
        Color(0xCCE3F1FF),
        Color(0x00BFD9F2),
      ], const [
        0.0,
        0.5,
        1.0,
      ]),
  );
  if (v < 2) return;

  final line = Paint()
    ..color = const Color(0xFFF4FAFF)
    ..strokeWidth = v == 2 ? 4 : 3
    ..strokeCap = StrokeCap.round;
  canvas.translate(center.dx, center.dy);
  for (int arm = 0; arm < 6; arm++) {
    canvas.drawLine(Offset.zero, const Offset(0, -27), line);
    final branch = v == 2 ? -15.0 : -18.0;
    canvas.drawLine(Offset(0, branch), Offset(-7, branch - 7), line);
    canvas.drawLine(Offset(0, branch), Offset(7, branch - 7), line);
    canvas.rotate(math.pi / 3);
  }
}

void _drawPetal(Canvas canvas, int v, Color tint) {
  const pinks = [
    Color(0xFFFFB7C5),
    Color(0xFFFFC9D6),
    Color(0xFFFF9FB6),
    Color(0xFFFFD9E2),
  ];
  final edge = Color.lerp(pinks[v], tint, 0.15)!;

  canvas.translate(_cell / 2, 0);
  canvas.scale(1 - v * 0.12, 1);
  canvas.translate(-_cell / 2, 0);

  final petal = Path()
    ..moveTo(32, 58)
    ..cubicTo(12, 48, 4, 22, 20, 8)
    ..quadraticBezierTo(27, 5, 32, 15)
    ..quadraticBezierTo(37, 5, 44, 8)
    ..cubicTo(60, 22, 52, 48, 32, 58)
    ..close();

  canvas.drawPath(
    petal,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(32, 58),
        const Offset(32, 8),
        [edge, Color.lerp(edge, Colors.white, 0.65)!],
      ),
  );
  canvas.drawLine(
    const Offset(32, 55),
    const Offset(32, 27),
    Paint()
      ..color = const Color(0x66E5718F)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round,
  );
}

void _drawLeaf(Canvas canvas, int v, Color tint) {
  const autumn = [
    Color(0xFFE07A3F),
    Color(0xFFE8A93A),
    Color(0xFFB9482E),
    Color(0xFFC9682F),
  ];
  final base = Color.lerp(autumn[v], tint, 0.15)!;
  final dark = Color.lerp(base, Colors.black, 0.35)!;

  final leaf = Path()
    ..moveTo(32, 4)
    ..cubicTo(52, 16, 58, 38, 32, 54)
    ..cubicTo(6, 38, 12, 16, 32, 4)
    ..close();

  canvas.drawPath(
    leaf,
    Paint()
      ..shader = ui.Gradient.linear(
        const Offset(16, 12),
        const Offset(48, 50),
        [Color.lerp(base, Colors.white, 0.3)!, base],
      ),
  );

  final vein = Paint()
    ..color = dark.opaque(0.7, iReallyMeanIt: true)
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  canvas.drawLine(const Offset(32, 10), const Offset(32, 54), vein);
  for (final vy in const [22.0, 32.0, 42.0]) {
    canvas.drawLine(Offset(32, vy), Offset(21, vy - 8), vein);
    canvas.drawLine(Offset(32, vy), Offset(43, vy - 8), vein);
  }
  canvas.drawLine(const Offset(32, 54), const Offset(36, 62), vein);
}
