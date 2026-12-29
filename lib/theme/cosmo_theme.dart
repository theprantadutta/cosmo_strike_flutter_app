// Cosmo Strike — design tokens + ThemeData for the retro LCD look.
//
// Every value is in logical px at the 960x432 reference frame (a ~2412x1080
// landscape phone). Screens never read these raw sizes directly for layout —
// they go through `context.cs` (CsLayout), which scales them to the device so
// small phones, iPhones, tablets and iPads all get the same composition.
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'lcd_palette.dart';

/// A colour that follows the chosen display ([LcdPalette.current]).
///
/// It stays `const`, so every `const` widget, style and default argument in the
/// app keeps working, while its channels are read from the live palette each
/// time something is painted. After a display change `LcdRepaint` redraws what
/// is on screen.
class LcdColor extends Color {
  const LcdColor(this.token, [this.opacityFactor = 1]) : super(0xFF000000);

  final LcdToken token;
  final double opacityFactor;

  Color get _now {
    final p = LcdPalette.current;
    return switch (token) {
      LcdToken.glow => p.glow,
      LcdToken.paper => p.paper,
      LcdToken.edge => p.edge,
      LcdToken.panel => p.panel,
      LcdToken.line => p.line,
      LcdToken.light => p.light,
      LcdToken.dim => p.dim,
      LcdToken.ink => p.ink,
      LcdToken.hot => p.hot,
      LcdToken.onInk => p.onInk,
    };
  }

  @override
  double get a => opacityFactor;
  @override
  double get r => _now.r;
  @override
  double get g => _now.g;
  @override
  double get b => _now.b;

  @override
  bool operator ==(Object other) =>
      other is LcdColor &&
      other.token == token &&
      other.opacityFactor == opacityFactor;

  @override
  int get hashCode => Object.hash(token, opacityFactor);
}

enum LcdToken { glow, paper, edge, panel, line, light, dim, ink, hot, onInk }

/// The UI's colours, all inks of the current LCD display. The old accent names
/// (cyan, gold, …) are kept as roles: a display only has full ink, half ink and
/// one accent, so meaning comes from fill, weight and words, never from hue.
class CsColors {
  CsColors._();

  static const bg = LcdColor(LcdToken.paper);
  static const bgGame = LcdColor(LcdToken.edge);
  static const raised = LcdColor(LcdToken.panel);
  static const raised2 = LcdColor(LcdToken.glow);
  static const scrim = LcdColor(LcdToken.edge, .86);

  static const ink = LcdColor(LcdToken.ink);
  static const ink70 = LcdColor(LcdToken.dim);
  static const ink60 = LcdColor(LcdToken.dim);
  static const ink55 = LcdColor(LcdToken.dim);
  static const ink45 = LcdColor(LcdToken.dim);
  static const ink30 = LcdColor(LcdToken.dim, .7);
  static const ink25 = LcdColor(LcdToken.dim, .6);
  static const onLight = LcdColor(LcdToken.onInk);

  static const hairline = LcdColor(LcdToken.line, .6);
  static const track = LcdColor(LcdToken.line, .5);
  static const lineSubtle = LcdColor(LcdToken.line);
  static const lineStrong = LcdColor(LcdToken.dim);
  static const fill03 = LcdColor(LcdToken.panel, .45);
  static const fill04 = LcdColor(LcdToken.panel, .7);
  static const fill07 = LcdColor(LcdToken.panel);

  static const cyan = ink;
  static const violet = ink70;
  static const pink = LcdColor(LcdToken.hot);
  static const gold = ink;
  static const mint = ink;

  // Semantic aliases — use these names in screens so meaning stays consistent.
  static const success = mint;
  static const reward = gold;
  static const danger = pink;
  static const info = cyan;
  static const xp = violet;
  static const rank2 = ink70;
  static const rank3 = lineSubtle;
}

