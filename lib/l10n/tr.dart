import '../debug/demo_mode.dart';
import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher, TextDirection;

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/logger.dart';

/// The app's languages. The English text itself is the key:
/// `'Try again'.tr`, or `'Tier {n}'.trf({'n': tier})` when a value goes in.
///
/// * One JSON file per language in `assets/l10n/`, bundled, so it works offline.
///   A text without a translation shows in English.
/// * The shared Cs widgets (CsLabel, CsButton, CsChip...) translate what they
///   are given; a raw `Text` needs `.tr` where it is shown. Keep models,
///   storage, analytics and API values in English.
/// * Never cut a sentence into pieces: use one text with `{name}` holes.
class Tr {
  Tr._();

  /// Code -> the language's own name, as shown in Settings.
  static const languages = <String, String>{
    'en': 'English',
    'de': 'Deutsch',
    'es': 'Español',
    'pt': 'Português',
    'id': 'Bahasa Indonesia',
    'tr': 'Türkçe',
    'vi': 'Tiếng Việt',
    'ru': 'Русский',
    'hi': 'हिन्दी',
    'ar': 'العربية',
  };

  static const _prefKey = 'app_language';

  /// The language on screen.
  static String get language => _language;
  static String _language = 'en';

  /// What the player picked in Settings; null follows the device.
  static String? get choice => _choice;
  static String? _choice;

  static Map<String, String> _texts = const {};

  /// Letters that join up or stack: letter-spacing breaks them, and they need
  /// a taller line than the Latin type scale gives.
  static bool get joinedScript => _language == 'hi' || _language == 'ar';

  static final _joinedLetters = RegExp('[\u0600-\u06FF\u0900-\u097F]');
  static bool hasJoinedLetters(String text) => joinedScript && _joinedLetters.hasMatch(text);

  static Locale get locale => Locale(_language);
  static List<Locale> get locales => [for (final code in languages.keys) Locale(code)];

  /// Reads the saved choice and loads the matching file. Never throws: any
  /// failure leaves the app in English.
  static Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      _choice = languages.containsKey(saved) ? saved : null;
      await load(_choice ?? deviceLanguage(PlatformDispatcher.instance.locales));
    } catch (e) {
      AppLogger.warning('Language not loaded, staying in English: $e');
    }
  }

  /// Saves the player's choice (null = follow the device) and loads it. The
  /// caller repaints the app.
  static Future<void> choose(String? code) async {
    _choice = code;
    final prefs = await SharedPreferences.getInstance();
    if (code == null) {
      await prefs.remove(_prefKey);
    } else {
      await prefs.setString(_prefKey, code);
    }
    await load(code ?? deviceLanguage(PlatformDispatcher.instance.locales));
  }

  /// The player's first device language that we have, else English.
  static String deviceLanguage(List<Locale> locales) {
    for (final l in locales) {
      // Android still reports Indonesian under its old code on some versions.
      final code = l.languageCode == 'in' ? 'id' : l.languageCode;
      if (languages.containsKey(code)) return code;
    }
    return 'en';
  }

  static Future<void> load(String code, {AssetBundle? bundle}) async {
    if (code == 'en') {
      _texts = const {};
      _language = 'en';
      return;
    }
    final raw = await (bundle ?? rootBundle).loadString('assets/l10n/$code.json');
    final texts = (jsonDecode(raw) as Map<String, dynamic>).cast<String, String>();
    // The layout stays left to right, so each Arabic text is marked as its own
    // right-to-left piece; otherwise its full stop lands on the wrong side.
    _texts = code == 'ar' ? texts.map((k, v) => MapEntry(k, _markArabic(v))) : texts;
    if (DemoMode.shotTour) _english = texts.keys.toSet();
    _language = code;
  }

  static final _arabic = RegExp('[\u0600-\u06FF]');

  /// "+8", "-6%", "$4.99" and "3 / 10" read left to right inside Arabic too;
  /// unmarked, the sign (or the XP / CR behind it) jumps to the other end.
  static final _signed = RegExp(r'[+\-×$]*(?:\{\w+\}|\d[\d.,:]*)(?:\s?/\s?(?:\{\w+\}|\d[\d.,:]*))*[%×]?(?: (?:XP|CR)\b)?');

  static String _markArabic(String text) {
    if (!_arabic.hasMatch(text)) return text;
    final marked = text.replaceAllMapped(_signed, (m) => _ltr(m[0]!));
    return '\u2067$marked\u2069';
  }

  static String _ltr(String text) => '\u2066$text\u2069';

  /// For a sentence built from several styled pieces: the pieces have to
  /// follow each other from the right in Arabic.
  static TextDirection get sentenceDirection => _language == 'ar' ? TextDirection.rtl : TextDirection.ltr;

  static String of(String text) {
    if (DemoMode.shotTour) return _tourOf(text);
    return _texts[text] ?? text;
  }

  // Screenshot tour only: the language changes while a moment is on screen, so
  // a text already translated is traced back to its English and done again.
  static final Map<String, (String, Map<String, Object?>)> _madeFrom = {};
  static Set<String> _english = const {};

  static String _tourOf(String text) {
    final made = _madeFrom[text];
    if (made != null && !_english.contains(text)) return made.$1.trf(made.$2);
    final out = _texts[text] ?? text;
    if (out != text) _madeFrom[out] = (text, const {});
    return out;
  }
}

extension TrText on String {
  /// This English text in the player's language.
  String get tr => Tr.of(this);

  /// Capitals in the player's language, for text that is translated already.
  /// Turkish has its own: i -> İ. English names in it keep the plain I.
  String get caps {
    if (Tr.language != 'tr') return toUpperCase();
    return replaceAllMapped(_turkishI, (m) => m[1] != null ? m[0]! : 'İ').toUpperCase();
  }

  static final RegExp _turkishI = RegExp(
      '(Space Shooter Classic|Daily Run|Overdrive|Frontline|Sortie|Cruise|Blitz|Knife Edge)|i');

  /// Same, with values: `'Tier {n}'.trf({'n': 3})`. Values are not translated.
  String trf(Map<String, Object?> values) {
    final out = Tr.of(this).replaceAllMapped(_hole, (m) {
      if (!values.containsKey(m[1])) return m[0]!;
      final value = '${values[m[1]]}';
      return DemoMode.shotTour ? value.tr : value;
    });
    // A text that is only its value ("{n}" -> "10") would trace back to itself.
    if (DemoMode.shotTour && values.isNotEmpty && !values.values.any((v) => '$v' == out)) {
      Tr._madeFrom[out] = (this, values);
    }
    return out;
  }

  static final RegExp _hole = RegExp(r'\{(\w+)\}');
}
