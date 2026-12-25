import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:safetorrent/l10n/app_l10n.dart';
import 'package:safetorrent/models/seedr_models.dart';
import 'package:safetorrent/services/local_storage.dart';
import 'package:safetorrent/services/release_parser.dart';
import 'package:safetorrent/services/seedr_service.dart';
import 'package:safetorrent/services/video_preview_service.dart';
import 'package:safetorrent/ui/sandbox_dialog.dart';
import 'package:url_launcher/url_launcher.dart';

class SeedrScreen extends StatefulWidget {
  const SeedrScreen({
    super.key,
    required this.storage,
    required this.refreshSignal,
    required this.onSessionChanged,
    this.onTransferStarted,
    this.onTransfersObserved,
    this.onTransferCancelled,
  });

  final LocalStorageService storage;
  final int refreshSignal;
  final VoidCallback onSessionChanged;
  final ValueChanged<String>? onTransferStarted;
  final void Function(String accountId, Set<String> transferIds, int rootItemCount)?
      onTransfersObserved;
  final ValueChanged<String>? onTransferCancelled;

  @override
  State<SeedrScreen> createState() => _SeedrScreenState();
}

class _SeedrScreenState extends State<SeedrScreen> {
  late final SeedrService _seedr = SeedrService(storage: widget.storage);

  // Add-account / Email + Password login UI state
  bool _showAddAccountForm = false;
  final _labelCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _obscurePass = true;
  bool _authBusy = false;
  String? _authError;

  // Live account explorer state
  SeedrFolderContents? _contents;
  Map<String, SeedrFolderContents> _subFolderContents = {};
  final Set<String> _expandedFolders = {};
  final Set<String> _loadingFolderIds = {};
  List<SeedrWishlistItem> _wishlist = const [];
  final List<(String id, String name)> _folderStack = [];
  bool _loadingFolder = false;
  String? _folderError;
  Timer? _liveTransferTimer;
  int _lastHandledSignal = 0;
  int _loadSeq = 0;
  String? _loadedAccountId;

  @override
  void initState() {
    super.initState();
    if (_seedr.isConnected) {
      _loadFolder();
    }
  }

