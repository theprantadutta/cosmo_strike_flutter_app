import 'dart:math' as math;
import 'dart:ui';

import 'package:cosmo_strike_flutter_app/theme/lcd_palette.dart';
import 'package:cosmo_strike_flutter_app/utils/constants.dart';
import 'package:flutter_test/flutter_test.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  test('every theme has a display of its own', () {
    for (final t in GameTheme.values) {
      expect(LcdPalette.byId(t.toString().split('.').last).id,
          t.toString().split('.').last);
    }
    expect(LcdPalette.all.length, GameTheme.values.length);
    expect(LcdPalette.all.map((p) => p.ink).toSet().length,
        LcdPalette.all.length);
  });

  for (final p in LcdPalette.all) {
    test('${p.name} is readable', () {
      for (final ground in [p.glow, p.paper, p.edge, p.panel]) {
        expect(_contrast(p.ink, ground), greaterThanOrEqualTo(6), reason: 'ink');
        expect(_contrast(p.dim, ground), greaterThanOrEqualTo(4), reason: 'dim');
        expect(_contrast(p.hot, ground), greaterThanOrEqualTo(4.5),
            reason: 'accent');
      }
      expect(_contrast(p.dim, p.panel), greaterThanOrEqualTo(4.5));
      expect(_contrast(p.onInk, p.ink), greaterThanOrEqualTo(7));
      // Scenery stays fainter than anything that matters.
      expect(_contrast(p.light, p.paper), lessThan(_contrast(p.dim, p.paper)));
    });
  }
}
