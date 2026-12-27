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
/// LaunchScreen.storyboard shows the still ship and the wordmark. This view
/// takes over from the same picture and blinks the engine while the app loads.
/// main.dart holds Flutter's first frame back until Home is ready; when it
/// arrives the ship dashes off and the LCD breaks up, block by block, onto
/// Home. It adds no loading time. Everything is Core Animation: it keeps moving
/// while the main thread works.
///
/// Shapes and timing mirror tools/retro/build_brand.py and Android's
/// LaunchOverlay.kt: change all three together.
final class LaunchOverlay: UIView {
  /// Longer than main.dart's own 15 s splash limit.
  private static let timeout: TimeInterval = 20
  private static let exitDuration: CFTimeInterval = 0.56
  private static let dot: CGFloat = 7
  private static let block: CGFloat = 28
  private static let cols: CGFloat = 21
  private static let rows: CGFloat = 15
  private static let paper = UIColor(red: 0.8, green: 0.867, blue: 0.643, alpha: 1)
  private static let ink = UIColor(red: 0.11, green: 0.196, blue: 0.122, alpha: 1)

  /// The hull as x, y, width runs on its grid.
  private static let hull: [CGFloat] = [
    4,0,9, 2,1,15, 4,2,4, 5,3,8, 2,4,8, 12,4,3, 0,5,10, 13,5,4, 2,6,18, 3,7,18, 2,8,18, 0,9,17, 2,10,13, 5,11,8, 4,12,4, 2,13,15, 4,14,9,
  ]

  /// Background and wordmark: what breaks up into blocks.
  private let backdrop = UIView()
  private let brand = UIImageView(image: UIImage(named: "BrandingImage"))
  private let ship = CALayer()
  private let flames = [CAShapeLayer(), CAShapeLayer()]

  private var leaving = false
  private var onGone: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    accessibilityElementsHidden = true
    autoresizingMask = [.flexibleWidth, .flexibleHeight]
    // The window adds the root view later; stay above it.
    layer.zPosition = 1000

    backdrop.backgroundColor = Self.paper
    addSubview(backdrop)
    backdrop.addSubview(brand)

    ship.bounds = CGRect(x: 0, y: 0, width: Self.cols * Self.dot, height: Self.rows * Self.dot)
    let body = CAShapeLayer()
    let path = CGMutablePath()
    for i in stride(from: 0, to: Self.hull.count, by: 3) {
      path.addRect(Self.cells(Self.hull[i], Self.hull[i + 1], Self.hull[i + 2]))
    }
    body.path = path
    body.fillColor = Self.ink.cgColor
    ship.addSublayer(body)
    flames[0].path = Self.path([(-1, 7), (-3, 7)])
    flames[1].path = Self.path([(-2, 7), (-1, 6), (-1, 8)])
    for flame in flames {
      flame.fillColor = Self.ink.cgColor
      flame.opacity = 0
      ship.addSublayer(flame)
    }
    layer.addSublayer(ship)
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
    ship.position = CGPoint(x: bounds.midX, y: bounds.midY)
    CATransaction.commit()
  }

  func install(in window: UIWindow, onGone: @escaping () -> Void) {
    self.onGone = onGone
    window.addSubview(self)
    if !UIAccessibility.isReduceMotionEnabled { startEngine() }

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

  /// Two flames taking turns, on and off like an LCD.
  private func startEngine() {
    for (flame, values) in zip(flames, [[1, 0], [0, 1]]) {
      let blink = CAKeyframeAnimation(keyPath: "opacity")
      blink.values = values
      blink.keyTimes = [0, 0.5, 1]
      blink.calculationMode = .discrete
      blink.duration = 0.18
      blink.repeatCount = .infinity
      flame.add(blink, forKey: "blink")
    }
  }

  private func leave() {
    guard !leaving else { return }
    leaving = true
    if UIAccessibility.isReduceMotionEnabled {
      UIView.animate(withDuration: 0.2, animations: { self.alpha = 0 }) { _ in self.finish() }
      return
    }
    playExit()
  }

  private func playExit() {
    let steps = 14
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self] in self?.finish() }

    // Dip back two dots, then go.
    let flight = CAKeyframeAnimation(keyPath: "transform.translation.x")
    flight.values = [0, -2 * Self.dot, bounds.width]
    flight.keyTimes = [0, 0.2, 1]
    flight.timingFunctions = [
      CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn),
    ]
    flight.duration = 0.42
    hold(flight)
    ship.add(flight, forKey: "flight")
    brand.isHidden = true

    // The screen switches off in blocks, left to right.
    let mask = CAShapeLayer()
    mask.frame = bounds
    mask.path = blocks(gone: 0)
    backdrop.layer.mask = mask
    let clear = CAKeyframeAnimation(keyPath: "path")
    clear.values = (0..<steps).map { blocks(gone: CGFloat($0 + 1) / CGFloat(steps)) }
    clear.keyTimes = (0...steps).map { NSNumber(value: Double($0) / Double(steps)) }
    clear.calculationMode = .discrete
    clear.beginTime = CACurrentMediaTime() + 0.09
    clear.duration = Self.exitDuration - 0.09
    hold(clear)
    mask.add(clear, forKey: "clear")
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

  // MARK: - Shapes

  /// The blocks of the screen still on.
  private func blocks(gone: CGFloat) -> CGPath {
    let path = CGMutablePath()
    let cols = Int((bounds.width / Self.block).rounded(.up))
    let rows = Int((bounds.height / Self.block).rounded(.up))
    for x in 0..<cols {
      for y in 0..<rows {
        let order = CGFloat((x * 37 + y * 53 + x * y * 7) % 100) / 100
        if gone > 0, gone >= CGFloat(x) / CGFloat(cols) * 0.7 + order * 0.3 { continue }
        path.addRect(
          CGRect(
            x: CGFloat(x) * Self.block, y: CGFloat(y) * Self.block,
            width: Self.block, height: Self.block))
      }
    }
    return path
  }

  private static func cells(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat = 1) -> CGRect {
    CGRect(x: x * dot, y: y * dot, width: width * dot, height: dot)
  }

  private static func path(_ points: [(CGFloat, CGFloat)]) -> CGPath {
    let path = CGMutablePath()
    for (x, y) in points { path.addRect(cells(x, y)) }
    return path
  }
}
