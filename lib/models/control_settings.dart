import 'package:cosmo_strike_flutter_app/utils/constants.dart';

/// The four ways to fly. All of them feed the same ship movement.
enum ControlScheme {
  drag('Drag', 'Slide a finger anywhere. The ship mirrors it.'),
  dpad('D-pad', 'Hold a direction to fly. Eight ways, like the old handhelds.'),
  joystick('Joystick', 'Push the stick further to fly faster.'),
  keypad('Keypad', '2 up, 8 down, 4 left, 6 right. The corners go diagonal.');

  const ControlScheme(this.label, this.help);
  final String label;
  final String help;

  bool get hasPad => this != drag;

  /// Digital pads fly at one speed; the others follow the thumb.
  bool get isDigital => this == dpad || this == keypad;

  /// Side of the pad in logical px at 100%: a thumb target, so it is the same
  /// physical size on every device.
  double get baseSize => switch (this) {
        drag => 0,
        dpad => 140,
        joystick => 132,
        keypad => 150,
      };
}

/// How this device is flown. Device-only: a phone and a tablet want different
/// pads, so it is never synced.
class ControlSettings {
  const ControlSettings({
    this.scheme = ControlScheme.drag,
    this.autoFire = true,
    this.placement = DPadPosition.bottomLeft,
    this.size = 1,
    this.opacity = .7,
    this.sensitivity = 1,
  });

  /// Pad on the left, middle or right; the action buttons take the other
  /// side. With Drag it only decides where the buttons go.
  final ControlScheme scheme;
  final bool autoFire;
  final DPadPosition placement;
  final double size;
  final double opacity;
  final double sensitivity;

  static const (double, double) sizeRange = (.8, 1.4);
  static const (double, double) opacityRange = (.3, 1);
  static const (double, double) sensitivityRange = (.5, 1.5);

  bool get actionsOnLeft => placement == DPadPosition.bottomRight;
  double get padSize => scheme.baseSize * size;

  /// Speed factor for a pad: digital pads can only be slowed down.
  double get padSpeed =>
      scheme.isDigital && sensitivity > 1 ? 1 : sensitivity;

  ControlSettings copyWith({
    ControlScheme? scheme,
    bool? autoFire,
    DPadPosition? placement,
    double? size,
    double? opacity,
    double? sensitivity,
  }) =>
      ControlSettings(
        scheme: scheme ?? this.scheme,
        autoFire: autoFire ?? this.autoFire,
        placement: placement ?? this.placement,
        size: size ?? this.size,
        opacity: opacity ?? this.opacity,
        sensitivity: sensitivity ?? this.sensitivity,
      );

  /// What players from before the four schemes had: the old "D-Pad" was an
  /// analog stick, so it lives on as the joystick, where they put it.
  factory ControlSettings.fromLegacy({
    required bool dPadEnabled,
    required DPadPosition position,
  }) =>
      dPadEnabled
          ? ControlSettings(
              scheme: ControlScheme.joystick, placement: position, opacity: 1)
          : const ControlSettings();

  Map<String, Object> toJson() => {
        'scheme': scheme.name,
        'autoFire': autoFire,
        'placement': placement.name,
        'size': size,
        'opacity': opacity,
        'sensitivity': sensitivity,
      };

  /// Unknown or broken values fall back to the default, never throw.
  factory ControlSettings.fromJson(Map<String, dynamic> json) {
    const d = ControlSettings();
    double number(String key, (double, double) range, double or) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(range.$1, range.$2)
          : or;
    }

    return ControlSettings(
      scheme: ControlScheme.values.asNameMap()[json['scheme']] ?? d.scheme,
      autoFire: json['autoFire'] is bool ? json['autoFire'] as bool : d.autoFire,
      placement:
          DPadPosition.values.asNameMap()[json['placement']] ?? d.placement,
      size: number('size', sizeRange, d.size),
      opacity: number('opacity', opacityRange, d.opacity),
      sensitivity: number('sensitivity', sensitivityRange, d.sensitivity),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ControlSettings &&
      other.scheme == scheme &&
      other.autoFire == autoFire &&
      other.placement == placement &&
      other.size == size &&
      other.opacity == opacity &&
      other.sensitivity == sensitivity;

  @override
  int get hashCode =>
      Object.hash(scheme, autoFire, placement, size, opacity, sensitivity);
}
