import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/cosmo_theme.dart';

/// "There is more this way", the handset way: the list dissolves into dots at
/// the edge, with a pixel arrow on it. Gone at the end of the list. Wrap the
/// scroll view itself; the app shows no scrollbars.
class CsScrollHint extends StatefulWidget {
  const CsScrollHint({super.key, required this.child, this.color = CsColors.bg});

  final Widget child;

  /// What the list sits on.
  final Color color;

  static const double height = 24;

  @override
  State<CsScrollHint> createState() => _CsScrollHintState();
}

class _CsScrollHintState extends State<CsScrollHint> {
  bool _above = false, _below = false;

  bool _onScroll(Notification n) {
    final ScrollMetrics m;
    if (n is ScrollMetricsNotification) {
      m = n.metrics;
    } else if (n is ScrollNotification) {
      m = n.metrics;
    } else {
      return false;
    }
    if ((n as ViewportNotificationMixin).depth != 0 || m.axis != Axis.vertical) return false;
    // A few pixels of padding are not worth an arrow.
    final above = m.extentBefore > 8, below = m.extentAfter > 8;
    if (mounted && (above != _above || below != _below)) {
      setState(() {
        _above = above;
        _below = below;
      });
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => NotificationListener<Notification>(
        onNotification: _onScroll,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            for (final up in const [true, false])
              Positioned(
                left: 0,
                right: 0,
                top: up ? 0 : null,
                bottom: up ? null : 0,
                height: CsScrollHint.height,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: (up ? _above : _below) ? 1 : 0,
                    duration: CsMotion.fast,
                    child: CustomPaint(painter: _MorePainter(up: up, color: widget.color)),
                  ),
                ),
              ),
          ],
        ),
      );
}

class _MorePainter extends CustomPainter {
  const _MorePainter({required this.up, required this.color});
  final bool up;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (up) {
      canvas
        ..translate(0, size.height)
        ..scale(1, -1);
    }
    const pitch = 4.0;
    // Dots thicken row by row, then a clean strip for the arrow.
    const rows = 3;
    final dots = Path();
    final cols = (size.width / pitch).ceil();
    for (var x = 0; x < cols; x++) {
      for (var y = 0; y < rows; y++) {
        final on = switch (y) { 0 => x % 4 == 0, 1 => x.isEven, _ => x % 4 != 2 };
        if (on) dots.addRect(Rect.fromLTWH(x * pitch, y * pitch, math.min(pitch, size.width - x * pitch), pitch));
      }
    }
    dots.addRect(Rect.fromLTRB(0, rows * pitch, size.width, size.height));
    canvas.drawPath(dots, Paint()..color = color);

    const d = 2.0;
    final ink = Paint()..color = CsColors.ink;
    final left = (size.width / 2).floorToDouble() - 4.5 * d;
    for (var r = 0; r < 5; r++) {
      canvas.drawRect(Rect.fromLTWH(left + r * d, rows * pitch + 1 + r * d, (9 - r * 2) * d, d), ink);
    }
  }

  @override
  bool shouldRepaint(_MorePainter old) => old.up != up || old.color != color;
}

/// No scrollbars, on any device (Flutter adds its own on desktops).
class CsScrollBehavior extends MaterialScrollBehavior {
  const CsScrollBehavior();

  @override
  Widget buildScrollbar(BuildContext context, Widget child, ScrollableDetails details) => child;
}
