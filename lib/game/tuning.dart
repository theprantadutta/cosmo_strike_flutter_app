/// Every gameplay-feel number introduced by the "thrill" pass lives here so
/// balancing is a one-file job. Values are per-level curves (1-based level)
/// or flat constants.
class GameTuning {
  /// The LCD bosses are drawn (and can be hit) 40% bigger than before; this
  /// much more hull keeps the fights as long as they were.
  static const double bossHullScale = 1.15;

  GameTuning._();

  static double _lerpLevel(int level, double l1, double l12) {
    final t = ((level - 1) / 11).clamp(0.0, 1.0);
    return l1 + (l12 - l1) * t;
  }

  // ---- Enemy fire ----

  /// Chance a normally straight-firing enemy aims its shot at the player.
  static double aimedChance(int level) => _lerpLevel(level, 0.12, 0.6);

  /// Enemy bullet speed multiplier (base: 220 aimed / 240 straight).
  static double enemyBulletSpeed(int level) => _lerpLevel(level, 1.0, 1.35);

  // ---- Intensity director ----

  /// Clean flying (no landed hit) for this long starts raising pressure.
  static const double calmBeforeRamp = 12.0;

  /// Seconds of clean flying to go from neutral to max intensity.
  static const double rampSeconds = 20.0;

  /// Intensity bounds: multiplies enemy fire rate, aimed chance and
  /// bullet speed (speed only gets half the swing).
  static const double minIntensity = 0.8;
  static const double maxIntensity = 1.25;

  /// Each landed hit knocks intensity down by this much.
  static const double hitRelief = 0.12;

  // ---- First runs (onboarding easing) ----
  //
  // A brand-new pilot's first [onboardingEaseRuns] runs fly with softer
  // enemy fire, ramping back to normal run by run. Applied on top of the
  // level curve and the intensity director, so the pressure SHAPE is the
  // same, just lower. Never applied to Daily Runs, Sector Cup runs or
  // Knife Edge (the gameplay screen decides eligibility).

  /// Runs that get eased. Matches FirstRunService.onboardingGameCount
  /// (asserted in test/onboarding_ease_test.dart).
  static const int onboardingEaseRuns = 3;

  /// Multipliers at FULL ease (the very first run); later runs blend
  /// toward 1.0 via [onboardingEase].
  static const double onboardingFireRateScale = 0.5;
  static const double onboardingBulletSpeedScale = 0.75;
  static const double onboardingAimedScale = 0.3;

  // The same ease also softens these, again at FULL ease.
  static const double easeDamageScale = 0.45;
  static const double easeEnemyMoveScale = 0.85;
  static const double easeObstacleScale = 0.5;
  static const double easeBossHullScale = 0.6;
  static const double easeBossSprayScale = 0.7;

  /// Longer gaps between a boss's attacks at full ease.
  static const double easeBossIntervalScale = 1.6;

  /// Holding still draws no sniper volley while the ease is above this.
  static const double easeNoSniperAbove = 0.4;

  // ---- First levels (everyone, every run) ----

  /// The first level that plays at full strength.
  static const int fullStrengthLevel = 8;

  /// The last level at full ease.
  static const int fullEaseLevel = 3;

  /// Ease by campaign level: full through [fullEaseLevel], a step less each
  /// level after it, none from [fullStrengthLevel] on. Same eligibility as the first-run ease; the
  /// stronger of the two counts.
  static double levelEase(int level) =>
      ((fullStrengthLevel - level) / (fullStrengthLevel - fullEaseLevel)).clamp(0.0, 1.0);

  /// Ease strength (1 = full, 0 = none) for a run, given how many runs the
  /// player had started BEFORE it: 0 -> 1.0, 1 -> 0.67, 2 -> 0.33, 3+ -> 0.
  static double onboardingEase(int runsStartedBefore) {
    if (runsStartedBefore < 0 || runsStartedBefore >= onboardingEaseRuns) {
      return 0;
    }
    return 1 - runsStartedBefore / onboardingEaseRuns;
  }

  /// Blends a full-ease multiplier toward 1.0 by [ease] (0..1).
  static double eased(double fullEaseScale, double ease) =>
      1 - (1 - fullEaseScale) * ease.clamp(0.0, 1.0);

  // ---- Idle punish ----

  /// Moving less than this (px) over [idleWindow] seconds counts as idle.
  static const double idleDistance = 40.0;
  static const double idleWindow = 4.0;

  /// While idle, a sniper volley of [idleVolleyShots] aimed shots fires
  /// from off-screen right every [idleVolleyEvery] seconds.
  static const double idleVolleyEvery = 3.0;
  static const int idleVolleyShots = 3;

  // ---- Power-up drops ----

  /// Orbs bob vertically at this speed (px/s) so they must be chased.
  static const double dropDriftY = 55.0;

  // ---- Graze / Overdrive ----

  /// Grazes needed to fill the Overdrive meter.
  static const int grazesForOverdrive = 12;

  /// Extra Overdrive charge for a formation wipe (0..1 of the meter).
  static const double wipeOverdriveCharge = 0.15;

  /// Base graze points (multiplied by the combo multiplier).
  static const int grazePoints = 15;

  /// A graze keeps a live chain going for this many extra seconds.
  static const double grazeChainExtend = 0.6;

  static const double overdriveSeconds = 5.0;
  static const double overdriveScoreMult = 2.0;
  static const double overdriveEnemyTimeScale = 0.8;
  static const double overdriveFireCooldown = 0.07;
  static const int overdriveDamage = 3;

  /// Enemy bullets within this radius of the ship are vaporised during
  /// Overdrive.
  static const double overdriveShieldRadius = 70.0;

  // ---- The field ----

  /// A screen with fewer units than this is zoomed out to it.
  static const double minFieldWidth = 860;
  static const double minFieldHeight = 390;

  // ---- Taking a hit ----

  /// Nothing else can hurt the ship for this long after a hit, so one mistake
  /// never costs two or three hits.
  static const double mercySeconds = 1.2;

  // ---- Losing a ship ----

  /// Empty sky between the explosion and the next ship flying in.
  static const double shipDownSeconds = 0.7;

  /// How long a ship takes to fly in from the left edge.
  static const double flyInSeconds = 0.75;

  /// Protection left once a new ship has arrived.
  static const double flyInGraceSeconds = 1.5;

  /// The last ship: slow motion, then the continue / game-over screen.
  static const double lastShipSlowMoSeconds = 0.6;
  static const double lastShipSlowMoScale = 0.35;
  static const double lastShipHoldSeconds = 0.7;

  /// At or below this hull the ship carries a warning glow.
  static const double lowHull = 0.34;

  // ---- Juice ----

  static const double bossWarningSeconds = 2.2;
  static const double bossKillSlowMoSeconds = 0.9;
  static const double bossKillSlowMoScale = 0.25;

  /// Chain lengths that trigger a streak callout.
  static const Map<int, String> streakCallouts = {
    10: 'RAMPAGE',
    20: 'UNSTOPPABLE',
    30: 'GODLIKE',
    50: 'LEGENDARY',
  };
}