/// An LCD has no gradients: these are flat ink, kept for the widgets that take
/// a [Gradient].
class CsGradients {
  CsGradients._();

  static const _flat = LinearGradient(colors: [CsColors.ink, CsColors.ink]);
  static const prism = _flat;
  static const prismText = _flat;
  static const progress = _flat;
  static const complete = _flat;
  static const gold = _flat;

  static SweepGradient sweep({double rotation = 0}) =>
      const SweepGradient(colors: [CsColors.ink, CsColors.ink]);
}

class CsSpace {
  CsSpace._();
  static const xxs = 4.0,
      xs = 6.0,
      sm = 8.0,
      md = 12.0,
      lg = 16.0,
      xl = 20.0,
      xxl = 24.0,
      padX = 32.0,
      padTop = 24.0,
      padBottom = 22.0,
      hud = 28.0;
}

class CsRadius {
  CsRadius._();
  static const tile = 7.0, card = 10.0, pill = 8.0, chip = 5.0;
}

/// The one button / key shape: a softly squared box, like a phone's keys.
class CsBox extends RoundedRectangleBorder {
  const CsBox({super.side})
      : super(borderRadius: const BorderRadius.all(Radius.circular(CsRadius.pill)));
}

/// [CsBox] for chips.
class CsChipBox extends RoundedRectangleBorder {
  const CsChipBox({super.side})
      : super(borderRadius: const BorderRadius.all(Radius.circular(CsRadius.chip)));
}

/// Motion tokens. The full table of which interaction uses which token, its
/// haptic and its reduce-motion fallback is `docs/motion/MOTION_SPEC.md`.
///
/// The overshooting curves are cubic approximations of a spring, so they work
/// with any implicit widget (`AnimatedScale`, `AnimatedContainer`…) and with
/// `Interval`s inside a `CsBeatSheet`. Their output leaves 0..1, so only use
/// them on properties that tolerate it (scale, translation, size), never on
/// opacity (clamp first) or colour.
class CsMotion {
  CsMotion._();

  // ── Durations ────────────────────────────────────────────────────────────
  /// 120 ms. Hover/press colour, reduce-motion fades. Same as [instant].
  static const fast = Duration(milliseconds: 120);

  /// 200 ms. Chip/segment fill crossfades, small state swaps.
  static const base = Duration(milliseconds: 200);

  /// 320 ms. Larger state changes (panel expand, dialog in).
  static const slow = Duration(milliseconds: 320);

  /// 280 ms. Route transitions.
  static const screen = Duration(milliseconds: 280);

  /// 600 ms. Number count-ups and odometer-style rolls of big values.
  static const countUp = Duration(milliseconds: 600);

  /// 6 s. One turn of a decorative prism ring (not a loop by default).
  static const ringTurn = Duration(seconds: 6);

  /// 120 ms. Press-down colour, reduce-motion fallbacks.
  static const instant = Duration(milliseconds: 120);

  /// 180 ms. Press-down scale, toggles' first half, toast exit.
  static const quick = Duration(milliseconds: 180);

  /// 250 ms. Press release spring.
  static const release = Duration(milliseconds: 250);

  /// 380 ms. One odometer character roll.
  static const roll = Duration(milliseconds: 380);

  /// 400 ms. Content fade-up, dialog/toast entrance, chip pops.
  static const gentle = Duration(milliseconds: 400);

  /// 450 ms. One-shot reward / HUD pop (`CsPop`).
  static const pop = Duration(milliseconds: 450);

  /// 900 ms. Hero moments (results card, progress fills that tell a story).
  static const lingering = Duration(milliseconds: 900);

  // ── Stagger ──────────────────────────────────────────────────────────────
  /// Delay added per list slot by `CsFadeUp`.
  static const staggerStep = Duration(milliseconds: 55);

  /// Slots past this index all start together, so long lists never make the
  /// player wait (8 × 55 ms ≈ 440 ms worst case).
  static const staggerMaxSlots = 8;

