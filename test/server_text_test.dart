import 'dart:convert';

import 'package:cosmo_strike_flutter_app/l10n/server_text.dart';
import 'package:cosmo_strike_flutter_app/l10n/tr.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _Bundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(utf8.encode(jsonEncode({
        'Score {n} points in a single run': '{n} Punkte in einem Einsatz',
        'Rank {n}-{n2}': 'Rang {n} bis {n2}',
        'Daily Cup': 'Tagescup',
      })));
}

void main() {
  tearDown(() => Tr.load('en'));

  test('numbers become holes; ordinals and words keep theirs', () {
    expect(serverTemplate('Score 1,000 points in a single run'), 'Score {n} points in a single run');
    expect(serverTemplate('Stay in the fight for 120s in a single run'), 'Stay in the fight for {n}s in a single run');
    expect(serverTemplate('Rank 6-10'), 'Rank {n}-{n2}');
    expect(serverTemplate('Daily Cup: 22nd place'), 'Daily Cup: 22nd place');
    expect(serverTemplate('Rookie Pilot'), 'Rookie Pilot');
  });

  test('English is untouched', () => expect(serverText('Rank 6-10'), 'Rank 6-10'));

  test('puts the numbers back, and leaves unknown texts alone', () async {
    await Tr.load('de', bundle: _Bundle());
    expect(serverText('Score 1,000 points in a single run'), '1,000 Punkte in einem Einsatz');
    expect(serverText('Rank 6-10'), 'Rang 6 bis 10');
    expect(serverText('Daily Cup'), 'Tagescup');
    expect(serverText('Fly 2 sorties today'), 'Fly 2 sorties today');
  });
}
