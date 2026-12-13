import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'devices.dart';
import 'payments.dart';
import '../i18n.dart';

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
                        Pill(blocked ? t('Amezuiwa', 'Blocked') : t('Anaruhusiwa', 'Allowed'),
                            blocked ? kBad : kGood),
                      ]),
                      const SizedBox(height: 4),
                      SelectableText(
                          [c['email'], c['phone']]
                              .where((v) => v != null)
                              .join(' • '),
                          style: const TextStyle(color: kMuted)),
                      Text(t('Alijiunga ${when(c['created_at'])}', 'Joined ${when(c['created_at'])}'),
                          style:
                              const TextStyle(color: kMuted, fontSize: 12)),
                      const SizedBox(height: 14),
                      if (blocked)
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: kGood, foregroundColor: kInk),
                          icon: const Icon(Icons.check_circle_outline),
                          label: Text(t('Mruhusu tena', 'Allow again')),
                          onPressed: () => _status(context, 'active', reload),
                        )
                      else
                        FilledButton.icon(
                          style: FilledButton.styleFrom(
                              backgroundColor: kBad, foregroundColor: kInk),
                          icon: const Icon(Icons.block),
                          label: Text(t('Mkate (zuia)', 'Block')),
                          onPressed: () =>
                              _status(context, 'suspended', reload),
                        ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.card_giftcard),
                        label: Text(t('Mpe mpango bila malipo', 'Give a free plan')),
                        onPressed: () => _grant(context, reload),
                      ),
                    ],
                  ),
                ),
              ),
              Section(t('Mipango', 'Plans')),
              if (subs.isEmpty)
                Empty(Icons.inbox_outlined, t('Hana mpango wowote', 'No plan at all')),
              for (final s in subs) _sub(context, s as Map, reload),
              Section(t('Vifaa', 'Devices')),
              if (devices.isEmpty)
                Empty(Icons.phonelink_off, t('Hakuna kifaa', 'No device')),
              for (final d in devices)
                DeviceCard(api: api, device: d as Map, reload: reload),
              Section(t('Malipo', 'Payments')),
              if (invoices.isEmpty)
                Empty(Icons.receipt_long_outlined, t('Hakuna malipo', 'No payments')),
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
        title: block ? t('Mkate mtu huyu?', 'Block this person?') : t('Mruhusu tena?', 'Allow again?'),
        body: block
            ? t('$title\n\nVPN yake inakatika ndani ya sekunde chache na anatolewa kwenye app. Unaweza kumruhusu tena baadaye.', '$title\n\nTheir VPN stops within seconds and they are signed out of the app. You can allow them again later.')
            : t('$title\n\nMipango yake yenye muda itaanza kufanya kazi tena.', '$title\n\nPlans that still have time start working again.'),
        action: block ? t('Mkate', 'Block') : t('Mruhusu', 'Allow'),
        danger: block);
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('customers/$id/status', {'status': status}),
        block ? t('Amekatwa', 'Blocked') : t('Ameruhusiwa', 'Allowed'));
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
              t('Inaisha ${when(s['expires_at'])}\nVifaa ${s['devices']} kati ya ${s['max_devices']}', 'Ends ${when(s['expires_at'])}\n${s['devices']} of ${s['max_devices']} devices'),
              style: const TextStyle(color: kMuted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.more_time),
              label: Text(t('Ongeza siku', 'Add days')),
              onPressed: () => _extend(context, s, reload),
            ),
            OutlinedButton.icon(
              icon: Icon(suspended ? Icons.play_arrow : Icons.pause),
              label: Text(suspended ? t('Ruhusu', 'Allow') : t('Simamisha', 'Pause')),
              onPressed: () async {
                final yes = await confirm(context,
                    title: suspended ? t('Ruhusu mpango?', 'Allow this plan?') : t('Simamisha mpango?', 'Pause this plan?'),
                    body: suspended
                        ? t('VPN itarudi kama bado una muda.', 'The VPN comes back if there is time left.')
                        : t('VPN ya mpango huu inakatika sasa.', 'The VPN of this plan stops now.'),
                    action: suspended ? t('Ruhusu', 'Allow') : t('Simamisha', 'Pause'),
                    danger: !suspended);
                if (!yes || !context.mounted) return;
                await run(
                    context,
                    () => api.post(
                        'subscriptions/${s['id']}/${suspended ? 'restore' : 'suspend'}'),
                    suspended ? t('Umeruhusiwa', 'Allowed') : t('Umesimamishwa', 'Paused'));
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
          Text(t('Ongeza siku ngapi?', 'Add how many days?'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          for (final d in [1, 3, 7, 30, 90])
            ListTile(
                title: Text(t('Siku $d', '$d days'), textAlign: TextAlign.center),
                onTap: () => Navigator.pop(c, d)),
        ]),
      ),
    );
    if (days == null || !context.mounted) return;
    final yes = await confirm(context,
        title: t('Ongeza siku $days?', 'Add $days days?'),
        body: t('Mpango ${s['plan']} wa $title.', 'Plan ${s['plan']} of $title.'),
        action: t('Ongeza', 'Add'));
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('subscriptions/${s['id']}/extend', {'days': days}),
        t('Siku $days zimeongezwa', '$days days added'));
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
                  Text(t('Siku ${p['days']} • vifaa ${p['max_devices']}', '${p['days']} days • ${p['max_devices']} devices')),
              onTap: () => Navigator.pop(c, p as Map),
            ),
        ]),
      ),
    );
    if (plan == null || !context.mounted) return;
    final yes = await confirm(context,
        title: t('Mpe ${plan['name']} bure?', 'Give ${plan['name']} for free?'),
        body: t('$title atapata siku ${plan['days']} bila kulipa.', '$title gets ${plan['days']} days without paying.'),
        action: t('Mpe', 'Give'));
    if (!yes || !context.mounted) return;
    await run(
        context,
        () => api.post('customers/$id/grant', {'plan_code': plan['code']}),
        t('Amepewa mpango', 'Plan given'));
    reload();
  }
}
