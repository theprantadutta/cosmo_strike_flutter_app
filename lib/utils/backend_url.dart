import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Where the backend lives, without a trailing slash. Release builds use the
/// live server, debug builds the one on the desk (`.env`).
///
/// `--dart-define=COSMO_API_URL=https://cosmostrike.pranta.dev` points a debug
/// build at another server: store captures need live data, and the iOS
/// simulator cannot run release builds.
abstract final class BackendUrl {
  static const String _override = String.fromEnvironment('COSMO_API_URL');
  static const String _live = 'https://cosmostrike.pranta.dev';

  static String get value {
    if (_override.isNotEmpty) return _override;
    return (kDebugMode ? dotenv.env['DEV_API_BACKEND_URL'] : null) ??
        dotenv.env['PROD_API_BACKEND_URL'] ??
        _live;
  }
}
