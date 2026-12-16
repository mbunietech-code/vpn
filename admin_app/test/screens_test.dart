import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mbunie_admin/api.dart';
import 'package:mbunie_admin/i18n.dart';
import 'package:mbunie_admin/screens/customer.dart';
import 'package:mbunie_admin/screens/customers.dart';
import 'package:mbunie_admin/screens/devices.dart';
import 'package:mbunie_admin/screens/home.dart';
import 'package:mbunie_admin/screens/login.dart';
import 'package:mbunie_admin/screens/payments.dart';
import 'package:mbunie_admin/theme.dart';

const _email = 'a.very.long.customer.address.for.layout@example-university.edu.cn';

const _sub = {
  'id': 1, 'plan': 'm3', 'status': 'active', 'expires_at': '2027-03-08T04:43:57Z',
  'max_devices': 3, 'devices': 2, 'online': true,
};
const _customer = {
  'id': 7, 'name': null, 'email': _email, 'phone': '+255711222333',
  'status': 'active', 'created_at': '2026-11-01T10:00:00Z', 'subscription': _sub,
};
const _device = {
  'id': 3, 'customer': {'id': 7, 'email': _email}, 'platform': 'android',
  'model': 'Samsung Galaxy A06 (SM-A065F) with a long name', 'app_version': '1.0.26',
  'protocol': 'vless-reality', 'state': 'online', 'last_seen_at': '2026-12-13T08:00:00Z',
  'last_error': 'Connected, but nothing gets through the tunnel: HTTP 504',
};
const _invoice = {
  'id': 9, 'customer': {'id': 7, 'email': _email}, 'plan': 'm3',
  'amount_cents': 6000, 'currency': 'cny', 'provider': 'manual',
  'method': 'Alipay', 'status': 'pending_review', 'has_proof': true,
  'user_note': 'Nimelipa', 'created_at': '2026-12-12T15:00:00Z',
};

Object _body(String path) {
  if (path.endsWith('/stats')) {
    return {
      'subscriptions': {'active': 33, 'expiring_3d': 4, 'suspended': 1},
      'payments': {
        'pending': 2,
        'revenue_this_month': {'cny': {'cents': 123400, 'count': 21}},
      },
      'online_now': {'customers': 26, 'devices': 35},
      'nodes': [
        {'name': 'Kuala Lumpur 1', 'status': 'online', 'last_health_at': '2026-12-13T08:32:23Z'},
      ],
    };
  }
  if (path.endsWith('/customers/7')) {
    return {
      'customer': _customer, 'subscriptions': [_sub],
      'devices': [_device], 'invoices': [_invoice],
    };
  }
  final row = path.endsWith('/customers')
      ? _customer
      : path.endsWith('/devices')
          ? _device
          : _invoice;
  return {'data': [row], 'meta': {'page': 1, 'last_page': 3, 'total': 60}};
}

Api _api() => Api(
    client: MockClient((r) async => http.Response(
        jsonEncode(_body(r.url.path)), 200,
        headers: {'content-type': 'application/json'})));

void main() {
  final screens = <String, Widget Function()>{
    'login': () => LoginScreen(api: _api(), onSignedIn: () {}),
    'home': () => HomeScreen(api: _api(), go: (_) {}, onSignedOut: () {}),
    'customers': () => CustomersScreen(api: _api()),
    'customer': () => CustomerScreen(api: _api(), id: 7, title: _email),
    'devices': () => DevicesScreen(api: _api()),
    'payments': () => PaymentsScreen(api: _api()),
  };

  // A small phone with large text: nothing may overflow.
  for (final entry in screens.entries) {
   for (final en in [false, true]) {
    testWidgets('${entry.key} fits a small phone (${en ? 'English' : 'Swahili'})',
        (tester) async {
      english.value = en;
      tester.view.physicalSize = const Size(720, 1500);
      tester.view.devicePixelRatio = 2;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
          MaterialApp(theme: adminTheme(), home: entry.value()));
      await tester.pumpAndSettle();

      final list = find.byType(ListView);
      if (list.evaluate().isNotEmpty) {
        await tester.drag(list.last, const Offset(0, -1500));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });
   }
  }

  test('texts follow the chosen language', () {
    english.value = false;
    expect(t('Watu', 'People'), 'Watu');
    english.value = true;
    expect(t('Watu', 'People'), 'People');
    english.value = false;
  });
}
