import 'dart:math';

import 'package:cosmo_strike_flutter_app/models/daily_challenge.dart' show ChallengeDifficulty;
import 'package:cosmo_strike_flutter_app/models/weekly_quest.dart';

/// Client-side Weekly Ops, the weekly twin of `LocalDirectives`: for guests,
/// offline, a slow server or an empty answer.
///
/// Same mix as the backend (2 easy, 2 medium, 1 hard), seeded by the local
/// Monday, so the set is stable for the week and rolls over with the hub's
/// countdown. The sync endpoint for weekly claims accepts any id, so progress
/// and claims push like the backend's own ops.
class LocalWeeklyOps {
  LocalWeeklyOps._();

  static const String idPrefix = 'local_';

  static bool isLocalId(String id) => id.startsWith(idPrefix);

  /// Keep in sync with `WeeklyQuestJobService.Templates`
  /// (cosmo-strike-dotnet-api).
  static const List<_Template> _templates = [
    // Score
    _Template(WeeklyQuestType.score, ChallengeDifficulty.easy, 'Weekly Warmup',
        'Score 500 in a single run', 500, 30, 100),
    _Template(WeeklyQuestType.score, ChallengeDifficulty.medium,
        'Sharper Reflexes', 'Score 1,500 in a single run', 1500, 60, 200),
    _Template(WeeklyQuestType.score, ChallengeDifficulty.hard,
        'Score Champion', 'Score 3,000 in a single run', 3000, 120, 400),
    // Kills
    _Template(WeeklyQuestType.enemiesKilled, ChallengeDifficulty.easy,
        'Weekly Skirmisher', 'Destroy 100 hostiles this week', 100, 30, 100),
    _Template(WeeklyQuestType.enemiesKilled, ChallengeDifficulty.medium,
        'Relentless', 'Destroy 250 hostiles this week', 250, 60, 200),
    _Template(WeeklyQuestType.enemiesKilled, ChallengeDifficulty.hard,
        'Fleet Annihilator', 'Destroy 500 hostiles this week', 500, 120, 400),
    // Sortie count
    _Template(WeeklyQuestType.gamesPlayed, ChallengeDifficulty.easy,
        'Five-a-Week', 'Fly 5 sorties this week', 5, 30, 100),
    _Template(WeeklyQuestType.gamesPlayed, ChallengeDifficulty.medium,
        'Regular Sortie', 'Fly 15 sorties this week', 15, 60, 200),
    _Template(WeeklyQuestType.gamesPlayed, ChallengeDifficulty.hard,
        'Marathon Pilot', 'Fly 30 sorties this week', 30, 120, 400),
    // Endurance
    _Template(WeeklyQuestType.survival, ChallengeDifficulty.easy,
        'Two-Minute Stand', 'Stay in the fight for 120s in a single run', 120, 30, 100),
    _Template(WeeklyQuestType.survival, ChallengeDifficulty.medium,
        'Five-Minute Stand', 'Stay in the fight for 300s in a single run', 300, 60, 200),
    _Template(WeeklyQuestType.survival, ChallengeDifficulty.hard,
        'Ten-Minute Stand', 'Stay in the fight for 600s in a single run', 600, 120, 400),
    // Sector Cups: never issued locally, cups need an account and the server.
    _Template(WeeklyQuestType.tournamentParticipation,
        ChallengeDifficulty.medium, 'Cup Contender', 'Fly 3 Sector Cup runs', 3, 75, 250),
    // Daily Directives
    _Template(WeeklyQuestType.dailyChallengesCompleted,
        ChallengeDifficulty.easy, 'On Orders', 'Clear 3 Daily Directives this week', 3, 40, 120),
    _Template(WeeklyQuestType.dailyChallengesCompleted,
        ChallengeDifficulty.medium, 'By the Book', 'Clear 7 Daily Directives this week', 7, 80, 240),
  ];

  static const _mix = {
    ChallengeDifficulty.easy: 2,
    ChallengeDifficulty.medium: 2,
    ChallengeDifficulty.hard: 1,
  };

  /// Local Monday 00:00 of [day]'s week.
  static DateTime weekStart(DateTime day) =>
      DateTime(day.year, day.month, day.day - (day.weekday - 1));

  /// The ops for [day]'s local week, deterministic for that week.
  static List<WeeklyQuest> forWeek(DateTime day) {
    final monday = weekStart(day);
    final key = '${monday.year.toString().padLeft(4, '0')}-'
        '${monday.month.toString().padLeft(2, '0')}-'
        '${monday.day.toString().padLeft(2, '0')}';
    final rng = Random(monday.year * 10000 + monday.month * 100 + monday.day);
    final out = <WeeklyQuest>[];
    for (final MapEntry(key: difficulty, value: count) in _mix.entries) {
      final pool = [
        for (final t in _templates)
          if (t.difficulty == difficulty && t.type != WeeklyQuestType.tournamentParticipation) t,
      ];
      for (var n = 1; n <= count; n++) {
        final t = pool.removeAt(rng.nextInt(pool.length));
        out.add(WeeklyQuest(
          id: '$idPrefix${key}_${difficulty.name}_$n',
          weekStartDate: monday,
          type: t.type,
          difficulty: difficulty,
          title: t.title,
          description: t.description,
          targetValue: t.target,
          coinReward: t.coins,
          battlePassXpReward: t.xp,
        ));
      }
    }
    return out;
  }

  /// Drift has no difficulty column for ops; the goal tells it.
  static ChallengeDifficulty difficultyOf(WeeklyQuestType type, int target) {
    for (final t in _templates) {
      if (t.type == type && t.target == target) return t.difficulty;
    }
    return ChallengeDifficulty.easy;
  }
}

class _Template {
  const _Template(this.type, this.difficulty, this.title, this.description,
      this.target, this.coins, this.xp);
  final WeeklyQuestType type;
  final ChallengeDifficulty difficulty;
  final String title;
  final String description;
  final int target;
  final int coins;
  final int xp;
}
