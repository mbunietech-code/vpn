import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key, required this.api});
  final Api api;

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  static const _filters = {
    'online': 'Online',
    'all': 'Vyote',
    'errors': 'Vyenye shida',
    'removed': 'Vilivyoondolewa',
  };

  final _list = GlobalKey<ReloadState<Map<String, dynamic>>>();
  String _filter = 'online';
  int _page = 1;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Vifaa')),
        body: Column(children: [
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final f in _filters.entries)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: ChoiceChip(
                      label: Text(f.value),
                      selected: _filter == f.key,
                      onSelected: (_) {
                        setState(() => _filter = f.key);
                        _page = 1;
                        _list.currentState?.reload();
                      },
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Loader<Map<String, dynamic>>(
              key: _list,
              load: () => widget.api
                  .get('devices', {'filter': _filter, 'page': '$_page'}),
              builder: (context, data, reload) {
                final devices = data['data'] as List? ?? [];

                return [
                  if (devices.isEmpty)
                    const Empty(Icons.phonelink_off, 'Hakuna kifaa hapa'),
                  for (final d in devices)
                    DeviceCard(
                        api: widget.api,
                        device: d as Map,
                        reload: reload,
                        showOwner: true),
                  Pages(
                      page: _page,
                      meta: data['meta'] as Map?,
                      onTurn: (p) {
                        _page = p;
                        reload();
                      }),
                ];
              },
            ),
          ),
        ]),
      );
}

class DeviceCard extends StatelessWidget {
  const DeviceCard(
      {super.key,
      required this.api,
      required this.device,
      required this.reload,
      this.showOwner = false});

  final Api api;
  final Map device;
  final VoidCallback reload;
  final bool showOwner;

  @override
  Widget build(BuildContext context) {
    final removed = device['state'] == 'removed';
    final name = '${device['model'] ?? device['platform'] ?? 'Kifaa'}';

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 4, right: 12),
            child: Icon(
                switch ('${device['platform']}'.toLowerCase()) {
                  'android' => Icons.phone_android,
                  'ios' => Icons.phone_iphone,
                  _ => Icons.computer,
                },
                color: device['state'] == 'online' ? kGood : kMuted),
          ),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
              if (showOwner)
                Text(who(device['customer'] as Map?),
                    style: const TextStyle(color: kCyan)),
              Text(
                  '${device['protocol'] ?? '—'} • app ${device['app_version'] ?? '—'} • ${ago(device['last_seen_at'])}',
                  style: const TextStyle(color: kMuted, fontSize: 12)),
              if (device['last_error'] != null)
                Text('${device['last_error']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: kWarn, fontSize: 12)),
              const SizedBox(height: 6),
              statusPill('${device['state']}'),
            ]),
          ),
          IconButton(
            tooltip: removed ? 'Kiruhusu' : 'Kiondoe',
            icon: Icon(removed ? Icons.undo : Icons.person_remove_alt_1,
                color: removed ? kGood : kBad),
            onPressed: () => removed ? _allow(context) : _remove(context),
          ),
        ]),
      ),
    );
  }

  Future<void> _remove(BuildContext context) async {
    final yes = await confirm(context,
        title: 'Kiondoe kifaa hiki?',
        body:
            'Kinakatwa VPN. Mteja atatolewa kwenye vifaa vyake VYOTE na anatakiwa kuingia tena; kifaa hiki hakitaweza.',
        action: 'Kiondoe',
        danger: true);
    if (!yes || !context.mounted) return;
    await run(context, () => api.post('devices/${device['id']}/remove'),
        'Kifaa kimeondolewa');
    reload();
  }

  Future<void> _allow(BuildContext context) async {
    final yes = await confirm(context,
        title: 'Kiruhusu tena?',
        body: 'Kifaa hiki kitaweza kuingia tena.',
        action: 'Ruhusu');
    if (!yes || !context.mounted) return;
    await run(context, () => api.post('devices/${device['id']}/allow'),
        'Kifaa kimeruhusiwa');
    reload();
  }
}
