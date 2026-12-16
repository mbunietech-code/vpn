import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mbunie_admin/notify.dart';
import 'package:mbunie_admin/updater.dart';

Map<String, dynamic> _stats(int pending, String node) => {
      'payments': {'pending': pending},
      'nodes': [
        {'name': 'KL1', 'status': node},
      ],
    };

void main() {
  test('each thing is announced once, and again when it grows', () {
    final seen = <String, String>{};
    expect(noticesFor(_stats(0, 'online'), null, seen), isEmpty);
    expect(noticesFor(_stats(2, 'online'), null, seen).map((n) => n.id), [1]);
    expect(noticesFor(_stats(2, 'online'), null, seen), isEmpty);
    expect(noticesFor(_stats(3, 'offline'), null, seen).map((n) => n.id), [1, 2]);
    expect(noticesFor(_stats(1, 'offline'), null, seen), isEmpty);
    final release = {'build': appBuild + 1, 'version': '9.9'};
    expect(noticesFor(_stats(1, 'online'), release, seen).map((n) => n.id), [3]);
    expect(noticesFor(_stats(1, 'online'), release, seen), isEmpty);
  });

  test('appBuild matches pubspec', () {
    final version = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((l) => l.startsWith('version:'));
    expect(version.split('+').last.trim(), '$appBuild');
  });
}
