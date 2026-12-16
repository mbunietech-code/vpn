import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mvpn/models.dart';
import 'package:mvpn/services/tunnel/tunnel_engine.dart';
import 'package:mvpn/services/vpn_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Refuses the old link the way the real engines do.
class _Engine implements TunnelEngine {
  final used = <String>[];

  @override
  bool get isReal => true;
  @override
  Stream<EngineReport> get reports => const Stream.empty();
  @override
  Stream<EngineTraffic> get traffic => const Stream.empty();
  @override
  Future<void> start({
    required String subUrl,
    required String apiToken,
    required String apiBase,
    ProtocolPref pref = ProtocolPref.auto,
  }) async {
    used.add(subUrl);
    if (subUrl.endsWith('/old')) {
      throw StateError('Could not get the VPN config (HTTP 404)');
    }
  }

  @override
  Future<void> stop() async {}
  @override
  Future<bool> selectServer(String tag) async => true;
  @override
  void dispose() {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  VpnController controller(_Engine engine) => VpnController(engine: engine)
    ..autoReconnect = false
    ..setConnection(subUrl: 'https://x/sub/old', apiToken: 't', apiBase: 'https://x');

  test('a dead config link is replaced and tried once more', () async {
    final engine = _Engine();
    final vpn = controller(engine);
    vpn.onStaleLink = () async => vpn.setConnection(
        subUrl: 'https://x/sub/new', apiToken: 't', apiBase: 'https://x');

    await vpn.connect();

    expect(engine.used, ['https://x/sub/old', 'https://x/sub/new']);
    expect(vpn.error, isNull);
  });

  test('the same link again: the error shows, no loop', () async {
    final engine = _Engine();
    final vpn = controller(engine)..onStaleLink = () async {};

    await vpn.connect();

    expect(engine.used, ['https://x/sub/old']);
    expect(vpn.status, VpnStatus.error);
  });
}
