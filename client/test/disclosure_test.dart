import 'package:flutter_test/flutter_test.dart';
import 'package:mvpn/services/app_state.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('nothing starts until the disclosure is accepted', () async {
    final state = AppState(requireDisclosure: true);
    await state.bootstrap();
    expect(state.gate, AuthGate.disclosure);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('mvpn_device_id'), isNull);
  });

  test('a yes is remembered and the app goes on', () async {
    final state = AppState(requireDisclosure: true);
    await state.bootstrap();
    await state.acceptDisclosure();
    expect(state.gate, AuthGate.needsAuth);

    final next = AppState(requireDisclosure: true);
    await next.bootstrap();
    expect(next.gate, AuthGate.needsAuth);
  });
}
