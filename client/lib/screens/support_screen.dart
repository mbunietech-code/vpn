import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../l10n/app_text.dart';
import '../services/api_client.dart';
import '../services/mvpn_scope.dart';
import '../theme/mvpn_theme.dart';

const supportEmail = 'support@mbuniehub.com';

/// Live chat with support. The messages live in the MbunieHub inbox; while this
/// tab is open the app asks for new replies every few seconds.
class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, required this.active});

  /// Only the visible tab asks the server for replies.
  final bool active;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> with WidgetsBindingObserver {
  static const _every = Duration(seconds: 5);
  static const _maxPhotoBytes = 6 * 1024 * 1024;

  final _input = TextEditingController();
  final _photos = <int, Future<Uint8List>>{};
  List<Map<String, dynamic>> _messages = const [];
  Timer? _timer;
  bool _foreground = true;
  bool _loaded = false;
  bool _loading = false;
  bool _sending = false;
  String? _error;

  ApiClient get _api => MvpnScope.of(context).api;

  String get _platform => Platform.operatingSystem;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(SupportScreen old) {
    super.didUpdateWidget(old);
    if (old.active != widget.active) _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _foreground = s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
    _schedule();
  }

  void _schedule() {
    final wanted = widget.active && _foreground;
    if (!wanted) {
      _timer?.cancel();
      _timer = null;
    } else if (_timer == null) {
      _timer = Timer.periodic(_every, (_) => _load());
      scheduleMicrotask(_load);
    }
  }

  Future<void> _load() async {
    if (_loading || !mounted) return;
    _loading = true;
    try {
      final data = await _api.supportMessages(_platform, MvpnConfig.appVersion);
      if (!mounted) return;
      setState(() {
        _messages = [
          for (final m in (data['messages'] as List? ?? const []))
            Map<String, dynamic>.from(m as Map),
        ];
        _loaded = true;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _explain(e));
    } finally {
      _loading = false;
    }
  }

  String _explain(Object e) =>
      e is ApiException && e.status != 0 && e.status != 404 ? e.message : context.tt('help.offline');

  Future<void> _send({File? photo}) async {
    final text = _input.text.trim();
    if (_sending || (text.isEmpty && photo == null)) return;
    setState(() => _sending = true);
    try {
      await _api.supportSend(
        body: text,
        image: photo,
        platform: _platform,
        version: MvpnConfig.appVersion,
      );
      _input.clear();
      await _load();
    } catch (e) {
      // The text stays in the box so it can be sent again.
      if (mounted) setState(() => _error = _explain(e));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _pickPhoto() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = picked?.files.single.path;
    if (path == null || !mounted) return;
    if (await File(path).length() > _maxPhotoBytes) {
      if (mounted) setState(() => _error = context.tt('help.photoTooBig'));
      return;
    }
    await _send(photo: File(path));
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _input.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.mvpn;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Text(context.tt('help.title')),
        actions: [
          IconButton(
            tooltip: supportEmail,
            icon: const Icon(Icons.mail_outline_rounded),
            onPressed: () => launchUrl(Uri(scheme: 'mailto', path: supportEmail)),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(_error!, style: TextStyle(color: c.danger, fontSize: 13)),
            ),
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: !_loaded && _error == null
                          ? const CircularProgressIndicator()
                          : Text(
                              context.tt('help.empty'),
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.textHint, height: 1.4),
                            ),
                    ),
                  )
                // Newest at the bottom, and the list stays there on new messages.
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    itemCount: _messages.length,
                    itemBuilder: (_, i) => _bubble(_messages[_messages.length - 1 - i]),
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: context.tt('help.photo'),
                    icon: const Icon(Icons.image_outlined),
                    onPressed: _sending ? null : _pickPhoto,
                  ),
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: 4000,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: context.tt('help.hint'),
                        counterText: '',
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.tt('help.send'),
                    icon: _sending
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.send_rounded, color: c.brand),
                    onPressed: _sending ? null : _send,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> m) {
    final c = context.mvpn;
    final fromSupport = m['from_admin'] == true;
    final body = (m['body'] as String?) ?? '';
    final at = DateTime.tryParse('${m['created_at']}')?.toLocal();
    final id = (m['id'] as num).toInt();
    String two(int n) => n.toString().padLeft(2, '0');

    return Align(
      alignment: fromSupport ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 320),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: fromSupport ? c.surface : c.brand.withValues(alpha: 0.14),
          border: Border.all(color: c.border),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (m['has_file'] == true && m['type'] == 'image')
              FutureBuilder<Uint8List>(
                future: _photos[id] ??= _api.supportFile(id),
                builder: (_, snap) => snap.hasData
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(snap.data!, width: 240, fit: BoxFit.cover),
                      )
                    : const Padding(
                        padding: EdgeInsets.all(24),
                        child: Icon(Icons.image_outlined),
                      ),
              )
            else if (m['has_file'] == true)
              Text(context.tt('help.otherFile'), style: TextStyle(color: c.textHint)),
            if (body.isNotEmpty)
              SelectableText(body, style: TextStyle(color: c.textPrimary, height: 1.35)),
            if (at != null)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  '${two(at.day)}/${two(at.month)} ${two(at.hour)}:${two(at.minute)}',
                  style: TextStyle(color: c.textHint, fontSize: 11),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
