import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Architecture Import Boundaries', () {
    List<File> dartFilesUnder(String dirPath) {
      final dir = Directory(dirPath);
      if (!dir.existsSync()) return const [];
      return dir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList();
    }

    test('core, domain, data, and application never import fluent_ui', () {
      final dirs = ['lib/core', 'lib/domain', 'lib/data', 'lib/application'];
      final violations = <String>[];
      for (final d in dirs) {
        for (final file in dartFilesUnder(d)) {
          final content = file.readAsStringSync();
          if (RegExp(r"^\s*import\s+'package:fluent_ui/", multiLine: true)
              .hasMatch(content)) {
            violations.add(file.path);
          }
        }
      }
      expect(violations, isEmpty, reason: 'fluent_ui leaked outside presentation/windows');
    });

    test('core, domain, application, and presentation never import dart:io', () {
      final dirs = [
        'lib/core',
        'lib/domain',
        'lib/application',
        'lib/presentation',
      ];
      final violations = <String>[];
      for (final d in dirs) {
        for (final file in dartFilesUnder(d)) {
          final content = file.readAsStringSync();
          if (RegExp(r"^\s*import\s+'dart:io'", multiLine: true)
              .hasMatch(content)) {
            violations.add(file.path);
          }
        }
      }
      expect(violations, isEmpty, reason: 'dart:io must be isolated inside lib/data');
    });

    test('no file imports flutter/material.dart unaliased alongside fluent_ui', () {
      final violations = <String>[];
      for (final file in dartFilesUnder('lib')) {
        final content = file.readAsStringSync();
        final hasFluent = content.contains("package:fluent_ui/fluent_ui.dart");
        final hasUnaliasedMaterial = RegExp(
          r"^\s*import\s+'package:flutter/material\.dart'\s*;",
          multiLine: true,
        ).hasMatch(content);
        if (hasFluent && hasUnaliasedMaterial) {
          violations.add(file.path);
        }
      }
      expect(violations, isEmpty);
    });
  });
}
