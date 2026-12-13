import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../api.dart';
import '../theme.dart';
import '../widgets.dart';
import '../i18n.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key, required this.api});
  final Api api;

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  static Map<String, String> get _filters => {
    'review': t('Yanasubiri', 'Waiting'),
    'paid': t('Yamelipwa', 'Paid'),
    'failed': t('Yamekataliwa', 'Rejected'),
    'all': t('Yote', 'All'),
  };

  final _list = GlobalKey<ReloadState<Map<String, dynamic>>>();
  String _status = 'review';
  int _page = 1;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('Malipo', 'Payments'))),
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
                      selected: _status == f.key,
                      onSelected: (_) {
                        setState(() => _status = f.key);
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
                  .get('invoices', {'status': _status, 'page': '$_page'}),
              builder: (context, data, reload) {
                final invoices = data['data'] as List? ?? [];

                return [
                  if (invoices.isEmpty)
                    Empty(
                        Icons.task_alt,
                        _status == 'review'
                            ? t('Hakuna malipo yanayosubiri', 'No payments waiting')
                            : t('Hakuna kitu hapa', 'Nothing here')),
                  for (final i in invoices)
                    InvoiceCard(
                        api: widget.api, invoice: i as Map, reload: reload),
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

class InvoiceCard extends StatelessWidget {
  const InvoiceCard(
      {super.key,
      required this.api,
      required this.invoice,
      required this.reload});

  final Api api;
  final Map invoice;
  final VoidCallback reload;

  @override
  Widget build(BuildContext context) {
    final open =
        invoice['status'] == 'pending' || invoice['status'] == 'pending_review';
    final hasProof = invoice['has_proof'] == true;
    final canApprove = open && (invoice['provider'] != 'manual' || hasProof);
    final note = invoice['user_note'] ?? invoice['review_note'];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(money(invoice),
                    style: const TextStyle(
                        fontSize: 20, fontWeight: FontWeight.w900)),
                Pill('${invoice['plan']}', kCyan),
                statusPill('${invoice['status']}'),
              ]),
          const SizedBox(height: 4),
          Text(who(invoice['customer'] as Map?)),
          Text(
              '${invoice['method'] ?? invoice['provider']} • ${when(invoice['created_at'])}',
              style: const TextStyle(color: kMuted, fontSize: 12)),
          if (note != null && '$note'.isNotEmpty)
            Text('$note', style: const TextStyle(color: kWarn, fontSize: 12)),
          if (hasProof || open) const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            if (hasProof)
              OutlinedButton.icon(
                icon: const Icon(Icons.image_outlined),
                label: const Text('Proof'),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) =>
                            ProofScreen(api: api, id: invoice['id'] as int))),
              ),
            if (canApprove)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: kGood, foregroundColor: kInk),
                icon: const Icon(Icons.check),
                label: Text(t('Ruhusu', 'Approve')),
                onPressed: () => _approve(context),
              ),
            if (open)
              OutlinedButton.icon(
                icon: const Icon(Icons.close, color: kBad),
                label: Text(t('Kataa', 'Reject'), style: TextStyle(color: kBad)),
                onPressed: () => _reject(context),
              ),
          ]),
        ]),
      ),
    );
  }

  Future<void> _approve(BuildContext context) async {
    final yes = await confirm(context,
        title: t('Ruhusu malipo haya?', 'Approve this payment?'),
        body:
            t('${money(invoice)} • ${invoice['plan']}\n${who(invoice['customer'] as Map?)}\n\nHakikisha umeona proof na pesa imeingia.', '${money(invoice)} • ${invoice['plan']}\n${who(invoice['customer'] as Map?)}\n\nMake sure you saw the proof and the money arrived.'),
        action: t('Ruhusu', 'Approve'));
    if (!yes || !context.mounted) return;
    await run(context, () => api.post('invoices/${invoice['id']}/approve'),
        t('Malipo yameruhusiwa, VPN imewashwa', 'Payment approved, VPN is on'));
    reload();
  }

  Future<void> _reject(BuildContext context) async {
    var text = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: kPanel,
        title: Text(t('Kataa malipo', 'Reject payment')),
        content: TextField(
          autofocus: true,
          maxLines: 2,
          maxLength: 300,
          onChanged: (v) => text = v,
          decoration: InputDecoration(labelText: t('Sababu', 'Reason')),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c), child: Text(t('Ghairi', 'Cancel'))),
          FilledButton(
              onPressed: () {
                if (text.trim().isNotEmpty) Navigator.pop(c, text.trim());
              },
              child: Text(t('Kataa', 'Reject'))),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;
    await run(
        context,
        () => api.post('invoices/${invoice['id']}/reject', {'reason': reason}),
        t('Malipo yamekataliwa', 'Payment rejected'));
    reload();
  }
}

class ProofScreen extends StatefulWidget {
  const ProofScreen({super.key, required this.api, required this.id});
  final Api api;
  final int id;

  @override
  State<ProofScreen> createState() => _ProofScreenState();
}

class _ProofScreenState extends State<ProofScreen> {
  late final Future<Uint8List> _image =
      widget.api.bytes('invoices/${widget.id}/proof');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('Proof ya malipo', 'Payment proof'))),
        body: FutureBuilder<Uint8List>(
          future: _image,
          builder: (context, snap) {
            if (snap.hasError) {
              return Empty(Icons.broken_image_outlined, '${snap.error}');
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            return InteractiveViewer(
                maxScale: 6, child: Center(child: Image.memory(snap.data!)));
          },
        ),
      );
}
