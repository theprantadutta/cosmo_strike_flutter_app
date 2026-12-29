import 'dart:convert';
import 'dart:typed_data';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';

/// One recorded run: the last stretch of a flight, small enough to keep a
/// couple of dozen on the device.
///
/// The [tape] is packed numbers, not pictures. Every sample holds the HUD and
/// where each ship, shot, rock and pickup was; [assets] names their sprites.
/// Unpack it with [ReplayTape.decode] only when it is played.
class GameReplay {
  const GameReplay({
    required this.id,
    required this.createdAt,
    required this.playerName,
    required this.finalScore,
    required this.gameTimeSeconds,
    required this.gameMode,
    required this.level,
    required this.kills,
    required this.pickups,
    required this.shipLost,
    required this.worldWidth,
    required this.worldHeight,
    required this.assets,
    required this.tape,
  });

  final String id;
  final DateTime createdAt;
  final String playerName;
  final int finalScore;

  /// Length of the whole run; the tape may hold only its end.
  final int gameTimeSeconds;
  final String gameMode;

  /// Furthest level reached.
  final int level;
  final int kills, pickups;
  final bool shipLost;

  /// Size of the playfield in game units.
  final double worldWidth, worldHeight;

  /// `path#frames` per sprite, indexed by the tape.
  final List<String> assets;

  /// Base64 of little-endian 16-bit numbers.
  final String tape;

  String get formattedDuration => '{n}m {n2}s'.trf({'n': gameTimeSeconds ~/ 60, 'n2': gameTimeSeconds % 60});

  String get gameOutcome => shipLost ? 'Ship lost' : 'Mission complete';

  String toJsonString() => json.encode({
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'playerName': playerName,
        'finalScore': finalScore,
        'gameTimeSeconds': gameTimeSeconds,
        'gameMode': gameMode,
        'level': level,
        'kills': kills,
        'pickups': pickups,
        'shipLost': shipLost,
        'worldWidth': worldWidth,
        'worldHeight': worldHeight,
        'assets': assets,
        'tape': tape,
      });

  /// Rows from before the recorder worked have no tape; the Replays screen
  /// deletes them.
  factory GameReplay.fromJsonString(String s) {
    final j = json.decode(s) as Map<String, dynamic>;
    return GameReplay(
      id: j['id'] as String? ?? '',
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      playerName: j['playerName'] as String? ?? '',
      finalScore: j['finalScore'] as int? ?? 0,
      gameTimeSeconds: j['gameTimeSeconds'] as int? ?? 0,
      gameMode: j['gameMode'] as String? ?? '',
      level: j['level'] as int? ?? 1,
      kills: j['kills'] as int? ?? 0,
      pickups: j['pickups'] as int? ?? 0,
      shipLost: j['shipLost'] as bool? ?? false,
      worldWidth: (j['worldWidth'] as num? ?? 854).toDouble(),
      worldHeight: (j['worldHeight'] as num? ?? 480).toDouble(),
      assets: (j['assets'] as List?)?.cast<String>() ?? const [],
      tape: j['tape'] as String? ?? '',
    );
  }
}

/// One thing on screen in one sample.
class ReplaySprite {
  const ReplaySprite(this.asset, this.id, this.x, this.y);

  /// Index into [GameReplay.assets].
  final int asset;

  /// Stays the same while the thing lives, so playback can glide it.
  final int id;
  final double x, y;
}

class ReplaySample {
  const ReplaySample({
    required this.score,
    required this.level,
    required this.wave,
    required this.hull,
    required this.lives,
    required this.sprites,
  });

  final int score, level, wave, lives;

  /// 0-100.
  final int hull;
  final List<ReplaySprite> sprites;
}

abstract final class ReplayTape {
  static const int samplesPerSecond = 10;
  static const int maxSeconds = 60;
  static const int maxSamples = samplesPerSecond * maxSeconds;

  static const int _header = 7;

  static Int16List pack(ReplaySample s) {
    final out = Int16List(_header + s.sprites.length * 4)
      ..[0] = (s.score >> 15) & 0x7FFF
      ..[1] = s.score & 0x7FFF
      ..[2] = s.level
      ..[3] = s.wave
      ..[4] = s.hull
      ..[5] = s.lives
      ..[6] = s.sprites.length;
    var i = _header;
    for (final e in s.sprites) {
      out[i++] = e.asset;
      out[i++] = e.id;
      out[i++] = e.x.round().clamp(-32768, 32767);
      out[i++] = e.y.round().clamp(-32768, 32767);
    }
    return out;
  }

  static String encode(Iterable<Int16List> samples) {
    final total = samples.fold(0, (n, s) => n + s.length);
    final data = ByteData(total * 2);
    var o = 0;
    for (final s in samples) {
      for (final v in s) {
        data.setInt16(o, v, Endian.little);
        o += 2;
      }
    }
    return base64.encode(data.buffer.asUint8List());
  }

  static List<ReplaySample> decode(String tape) {
    final bytes = base64.decode(tape);
    final d = ByteData.sublistView(bytes);
    final n = bytes.length ~/ 2;
    int at(int i) => d.getInt16(i * 2, Endian.little);
    final out = <ReplaySample>[];
    var i = 0;
    while (i + _header <= n) {
      final count = at(i + 6);
      final end = i + _header + count * 4;
      if (count < 0 || end > n) break;
      out.add(ReplaySample(
        score: (at(i) << 15) | at(i + 1),
        level: at(i + 2),
        wave: at(i + 3),
        hull: at(i + 4),
        lives: at(i + 5),
        sprites: [
          for (var p = i + _header; p < end; p += 4)
            ReplaySprite(at(p), at(p + 1), at(p + 2).toDouble(), at(p + 3).toDouble()),
        ],
      ));
      i = end;
    }
    return out;
  }
}
