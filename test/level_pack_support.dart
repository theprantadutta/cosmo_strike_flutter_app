import 'dart:convert';
import 'dart:io';

import 'package:cosmo_strike_flutter_app/game/levels/backdrop_def.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_catalog.dart';
import 'package:cosmo_strike_flutter_app/game/levels/level_pack.dart';
import 'package:cosmo_strike_flutter_app/utils/campaign_catalog.dart';

Map<String, dynamic> builtManifest() =>
    jsonDecode(File('level_packs/manifest.json').readAsStringSync())
        as Map<String, dynamic>;

/// The packs built by tools/level_packs, in campaign order.
List<LevelPack> builtPacks() => [
      for (final p in (builtManifest()['packs'] as List))
        LevelPack.parse(File('level_packs/${p['file']}').readAsStringSync()),
    ];

void forgetPacks() {
  CampaignCatalog.removePackAreas();
  LevelCatalog.packs.clear();
  BackdropCatalog.packs.clear();
  BiomeCatalog.packs.clear();
}