  /// The entrance delay for list slot [index] (capped at [staggerMaxSlots]).
  static Duration stagger(int index) =>
      staggerStep * index.clamp(0, staggerMaxSlots);

  // ── Curves ───────────────────────────────────────────────────────────────
  /// Material-ish decelerate; the default for colour and layout tweens.
  static const standard = Cubic(0.2, 0, 0, 1);

  /// Slight overshoot at the end (legacy; prefer [springSoft]).
  static const emphasis = Cubic(0.3, 0, 0, 1.2);

  /// Settles gently, no overshoot. Fades, fade-ups, progress fills, press-down.
  static const easeOutSoft = Cubic(0.2, 0.8, 0.2, 1);

  /// ~8% overshoot. Press release, toggles, counters, deselect.
  static const springSoft = Cubic(0.3, 1.5, 0.5, 1);

  /// ~15% overshoot. Pops: rewards, stars, chain counter, selected chips.
  static const springPop = Cubic(0.3, 1.8, 0.5, 1);

  /// Fast start, soft landing. Things arriving from off-screen (toasts, cards).
  static const dropIn = Cubic(0.3, 0.9, 0.4, 1);

  /// Accelerates away. Anything leaving (toast out, dialog out).
  static const exit = Cubic(0.4, 0, 0.5, 1);

  /// Ease-in-out for things moving between two on-screen spots (tab indicator,
  /// a coin flying to the wallet).
  static const travel = Cubic(0.45, 0, 0.25, 1);
}

class CsFonts {
  CsFonts._();
  static const display = 'JetBrainsMono';
  static const mono = 'JetBrainsMono';
}

/// Responsive metrics for the current screen.
///
/// `s` is the scale from the 960x432 design frame to this device, taken from
/// whichever axis is tighter so a composition never overflows:
///   small phone 640x360 → ~0.72 · Galaxy/iPhone 850-930 wide → ~0.9-0.97
///   iPad 11" 1194x834 → 1.24 · large tablets → capped at 1.4.
/// Tablets keep the phone composition but get more breathing room vertically,
/// so layouts should distribute height with Spacer/Expanded rather than fixed
/// offsets.
class CsLayout {
  CsLayout._(this.size, this.s);

  factory CsLayout.of(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final raw = math.min(size.width / 960, size.height / 432);
    return CsLayout._(size, raw.clamp(0.72, 1.4).toDouble());
  }

  final Size size;
  final double s;

  /// Scale a design-frame value to this device.
  double call(double v) => v * s;

  /// Tablet / iPad class device (much taller than a phone in landscape).
  bool get isTablet => size.shortestSide >= 600;

  /// Short phones (iPhone SE / 640x360 class) — trim secondary content.
  bool get isCompact => size.height < 380;

  /// Width-to-height ratio; phones are ~2.0-2.2, tablets ~1.33-1.6.
  double get aspect => size.width / size.height;

  EdgeInsets get screenPadding => EdgeInsets.fromLTRB(
        CsSpace.padX * s,
        CsSpace.padTop * s,
        CsSpace.padX * s,
        CsSpace.padBottom * s,
      );

  double get gap => CsSpace.lg * s;
  double get groupGap => CsSpace.xxl * s;

  /// Width of the left summary column on the standard two-region layout.
  double get sideColumn => (isTablet ? 320 : 290) * s;

  CsType get type => CsType(s);
}

/// The type scale, pre-scaled for the current device. Get it with
/// `context.type` (or `context.cs.type`).
class CsType {
  const CsType(this.s) : _latin = false;

  /// For text that is English in every language (the logo).
  const CsType.latin(this.s) : _latin = true;

  final double s;
  final bool _latin;

  bool get _joined => !_latin && Tr.joinedScript;

  /// Hindi and Arabic letters reach above and below the Latin line.
  double? _lineHeight(double? h) =>
      _joined && h != null && h < 1.25 ? 1.25 : h;

