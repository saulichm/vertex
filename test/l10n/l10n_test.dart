import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vertex/features/shared/error_messages.dart';
import 'package:vertex/l10n/src/app_localizations.dart';
import 'package:vertex/l10n/src/app_localizations_en.dart';
import 'package:vertex_math/vertex_math.dart';

Set<String> arbKeys(String path) {
  final map = jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;
  return map.keys.where((k) => !k.startsWith('@')).toSet();
}

/// One instance of every error type, including all `reason` branches.
List<MathError> allErrors() => const [
  IncompleteExpression(),
  UnexpectedToken(),
  UnexpectedToken(found: '+'),
  InvalidDefinition(reason: 'lhs'),
  InvalidDefinition(reason: 'param'),
  InvalidDefinition(reason: 'body'),
  DivisionByZero(),
  DomainError(fn: 'ln'),
  UndefinedError(fn: 'f', arg: 'x'),
  OverflowError(),
  UnknownName(name: 'q'),
  FunctionWithoutCall(name: 'f'),
  InvalidArgument(fn: 'nCr', reason: 'arity'),
  InvalidArgument(fn: 'nCr', reason: 'integer'),
  InvalidArgument(fn: 'nCr', reason: 'range'),
  InvalidArgument(fn: 'nCr', reason: 'nonzero'),
  InvalidArgument(fn: 'log', reason: 'base'),
  InvalidArgument(fn: 'nCr', reason: 'order'),
  InvalidArgument(fn: 'nCr', reason: 'other'),
  ReservedName(name: 'x'),
  RecursionTooDeep(),
  InputTooLong(),
];

void main() {
  group('l10n completeness', () {
    // The app is English only. A second language would again need the
    // key comparison and an entry in `CFBundleLocalizations`.
    test('English is the only language', () {
      expect(arbKeys('lib/l10n/app_en.arb'), isNotEmpty);
      expect(
        Directory('lib/l10n')
            .listSync()
            .whereType<File>()
            .map((file) => file.uri.pathSegments.last),
        ['app_en.arb'],
      );
      expect(AppLocalizations.supportedLocales.map((l) => l.languageCode), [
        'en',
      ]);
    });

    test('every error has a text', () {
      final locales = <AppLocalizations>[AppLocalizationsEn()];
      for (final l10n in locales) {
        for (final error in allErrors()) {
          expect(
            errorMessage(l10n, error),
            isNotEmpty,
            reason: '$error (${l10n.localeName})',
          );
        }
        // Non-constant type.
        expect(
          errorMessage(l10n, CircularDefinition(chain: ['f', 'g'])),
          isNotEmpty,
        );
      }
    });

    test('every builtin has a spoken label', () {
      expect(Builtins.all, isNotEmpty);
      for (final b in Builtins.all) {
        expect(b.speech, isNotEmpty, reason: b.id);
      }
    });
  });
}
