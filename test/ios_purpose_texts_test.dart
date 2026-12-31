import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// iOS shows these texts when it asks for a permission, and Apple checks that
/// they exist when a build is uploaded.
void main() {
  final plist = File('ios/Runner/Info.plist').readAsStringSync();
  final texts = {
    for (final match in RegExp(
      r'<key>(NS\w+UsageDescription)</key>\s*<string>([^<]*)</string>',
    ).allMatches(plist))
      match[1]!: match[2]!,
  };

  Map<String, String> translated(String language) => {
    for (final match
        in RegExp(r'"(NS\w+UsageDescription)" = "([^"]*)";').allMatches(
          File('ios/Runner/$language.lproj/InfoPlist.strings')
              .readAsStringSync(),
        ))
      match[1]!: match[2]!,
  };

  test('both location texts are present', () {
    // The second one is needed because of the libraries, see Info.plist.
    expect(
      texts.keys,
      containsAll([
        'NSLocationWhenInUseUsageDescription',
        'NSLocationAlwaysAndWhenInUseUsageDescription',
      ]),
    );
  });

  test('the English texts are the same as in Info.plist', () {
    expect(translated('en'), texts);
  });

  test('every text is translated into Japanese', () {
    final japanese = translated('ja');
    expect(japanese.keys.toSet(), texts.keys.toSet());
    expect(japanese.values, everyElement(isNotEmpty));
  });
}
