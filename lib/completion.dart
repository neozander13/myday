import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

class CompletionMotion extends StatelessWidget {
  final Animation<double>? progress;
  final Widget child;
  const CompletionMotion({
    super.key,
    required this.progress,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final animation = progress;
    if (animation == null) return child;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, card) {
          final t = animation.value;
          final collapse = const Interval(
            .62,
            1,
            curve: Curves.easeInOut,
          ).transform(t);
          final jump = math.sin(
            math.pi *
                const Interval(0, .52, curve: Curves.easeInOut).transform(t),
          );
          return Align(
            alignment: Alignment.topCenter,
            heightFactor: 1 - collapse,
            child: Opacity(
              opacity: 1 - collapse,
              child: Transform.translate(
                offset: Offset(0, -6 * jump - 10 * collapse),
                child: CustomPaint(foregroundPainter: _Sparks(t), child: card),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Sparks extends CustomPainter {
  final double t;
  const _Sparks(this.t);
  static const colors = [
    Color(0xffffac29),
    Color(0xff397df1),
    Color(0xff14baa7),
    Color(0xffff7966),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    final u = const Interval(.08, .69).transform(t);
    if (u == 0 || u == 1) return;
    final center = Offset(24, (size.height - 5) / 2 + 6 * u * u);
    final radius = 12 + 23 * Curves.easeOut.transform(u);
    final paint = Paint();
    for (var i = 0; i < 10; i++) {
      final angle = math.pi * i / 5 + .15;
      canvas.drawCircle(
        center + Offset.fromDirection(angle, radius),
        2.7 * math.sin(math.pi * u),
        paint..color = colors[i % colors.length],
      );
    }
  }

  @override
  bool shouldRepaint(_Sparks oldDelegate) => oldDelegate.t != t;
}

class BouncingCheck extends StatelessWidget {
  final Animation<double> progress;
  final Color color;
  const BouncingCheck(this.progress, this.color, {super.key});
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: progress,
    child: Icon(Icons.check_circle, color: color),
    builder: (_, icon) => Transform.scale(
      scale:
          1 +
          .42 *
              math.sin(
                math.pi * const Interval(0, .44).transform(progress.value),
              ),
      child: icon,
    ),
  );
}
