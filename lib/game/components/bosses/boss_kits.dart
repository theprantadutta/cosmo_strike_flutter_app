import '../../levels/formation.dart';
import '../../levels/level_def.dart';
import 'boss_attacks.dart';
import 'boss_brain.dart';

/// The five boss fight kits: three phases with a signature attack each and at
/// least four attacks to a phase, dealt like cards (see [BossPhase.attacks]).
/// Numbers (hp, bullet speed, cadence) ramp per level via BossDef.

/// DREADNOUGHT (Asteroid Belt): a gun platform. Rakes the field row by row,
/// then learns the charge beam.
class DreadnoughtBrain extends BossBrain {
  const DreadnoughtBrain();

  @override
  List<BossPhase> get phases => const [
        BossPhase(
          untilHpFrac: 0.66,
          attacks: [
            TurretSweepAttack(),
            AimedBurstAttack(),
            SplitShellAttack(),
            SlalomAttack(gates: 2),
          ],
        ),
        BossPhase(
          untilHpFrac: 0.33,
          intervalScale: 0.9,
          attacks: [
            BeamRowAttack(),
            RicochetAttack(salvos: 1),
            TurretSweepAttack(),
            KeypadAttack(keys: 4),
          ],
        ),
        BossPhase(
          untilHpFrac: 0,
          intervalScale: 0.75,
          movement: BossMovement.sweepVertical,
          attacks: [
            SlalomAttack(),
            BeamRowAttack(),
            AimedFanAttack(),
            RicochetAttack(),
            TurretSweepAttack(rows: 7),
          ],
        ),
      ];
}

/// WAR MACHINE (Neon Ruins): artillery. Mortars and split shells; at half
/// health it hides behind shield generators, then brings the twin lasers.
class WarMachineBrain extends BossBrain {
  const WarMachineBrain();

  @override
  List<BossPhase> get phases => const [
        BossPhase(
          untilHpFrac: 0.66,
          attacks: [
            MortarLobAttack(count: 3),
            AimedBurstAttack(),
            KeypadAttack(keys: 4),
            SplitShellAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0.33,
          intervalScale: 0.9,
          podCount: 2,
          invulnerableWhilePods: true,
          attacks: [
            AimedFanAttack(),
            MortarLobAttack(count: 4),
            HuntersAttack(),
            SlalomAttack(gates: 2),
          ],
        ),
        BossPhase(
          untilHpFrac: 0,
          intervalScale: 0.75,
          attacks: [
            CrossfireBeamsAttack(),
            MortarLobAttack(count: 4),
            RicochetAttack(),
            KeypadAttack(),
            SplitShellAttack(shells: 2, pieces: 4),
          ],
        ),
      ];
}

/// HIVE QUEEN (Hive Nebula): organic. Pulses, hunters and larva escorts, then
/// she rams.
class HiveQueenBrain extends BossBrain {
  const HiveQueenBrain();

  static const _larva = FormationSpec(
    shape: FormationShape.serpentine,
    type: EnemyType.wasp,
    count: 4,
    y01: 0.35,
    spacing: 44,
    wipeBonus: 150,
  );

  @override
  List<BossPhase> get phases => const [
        BossPhase(
          untilHpFrac: 0.66,
          attacks: [
            PulseRingAttack(),
            HuntersAttack(),
            AimedBurstAttack(),
            TunnelAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0.33,
          intervalScale: 0.9,
          addWave: _larva,
          attacks: [
            DashSweepAttack(),
            EchoRingAttack(count: 11),
            WhipStreamAttack(),
            SplitShellAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0,
          intervalScale: 0.78,
          addWave: _larva,
          attacks: [
            TunnelAttack(),
            DashSweepAttack(),
            PulseRingAttack(count: 14),
            HuntersAttack(count: 4),
            KeypadAttack(),
          ],
        ),
      ];
}

/// LEVIATHAN (Crystal Expanse): the wall. Its curtain always leaves a marked
/// gap; later it dives, drops shards and doubles the curtain.
class LeviathanBrain extends BossBrain {
  const LeviathanBrain();

  @override
  List<BossPhase> get phases => const [
        BossPhase(
          untilHpFrac: 0.66,
          attacks: [
            BulletWallAttack(gapHalf: 60),
            AimedBurstAttack(),
            SlalomAttack(),
            ShardRainAttack(waves: 1),
          ],
        ),
        BossPhase(
          untilHpFrac: 0.33,
          intervalScale: 0.9,
          movement: BossMovement.sweepVertical,
          attacks: [
            DashSweepAttack(),
            BulletWallAttack(gapHalf: 52),
            RicochetAttack(),
            BeamRowAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0,
          intervalScale: 0.8,
          movement: BossMovement.sweepVertical,
          attacks: [
            BulletWallAttack(gapHalf: 52, walls: 2),
            TunnelAttack(),
            DashSweepAttack(),
            GridBeamsAttack(),
            AimedFanAttack(),
          ],
        ),
      ];
}

/// MOTHERSHIP (the finale): starts untouchable behind four escort pods;
/// expose the core, then everything it has.
class MothershipBrain extends BossBrain {
  const MothershipBrain();

  static const _drones = FormationSpec(
    shape: FormationShape.vWedge,
    type: EnemyType.drone,
    count: 3,
    y01: 0.5,
    spacing: 48,
    wipeBonus: 150,
  );

  @override
  List<BossPhase> get phases => const [
        BossPhase(
          untilHpFrac: 0.66,
          podCount: 4,
          invulnerableWhilePods: true,
          attacks: [
            AimedFanAttack(),
            KeypadAttack(),
            AimedBurstAttack(),
            SlalomAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0.33,
          intervalScale: 0.88,
          addWave: _drones,
          attacks: [
            SpiralBarrageAttack(),
            MortarLobAttack(count: 4),
            CrossfireBeamsAttack(),
            SplitShellAttack(shells: 2, pieces: 4),
            RicochetAttack(),
          ],
        ),
        BossPhase(
          untilHpFrac: 0,
          intervalScale: 0.72,
          addWave: _drones,
          attacks: [
            RotatingGapRadialAttack(),
            GridBeamsAttack(),
            SpiralBarrageAttack(),
            TunnelAttack(),
            HuntersAttack(count: 4),
            EchoRingAttack(count: 11),
          ],
        ),
      ];
}