  TextStyle display(
    double size, {
    FontWeight weight = FontWeight.w800,
    double em = -0.03,
    double? height,
    Color color = CsColors.ink,
  }) =>
      TextStyle(
        fontFamily: CsFonts.display,
        fontSize: size * s,
        fontWeight: weight,
        letterSpacing: _joined ? 0 : size * s * em,
        height: _lineHeight(height),
        color: color,
      );

  TextStyle mono(
    double size, {
    FontWeight weight = FontWeight.w500,
    double em = 0.14,
    Color color = CsColors.ink60,
    double? height,
  }) =>
      TextStyle(
        fontFamily: CsFonts.mono,
        fontSize: size * s * (_joined && size < 12 ? 1.15 : 1), // small Hindi and Arabic is hard to read
        fontWeight: weight,
        letterSpacing: _joined ? 0 : size * s * em,
        color: color,
        height: _lineHeight(height),
      );

  /// THE numeric style: every score, stat value and big counter goes through
  /// this: tabular figures, so counting values don't jitter.
  TextStyle number(
    double size, {
    FontWeight weight = FontWeight.w600,
    double em = -0.02,
    double? height,
    Color color = CsColors.ink,
  }) =>
      TextStyle(
        fontFamily: CsFonts.mono,
        fontSize: size * s,
        fontWeight: weight,
        letterSpacing: _joined ? 0 : size * s * em,
        height: height,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  TextStyle get hero => display(76, em: -0.06, height: 1);
  TextStyle get scoreGiant => number(84, em: -0.04, height: 0.9, weight: FontWeight.w800);
  TextStyle get title => display(40, em: -0.04, height: 1);
  TextStyle get section => display(36, em: -0.03, height: 1.05);
  TextStyle get hudScore => number(34, em: -0.02, height: 1, weight: FontWeight.w800);
  TextStyle get statValue => number(24, em: 0, height: 1.1);
  TextStyle get rowTitle => display(16, weight: FontWeight.w700, em: 0, height: 1.2);
  TextStyle get body => display(13, weight: FontWeight.w400, em: 0, height: 1.35, color: CsColors.ink60);
  TextStyle get button => display(14, weight: FontWeight.w700, em: 0.08, height: 1);
  TextStyle get nav => display(12, weight: FontWeight.w600, em: 0.14, height: 1, color: CsColors.ink70);
  TextStyle get label => mono(11, color: CsColors.ink55);
  TextStyle get micro => mono(9, color: CsColors.ink45);
}

extension CsContext on BuildContext {
  CsLayout get cs => CsLayout.of(this);
  CsType get type => CsType(CsLayout.of(this).s);
}

ThemeData buildCosmoTheme() {
  const t = CsType(1);
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: CsFonts.display,
  );
  return base.copyWith(
    scaffoldBackgroundColor: CsColors.bg,
    canvasColor: CsColors.bg,
    colorScheme: const ColorScheme.dark(
      surface: CsColors.bg,
      surfaceContainer: CsColors.raised,
      surfaceContainerHigh: CsColors.raised2,
      primary: CsColors.ink,
      onPrimary: CsColors.onLight,
      secondary: CsColors.cyan,
      onSecondary: CsColors.onLight,
      tertiary: CsColors.pink,
      error: CsColors.pink,
      onError: CsColors.onLight,
      onSurface: CsColors.ink,
      onSurfaceVariant: CsColors.ink60,
      outline: CsColors.lineStrong,
      outlineVariant: CsColors.hairline,
    ),
    dividerColor: CsColors.hairline,
    dividerTheme: const DividerThemeData(color: CsColors.hairline, thickness: 1, space: 1),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.transparent,
    hoverColor: CsColors.fill04,
    iconTheme: const IconThemeData(color: CsColors.ink, size: 22, fill: 1, weight: 500),
    textTheme: base.textTheme
        .apply(fontFamily: CsFonts.display, bodyColor: CsColors.ink, displayColor: CsColors.ink),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: CsColors.cyan,
      selectionColor: LcdColor(LcdToken.light),
      selectionHandleColor: CsColors.cyan,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: false,
      labelStyle: t.label,
      floatingLabelStyle: t.label.copyWith(color: CsColors.ink),
      hintStyle: t.body.copyWith(color: CsColors.ink30),
      helperStyle: t.micro,
      errorStyle: t.micro.copyWith(color: CsColors.pink),
      contentPadding: const EdgeInsets.symmetric(vertical: 12),
      border: const UnderlineInputBorder(borderSide: BorderSide(color: CsColors.lineSubtle)),
      enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: CsColors.lineSubtle)),
      focusedBorder: const UnderlineInputBorder(borderSide: BorderSide(color: CsColors.ink, width: 1.5)),
      errorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: CsColors.pink)),
      focusedErrorBorder: const UnderlineInputBorder(borderSide: BorderSide(color: CsColors.pink, width: 1.5)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: CsColors.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      barrierColor: CsColors.scrim,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CsRadius.card),
        side: const BorderSide(color: CsColors.lineSubtle),
      ),
      titleTextStyle: t.display(22),
      contentTextStyle: t.body,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: CsColors.raised,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: CsColors.scrim,
      elevation: 0,
      showDragHandle: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(CsRadius.card)),
        side: BorderSide(color: CsColors.lineSubtle),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: CsColors.raised2,
      elevation: 0,
      contentTextStyle: t.mono(12, color: CsColors.ink, em: 0.06),
      actionTextColor: CsColors.gold,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CsRadius.pill),
        side: const BorderSide(color: CsColors.lineSubtle),
      ),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 2,
      activeTrackColor: CsColors.ink,
      inactiveTrackColor: CsColors.track,
      thumbColor: CsColors.ink,
      overlayColor: LcdColor(LcdToken.light, .4),
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 7, elevation: 0, pressedElevation: 0),
      trackShape: RectangularSliderTrackShape(),
      showValueIndicator: ShowValueIndicator.never,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? CsColors.onLight : CsColors.ink45,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? CsColors.ink : Colors.transparent,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? CsColors.ink : CsColors.lineStrong,
      ),
      trackOutlineWidth: const WidgetStatePropertyAll(1),
      thumbIcon: const WidgetStatePropertyAll(null),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? CsColors.ink : Colors.transparent,
      ),
      checkColor: const WidgetStatePropertyAll(CsColors.onLight),
      side: const BorderSide(color: CsColors.lineStrong),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? CsColors.ink : CsColors.lineStrong,
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: CsColors.ink,
      linearTrackColor: CsColors.track,
      circularTrackColor: Colors.transparent,
      linearMinHeight: 2,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: CsColors.raised2,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: CsColors.lineSubtle),
      ),
      textStyle: t.mono(11, color: CsColors.ink),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: CsColors.raised,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      textStyle: t.rowTitle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(CsRadius.tile),
        side: const BorderSide(color: CsColors.lineSubtle),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: CsColors.ink,
      unselectedLabelColor: CsColors.ink45,
      labelStyle: t.nav,
      unselectedLabelStyle: t.nav,
      indicatorColor: CsColors.ink,
      dividerColor: CsColors.hairline,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: CsColors.ink60,
        textStyle: t.button,
        shape: const CsBox(),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: CsColors.ink,
        foregroundColor: CsColors.onLight,
        elevation: 0,
        textStyle: t.button,
        shape: const CsBox(),
        padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: CsColors.ink,
        side: const BorderSide(color: CsColors.lineStrong),
        textStyle: t.button,
        shape: const CsBox(),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(backgroundColor: CsColors.bg),
        TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(backgroundColor: CsColors.bg),
      },
    ),
  );
}
