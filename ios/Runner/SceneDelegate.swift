import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var launchOverlay: LaunchOverlay?

  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    guard let window = window else { return }
    let overlay = LaunchOverlay(frame: window.bounds)
    overlay.install(in: window) { [weak self] in self?.launchOverlay = nil }
    launchOverlay = overlay
  }
}

/// The animated launch splash, drawn over the Flutter view.
///
/// LaunchScreen.storyboard shows the sun and the wordmark. This view starts
/// from the same picture, flies the ship in and lights its engine, then waits.
/// main.dart holds Flutter's first frame back until Home is ready; when it
/// arrives the ship blasts off and a prism ring opens from the sun onto Home.
/// The animation plays while the app loads, so it adds no loading time.
/// Everything is Core Animation: it keeps moving while the main thread works.
///
/// Shapes and timing mirror tools/marketing/render_logo_options.py and
/// Android's LaunchOverlay.kt: change all three together.
final class LaunchOverlay: UIView {
  /// Longer than main.dart's own 15 s splash limit.
  private static let timeout: TimeInterval = 20
  private static let shipReady: CFTimeInterval = 0.7
  private static let exitDuration: CFTimeInterval = 0.56

  /// Points per art unit: a 256 pt LaunchImage holding the mark at 66 %.
  private static let unit: CGFloat = 256 * 0.66 / 1024
  private static let artCenter = CGPoint(x: 512, y: 540)
  private static let sunCenter = CGPoint(x: 512, y: 470)
  private static let sunRadius: CGFloat = 330

  private static let prism = [
    color(0x7CF5FF), color(0xA78BFA), color(0xFF8AD8), color(0xFFD58A),
  ]
  private static let prismStops: [NSNumber] = [0, 0.38, 0.7, 1]

  /// Background, wordmark and sun: what the opening ring cuts away.
  private let backdrop = UIView()
  private let brand = UIImageView(image: UIImage(named: "BrandingImage"))
  /// Art space (origin at the art's top left), centred and scaled to points.
  private let sunSpace = CALayer()
  private let shipSpace = CALayer()
  private let ship = CALayer()
  private let flame = CAGradientLayer()

  private var shownAt: CFTimeInterval = 0
  private var leaving = false
  private var onGone: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    autoresizingMask = [.flexibleWidth, .flexibleHeight]
    // The window adds the root view later; stay above it.
    layer.zPosition = 1000

