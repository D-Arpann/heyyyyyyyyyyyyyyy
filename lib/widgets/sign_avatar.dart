import 'dart:math' as math;

import 'package:flutter/material.dart';

class SignAvatar extends StatefulWidget {
  const SignAvatar({super.key, required this.signs, required this.isActive});

  final List<String> signs;
  final bool isActive;

  @override
  State<SignAvatar> createState() => _SignAvatarState();
}

class _SignAvatarState extends State<SignAvatar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.signs.isEmpty
        ? 'idle'
        : widget.signs[(_controller.value * widget.signs.length).floor() %
              widget.signs.length];

    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _AvatarPainter(
          sign: current,
          t: widget.isActive ? _controller.value : 0,
          color: Theme.of(context).colorScheme.primary,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _AvatarPainter extends CustomPainter {
  _AvatarPainter({required this.sign, required this.t, required this.color});

  final String sign;
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height * .47);
    final scale = math.min(size.width, size.height) / 310;
    final p = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 14 * scale
      ..color = color.withValues(alpha: .9);
    final skin = Paint()..color = const Color(0xFFFFC7A8);
    final shirt = Paint()..color = color.withValues(alpha: .16);
    final line = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5 * scale
      ..color = const Color(0xFF111827);

    canvas.drawOval(
      Rect.fromCenter(
        center: c.translate(0, 52 * scale),
        width: 118 * scale,
        height: 160 * scale,
      ),
      shirt,
    );
    canvas.drawCircle(c.translate(0, -72 * scale), 38 * scale, skin);
    canvas.drawArc(
      Rect.fromCircle(center: c.translate(0, -80 * scale), radius: 34 * scale),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xFF111827)
        ..strokeWidth = 13 * scale
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c.translate(-13 * scale, -75 * scale), 3 * scale, line);
    canvas.drawCircle(c.translate(13 * scale, -75 * scale), 3 * scale, line);
    canvas.drawArc(
      Rect.fromCenter(
        center: c.translate(0, -62 * scale),
        width: 25 * scale,
        height: 14 * scale,
      ),
      0,
      math.pi,
      false,
      line,
    );

    final pose = _pose(scale);
    final leftShoulder = c.translate(-50 * scale, -6 * scale);
    final rightShoulder = c.translate(50 * scale, -6 * scale);
    _arm(canvas, p, skin, leftShoulder, pose.$1, pose.$2, scale);
    _arm(canvas, p, skin, rightShoulder, pose.$3, pose.$4, scale);

    final label = TextPainter(
      text: TextSpan(
        text: sign == 'idle' ? 'READY' : sign.toUpperCase(),
        style: TextStyle(
          color: const Color(0xFF111827),
          fontSize: 16 * scale,
          fontWeight: FontWeight.w800,
          letterSpacing: 0,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(
      canvas,
      Offset((size.width - label.width) / 2, size.height - 42),
    );
  }

  (Offset, Offset, Offset, Offset) _pose(double s) {
    final wave = math.sin(t * math.pi * 2);
    Offset o(double x, double y) => Offset(x * s, y * s);
    switch (sign) {
      case 'hello':
        return (o(-88, -50), o(-118, -95 - wave * 15), o(88, -34), o(120, -8));
      case 'water':
        return (o(-72, -8), o(-48, -56), o(72, -8), o(38, -56));
      case 'food':
        return (o(-58, 10), o(-24, -58), o(58, 10), o(24, -58));
      case 'help':
        return (o(-42, 38), o(38, 12), o(74, -4), o(38, 12));
      case 'please':
        return (
          o(-84, 12),
          o(-8 + wave * 18, 0),
          o(84, 12),
          o(8 + wave * 18, 0),
        );
      case 'thanks':
        return (o(-56, -36), o(-10, -68), o(56, -36), o(10, -68));
      case 'yes':
        return (o(-70, -8), o(-35, -42 + wave * 16), o(78, 0), o(112, 38));
      case 'no':
        return (o(-80, -18), o(-108, -18), o(80, -18), o(108, -18));
      case 'love':
        return (o(-70, -22), o(0, 10), o(70, -22), o(0, 10));
      default:
        return (
          o(-82, 4),
          o(-116, 42 + wave * 8),
          o(82, 4),
          o(116, 42 - wave * 8),
        );
    }
  }

  void _arm(
    Canvas canvas,
    Paint arm,
    Paint hand,
    Offset shoulder,
    Offset elbow,
    Offset wrist,
    double scale,
  ) {
    final e = shoulder + elbow;
    final w = shoulder + wrist;
    canvas.drawLine(shoulder, e, arm);
    canvas.drawLine(e, w, arm);
    canvas.drawCircle(w, 13 * scale, hand);
  }

  @override
  bool shouldRepaint(covariant _AvatarPainter oldDelegate) =>
      oldDelegate.sign != sign ||
      oldDelegate.t != t ||
      oldDelegate.color != color;
}
