import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:workmanager/workmanager.dart';

import 'api.dart';
import 'i18n.dart';
import 'updater.dart';

const _task = 'mbunie-admin-check';
const _store = FlutterSecureStorage();
final _plugin = FlutterLocalNotificationsPlugin();

class Notice {
  const Notice(this.id, this.title, this.body);
  final int id;
  final String title;
  final String body;
}

/// What is worth telling the admin, compared with what was told before.
/// [seen] is updated, so each thing is announced once.
List<Notice> noticesFor(
    Map<String, dynamic> stats, Map<String, dynamic>? release, Map<String, String> seen) {
  final notices = <Notice>[];

  final pending =
      (((stats['payments'] as Map?)?['pending']) as num?)?.toInt() ?? 0;
  if (pending > (int.tryParse(seen['pending'] ?? '') ?? 0)) {
    notices.add(Notice(
        1,
        t('Malipo yanasubiri', 'Payments waiting'),
        t('Malipo $pending yanasubiri uyakague.',
            '$pending payments are waiting for you.')));
  }
  seen['pending'] = '$pending';

  final down = [
    for (final n in (stats['nodes'] as List? ?? []))
      if ((n as Map)['status'] != 'online') '${n['name']}',
  ].join(', ');
  if (down.isNotEmpty && down != seen['down']) {
    notices.add(Notice(2, t('Server ina shida', 'Server problem'),
        t('Haiko online: $down', 'Not online: $down')));
  }
  seen['down'] = down;

  if (release != null && '${release['build']}' != seen['build']) {
    notices.add(Notice(
        3,
        t('Toleo jipya la Mbunie Admin', 'New Mbunie Admin version'),
        t('Fungua app kusakinisha ${release['version']}.',
            'Open the app to install ${release['version']}.')));
    seen['build'] = '${release['build']}';
  }

  return notices;
}

Future<void> _init() => _plugin.initialize(
    settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher')));

/// Asks the server and shows what changed. Silent when signed out.
Future<void> checkNow(Api api) async {
  if (!api.signedIn) return;
  final stats = await api.get('stats');
  Map<String, dynamic>? release;
  try {
    release = await newerRelease(api);
  } catch (_) {}
  final seen = <String, String>{
    for (final k in ['pending', 'down', 'build'])
      k: await _store.read(key: 'seen_$k') ?? '',
  };
  final notices = noticesFor(stats, release, seen);
  for (final e in seen.entries) {
    await _store.write(key: 'seen_${e.key}', value: e.value);
  }
  if (notices.isEmpty) return;
  await _init();
  for (final n in notices) {
    await _plugin.show(
        id: n.id,
        title: n.title,
        body: n.body,
        notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('admin', 'Mbunie Admin',
                importance: Importance.high, priority: Priority.high)));
  }
}

/// Runs about every 15 minutes, also with the app closed.
@pragma('vm:entry-point')
void backgroundCheck() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    try {
      await loadLanguage();
      final api = Api();
      await api.restore();
      await checkNow(api);
    } catch (_) {}
    return true;
  });
}

/// Call once signed in: asks to show notifications and schedules the check.
Future<void> startNotifications() async {
  await _init();
  await _plugin
      .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>()
      ?.requestNotificationsPermission();
  await Workmanager().initialize(backgroundCheck);
  await Workmanager().registerPeriodicTask(_task, _task,
      frequency: const Duration(minutes: 15),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
}

Future<void> stopNotifications() async {
  await Workmanager().cancelAll();
  for (final k in ['pending', 'down', 'build']) {
    await _store.delete(key: 'seen_$k');
  }
}
