import 'tr.dart';

/// Whole numbers, "1,000" included. Ordinals ("2nd") and digits inside a word
/// stay part of the text.
final _number = RegExp(r'(?<!\w)\d+(?:[.,]\d+)*(?!\d|(?:st|nd|rd|th)\b)');

/// The template [serverText] looks up: "Score 1,000 points" becomes
/// "Score {n} points", further numbers become {n2}, {n3}...
String serverTemplate(String english) {
  var i = 0;
  return english.replaceAllMapped(_number, (_) => ++i == 1 ? '{n}' : '{n$i}');
}

/// A finished English sentence that comes from the backend or the local
/// directive list ("Destroy 15 hostiles today") in the player's language.
/// Without a translation it is returned unchanged.
String serverText(String english) {
  if (Tr.language == 'en') return english;
  final exact = Tr.of(english);
  if (exact != english) return exact;
  var i = 0;
  return serverTemplate(english).trf({
    for (final m in _number.allMatches(english)) ++i == 1 ? 'n' : 'n$i': m[0],
  });
}
