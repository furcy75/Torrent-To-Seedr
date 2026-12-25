import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:safetorrent/app_version.dart';
import 'package:safetorrent/l10n/app_l10n.dart';
import 'package:safetorrent/services/release_parser.dart';
import 'package:safetorrent/services/update_service.dart';

class UpdateDialog extends StatefulWidget {
  const UpdateDialog({
    super.key,
    required this.info,
    this.updateService,
  });

  final AppUpdateInfo info;
  final UpdateService? updateService;

  static Future<void> show(
    BuildContext context, {
    required AppUpdateInfo info,
    UpdateService? updateService,
  }) {
    return showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (_) => UpdateDialog(info: info, updateService: updateService),
    );
  }

  @override
  State<UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<UpdateDialog> {
  late final UpdateService _service = widget.updateService ?? UpdateService();
  bool _busy = false;
  double _progress = 0;
  String? _error;

  @override
  void dispose() {
    if (widget.updateService == null) {
      _service.close();
    }
    super.dispose();
  }

  Future<void> _startUpdate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _error = null;
    });
    try {
      final launchedInstaller = await _service.applyUpdate(
        widget.info,
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      if (launchedInstaller) {
        // Exit immediately so the silent Inno Setup installer can replace
        // safetorrent.exe cleanly and relaunch the updated app.
        exit(0);
      }
      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = '$e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final info = widget.info;
    final pct = (_progress * 100).round().clamp(0, 100);

    void confirmPrimary() {
      if (!_busy) _startUpdate();
    }

    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter): confirmPrimary,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): confirmPrimary,
        const SingleActivator(LogicalKeyboardKey.space): confirmPrimary,
      },
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          backgroundColor: const Color(0xFF111C33),
          title: Row(
            children: [
              const Icon(Icons.system_update_alt, color: Color(0xFF22C55E), size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t('update_available_title', {'version': info.latestVersion}),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.t('update_available_body', {
                    'current': kAppVersion,
                    'latest': info.latestVersion,
                  }),
                ),
                if (info.assetName != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    '📦 ${info.assetName}'
                    '${info.sizeBytes > 0 ? ' (${ReleaseParser.formatSize(info.sizeBytes)})' : ''}',
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                  ),
                ],
                if (info.notes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 180),
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0B1120),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF1E293B)),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        info.notes,
                        style: const TextStyle(fontSize: 12, color: Color(0xFFCBD5E1)),
                      ),
                    ),
                  ),
                ],
                if (_busy) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: _progress > 0 ? _progress : null,
                    minHeight: 6,
                    color: const Color(0xFF22C55E),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.t('update_downloading', {'pct': '$pct'}),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFFFCA5A5)),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: Text(l10n.t('donate_later')),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)),
              onPressed: _busy ? null : _startUpdate,
              icon: Icon(
                info.canAutoInstall ? Icons.autorenew : Icons.download,
                size: 18,
              ),
              label: Text(
                info.canAutoInstall
                    ? l10n.t('update_install_restart')
                    : l10n.t('update_download_btn'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
