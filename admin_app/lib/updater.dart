import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'api.dart';

/// The build number of this app; keep equal to the "+N" in pubspec.yaml.
const appBuild = 4;

const _channel = MethodChannel('mbunie/update');

class Update {
  Update(this.version, this.build, this.file);
  final String version;
  final int build;
  final File file;
}

/// The newer build on the server, or null.
Future<Map<String, dynamic>?> newerRelease(Api api) async {
  final r = await api.get('app');
  return ((r['build'] as num?) ?? 0) > appBuild ? r : null;
}

/// Downloads a newer version, checked against the server's hash. Null when
/// this one is the newest.
Future<Update?> downloadUpdate(Api api) async {
  final r = await newerRelease(api);
  if (r == null) return null;
  final build = (r['build'] as num).toInt();
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  final file = File('${dir.path}/mbunie-admin-$build.apk');
  final wanted = '${r['sha256']}'.toLowerCase();

  if (!file.existsSync() ||
      '${sha256.convert(await file.readAsBytes())}' != wanted) {
    if (dir.existsSync()) await dir.delete(recursive: true);
    final bytes =
        await api.bytes('app/apk', timeout: const Duration(minutes: 5));
    if ('${sha256.convert(bytes)}' != wanted) return null;
    await dir.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }
  return Update('${r['version']}', build, file);
}

/// Opens Android's installer. False when the phone first has to allow this
/// app to install updates (its settings page is opened).
Future<bool> installUpdate(Update update) async =>
    await _channel.invokeMethod<bool>('install', update.file.path) ?? false;
