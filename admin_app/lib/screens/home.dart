import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';
import '../notify.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen(
      {super.key,
      required this.api,
      required this.go,
      required this.onSignedOut});

  final Api api;
  final ValueChanged<int> go;
  final VoidCallback onSignedOut;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Mbunie Admin'),
          actions: [
            const LangButton(),
            IconButton(
              tooltip: t('Toka', 'Sign out'),
              icon: const Icon(Icons.logout),
              onPressed: () async {
                if (await confirm(context,
                    title: t('Toka kwenye app?', 'Sign out of the app?'),
                    body: t('Utahitaji email na password kuingia tena.', 'You will need the email and password to sign in again.'),
                    action: t('Toka', 'Sign out'))) {
                  await stopNotifications();
                  await api.logout();
                  onSignedOut();
                }
              },
            ),
          ],
        ),
        body: Loader<Map<String, dynamic>>(
          load: () => api.get('stats'),
          builder: (context, data, reload) {
            final subs = data['subscriptions'] as Map? ?? {};
            final pay = data['payments'] as Map? ?? {};
            final online = data['online_now'] as Map? ?? {};
            final nodes = data['nodes'] as List? ?? [];
            // Free trials are zero-amount invoices: not revenue.
            final month = pay['revenue_this_month'];
            final revenue = month is Map
                ? (Map.of(month)..removeWhere((_, v) => ((v as Map)['cents'] ?? 0) == 0))
                : null;
            final pending = (pay['pending'] as num?) ?? 0;

            return [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF1D3FBF), Color(0xFF0E86C8)]),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t('Wako online sasa', 'Online now'),
                        style: TextStyle(color: Colors.white70)),
                    Text('${online['customers'] ?? 0}',
                        style: const TextStyle(
                            fontSize: 54,
                            height: 1.1,
                            fontWeight: FontWeight.w900)),
                    Text(t('watu • vifaa ${online['devices'] ?? 0}', 'people • ${online['devices'] ?? 0} devices'),
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                _Stat(t('Wanaotumia', 'Active'), '${subs['active'] ?? 0}', kGood,
                    () => go(1)),
                const SizedBox(width: 10),
                _Stat(t('Zinaisha siku 3', 'Ending in 3 days'), '${subs['expiring_3d'] ?? 0}', kWarn,
                    () => go(1)),
              ]),
              Row(children: [
                _Stat(t('Malipo yanasubiri', 'Payments waiting'), '$pending',
                    pending > 0 ? kBad : kMuted, () => go(3)),
                const SizedBox(width: 10),
                _Stat(t('Waliozuiwa', 'Blocked'), '${subs['suspended'] ?? 0}', kBad,
                    () => go(1)),
              ]),
              Section(t('Mapato ya mwezi huu', 'Revenue this month')),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: revenue != null && revenue.isNotEmpty
                      ? Column(children: [
                          for (final e in revenue.entries)
                            SizedBox(
                              width: double.infinity,
                              child: Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  children: [
                                    Text(
                                        money({
                                          'amount_cents': e.value['cents'],
                                          'currency': e.key
                                        }),
                                        style: const TextStyle(
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800)),
                                    Text(t('malipo ${e.value['count']}', '${e.value['count']} payments'),
                                        style: const TextStyle(color: kMuted)),
                                  ]),
                            ),
                        ])
                      : Text(t('Bado hakuna.', 'Nothing yet.'),
                          style: TextStyle(color: kMuted)),
                ),
              ),
              Section('Servers'),
              for (final n in nodes)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.dns_rounded,
                        color: n['status'] == 'online' ? kGood : kBad),
                    title: Text('${n['name']}'),
                    subtitle:
                        Text(t('Ripoti ya mwisho ${ago(n['last_health_at'])}', 'Last report ${ago(n['last_health_at'])}')),
                    trailing: Pill('${n['status']}',
                        n['status'] == 'online' ? kGood : kBad),
                  ),
                ),
            ];
          },
        ),
      );
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color, this.onTap);
  final String label;
  final String value;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                          color: color)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kMuted)),
                ],
              ),
            ),
          ),
        ),
      );
}
