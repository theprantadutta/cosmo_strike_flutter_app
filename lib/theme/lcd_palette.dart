import 'dart:ui';

/// One LCD "display": the lit panel, the inks on it and the panels of the
/// menus. The game shader and the menus both read [LcdPalette.current].
class LcdPalette {
  const LcdPalette({
    required this.id,
    required this.name,
    required this.description,
    required this.glow,
    required this.paper,
    required this.edge,
    required this.panel,
    required this.line,
    required this.light,
    required this.dim,
    required this.ink,
    required this.hot,
    required this.onInk,
    this.dark = false,
  });

  /// The Dart name of the matching `GameTheme`.
  final String id;
  final String name;
  final String description;

  /// Panel colour in the lit middle, around it, and at the corners.
  final Color glow, paper, edge;

  /// Raised menu surfaces and their border.
  final Color panel, line;

  /// Faint, secondary, full ink and the accent.
  final Color light, dim, ink, hot;

  /// Text on a filled (ink) button.
  final Color onInk;
  final bool dark;

  // Every text colour here passes 4.5:1 on its own panel
  // (test/lcd_palette_test.dart). `dim` is darker than the design mockups'
  // because theirs was too faint for small text.
  static const prismNoir = LcdPalette(
    id: 'prismNoir',
    name: 'Handset',
    description: 'The classic. Dark ink on an olive screen.',
    glow: Color(0xFFD7E5B0),
    paper: Color(0xFFBBCF93),
    edge: Color(0xFFA5BD81),
    panel: Color(0xFFB4C88D),
    line: Color(0xFF758D59),
    light: Color(0xFF93AC72),
    dim: Color(0xFF3B5330),
    ink: Color(0xFF1B311E),
    hot: Color(0xFF233E23),
    onInk: Color(0xFFD2E1AD),
  );

  static const highContrast = LcdPalette(
    id: 'highContrast',
    name: 'High Contrast',
    description: 'Black on white. The easiest to read.',
    glow: Color(0xFFFFFFFF),
    paper: Color(0xFFF4F4F0),
    edge: Color(0xFFE6E6E0),
    panel: Color(0xFFE9E9E3),
    line: Color(0xFF4A4A46),
    light: Color(0xFFA9A9A2),
    dim: Color(0xFF333330),
    ink: Color(0xFF000000),
    hot: Color(0xFF9A2A00),
    onInk: Color(0xFFFFFFFF),
  );

  static const neonGrid = LcdPalette(
    id: 'neonGrid',
    name: 'Afterburn',
    description: 'Amber dots on a dark screen.',
    glow: Color(0xFF3A2E1C),
    paper: Color(0xFF2A2216),
    edge: Color(0xFF19160E),
    panel: Color(0xFF322617),
    line: Color(0xFF856235),
    light: Color(0xFF6B5230),
    dim: Color(0xFFC79750),
    ink: Color(0xFFFFE4A2),
    hot: Color(0xFFFF993F),
    onInk: Color(0xFF211A11),
    dark: true,
  );

  static const monochrome = LcdPalette(
    id: 'monochrome',
    name: 'Graphite',
    description: 'Plain grey, like a pocket calculator.',
    glow: Color(0xFFD9DCD6),
    paper: Color(0xFFC2C6BF),
    edge: Color(0xFFABB0A8),
    panel: Color(0xFFB9BEB6),
    line: Color(0xFF737A72),
    light: Color(0xFF959C93),
    dim: Color(0xFF434943),
    ink: Color(0xFF1A1E1B),
    hot: Color(0xFF2C332E),
    onInk: Color(0xFFDCE0D9),
  );

  static const crimson = LcdPalette(
    id: 'crimson',
    name: 'Crimson Red',
    description: 'A night display. Red dots in the dark.',
    glow: Color(0xFF3B1113),
    paper: Color(0xFF290B0D),
    edge: Color(0xFF180607),
    panel: Color(0xFF330F11),
    line: Color(0xFF8E3335),
    light: Color(0xFF6A2628),
    dim: Color(0xFFE27A70),
    ink: Color(0xFFFFC9BC),
    hot: Color(0xFFFF5A45),
    onInk: Color(0xFF210809),
    dark: true,
  );

  static const abyss = LcdPalette(
    id: 'abyss',
    name: 'Abyss Blue',
    description: 'White dots on deep blue.',
    glow: Color(0xFF1F4FB4),
    paper: Color(0xFF183F96),
    edge: Color(0xFF112E74),
    panel: Color(0xFF1C489F),
    line: Color(0xFF6E95E0),
    light: Color(0xFF4672CC),
    dim: Color(0xFFB4CDFA),
    ink: Color(0xFFF3F8FF),
    hot: Color(0xFFFFD166),
    onInk: Color(0xFF12306F),
    dark: true,
  );

  static const ion = LcdPalette(
    id: 'ion',
    name: 'Ion Ice',
    description: 'Navy ink on an ice-blue light.',
    glow: Color(0xFFCDEBF2),
    paper: Color(0xFFADD6E2),
    edge: Color(0xFF93C1D0),
    panel: Color(0xFFA9D2DE),
    line: Color(0xFF5C93A6),
    light: Color(0xFF84B3C3),
    dim: Color(0xFF22505F),
    ink: Color(0xFF0B2C38),
    hot: Color(0xFF0F4A66),
    onInk: Color(0xFFD5F0F6),
  );

  static const aurora = LcdPalette(
    id: 'aurora',
    name: 'Aurora Green',
    description: 'Green phosphor glow, late at night.',
    glow: Color(0xFF0F3322),
    paper: Color(0xFF0A2418),
    edge: Color(0xFF05160E),
    panel: Color(0xFF0D2C1D),
    line: Color(0xFF2E7A50),
    light: Color(0xFF225C3D),
    dim: Color(0xFF5FC98D),
    ink: Color(0xFFC4FFD9),
    hot: Color(0xFFF0FF7A),
    onInk: Color(0xFF06190F),
    dark: true,
  );

  static const solar = LcdPalette(
    id: 'solar',
    name: 'Solar Orange',
    description: 'Dark ink on a bright orange light.',
    glow: Color(0xFFFFC163),
    paper: Color(0xFFF7A93F),
    edge: Color(0xFFE58F25),
    panel: Color(0xFFF2A640),
    line: Color(0xFFA8611A),
    light: Color(0xFFCF8026),
    dim: Color(0xFF5F2F06),
    ink: Color(0xFF351A04),
    hot: Color(0xFF5C1F00),
    onInk: Color(0xFFFFD694),
  );

  static const handset = prismNoir;
  static const afterburn = neonGrid;

  static const List<LcdPalette> all = [
    prismNoir, neonGrid, monochrome, highContrast, //
    solar, ion, abyss, aurora, crimson,
  ];

  /// The display for a [GameTheme] (its Dart name; saved ids never change).
  static LcdPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => prismNoir);

  static LcdPalette current = prismNoir;

  /// Bumped with [current]; painters compare it to know when to redraw.
  static int version = 0;

  static void use(LcdPalette p) {
    if (identical(p, current)) return;
    current = p;
    version++;
  }
}
