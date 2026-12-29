import 'dart:convert';
import 'dart:io';

import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';

final _holes = RegExp(r'\{\w+\}');

Map<String, String> _read(String code) =>
    (jsonDecode(File('assets/l10n/$code.json').readAsStringSync()) as Map).cast<String, String>();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final keys = (jsonDecode(File('tools/l10n/keys.json').readAsStringSync()) as Map).keys.cast<String>().toSet();

  for (final code in Tr.languages.keys.where((c) => c != 'en')) {
    test('$code has every text and keeps the {holes}', () {
      final texts = _read(code);
      expect(keys.difference(texts.keys.toSet()), isEmpty, reason: 'missing');
      expect(texts.keys.toSet().difference(keys), isEmpty, reason: 'no longer used');
      for (final e in texts.entries) {
        expect(e.value.trim(), isNotEmpty, reason: e.key);
        expect(_holes.allMatches(e.value).map((m) => m[0]).toSet(), _holes.allMatches(e.key).map((m) => m[0]).toSet(),
            reason: e.key);
        expect(e.value.contains('\u2014'), isFalse, reason: 'em dash: ${e.key}');
      }
    });
  }

  test('Turkish capitals', () async {
    await Tr.load('tr');
    expect('Giriş yap, Daily Run'.caps, 'GİRİŞ YAP, DAILY RUN');
    await Tr.load('en');
    expect('Sign in'.caps, 'SIGN IN');
  });

  test('Arabic keeps signs, prices and progress in reading order', () async {
    await Tr.load('ar');
    expect('+{n} CR'.trf({'n': 8}), '+8 CR', reason: 'nothing Arabic in it, nothing to mark');
    final withArabic = Tr.of('Level {level}');
    expect(withArabic.startsWith('\u2067') && withArabic.contains('\u2066{level}\u2069'), isTrue);
    await Tr.load('en');
  });

  test('all-capitals labels stay in capitals', () {
    for (final code in ['de', 'es', 'pt', 'id', 'tr', 'vi', 'ru']) {
      for (final e in _read(code).entries) {
        final key = e.key.replaceAll(_holes, '');
        if (RegExp('[A-Za-z]').allMatches(key).length < 3 || key != key.toUpperCase()) continue;
        final value = e.value.replaceAll(_holes, '');
        expect(value, value.toUpperCase(), reason: '$code: ${e.key}');
      }
    }
  });

  test('falls back to English, fills holes, follows the device', () async {
    expect('No such text'.tr, 'No such text');
    expect('Tier {n} of {m}'.trf({'n': 3}), 'Tier 3 of {m}');
    expect(Tr.deviceLanguage(const [Locale('fr'), Locale('hi', 'IN')]), 'hi');
    expect(Tr.deviceLanguage(const [Locale('in')]), 'id');
    expect(Tr.deviceLanguage(const [Locale('ja')]), 'en');
  });
}