    backdrop.backgroundColor = UIColor(cgColor: Self.color(0x0A0A0D))
    addSubview(backdrop)
    backdrop.addSubview(brand)
    backdrop.layer.addSublayer(sunSpace)
    layer.addSublayer(shipSpace)
    buildSun()
    buildShip()
  }

  required init?(coder: NSCoder) {
    fatalError("init(coder:) is not used")
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    backdrop.frame = bounds
    brand.frame = CGRect(x: bounds.midX - 100, y: bounds.maxY - 24 - 80, width: 200, height: 80)
    for space in [sunSpace, shipSpace] {
      space.bounds = CGRect(x: 0, y: 0, width: 1024, height: 1024)
      space.anchorPoint = CGPoint(x: Self.artCenter.x / 1024, y: Self.artCenter.y / 1024)
      space.position = CGPoint(x: bounds.midX, y: bounds.midY)
      space.transform = CATransform3DMakeScale(Self.unit, Self.unit, 1)
    }
    CATransaction.commit()
  }

  func install(in window: UIWindow, onGone: @escaping () -> Void) {
    self.onGone = onGone
    window.addSubview(self)
    shownAt = CACurrentMediaTime()
    if !UIAccessibility.isReduceMotionEnabled { playEntrance() }

    if let flutter = window.rootViewController as? FlutterViewController {
      flutter.setFlutterViewDidRenderCallback { [weak self] in
        DispatchQueue.main.async { self?.leave() }
      }
    } else {
      leave()
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.timeout) { [weak self] in
      self?.leave()
    }
  }

  // MARK: - Animation

  private func playEntrance() {
    let sun = sunSpace.sublayers?.first
    let swell = CASpringAnimation(keyPath: "transform.scale")
    swell.fromValue = 0.9
    swell.toValue = 1
    swell.damping = 12
    swell.duration = 0.5
    sun?.add(swell, forKey: "swell")

    let decelerate = CAMediaTimingFunction(controlPoints: 0.1, 0.9, 0.2, 1)
    add(to: ship, "transform.scale", from: 0.001, to: 1, at: 0.08, for: 0.62, decelerate)
    add(to: ship, "transform.translation.y", from: 260, to: 0, at: 0.08, for: 0.62, decelerate)
    let overshoot = CAMediaTimingFunction(controlPoints: 0.3, 1.5, 0.6, 1)
    add(to: flame, "transform.scale.y", from: 0.001, to: 1, at: 0.36, for: 0.32, overshoot)

    let flicker = CABasicAnimation(keyPath: "transform.scale.y")
    flicker.fromValue = 1
    flicker.toValue = 0.78
    flicker.beginTime = shownAt + Self.shipReady
    flicker.duration = 0.11
    flicker.autoreverses = true
    flicker.repeatCount = .infinity
    flame.add(flicker, forKey: "flicker")

    let ring = CAShapeLayer()
    ring.frame = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    ring.anchorPoint = CGPoint(x: Self.sunCenter.x / 1024, y: Self.sunCenter.y / 1024)
    ring.position = Self.sunCenter
    ring.path = Self.circle(Self.sunCenter, 334)
    ring.fillColor = nil
    ring.strokeColor = Self.color(0x7CF5FF)
    ring.lineWidth = 10
    ring.opacity = 0
    sunSpace.addSublayer(ring)
    let easeOut = CAMediaTimingFunction(name: .easeOut)
    add(to: ring, "transform.scale", from: 1, to: 1.5, at: 0.52, for: 0.38, easeOut)
    add(to: ring, "opacity", from: 0.9, to: 0, at: 0.52, for: 0.38, easeOut, holdBefore: false)
  }

  private func leave() {
    guard !leaving else { return }
    leaving = true
    if UIAccessibility.isReduceMotionEnabled {
      UIView.animate(withDuration: 0.2, animations: { self.alpha = 0 }) { _ in self.finish() }
      return
    }
    // Let the ship finish arriving when the app was faster than it.
    let wait = max(0, Self.shipReady - (CACurrentMediaTime() - shownAt))
    DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in self?.playExit() }
  }

  private func playExit() {
    let now = CACurrentMediaTime()
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in self?.finish() }

    // Dip, then accelerate off the top edge.
    let away = bounds.midY / Self.unit + 900
    let flight = CAKeyframeAnimation(keyPath: "transform.translation.y")
    flight.values = [0, 26, -away]
    flight.keyTimes = [0, 0.2, 1]
    flight.timingFunctions = [
      CAMediaTimingFunction(name: .easeOut),
      CAMediaTimingFunction(controlPoints: 0.6, 0, 0.9, 0.5),
    ]
    flight.duration = 0.44
    hold(flight)
    ship.add(flight, forKey: "flight")

    flame.removeAnimation(forKey: "flicker")
    let burn = CABasicAnimation(keyPath: "transform.scale.y")
    burn.fromValue = 1
    burn.toValue = 6
    burn.duration = 0.44
    burn.timingFunction = CAMediaTimingFunction(name: .easeIn)
    hold(burn)
    flame.add(burn, forKey: "burn")

    let fade = CABasicAnimation(keyPath: "opacity")
    fade.fromValue = 1
    fade.toValue = 0
    fade.duration = 0.2
    hold(fade)
    brand.layer.add(fade, forKey: "fade")

    // The opening: cut the backdrop away from the sun outwards.
    let center = CGPoint(
      x: bounds.midX,
      y: bounds.midY + (Self.sunCenter.y - Self.artCenter.y) * Self.unit)
    let far = hypot(bounds.width, bounds.height) * 0.62
    let start = now + 0.17
    let length = Self.exitDuration - 0.17
    let easeIn = CAMediaTimingFunction(name: .easeIn)

    let mask = CAShapeLayer()
    mask.frame = bounds
    mask.fillRule = .evenOdd
    mask.path = opening(center, 0.5)
    backdrop.layer.mask = mask
    let open = CABasicAnimation(keyPath: "path")
    open.fromValue = opening(center, 0.5)
    open.toValue = opening(center, far)
    open.beginTime = start
    open.duration = length
    open.timingFunction = easeIn
    hold(open)
    mask.add(open, forKey: "open")

    for (rgb, width, offset, alpha) in [
      (UInt32(0xFF8AD8), CGFloat(12), CGFloat(8), Float(0.67)),
      (UInt32(0x7CF5FF), CGFloat(5), CGFloat(0), Float(1)),
    ] {
      let edge = CAShapeLayer()
      edge.frame = bounds
      edge.fillColor = nil
      edge.strokeColor = Self.color(rgb)
      edge.lineWidth = width
      edge.opacity = 0
      layer.insertSublayer(edge, below: shipSpace)
      let grow = CABasicAnimation(keyPath: "path")
      grow.fromValue = Self.circle(center, 0.5 + offset)
      grow.toValue = Self.circle(center, far + offset)
      let dim = CABasicAnimation(keyPath: "opacity")
      dim.fromValue = alpha
      dim.toValue = 0
      for animation in [grow, dim] {
        animation.beginTime = start
        animation.duration = length
        animation.timingFunction = easeIn
        edge.add(animation, forKey: animation.keyPath)
      }
    }
    CATransaction.commit()
  }

  private func finish() {
    removeFromSuperview()
    onGone?()
    onGone = nil
  }

  private func hold(_ animation: CAAnimation) {
    animation.fillMode = .both
    animation.isRemovedOnCompletion = false
  }

  private func add(
    to layer: CALayer, _ keyPath: String, from: CGFloat, to: CGFloat,
    at start: CFTimeInterval, for duration: CFTimeInterval,
    _ timing: CAMediaTimingFunction, holdBefore: Bool = true
  ) {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.fromValue = from
    animation.toValue = to
    animation.beginTime = shownAt + start
    animation.duration = duration
    animation.timingFunction = timing
    // The model already holds the end value: only the wait needs covering.
    animation.fillMode = holdBefore ? .backwards : .removed
    layer.add(animation, forKey: keyPath)
  }

  // MARK: - Shapes

  private func buildSun() {
    let sun = CALayer()
    sun.bounds = CGRect(x: 0, y: 0, width: 1024, height: 1024)
    sun.anchorPoint = CGPoint(x: Self.sunCenter.x / 1024, y: Self.sunCenter.y / 1024)
    sun.position = Self.sunCenter
    sunSpace.addSublayer(sun)

    let glow = CAGradientLayer()
    glow.type = .radial
    glow.frame = Self.square(Self.sunCenter, 470)
    glow.startPoint = CGPoint(x: 0.5, y: 0.5)
    glow.endPoint = CGPoint(x: 1, y: 1)
    glow.colors = [0.6, 0.5, 0.15, 0].map { Self.color(0xFF8AD8, CGFloat($0)) }
    glow.locations = [0, 0.68, 0.82, 1]
    sun.addSublayer(glow)

    let disc = CAGradientLayer()
    disc.frame = Self.square(Self.sunCenter, Self.sunRadius)
    disc.cornerRadius = Self.sunRadius
    disc.masksToBounds = true
    disc.startPoint = CGPoint(x: 0, y: 1)
    disc.endPoint = CGPoint(x: 1, y: 0)
    disc.colors = Self.prism
    disc.locations = Self.prismStops
    sun.addSublayer(disc)
    for (y, height) in [(590, 20), (650, 30), (722, 42)] as [(CGFloat, CGFloat)] {
      let stripe = CALayer()
      stripe.backgroundColor = Self.color(0x1B0C46)
      stripe.frame = CGRect(x: 0, y: y - 140, width: 660, height: height)
      disc.addSublayer(stripe)
    }
  }

  private func buildShip() {
    // Ship space: the hull's own origin sits at (512, 520) in art space.
    ship.position = CGPoint(x: 512, y: 520)
    shipSpace.addSublayer(ship)
    let hull = CALayer()
    hull.transform = CATransform3DMakeScale(0.98, 0.98, 1)
    ship.addSublayer(hull)

    let cyan = Self.color(0x7CF5FF)
    fill(
      flame, Self.polygon([(-46, 300), (0, 470), (46, 300)]),
      [Self.color(0xFFFFFF), cyan, Self.color(0x7CF5FF, 0)])
    // Grows down from the nozzle.
    let nozzle = flame.frame
    flame.anchorPoint = CGPoint(x: 0.5, y: 0)
    flame.frame = nozzle
    hull.addSublayer(flame)

    let facets: [([(CGFloat, CGFloat)], [CGColor])] = [
      (
        [(0, -430), (-62, -40), (-290, 200), (-190, 330), (0, 235)],
        [Self.color(0xFFFFFF), Self.color(0xC9C6DE)]
      ),
      (
        [(0, -430), (62, -40), (290, 200), (190, 330), (0, 235)],
        [Self.color(0x6F6A94), Self.color(0x38335A)]
      ),
      (
        [(-62, -40), (-290, 200), (-190, 330), (-70, 150)],
        [Self.color(0xB9B4D6), Self.color(0x7E78A6)]
      ),
      (
        [(62, -40), (70, 150), (190, 330), (290, 200)],
        [Self.color(0x4A446F), Self.color(0x4A446F)]
      ),
    ]
    for (points, colors) in facets {
      let facet = CAGradientLayer()
      fill(facet, Self.polygon(points), colors)
      hull.addSublayer(facet)
    }
    let spine = CAGradientLayer()
    fill(
      spine, Self.polygon([(0, -430), (-16, -60), (-26, 320), (26, 320), (16, -60)]),
      Array(Self.prism.reversed()))
    spine.locations = [0, 0.3, 0.62, 1]
    hull.addSublayer(spine)

    let canopy = CGMutablePath()
    canopy.move(to: CGPoint(x: 0, y: -205))
    canopy.addCurve(
      to: CGPoint(x: 0, y: -20),
      control1: CGPoint(x: 34, y: -150), control2: CGPoint(x: 38, y: -70))
    canopy.addCurve(
      to: CGPoint(x: 0, y: -205),
      control1: CGPoint(x: -38, y: -70), control2: CGPoint(x: -34, y: -150))
    let glint = CGMutablePath()
    glint.move(to: CGPoint(x: -6, y: -182))
    glint.addCurve(
      to: CGPoint(x: -12, y: -62),
      control1: CGPoint(x: -24, y: -140), control2: CGPoint(x: -26, y: -95))
    glint.addCurve(
      to: CGPoint(x: -6, y: -182),
      control1: CGPoint(x: -14, y: -100), control2: CGPoint(x: -12, y: -140))
    for (path, color) in [(canopy, Self.color(0x0B0914)), (glint, cyan)] {
      let part = CAShapeLayer()
      part.path = path
      part.fillColor = color
      hull.addSublayer(part)
    }
  }

  /// Fills `path` with a top-to-bottom gradient over its own box.
  private func fill(_ layer: CAGradientLayer, _ path: CGPath, _ colors: [CGColor]) {
    let box = path.boundingBox
    layer.frame = box
    layer.colors = colors
    var shift = CGAffineTransform(translationX: -box.minX, y: -box.minY)
    let mask = CAShapeLayer()
    mask.path = path.copy(using: &shift)
    layer.mask = mask
  }

  private func opening(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
    let path = CGMutablePath()
    path.addRect(bounds)
    path.addPath(Self.circle(center, radius))
    return path
  }

  private static func polygon(_ points: [(CGFloat, CGFloat)]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
    path.closeSubpath()
    return path
  }

  private static func square(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
  }

  private static func circle(_ center: CGPoint, _ radius: CGFloat) -> CGPath {
    CGPath(ellipseIn: square(center, radius), transform: nil)
  }

  private static func color(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    UIColor(
      red: CGFloat((rgb >> 16) & 0xFF) / 255,
      green: CGFloat((rgb >> 8) & 0xFF) / 255,
      blue: CGFloat(rgb & 0xFF) / 255,
      alpha: alpha
    ).cgColor
  }
}
