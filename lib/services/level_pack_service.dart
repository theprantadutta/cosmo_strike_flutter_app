import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flame/flame.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import '../data/daos/stage_progress_dao.dart';
import '../debug/demo_mode.dart';
import '../game/levels/level_catalog.dart';
import '../game/levels/level_pack.dart';
import '../utils/campaign_catalog.dart';
import '../utils/logger.dart';

/// Levels 13+ from the API, one area (3 levels) per file.
///
/// Offline-first: packs already on the device load at startup and play without
/// a connection. New ones download quietly, [_levelsAhead] levels before the
/// player gets there; no screen ever waits for one. A file is only used after
/// its checksum matches and [LevelPack.parse] accepts all of it.
///
/// Server side: static files in the API's `wwwroot/public/level-packs/`.
class LevelPackService {
  LevelPackService(this._stages, {http.Client? client, Directory? folder})
      : _client = client ?? http.Client(),
        _folderOverride = folder;

  final StageProgressDao _stages;
  final http.Client _client;
  final Directory? _folderOverride;

  /// Fetch an area once the player is this close to its first level.
  /// The autopilot build wants them all.
  static const int _levelsAhead = DemoMode.enabled ? 100 : 7;
  static const int _maxBytes = 8 * 1024 * 1024;
  static const Duration _timeout = Duration(seconds: 40);

  /// Dev only: `--dart-define=COSMO_LEVEL_PACKS_URL=http://127.0.0.1:8799`.
  static const String _urlOverride =
      String.fromEnvironment('COSMO_LEVEL_PACKS_URL');

  static String get _baseUrl {
    if (_urlOverride.isNotEmpty) return _urlOverride;
    final host = (kDebugMode ? dotenv.env['DEV_API_BACKEND_URL'] : null) ??
        dotenv.env['PROD_API_BACKEND_URL'] ??
        'https://cosmostrike.pranta.dev';
    return '$host/public/level-packs';
  }

  /// Installed packs, in campaign order.
  final List<LevelPack> _installed = [];
  Future<void>? _loading;
  Future<void>? _syncing;

  Future<Directory> _folder() async {
    final dir = _folderOverride ??
        Directory('${(await getApplicationSupportDirectory()).path}/level_packs');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  /// Register what is on the device. Never throws: without packs the game is
  /// simply the built-in campaign.
  Future<void> loadInstalled() => _loading ??= () async {
        try {
          final files = [
            await for (final f in (await _folder()).list())
              if (f is File && f.path.endsWith('.json')) f,
          ];
          // Off the UI thread: with many areas this is megabytes of JSON.
          final paths = [for (final f in files) f.path];
          final (packs, damaged) = await compute(_readAll, paths);
          for (final path in damaged) {
            // Broken, or made for another app version: fetch it again.
            AppLogger.warning('Level pack $path dropped');
            await File(path).delete();
          }
          packs.sort((a, b) => a.firstLevel.compareTo(b.firstLevel));
          for (final p in packs) {
            if (p.firstLevel == LevelCatalog.count + 1) await _register(p);
          }
        } catch (e) {
          AppLogger.warning('Level packs not loaded: $e');
        }
      }();

  static (List<LevelPack>, List<String>) _readAll(List<String> paths) {
    final packs = <LevelPack>[], damaged = <String>[];
    for (final path in paths) {
      try {
        packs.add(LevelPack.parse(File(path).readAsStringSync()));
      } catch (_) {
        damaged.add(path);
      }
    }
    return (packs, damaged);
  }

  Future<void> _register(LevelPack pack) async {
    pack.register();
    _installed.add(pack);
    await _stages.openNewLevels();
  }

  /// Download what the player will need soon. Safe to call often (launch,
  /// every level clear); quietly gives up when offline.
  Future<void> sync() => _syncing ??= () async {
        try {
          await loadInstalled();
          await _sync();
        } catch (e) {
          AppLogger.warning('Level pack sync: $e');
        } finally {
          _syncing = null;
        }
      }();

  Future<void> _sync() async {
    final reached = await _stages.furthestReached();
    // Nothing to fetch yet: don't even ask the server.
    if (LevelCatalog.count + 1 > reached + _levelsAhead && _installed.isEmpty) {
      return;
    }
    final manifest = jsonDecode(utf8.decode(await _get('manifest.json')))
        as Map<String, dynamic>;
    final entries = (manifest['packs'] as List).cast<Map<String, dynamic>>()
      ..sort((a, b) =>
          (a['firstLevel'] as int).compareTo(b['firstLevel'] as int));
    final folder = await _folder();
    for (final e in entries) {
      if ((e['engine'] as int) > LevelPack.engineVersion) break;
      final id = e['id'] as String;
      final first = e['firstLevel'] as int;
      final have = _installed.where((p) => p.id == id).firstOrNull;
      if (have != null && have.version >= (e['version'] as int)) continue;
      if (have == null && first != LevelCatalog.count + 1) break;
      if (first > reached + _levelsAhead) break;

      final bytes = await _get(e['file'] as String);
      if (sha256.convert(bytes).toString() != e['sha256']) {
        throw FormatException('Level pack $id: checksum mismatch');
      }
      final source = utf8.decode(bytes);
      final pack = await compute(LevelPack.parse, source);
      if (pack.id != id || pack.firstLevel != first) {
        throw FormatException('Level pack $id is not what the manifest says');
      }
      // Prove the art decodes before the pack counts as installed.
      for (final png in pack.images.values) {
        (await _decode(png)).dispose();
      }
      final temp = File('${folder.path}/$id.part');
      await temp.writeAsString(source, flush: true);
      await temp.rename('${folder.path}/$id.json');
      // An update of an area already in use starts with the next launch.
      if (have == null) await _register(pack);
      AppLogger.success('Level pack $id v${pack.version} installed');
    }
  }

  Future<Uint8List> _get(String file) async {
    if (file.contains('..') || file.contains('//')) {
      throw FormatException('Bad pack file "$file"');
    }
    final response =
        await _client.get(Uri.parse('$_baseUrl/$file')).timeout(_timeout);
    if (response.statusCode != 200) {
      throw HttpException('HTTP ${response.statusCode} for $file');
    }
    if (response.bodyBytes.length > _maxBytes) {
      throw FormatException('$file is too big');
    }
    return response.bodyBytes;
  }

  static Future<ui.Image> _decode(List<int> png) async {
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(png));
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// Put the art of [level]'s area, and of the area after it, into Flame's
  /// image cache. The pre-game loader awaits this; the game calls it again on
  /// each level so the next area is always decoded before it is needed.
  Future<void> warmArt(int level) async {
    await loadInstalled();
    for (final pack in List.of(_installed)) {
      final last = pack.firstLevel + CampaignCatalog.levelsPerBiome - 1;
      if (last < level ||
          pack.firstLevel > level + CampaignCatalog.levelsPerBiome) {
        continue;
      }
      for (final e in pack.images.entries) {
        if (Flame.images.containsKey(e.key)) continue;
        final image = await _decode(e.value);
        if (Flame.images.containsKey(e.key)) {
          image.dispose();
        } else {
          Flame.images.add(e.key, image);
        }
      }
    }
  }
}