  @override
  void didUpdateWidget(covariant SeedrScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.refreshSignal != _lastHandledSignal) {
      _lastHandledSignal = widget.refreshSignal;
      if (_seedr.isConnected && !_showAddAccountForm) {
        final activeId = _seedr.activeAccount?.id;
        if (activeId != _loadedAccountId) {
          _resetExplorerState();
        }
        _loadFolder(folderId: _currentFolderId);
      } else if (!_seedr.isConnected) {
        _resetExplorerState();
      }
    }
  }

  void _resetExplorerState() {
    _liveTransferTimer?.cancel();
    _liveTransferTimer = null;
    _loadSeq++;
    _loadedAccountId = null;
    _contents = null;
    _subFolderContents = {};
    _expandedFolders.clear();
    _loadingFolderIds.clear();
    _wishlist = const [];
    _folderStack.clear();
    _folderError = null;
  }

  void _resetExpansion() {
    _expandedFolders.clear();
    _subFolderContents = {};
    _loadingFolderIds.clear();
  }

  @override
  void dispose() {
    _liveTransferTimer?.cancel();
    _labelCtrl.dispose();
    _emailCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  String? get _currentFolderId => _folderStack.isEmpty ? null : _folderStack.last.$1;

  void _syncLiveTransferTimer() {
    final hasTransfers = (_contents?.torrents.isNotEmpty ?? false) &&
        _seedr.isConnected &&
        !_showAddAccountForm;
    if (hasTransfers && _liveTransferTimer == null) {
      _liveTransferTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (mounted && _seedr.isConnected && !_loadingFolder && !_showAddAccountForm) {
          _loadFolder(folderId: _currentFolderId, silent: true);
        }
      });
    } else if (!hasTransfers) {
      _liveTransferTimer?.cancel();
      _liveTransferTimer = null;
    }
  }

  Future<void> _switchAccount(String accountId) async {
    if (widget.storage.activeSeedrAccount?.id == accountId && !_showAddAccountForm) {
      await _loadFolder(folderId: _currentFolderId);
      return;
    }
    await widget.storage.setActiveSeedrAccount(accountId);
    if (!mounted) return;
    setState(() {
      _showAddAccountForm = false;
      _authError = null;
      _resetExplorerState();
    });
    widget.onSessionChanged();
    await _loadFolder();
  }

  // -------------------------------------------------------------------
  // Email + Password OAuth Flow (Password never saved on disk)
  // -------------------------------------------------------------------
  Future<void> _loginWithPassword() async {
    final l10n = AppL10n.of(context);
    final email = _emailCtrl.text.trim();
    final pass = _passCtrl.text;
    if (email.isEmpty || pass.isEmpty) {
      setState(() => _authError = l10n.t('enter_email_pass'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _authBusy = true;
      _authError = null;
    });
    try {
      final session = await _seedr.loginWithPassword(
        email: email,
        password: pass,
        label: _labelCtrl.text,
      );
      if (Platform.isAndroid) {
        TextInput.finishAutofillContext();
      }
      _labelCtrl.clear();
      _emailCtrl.clear();
      _passCtrl.clear();
      if (!mounted) return;
      setState(() {
        _authBusy = false;
        _showAddAccountForm = false;
        _resetExplorerState();
      });
      widget.onSessionChanged();
      _showSnack(l10n.t('account_connected', {'name': session.displayName}));
      await _loadFolder();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _authBusy = false;
        _authError = e.toString();
      });
    }
  }

  Widget _confirmShortcutWrapper({
    required VoidCallback onConfirm,
    required Widget child,
  }) {
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter): onConfirm,
        const SingleActivator(LogicalKeyboardKey.numpadEnter): onConfirm,
        const SingleActivator(LogicalKeyboardKey.space): onConfirm,
        const SingleActivator(LogicalKeyboardKey.select): onConfirm,
        const SingleActivator(LogicalKeyboardKey.gameButtonA): onConfirm,
      },
      child: Focus(autofocus: true, child: child),
    );
  }

  Future<void> _promptRenameAccount(SeedrSession account) async {
    final l10n = AppL10n.of(context);
    final ctrl = TextEditingController(text: account.displayName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111C33),
        title: Text(l10n.t('rename_account_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
          decoration: InputDecoration(labelText: l10n.t('account_label_field')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.t('cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newName == null || newName.isEmpty) return;
    await widget.storage.renameSeedrAccount(account.id, newName);
    if (!mounted) return;
    setState(() {});
    widget.onSessionChanged();
  }

  Future<void> _disconnectActiveAccount() async {
    final active = _seedr.activeAccount;
    if (active == null) return;
    final l10n = AppL10n.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _confirmShortcutWrapper(
        onConfirm: () => Navigator.pop(ctx, true),
        child: AlertDialog(
          backgroundColor: const Color(0xFF111C33),
          title: Text(l10n.t('disconnect_title')),
          content: Text(l10n.t('disconnect_body', {'name': active.displayName})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.t('cancel'))),
            FilledButton(
              autofocus: true,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.t('disconnect')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    _liveTransferTimer?.cancel();
    _liveTransferTimer = null;
    await _seedr.disconnectAccount(active.id);
    if (!mounted) return;
    setState(() {
      _resetExplorerState();
      _showAddAccountForm = false;
    });
    widget.onSessionChanged();
    _showSnack(l10n.t('account_disconnected', {'name': active.displayName}));
    if (_seedr.isConnected) {
      await _loadFolder();
    }
  }

  // -------------------------------------------------------------------
  // Live Seedr Folder / Transfer / Download Operations
  // -------------------------------------------------------------------
  Future<void> _loadFolder({String? folderId, bool silent = false}) async {
    if (!mounted) return;
    final active = _seedr.activeAccount;
    if (active == null) return;
    if (_loadedAccountId != null && _loadedAccountId != active.id) {
      setState(() => _resetExplorerState());
      folderId = null;
    }
    final seq = ++_loadSeq;
    final requestedAccountId = active.id;
    if (!silent) {
      setState(() {
        _loadingFolder = true;
        _folderError = null;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        _seedr.listContents(account: active, folderId: folderId),
        _seedr.fetchWishlist(account: active).catchError((_) => const <SeedrWishlistItem>[]),
      ]);
      final data = results[0] as SeedrFolderContents;
      final wishlist = results[1] as List<SeedrWishlistItem>;
      if (!mounted || seq != _loadSeq || _seedr.activeAccount?.id != requestedAccountId) {
        return;
      }
      final validIds = data.folders.map((f) => f.id).toSet();
      setState(() {
        _loadedAccountId = requestedAccountId;
        _loadingFolder = false;
        _contents = data;
        _wishlist = wishlist;
        _expandedFolders.removeWhere((id) => !validIds.contains(id));
        if (!silent) {
          _subFolderContents.removeWhere((id, _) => !_expandedFolders.contains(id));
        }
      });
      if (folderId == null || folderId.isEmpty || folderId == '0') {
        widget.onTransfersObserved?.call(
          active.id,
          data.torrents.map((t) => t.id).toSet(),
          data.folders.length + data.files.length,
        );
      }
      _syncLiveTransferTimer();
      if (!silent && _expandedFolders.isNotEmpty) {
        _refreshExpandedFolders(active);
      }
    } on SeedrApiException catch (e) {
      if (!mounted || seq != _loadSeq || _seedr.activeAccount?.id != requestedAccountId) {
        return;
      }
      if (!silent) {
        setState(() {
          _loadingFolder = false;
          _folderError = e.message;
        });
      }
    } catch (e) {
      if (!mounted || seq != _loadSeq || _seedr.activeAccount?.id != requestedAccountId) {
        return;
      }
      if (!silent) {
        setState(() {
          _loadingFolder = false;
          _folderError = '$e';
        });
      }
    }
  }

  Future<void> _toggleFolderExpanded(SeedrFolderEntry folder) async {
    if (_expandedFolders.contains(folder.id)) {
      setState(() => _expandedFolders.remove(folder.id));
      return;
    }
    final active = _seedr.activeAccount;
    if (active == null) return;
    setState(() => _expandedFolders.add(folder.id));
    if (_subFolderContents.containsKey(folder.id) ||
        _loadingFolderIds.contains(folder.id)) {
      return;
    }
    setState(() => _loadingFolderIds.add(folder.id));
    try {
      final sub = await _seedr.listContents(account: active, folderId: folder.id);
      if (!mounted || _seedr.activeAccount?.id != active.id) return;
      setState(() {
        _subFolderContents[folder.id] = sub;
        _loadingFolderIds.remove(folder.id);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFolderIds.remove(folder.id);
        _expandedFolders.remove(folder.id);
      });
      _showSnack('$e');
    }
  }

  Future<void> _refreshExpandedFolders(SeedrSession account) async {
    final ids = _expandedFolders.toList();
    if (ids.isEmpty) return;
    final fetched = await Future.wait(
      ids.map((id) async {
        try {
          final sub = await _seedr.listContents(account: account, folderId: id);
          return MapEntry(id, sub);
        } catch (_) {
          return null;
        }
      }),
    );
    if (!mounted || _seedr.activeAccount?.id != account.id) return;
    setState(() {
      for (final entry in fetched.whereType<MapEntry<String, SeedrFolderContents>>()) {
        _subFolderContents[entry.key] = entry.value;
      }
    });
  }

  Future<void> _openExternalUrl(String rawUrl) async {
    final l10n = AppL10n.of(context);
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) return;
    if (uri.scheme.toLowerCase() != 'https' || uri.host.isEmpty) {
      return;
    }
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      await Clipboard.setData(ClipboardData(text: rawUrl));
      _showSnack(l10n.t('browser_open_failed'));
    }
  }

  Future<void> _downloadFile(SeedrFileEntry file, {bool copyOnly = false}) async {
    final l10n = AppL10n.of(context);
    try {
      _showSnack(l10n.t('fetching_https'));
      final url = await _seedr.fetchFileDownloadUrl(file.folderFileId);
      if (!mounted) return;
      if (copyOnly) {
        await Clipboard.setData(ClipboardData(text: url));
        _showSnack(l10n.t('https_copied'));
      } else {
        await _openExternalUrl(url);
      }
    } catch (e) {
      _showSnack('$e');
    }
  }

  final VideoPreviewService _videoPreview = VideoPreviewService();

  Future<void> _previewVideoFile(SeedrFileEntry file) async {
    final l10n = AppL10n.of(context);
    try {
      _showSnack(l10n.t('video_preview_loading'));
      final url = await _seedr.fetchFileDownloadUrl(file.folderFileId);
      if (!mounted) return;
      final res = await _videoPreview.openVideoStream(url);
      if (!mounted) return;
      if (res.launched) {
        _showSnack(
          l10n.t('video_preview_opened', {'player': res.playerName ?? 'Player'}),
        );
      } else {
        await Clipboard.setData(ClipboardData(text: url));
        _showSnack(l10n.t('browser_open_failed'));
      }
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _previewFolderVideo(SeedrFolderEntry folder) async {
    final l10n = AppL10n.of(context);
    try {
      _showSnack(l10n.t('video_preview_loading'));
      final sub = _subFolderContents[folder.id] ?? await _seedr.listContents(folderId: folder.id);
      if (!mounted) return;
      final mainVideo = VideoPreviewService.pickMainVideoFile(sub.files);
      if (mainVideo == null) {
        _showSnack(l10n.t('video_preview_no_video'));
        return;
      }
      final url = await _seedr.fetchFileDownloadUrl(mainVideo.folderFileId);
      if (!mounted) return;
      final res = await _videoPreview.openVideoStream(url);
      if (!mounted) return;
      if (res.launched) {
        _showSnack(
          l10n.t('video_preview_opened', {'player': res.playerName ?? 'Player'}),
        );
      } else {
        await Clipboard.setData(ClipboardData(text: url));
        _showSnack(l10n.t('browser_open_failed'));
      }
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _downloadFolderZip(SeedrFolderEntry folder) async {
    final l10n = AppL10n.of(context);
    try {
      _showSnack(l10n.t('preparing_zip'));
      final url = await _seedr.createFolderZipUrl(folder.id);
      if (!mounted) return;
      await _openExternalUrl(url);
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _confirmAndDelete({
    required String type,
    required String id,
    required String label,
  }) async {
    final l10n = AppL10n.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _confirmShortcutWrapper(
        onConfirm: () => Navigator.pop(ctx, true),
        child: AlertDialog(
          backgroundColor: const Color(0xFF111C33),
          title: Text(l10n.t('delete_seedr_title')),
          content: Text(l10n.t('delete_seedr_body', {'label': label})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.t('cancel'))),
            FilledButton(
              autofocus: true,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.t('delete')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      if (type == 'torrent') {
        widget.onTransferCancelled?.call(id);
      }
      await _seedr.deleteItem(type: type, id: id);
      _showSnack(l10n.t('deleted_from_seedr', {'label': label}));
      await _loadFolder(folderId: _currentFolderId);
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _startWishlistItem(SeedrWishlistItem item) async {
    final active = _seedr.activeAccount;
    if (active == null) return;
    final l10n = AppL10n.of(context);
    try {
      final msg = await _seedr.startWishlistItem(item.id, account: active);
      widget.onTransferStarted?.call(active.id);
      if (!mounted) return;
      _showSnack(l10n.t('seedr_wishlist_started', {'title': item.title, 'msg': msg}));
      await _loadFolder(folderId: _currentFolderId);
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _confirmAndRemoveWishlist(SeedrWishlistItem item) async {
    final active = _seedr.activeAccount;
    if (active == null) return;
    final l10n = AppL10n.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => _confirmShortcutWrapper(
        onConfirm: () => Navigator.pop(ctx, true),
        child: AlertDialog(
          backgroundColor: const Color(0xFF111C33),
          title: Text(l10n.t('seedr_wishlist_remove_title')),
          content: Text(l10n.t('seedr_wishlist_remove_body', {'title': item.title})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(l10n.t('cancel'))),
            FilledButton(
              autofocus: true,
              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFEF4444)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.t('delete')),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      await _seedr.removeWishlistItem(item.id, account: active);
      if (!mounted) return;
      _showSnack(l10n.t('seedr_wishlist_removed', {'title': item.title}));
      await _loadFolder(folderId: _currentFolderId);
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _promptAddManualMagnet() async {
    final active = _seedr.activeAccount;
    if (active == null) return;
    final l10n = AppL10n.of(context);
    final ctrl = TextEditingController();
    final magnet = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111C33),
        title: Text(l10n.t('add_magnet_title', {'name': active.displayName})),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
          decoration: const InputDecoration(
            labelText: 'magnet:?xt=urn:btih:...',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.t('cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(l10n.t('send')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (magnet == null || magnet.isEmpty) return;

    try {
      final msg = await _seedr.addMagnet(magnet, account: active);
      widget.onTransferStarted?.call(active.id);
      _showSnack(
        msg == SeedrService.queuedSentinel
            ? l10n.t('seedr_queued_snack', {'account': active.displayName})
            : '☁️ ${active.displayName} : $msg',
      );
      await _loadFolder(folderId: _currentFolderId);
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _addManualTorrentToActive() async {
    await SandboxDialog.pickAndInspectLocalTorrent(
      context,
      storage: widget.storage,
      onSentToSeedr: () {
        if (mounted) _loadFolder(folderId: _currentFolderId);
      },
      onSeedrTransferStarted: widget.onTransferStarted,
    );
  }

  Future<void> _promptRenameSeedrItem({
    required bool isFolder,
    required String id,
    String? fileId,
    required String currentName,
  }) async {
    final active = _seedr.activeAccount;
    if (active == null) return;
    final l10n = AppL10n.of(context);
    final ctrl = TextEditingController(text: currentName);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111C33),
        title: Text(l10n.t('rename_file_title')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(l10n.t('cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(l10n.t('save')),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (newName == null || newName.isEmpty || newName == currentName) return;
    try {
      if (isFolder) {
        await _seedr.renameFolder(id, newName, account: active);
      } else {
        await _seedr.renameFile(id, newName, fileId: fileId, account: active);
      }
      if (!mounted) return;
      _showSnack(l10n.t('file_renamed_snack', {'name': newName}));
      await _loadFolder(folderId: _currentFolderId);
    } catch (e) {
      _showSnack('$e');
    }
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(msg),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final showLogin = !_seedr.isConnected || _showAddAccountForm;
    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth > 960
            ? (constraints.maxWidth - 960) / 2 + 16
            : 16.0;
        final listPadding = EdgeInsets.symmetric(horizontal: hPad, vertical: 16);
        return showLogin
            ? _buildLoginView(l10n, listPadding)
            : _buildDashboard(l10n, listPadding);
      },
    );
  }

  Widget _buildAccountsBar(AppL10n l10n) {
    final accounts = _seedr.accounts;
    final activeId = _seedr.activeAccount?.id;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.switch_account_outlined, color: Color(0xFF38BDF8), size: 18),
                const SizedBox(width: 6),
                Text(
                  l10n.t('seedr_accounts_header', {'count': '${accounts.length}'}),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _showAddAccountForm = true;
                      _authError = null;
                    });
                  },
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
                  label: Text(l10n.t('add_account')),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: accounts.map((acc) {
                final selected = acc.id == activeId && !_showAddAccountForm;
                final free = acc.lastSpaceFree;
                final suffix = free != null
                    ? ' • ${l10n.t('free_suffix', {'size': ReleaseParser.formatSize(free)})}'
                    : '';
                return ChoiceChip(
                  selected: selected,
                  onSelected: (_) => _switchAccount(acc.id),
                  avatar: Icon(
                    selected ? Icons.cloud_done : Icons.cloud_outlined,
                    size: 16,
                    color: selected ? const Color(0xFF22C55E) : const Color(0xFF94A3B8),
                  ),
                  label: Text('${acc.displayName}$suffix'),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLoginView(AppL10n l10n, EdgeInsets listPadding) {
    final hasExistingAccounts = _seedr.isConnected;

    return ListView(
      padding: listPadding,
      children: [
        if (hasExistingAccounts) _buildAccountsBar(l10n),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.cloud_outlined, color: Color(0xFF38BDF8), size: 30),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasExistingAccounts
                                ? l10n.t('add_seedr_account')
                                : l10n.t('connect_seedr'),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            l10n.t('connect_seedr_subtitle'),
                            style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    ),
                    if (hasExistingAccounts)
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _showAddAccountForm = false;
                            _authError = null;
                          });
                        },
                        icon: const Icon(Icons.arrow_back, size: 16),
                        label: Text(l10n.t('back')),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _labelCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.t('account_label_field'),
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                ),
                const SizedBox(height: 12),
                AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: Platform.isAndroid
                            ? const [AutofillHints.email, AutofillHints.username]
                            : null,
                        decoration: InputDecoration(
                          labelText: l10n.t('seedr_email'),
                          prefixIcon: const Icon(Icons.email_outlined),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _passCtrl,
                        obscureText: _obscurePass,
                        textInputAction: TextInputAction.done,
                        autofillHints:
                            Platform.isAndroid ? const [AutofillHints.password] : null,
                        onSubmitted: (_) => _loginWithPassword(),
                        decoration: InputDecoration(
                          labelText: l10n.t('seedr_password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _obscurePass = !_obscurePass),
                            icon: Icon(_obscurePass ? Icons.visibility_off : Icons.visibility),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.t('password_never_saved'),
                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _authBusy ? null : _loginWithPassword,
                  icon: _authBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.login),
                  label: Text(l10n.t('login_seedr')),
                ),
                if (_authError != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF450A0A),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _authError!,
                      style: const TextStyle(color: Color(0xFFFCA5A5), fontSize: 13),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDashboard(AppL10n l10n, EdgeInsets listPadding) {
    final s = _seedr.activeAccount!;
    final c = _contents;
    final ratio = c?.usedRatio ?? s.usedRatio;
    final spaceUsed = c?.spaceUsed ?? s.lastSpaceUsed ?? 0;
    final spaceMax = c?.spaceMax ?? s.lastSpaceMax ?? 0;
    final barColor = ratio > 0.9
        ? const Color(0xFFEF4444)
        : ratio > 0.75
            ? const Color(0xFFF59E0B)
            : const Color(0xFF22C55E);

    return RefreshIndicator(
      onRefresh: () => _loadFolder(folderId: _currentFolderId),
      child: ListView(
        padding: listPadding,
        children: [
          _buildAccountsBar(l10n),

          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.cloud_done_outlined, color: Color(0xFF22C55E), size: 28),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.displayName,
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                            ),
                            Text(
                              [
                                if (s.username != null && s.username != s.displayName) s.username!,
                                if (s.email != null && s.email != s.displayName) s.email!,
                                if (s.packageName != null)
                                  l10n.t('offer_label', {'plan': s.packageName!}),
                              ].join(' • '),
                              style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.t('tooltip_rename'),
                        onPressed: () => _promptRenameAccount(s),
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      ),
                      IconButton(
                        tooltip: l10n.t('tooltip_refresh'),
                        onPressed:
                            _loadingFolder ? null : () => _loadFolder(folderId: _currentFolderId),
                        icon: const Icon(Icons.refresh),
                      ),
                      IconButton(
                        tooltip: l10n.t('tooltip_disconnect'),
                        onPressed: _disconnectActiveAccount,
                        icon: const Icon(Icons.logout, color: Color(0xFFEF4444)),
                      ),
                    ],
                  ),
                  if (spaceMax > 0) ...[
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.t('space_used', {
                            'used': ReleaseParser.formatSize(spaceUsed),
                            'max': ReleaseParser.formatSize(spaceMax),
                          }),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          l10n.t('space_free', {
                            'free': ReleaseParser.formatSize(
                              (spaceMax - spaceUsed).clamp(0, spaceMax),
                            ),
                          }),
                          style: const TextStyle(fontSize: 12, color: Color(0xFF86EFAC)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 8,
                        backgroundColor: const Color(0xFF1E293B),
                        valueColor: AlwaysStoppedAnimation<Color>(barColor),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: _promptAddManualMagnet,
                        icon: const Icon(Icons.add_link, size: 17),
                        label: Text(l10n.t('add_magnet')),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: _addManualTorrentToActive,
                        icon: const Icon(Icons.upload_file_outlined, size: 17),
                        label: Text(l10n.t('open_local_torrent')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _openExternalUrl('https://www.seedr.cc/files'),
                        icon: const Icon(Icons.open_in_new, size: 16),
                        label: Text(l10n.t('open_seedr_web')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          _buildWishlistSection(l10n),
          const SizedBox(height: 12),

          if (_folderError != null)
            Card(
              color: const Color(0xFF450A0A),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(_folderError!, style: const TextStyle(color: Color(0xFFFCA5A5))),
              ),
            ),

          if (_loadingFolder && c == null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (c != null) ...[
            if (c.torrents.isNotEmpty) ...[
              Text(
                l10n.t('active_transfers_header'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
              ),
              const SizedBox(height: 8),
              ...c.torrents.map(
                (t) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                t.name,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                            ),
                            IconButton(
                              tooltip: l10n.t('cancel_transfer'),
                              icon: const Icon(Icons.cancel_outlined, color: Color(0xFFEF4444)),
                              onPressed: () => _confirmAndDelete(
                                type: 'torrent',
                                id: t.id,
                                label: t.name,
                              ),
                            ),
                          ],
                        ),
                        LinearProgressIndicator(
                          value: t.progress / 100.0,
                          minHeight: 6,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${t.progress.toStringAsFixed(1)}% • ${ReleaseParser.formatSize(t.sizeBytes)} • '
                          '${ReleaseParser.formatSize(t.downloadRate)}/s'
                          '${t.seeders > 0 ? ' • ▲ ${t.seeders}' : ''}',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            Row(
              children: [
                if (_folderStack.isNotEmpty)
                  IconButton(
                    tooltip: l10n.t('parent_folder'),
                    onPressed: () {
                      setState(() {
                        _folderStack.removeLast();
                        _resetExpansion();
                      });
                      _loadFolder(folderId: _currentFolderId);
                    },
                    icon: const Icon(Icons.arrow_back),
                  ),
                Expanded(
                  child: SelectableText(
                    _folderStack.isEmpty
                        ? l10n.t('seedr_files_header', {'name': s.displayName})
                        : '📁 ${_folderStack.map((e) => e.$2).join(' / ')}',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (c.folders.isEmpty && c.files.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    l10n.t('seedr_folder_empty'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF94A3B8)),
                  ),
                ),
              ),

            ...c.folders.map((f) {
              final isExpanded = _expandedFolders.contains(f.id);
              final isLoading = _loadingFolderIds.contains(f.id);
              final sub = _subFolderContents[f.id];
              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _toggleFolderExpanded(f),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Icon(
                                      isExpanded
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                      color: const Color(0xFF94A3B8),
                                      size: 22,
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      f.playVideo
                                          ? Icons.video_library_outlined
                                          : Icons.folder_outlined,
                                      color: const Color(0xFF38BDF8),
                                      size: 24,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          SelectableText(
                                            f.name,
                                            onTap: () => _toggleFolderExpanded(f),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            ReleaseParser.formatSize(f.sizeBytes),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (f.playVideo)
                            IconButton(
                              tooltip: l10n.t('video_preview_btn'),
                              visualDensity: VisualDensity.compact,
                              icon: const Icon(
                                Icons.play_circle_outline,
                                color: Color(0xFF22C55E),
                              ),
                              onPressed: () => _previewFolderVideo(f),
                            ),
                          IconButton(
                            tooltip: l10n.t('rename_file_btn'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => _promptRenameSeedrItem(
                              isFolder: true,
                              id: f.id,
                              currentName: f.name,
                            ),
                          ),
                          IconButton(
                            tooltip: l10n.t('download_zip'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.folder_zip_outlined),
                            onPressed: () => _downloadFolderZip(f),
                          ),
                          IconButton(
                            tooltip: l10n.t('delete_folder'),
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(
                              Icons.delete_outline,
                              color: Color(0xFFEF4444),
                            ),
                            onPressed: () => _confirmAndDelete(
                              type: 'folder',
                              id: f.id,
                              label: f.name,
                            ),
                          ),
                        ],
                      ),
                      if (isExpanded) ...[
                        if (isLoading)
                          const Padding(
                            padding: EdgeInsets.only(top: 10),
                            child: LinearProgressIndicator(minHeight: 2),
                          )
                        else if (sub != null &&
                            sub.files.isEmpty &&
                            sub.folders.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 8, left: 30),
                            child: Text(
                              l10n.t('seedr_folder_empty'),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF94A3B8),
                              ),
                            ),
                          )
                        else if (sub != null)
                          Container(
                            margin: const EdgeInsets.only(top: 10),
                            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0B1120),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFF1E293B)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (var i = 0; i < sub.folders.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 14,
                                      color: Color(0xFF1E293B),
                                    ),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(6),
                                    onTap: () {
                                      final sf = sub.folders[i];
                                      setState(() {
                                        _resetExpansion();
                                        _folderStack.add((f.id, f.name));
                                        _folderStack.add((sf.id, sf.name));
                                      });
                                      _loadFolder(folderId: sf.id);
                                    },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(
                                            Icons.subdirectory_arrow_right,
                                            size: 16,
                                            color: Color(0xFF38BDF8),
                                          ),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              sub.folders[i].name,
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                          Text(
                                            ReleaseParser.formatSize(
                                              sub.folders[i].sizeBytes,
                                            ),
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: Color(0xFF94A3B8),
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          const Icon(
                                            Icons.chevron_right,
                                            size: 18,
                                            color: Color(0xFF64748B),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                                if (sub.folders.isNotEmpty &&
                                    sub.files.isNotEmpty)
                                  const Divider(
                                    height: 16,
                                    color: Color(0xFF1E293B),
                                  ),
                                for (var i = 0; i < sub.files.length; i++) ...[
                                  if (i > 0)
                                    const Divider(
                                      height: 16,
                                      color: Color(0xFF1E293B),
                                    ),
                                  _buildFileItemContent(
                                    l10n,
                                    sub.files[i],
                                    compact: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              );
            }),

            ...c.files.map(
              (f) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: _buildFileItemContent(l10n, f),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFileItemContent(
    AppL10n l10n,
    SeedrFileEntry f, {
    bool compact = false,
  }) {
    final isVideo = VideoPreviewService.isVideoFile(
      f.name,
      playVideoFlag: f.playVideo,
    );
    final btnPadding = compact
        ? const EdgeInsets.symmetric(horizontal: 10, vertical: 6)
        : null;
    final btnMinSize = compact ? const Size(0, 32) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              isVideo
                  ? Icons.movie_creation_outlined
                  : Icons.insert_drive_file_outlined,
              size: compact ? 18 : 22,
              color: isVideo ? const Color(0xFF22C55E) : const Color(0xFF94A3B8),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    f.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: compact ? 13 : 14,
                    ),
                  ),
                  Text(
                    ReleaseParser.formatSize(f.sizeBytes),
                    style: TextStyle(
                      fontSize: compact ? 11.5 : 12,
                      color: const Color(0xFF94A3B8),
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: l10n.t('rename_file_btn'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.edit_outlined, size: 19),
              onPressed: () => _promptRenameSeedrItem(
                isFolder: false,
                id: f.folderFileId,
                fileId: f.fileId,
                currentName: f.name,
              ),
            ),
            IconButton(
              tooltip: l10n.t('delete'),
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.delete_outline,
                size: 19,
                color: Color(0xFFEF4444),
              ),
              onPressed: () => _confirmAndDelete(
                type: 'file',
                id: f.folderFileId,
                label: f.name,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 6 : 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (isVideo)
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                  padding: btnPadding,
                  minimumSize: btnMinSize,
                ),
                onPressed: () => _previewVideoFile(f),
                icon: Icon(Icons.play_circle_outline, size: compact ? 15 : 17),
                label: Text(
                  l10n.t('video_preview_btn'),
                  style: compact ? const TextStyle(fontSize: 12) : null,
                ),
              ),
            FilledButton.icon(
              style: compact
                  ? FilledButton.styleFrom(
                      padding: btnPadding,
                      minimumSize: btnMinSize,
                    )
                  : null,
              onPressed: () => _downloadFile(f, copyOnly: false),
              icon: Icon(Icons.download, size: compact ? 15 : 16),
              label: Text(
                l10n.t('download_https'),
                style: compact ? const TextStyle(fontSize: 12) : null,
              ),
            ),
            OutlinedButton.icon(
              style: compact
                  ? OutlinedButton.styleFrom(
                      padding: btnPadding,
                      minimumSize: btnMinSize,
                    )
                  : null,
              onPressed: () => _downloadFile(f, copyOnly: true),
              icon: Icon(Icons.copy, size: compact ? 15 : 16),
              label: Text(
                l10n.t('copy_direct_link'),
                style: compact ? const TextStyle(fontSize: 12) : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildWishlistSection(AppL10n l10n) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.star_outline, color: Color(0xFFFACC15), size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    l10n.t('seedr_wishlist_header', {'count': '${_wishlist.length}'}),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                  ),
                ),
                IconButton(
                  tooltip: l10n.t('tooltip_refresh'),
                  visualDensity: VisualDensity.compact,
                  onPressed: _loadingFolder ? null : () => _loadFolder(folderId: _currentFolderId),
                  icon: const Icon(Icons.refresh, size: 18),
                ),
              ],
            ),
            if (_wishlist.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.t('seedr_wishlist_empty'),
                  style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                ),
              )
            else ...[
              const SizedBox(height: 8),
              ..._wishlist.map(
                (w) => Container(
                  margin: const EdgeInsets.only(bottom: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0B1120),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF1E293B)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.star, size: 16, color: Color(0xFFFACC15)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(
                              w.title,
                              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                            ),
                            if (w.sizeBytes > 0)
                              Text(
                                ReleaseParser.formatSize(w.sizeBytes),
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                              ),
                          ],
                        ),
                      ),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          minimumSize: const Size(0, 32),
                        ),
                        onPressed: () => _startWishlistItem(w),
                        icon: const Icon(Icons.download_outlined, size: 16),
                        label: Text(
                          l10n.t('seedr_wishlist_download'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.t('delete'),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.delete_outline, size: 19, color: Color(0xFFEF4444)),
                        onPressed: () => _confirmAndRemoveWishlist(w),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
