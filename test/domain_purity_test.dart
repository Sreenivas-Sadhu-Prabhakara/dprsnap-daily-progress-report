import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the three promises the code makes that a reader cannot check by
/// reading one file: the domain runs without a device, nothing reaches the
/// network, and not one glyph is fetched from outside.
void main() {
  final domain = Directory('lib/domain');

  Iterable<File> dartFiles(Directory dir) => dir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'));

  test('the domain directory holds the rules', () {
    expect(domain.existsSync(), isTrue);
    expect(dartFiles(domain).length, greaterThanOrEqualTo(6));
  });

  test('no file in lib/domain imports Flutter or anything platform-bound', () {
    const banned = <String>[
      'package:flutter/',
      'package:flutter_test/',
      'dart:ui',
      'dart:io',
      'package:shared_preferences/',
      'package:image_picker/',
      'package:geolocator/',
      'package:share_plus/',
    ];

    final offences = <String>[];
    for (final file in dartFiles(domain)) {
      for (final line in file.readAsStringSync().split('\n')) {
        final trimmed = line.trim();
        if (!trimmed.startsWith('import ') && !trimmed.startsWith('export ')) {
          continue;
        }
        for (final needle in banned) {
          if (trimmed.contains(needle)) offences.add('${file.path}: $trimmed');
        }
      }
    }
    expect(offences, isEmpty);
  });

  test('no file anywhere in lib makes a network call', () {
    // There is no backend, no weather service, no map service and no location
    // lookup. Weather is typed in; a position comes from the device sensor.
    const banned = <String>[
      'package:http/',
      'dart:html',
      'HttpClient',
      'Socket.connect',
      'WebSocket',
      'openweather',
      'googleapis',
      'maps.google',
      'api.',
    ];

    final offences = <String>[];
    for (final file in dartFiles(Directory('lib'))) {
      final source = file.readAsStringSync();
      for (final needle in banned) {
        if (source.contains(needle)) offences.add('${file.path}: $needle');
      }
    }
    expect(
      offences,
      isEmpty,
      reason: 'the tool fetches nothing, including weather and maps',
    );
  });

  test('no quantity or coordinate is held in a double', () {
    // A binary float near a quantity a client reconciles against a challan is
    // the one mistake that cannot be seen in the output until it matters.
    final offences = <String>[];
    for (final file in dartFiles(domain)) {
      for (final line in file.readAsStringSync().split('\n')) {
        if (!RegExp(r'\bdouble\b').hasMatch(line)) continue;
        if (line.trimLeft().startsWith('///')) continue;
        if (line.trimLeft().startsWith('//')) continue;
        offences.add('${file.path}: ${line.trim()}');
      }
    }
    expect(offences, isEmpty);
  });

  test('every character the UI shows is one the bundled font draws', () {
    // Flutter's web engine silently downloads a fallback font from
    // fonts.gstatic.com for a glyph it decides the registered font cannot
    // draw. A sibling tool in this catalog measured that in a real browser:
    // the em dash, the middle dot and the curly apostrophe each triggered a
    // download even though the bundled Roboto declares them. Bundling the font
    // is therefore not enough, so the interface is written in ASCII and the
    // allow-list below is empty. Adding a character to it means proving in a
    // browser that it fetches nothing.
    const allowed = <int>{};
    expect(
      allowed,
      isEmpty,
      reason: 'if this list grows, the browser check must be re-run',
    );

    final offences = <String>[];
    for (final file in dartFiles(Directory('lib'))) {
      final source = file.readAsStringSync();
      for (final rune in source.runes) {
        if (rune < 0x80 || allowed.contains(rune)) continue;
        offences.add(
          '${file.path}: U+'
          '${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}',
        );
      }
      for (final m in RegExp(
        r'\\u\{?([0-9a-fA-F]{4,6})\}?',
      ).allMatches(source)) {
        final rune = int.parse(m.group(1)!, radix: 16);
        if (rune < 0x80 || allowed.contains(rune)) continue;
        offences.add('${file.path}: escaped U+${m.group(1)!.toUpperCase()}');
      }
    }
    expect(offences.toSet(), isEmpty);
  });

  test('the font is bundled with its licence, so none is downloaded', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('family: Roboto'));
    for (final weight in <String>['Regular', 'Medium', 'Bold']) {
      expect(pubspec, contains('fonts/Roboto-$weight.ttf'));
      expect(File('fonts/Roboto-$weight.ttf').existsSync(), isTrue);
    }
    expect(
      File('fonts/Roboto_LICENSE.txt').existsSync(),
      isTrue,
      reason: 'a bundled font ships with its licence',
    );
  });

  test('the dependencies are the five the README justifies', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final runtime = pubspec
        .split('dev_dependencies:')
        .first
        .split('dependencies:')
        .last;
    const expected = <String>[
      'crypto',
      'image_picker',
      'geolocator',
      'shared_preferences',
      'share_plus',
    ];
    final found = RegExp(r'^  ([a-z_]+):', multiLine: true)
        .allMatches(runtime)
        .map((m) => m.group(1)!)
        .where((name) => name != 'flutter')
        .toList();
    expect(found..sort(), (List<String>.of(expected)..sort()));
  });

  test('there is no PDF library, by design', () {
    // The browser renders the report to PDF from the print stylesheet. A PDF
    // package would be a second renderer to keep in step with the first.
    final pubspec = File('pubspec.yaml').readAsStringSync().toLowerCase();
    for (final needle in <String>['pdf:', 'printing:', 'syncfusion']) {
      expect(pubspec, isNot(contains(needle)));
    }
  });

  test('no platform folder is committed that this build does not use', () {
    // The app is built and verified for the web. Android and iOS projects are
    // generated on demand; carrying unbuilt ones would be dead weight that
    // nobody tests.
    for (final unused in <String>[
      'android',
      'ios',
      'macos',
      'linux',
      'windows',
    ]) {
      expect(Directory(unused).existsSync(), isFalse, reason: unused);
    }
    expect(Directory('web').existsSync(), isTrue);
  });
}
