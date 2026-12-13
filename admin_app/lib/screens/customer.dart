import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'devices.dart';
import 'payments.dart';

class CustomerScreen extends StatelessWidget {
  const CustomerScreen(
      {super.key, required this.api, required this.id, required this.title});

  final Api api;
  final int id;
  final String title;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
            title: Text(title,
                style: const TextStyle(fontSize: 17),
                overflow: TextOverflow.ellipsis)),
        body: Loader<Map<String, dynamic>>(
          load: () => api.get('customers/$id'),
          builder: (context, data, reload) {
            final c = data['customer'] as Map;
            final subs = data['subscriptions'] as List? ?? [];
            final devices = data['devices'] as List? ?? [];
            final invoices = data['invoices'] as List? ?? [];
            final blocked = c['status'] == 'suspended';

            return [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(children: [
                        Expanded(
                          child: Text((c['name'] ?? who(c)).toString(),
                              style: const TextStyle(
                                  fontSize: 20, fontWeight: FontWeight.w800)),
                        ),
                        Pill(blocked ? 'Amezuiwa' : 'Anaruhusiwa',
                            blocked ? kBad : kGood),
                      ]),
                      const SizedBox(height: 4),
                      SelectableText(
                          [c['email'], c['phone']]
                              .where((v) => v != null)
                              .join(' • '),
                          style: const TextStyle(color: kMuted)),
                      Text('Alijiunga ${when(c['created_at'])}',
                          style:
                              const TextStyle(color: kMuted, fontSize: 12)),
                      const SizedBox(height: 14),
                      if (blocked)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: kGood, foregroundColor: kInk),
                          icon: const Icon(Icons.check_circle_outline),
                          label: const Text('Mruhusu tena'),
                          onPressed: () => _status(context, 'active', reload),
                        )
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: kBad, foregroundColor: kInk),
                          icon: const Icon(Icons.block),
                          label: const Text('Mkate (zuia)'),
                          onPressed: () =>
                              _status(context, 'suspended', reload),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.card_giftcard),
                        label: const Text('Mpe mpango bila malipo'),
                        onPressed: () => _grant(context, reload),
                      ),
                    ],
                  ),
                ),
              ),
              const Section('Mipango'),
              if (subs.isEmpty)
                const Empty(Icons.inbox_outlined, 'Hana mpango wowote'),
              for (final s in subs) _sub(context, s as Map, reload),
              const Section('Vifaa'),
              if (devices.isEmpty)
                const Empty(Icons.phonelink_off, 'Hakuna kifaa'),
              for (final d in devices)
                DeviceCard(api: api, device: d as Map, reload: reload),
              const Section('Malipo'),
              if (invoices.isEmpty)
                const Empty(Icons.receipt_long_outlined, 'Hakuna malipo'),
              for (final i in invoices)
                InvoiceCard(api: api, invoice: i as Map, reload: reload),
            ];
          },
        ),
      );

  Future<void> _status(
      BuildContext context, String status, VoidCallback reload) async {
    final block = status == 'suspended';
    final yes = await confirm(context,
        title: block ? 'Mkate mtu huyu?' : 'Mruhusu tena?',
        body: block
            ? '$title\n\nVPN yake inakatika ndani ya sekunde chache na anatolewa kwenye app. Unaweza kumruhusu tena baadaye.'
            : '$title\n\nMipango yake yenye muda itaanza kufanya kazi tena.',
        action: block ? 'Mkate' : 'Mruhusu',
        danger: block);
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('customers/$id/status', {'status': status}),
        block ? 'Amekatwa' : 'Ameruhusiwa');
    reload();
  }

  Widget _sub(BuildContext context, Map s, VoidCallback reload) {
    final suspended = s['status'] == 'suspended';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('${s['plan']}'.toUpperCase(),
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const Spacer(),
            statusPill('${s['status']}'),
          ]),
          const SizedBox(height: 4),
          Text(
              'Inaisha ${when(s['expires_at'])}\nVifaa ${s['devices']} kati ya ${s['max_devices']}',
              style: const TextStyle(color: kMuted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.more_time),
              label: const Text('Ongeza siku'),
              onPressed: () => _extend(context, s, reload),
            ),
            OutlinedButton.icon(
              icon: Icon(suspended ? Icons.play_arrow : Icons.pause),
              label: Text(suspended ? 'Ruhusu' : 'Simamisha'),
              onPressed: () async {
                final yes = await confirm(context,
                    title: suspended ? 'Ruhusu mpango?' : 'Simamisha mpango?',
                    body: suspended
                        ? 'VPN itarudi kama bado una muda.'
                        : 'VPN ya mpango huu inakatika sasa.',
                    action: suspended ? 'Ruhusu' : 'Simamisha',
                    danger: !suspended);
                if (!yes || !context.mounted) return;
                await run(
                    context,
                    () => api.post(
                        'subscriptions/${s['id']}/${suspended ? 'restore' : 'suspend'}'),
                    suspended ? 'Umeruhusiwa' : 'Umesimamishwa');
                reload();
              },
            ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _extend(
      BuildContext context, Map s, VoidCallback reload) async {
    final days = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: kPanel,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Text('Ongeza siku ngapi?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          for (final d in [1, 3, 7, 30, 90])
            ListTile(
                title: Text('Siku $d', textAlign: TextAlign.center),
                onTap: () => Navigator.pop(c, d)),
        ]),
      ),
    );
    if (days == null || !context.mounted) return;
    final yes = await confirm(context,
        title: 'Ongeza siku $days?',
        body: 'Mpango ${s['plan']} wa $title.',
        action: 'Ongeza');
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('subscriptions/${s['id']}/extend', {'days': days}),
        'Siku $days zimeongezwa');
    reload();
  }

  Future<void> _grant(BuildContext context, VoidCallback reload) async {
    final List plans;
    try {
      plans = (await api.get('plans'))['data'] as List;
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$e')));
      }
      return;
    }
    if (!context.mounted) return;
    final plan = await showModalBottomSheet<Map>(
      context: context,
      backgroundColor: kPanel,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final p in plans.where((p) => p['is_active'] == true))
            ListTile(
              title: Text('${p['name']} (${p['code']})'),
              subtitle:
                  Text('Siku ${p['days']} • vifaa ${p['max_devices']}'),
              onTap: () => Navigator.pop(c, p as Map),
            ),
        ]),
      ),
    );
    if (plan == null || !context.mounted) return;
    final yes = await confirm(context,
        title: 'Mpe ${plan['name']} bure?',
        body: '$title atapata siku ${plan['days']} bila kulipa.',
        action: 'Mpe');
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('customers/$id/grant', {'plan_code': plan['code']}),
        'Amepewa mpango');
    reload();
  }
}
