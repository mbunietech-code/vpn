import 'dart:async';

import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import 'customer.dart';
import '../i18n.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key, required this.api});
  final Api api;

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _list = GlobalKey<ReloadState<Map<String, dynamic>>>();
  Timer? _typing;
  String _query = '';
  int _page = 1;

  void _search(String value) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 450), () {
      _query = value.trim();
      _page = 1;
      _list.currentState?.reload();
    });
  }

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('Watu', 'People'))),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: TextField(
              onChanged: _search,
              autocorrect: false,
              decoration: InputDecoration(
                  hintText: t('Tafuta kwa email, simu au jina', 'Search by email, phone or name'),
                  prefixIcon: Icon(Icons.search)),
            ),
          ),
          Expanded(
            child: Loader<Map<String, dynamic>>(
              key: _list,
              load: () => widget.api
                  .get('customers', {'q': _query, 'page': '$_page'}),
              builder: (context, data, reload) {
                final people = data['data'] as List? ?? [];

                return [
                  if (people.isEmpty)
                    Empty(Icons.person_search, t('Hakuna mtu aliyepatikana', 'Nobody found')),
                  for (final p in people) _tile(context, p as Map, reload),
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

  Widget _tile(BuildContext context, Map p, VoidCallback reload) {
    final sub = p['subscription'] as Map?;
    final blocked = p['status'] == 'suspended';
    final label = who(p);

    return Card(
      child: ListTile(
        onTap: () async {
          await Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => CustomerScreen(
                      api: widget.api, id: p['id'] as int, title: label)));
          reload();
        },
        leading: CircleAvatar(
          backgroundColor: (blocked ? kBad : kBlue).withValues(alpha: .2),
          child: Text(label.isEmpty ? '?' : label[0].toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(sub == null
            ? t('Hana mpango', 'No plan')
            : t('${sub['plan']} • hadi ${when(sub['expires_at'])}', '${sub['plan']} • until ${when(sub['expires_at'])}')),
        trailing: blocked
            ? statusPill('suspended')
            : sub == null
                ? null
                : statusPill('${sub['status']}'),
      ),
    );
  }
}
