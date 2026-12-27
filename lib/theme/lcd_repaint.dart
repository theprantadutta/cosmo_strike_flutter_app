import 'dart:async';

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// Redraws everything after the display changed.
///
/// The colours are live (`LcdColor`), but Flutter caches what it painted with
/// them: laid-out text, box painters, pictures. This drops those caches without
/// rebuilding the navigator, so scroll positions and open screens stay.
abstract final class LcdRepaint {
  static void all() {
    final root = WidgetsBinding.instance.rootElement;
    if (root == null) return;
    void element(Element e) {
      e.markNeedsBuild();
      e.visitChildren(element);
    }

    void object(RenderObject o) {
      if (o is RenderDecoratedBox) {
        final decoration = o.decoration;
        o.decoration = const BoxDecoration();
        o.decoration = decoration;
      }
      o.markNeedsPaint();
      o.visitChildren(object);
    }

    element(root);
    for (final view in RendererBinding.instance.renderViews) {
      object(view);
    }
    // Text keeps its colours in the laid-out paragraph; this is Flutter's own
    // "fonts changed, lay text out again" signal.
    unawaited(PaintingBinding.instance.handleSystemMessage(
        const <String, dynamic>{'type': 'fontsChange'}));
    SchedulerBinding.instance.scheduleFrame();
  }
}
