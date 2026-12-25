import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:safetorrent/l10n/app_l10n.dart';
import 'package:safetorrent/models/app_settings.dart';
import 'package:safetorrent/models/movie_suggestion.dart';
import 'package:safetorrent/models/torrent_result.dart';
import 'package:safetorrent/models/watchlist_item.dart';
import 'package:safetorrent/sandbox/sandbox_worker.dart';
import 'package:safetorrent/services/allocine_service.dart';
import 'package:safetorrent/services/indexers_service.dart';
import 'package:safetorrent/services/local_storage.dart';
import 'package:safetorrent/services/release_parser.dart';
import 'package:safetorrent/services/seedr_service.dart';
import 'package:safetorrent/services/thumbnail_service.dart';
import 'package:safetorrent/ui/home_shell.dart';
import 'package:safetorrent/ui/nfo_dialog.dart';
import 'package:safetorrent/ui/sandbox_dialog.dart';
import 'package:safetorrent/ui/seedr_picker_dialog.dart';
import 'package:safetorrent/ui/widgets/country_flag.dart';

enum _SortMode { seeders, dateDesc, dateAsc, quality, sizeDesc, sizeAsc }

class SearchScreen extends StatefulWidget {
  const SearchScreen({
    super.key,
    required this.storage,
    required this.pendingRequest,
    required this.triggerId,
    required this.onDataChanged,
    this.settingsRevision = 0,
    this.onOpenSeedr,
    this.onSeedrTransferStarted,
  });

  final LocalStorageService storage;
  final PendingSearchRequest? pendingRequest;
  final int triggerId;
  final int settingsRevision;
  final VoidCallback onDataChanged;
  final VoidCallback? onOpenSeedr;
  final ValueChanged<String>? onSeedrTransferStarted;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  // Editable Torrent Search Query
  final _torrentQueryCtrl = TextEditingController();
  final _torrentQueryFocus = FocusNode();

  final _allocineService = AllocineService();
  final _indexersService = IndexersService();
  final _thumbnailService = ThumbnailService();

  MediaType _mediaType = MediaType.movie;
  MovieSuggestion? _selectedMedia;

  // Persisted quick filter tags & default sort order (saved in AppSettings)
  late SavedSearchFilters _filters;
  late _SortMode _sortMode;

  bool _searchingTorrents = false;
  bool _hasSearchedTorrents = false;
  List<TorrentResult> _results = [];
  List<String> _queriedIndexers = [];
  final Map<String, String> _resolvedThumbnails = {};
  int _thumbGeneration = 0;
  String? _activeWatchlistId;
  int _lastHandledTrigger = 0;

  static _SortMode _sortModeFromKey(String key) {
    return switch (key) {
      'dateDesc' => _SortMode.dateDesc,
      'dateAsc' => _SortMode.dateAsc,
      'quality' => _SortMode.quality,
      'sizeDesc' => _SortMode.sizeDesc,
      'sizeAsc' => _SortMode.sizeAsc,
      _ => _SortMode.seeders,
    };
  }

  @override
  void initState() {
    super.initState();
    _filters = widget.storage.settings.savedFilters;
    _sortMode = _sortModeFromKey(widget.storage.settings.defaultSortMode);
  }

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.settingsRevision != oldWidget.settingsRevision) {
      setState(() {
        _filters = widget.storage.settings.savedFilters;
        _sortMode = _sortModeFromKey(widget.storage.settings.defaultSortMode);
      });
    }
    if (widget.triggerId != _lastHandledTrigger && widget.pendingRequest != null) {
      _lastHandledTrigger = widget.triggerId;
      final req = widget.pendingRequest!;
      final media = req.movie;
      _activeWatchlistId = req.watchlistId;
      if (media.mediaType == MediaType.other) {
        _selectedMedia = null;
        _setTorrentQueryFromTitle(req.customQuery ?? media.titleFr);
        _performTorrentSearch();
      } else {
        _mediaType = media.mediaType;
        _selectedMedia = media;
        if (req.customQuery != null && req.customQuery!.trim().isNotEmpty) {
          _torrentQueryCtrl.text = req.customQuery!.trim();
          _torrentQueryCtrl.selection =
              TextSelection.collapsed(offset: _torrentQueryCtrl.text.length);
        } else {
          _setTorrentQueryFromTitle(media.titleFr, year: media.year);
        }
        _performTorrentSearch();

        if (media.posterUrl == null || media.posterUrl!.isEmpty) {
          _silentlyEnrichPoster(media, req.watchlistId);
        }
      }
    }
  }

  Future<void> _silentlyEnrichPoster(MovieSuggestion media, String? watchlistId) async {
    final hits = await _allocineService.resolveTitles(
      media.titleFr,
      mediaType: media.mediaType,
      limit: 2,
    );
    if (!mounted || hits.isEmpty) return;
    final match = hits.firstWhere(
      (h) => h.posterUrl != null && h.posterUrl!.isNotEmpty,
      orElse: () => hits.first,
    );
    if (match.posterUrl == null || match.posterUrl!.isEmpty) return;

    setState(() {
      if (_selectedMedia?.titleFr == media.titleFr) {
        _selectedMedia = _selectedMedia?.copyWith(
          posterUrl: match.posterUrl,
          titleEn: _selectedMedia?.titleEn ?? match.titleEn,
          titleEs: _selectedMedia?.titleEs ?? match.titleEs,
          tvMazeId: _selectedMedia?.tvMazeId ?? match.tvMazeId,
          seriesStatus: _selectedMedia?.seriesStatus ?? match.seriesStatus,
          seasonCount: _selectedMedia?.seasonCount ?? match.seasonCount,
          nextSeasonInfo: _selectedMedia?.nextSeasonInfo ?? match.nextSeasonInfo,
          nextReleaseDate: _selectedMedia?.nextReleaseDate ?? match.nextReleaseDate,
        );
      }
    });

    if (watchlistId != null) {
      final idx = widget.storage.watchlist.indexWhere((e) => e.id == watchlistId);
      if (idx != -1) {
        await widget.storage.updateWatchlistItem(
          widget.storage.watchlist[idx].copyWith(
            posterUrl: match.posterUrl,
            tvMazeId: match.tvMazeId,
            seriesStatus: match.seriesStatus,
            seasonCount: match.seasonCount,
            nextSeasonInfo: match.nextSeasonInfo,
            nextReleaseDate: match.nextReleaseDate,
          ),
        );
        widget.onDataChanged();
      }
    }
  }

  @override
  void dispose() {
    _torrentQueryCtrl.dispose();
    _torrentQueryFocus.dispose();
    super.dispose();
  }

  int _searchSeq = 0;

  void _resetAllToZero() {
    _searchSeq++;
    setState(() {
      _torrentQueryCtrl.clear();
      _selectedMedia = null;
      _results = [];
      _queriedIndexers = [];
      _countsByIndexer = {};
      _indexerErrors = {};
      _resolvedThumbnails.clear();
      _thumbGeneration++;
      _activeWatchlistId = null;
      _searchingTorrents = false;
      _hasSearchedTorrents = false;
      // Preserve user's persisted filters and restore configured default sort!
      _sortMode = _sortModeFromKey(widget.storage.settings.defaultSortMode);
    });
    _torrentQueryFocus.requestFocus();
  }

  void _updateFilters(SavedSearchFilters next) {
    setState(() => _filters = next);
    widget.storage.updateSettings(
      widget.storage.settings.copyWith(savedFilters: next),
    );
  }

  List<String> _toggleInList(List<String> current, String value, bool selected) {
    final next = List<String>.from(current);
    if (selected) {
      if (!next.contains(value)) next.add(value);
    } else {
      next.remove(value);
    }
    return next;
  }

  bool get _hasAnyTagFilters => _filters.hasAny;

  void _clearAllTagFilters() {
    _updateFilters(SavedSearchFilters.cleared);
  }

  /// Replaces the editable Torrent Search field with [title] (optionally with [year])
  /// so the user can still modify it or append extra keywords before searching.
  void _setTorrentQueryFromTitle(String title, {int? year}) {
    final clean = title.trim();
    final next = (year != null && _mediaType == MediaType.movie) ? '$clean $year' : clean;
    _torrentQueryCtrl.text = next;
    _torrentQueryCtrl.selection = TextSelection.collapsed(offset: next.length);
  }

  /// Appends a helper token (e.g. `S01`, `Complete`, year, etc.) into the editable query
  /// if not already present.
  void _appendTokenToTorrentQuery(String token) {
    final current = _torrentQueryCtrl.text.trim();
    final lowerTokens = current.toLowerCase().split(RegExp(r'\s+'));
    if (lowerTokens.contains(token.toLowerCase())) return;
    final next = current.isEmpty ? token : '$current $token';
    setState(() {
      _torrentQueryCtrl.text = next;
      _torrentQueryCtrl.selection = TextSelection.collapsed(offset: next.length);
    });
    _torrentQueryFocus.requestFocus();
  }

  // -------------------------------------------------------------------
  // Area 2: Editable Torrent Search (Full Catalog)
  // -------------------------------------------------------------------
  Map<String, int> _countsByIndexer = {};
  Map<String, String> _indexerErrors = {};

  Future<void> _performTorrentSearch() async {
    final l10n = AppL10n.of(context);
    final rawQuery = _torrentQueryCtrl.text.trim();
    if (rawQuery.isEmpty) {
      _showSnack(l10n.t('enter_torrent_query'));
      _torrentQueryFocus.requestFocus();
      return;
    }

    FocusScope.of(context).unfocus();

    final seq = ++_searchSeq;
    setState(() {
      _searchingTorrents = true;
      _hasSearchedTorrents = true;
      _results = [];
      _countsByIndexer = {};
      _indexerErrors = {};
    });

    try {
      final summary = await _indexersService.search(
        query: rawQuery,
        mediaType: _selectedMedia?.mediaType ?? _mediaType,
        includeAllLanguages: true,
        settings: widget.storage.settings,
      );
      if (!mounted || seq != _searchSeq) return;

      final nowUtc = DateTime.now().toUtc();
      var matchedIdx = _activeWatchlistId != null
          ? widget.storage.watchlist.indexWhere((e) => e.id == _activeWatchlistId)
          : -1;
      if (matchedIdx == -1) {
        final lowQ = rawQuery.toLowerCase();
        final lowSel = _selectedMedia?.titleFr.toLowerCase();
        matchedIdx = widget.storage.watchlist.indexWhere(
          (e) =>
              e.titleFr.toLowerCase() == lowQ ||
              (lowSel != null && e.titleFr.toLowerCase() == lowSel),
        );
      }
      if (matchedIdx != -1) {
        final item = widget.storage.watchlist[matchedIdx];
        await widget.storage.updateWatchlistItem(
          item.copyWith(
            posterUrl: _selectedMedia?.posterUrl ?? item.posterUrl,
            found: summary.results.isNotEmpty,
            lastResultCount: summary.results.length,
            lastCheckedAt: nowUtc,
          ),
        );
      }
      _activeWatchlistId = null;

      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searchingTorrents = false;
        _results = summary.results;
        _queriedIndexers = summary.indexersQueried;
        _countsByIndexer = summary.countsByIndexer;
        _indexerErrors = summary.errors;
        _resolvedThumbnails.clear();
      });
      widget.onDataChanged();
      _resolveResultThumbnails(summary.results);
    } catch (_) {
      if (mounted && seq == _searchSeq) {
        setState(() => _searchingTorrents = false);
      }
    }
  }

  /// Resolves visual cover art / posters asynchronously for torrent results that
  /// do not already include a direct `thumbnailUrl` from their indexer.
  Future<void> _resolveResultThumbnails(List<TorrentResult> results) async {
    final gen = ++_thumbGeneration;
    final selectedPoster = _selectedMedia?.posterUrl;
    final selectedTitles = _selectedMedia?.allDistinctTitles
            .map((t) => t.toLowerCase())
            .toSet() ??
        const <String>{};

    // Group results by cleaned media title so we only query once per distinct work
    final groups = <String, List<TorrentResult>>{};
    final sampleTitleByGroup = <String, String>{};

    for (final item in results) {
      if (item.thumbnailUrl != null && item.thumbnailUrl!.isNotEmpty) continue;

      final cleaned = ThumbnailService.extractCleanQuery(item.title);
      if (cleaned.cleanTitle.length < 2) continue;

      // Instant match with already-selected Movie/Series info poster (zero network!)
      if (selectedPoster != null &&
          selectedPoster.isNotEmpty &&
          selectedTitles.any(
            (t) =>
                t == cleaned.cleanTitle.toLowerCase() ||
                cleaned.cleanTitle.toLowerCase().contains(t) ||
                t.contains(cleaned.cleanTitle.toLowerCase()),
          )) {
        _resolvedThumbnails[item.id] = selectedPoster;
        continue;
      }

      // Instant hit from in-memory cache
      final cached = _thumbnailService.getCached(item.title);
      if (cached != null) {
        _resolvedThumbnails[item.id] = cached;
        continue;
      }

      final key = ThumbnailService.cacheKeyFor(cleaned);
      groups.putIfAbsent(key, () => []).add(item);
      sampleTitleByGroup.putIfAbsent(key, () => item.title);
    }

    if (mounted && _resolvedThumbnails.isNotEmpty) {
      setState(() {});
    }

    // Fetch up to 12 distinct titles in parallel (fast & polite)
    final entries = groups.entries.take(12).toList();
    if (entries.isEmpty) return;

    await Future.wait(
      entries.map((entry) async {
        final sampleTitle = sampleTitleByGroup[entry.key]!;
        final url = await _thumbnailService.resolveForTitle(sampleTitle);
        if (!mounted || gen != _thumbGeneration || url == null || url.isEmpty) return;
        setState(() {
          for (final item in entry.value) {
            _resolvedThumbnails[item.id] = url;
          }
        });
      }),
    );
  }

  Future<void> _saveForLater({MovieSuggestion? overrideMedia}) async {
    final l10n = AppL10n.of(context);
    final rawQuery = _torrentQueryCtrl.text.trim();
    final m = overrideMedia ?? _selectedMedia;
    // If the user typed a custom/special query (different from the base movie title),
    // save that exact special search so relaunching replays it verbatim.
    final isSpecialQuery = rawQuery.isNotEmpty &&
        (m == null ||
            (rawQuery.toLowerCase() != m.titleFr.toLowerCase() &&
                rawQuery.toLowerCase() !=
                    '${m.titleFr}${m.year != null ? ' ${m.year}' : ''}'.toLowerCase()));
    final titleFr = isSpecialQuery ? rawQuery : (m?.titleFr ?? rawQuery);
    if (titleFr.isEmpty) {
      _showSnack(l10n.t('enter_title_first'));
      return;
    }
    final titleOrig = !isSpecialQuery
        ? (m?.titleEn ??
            (m != null && m.titleOriginal.toLowerCase() != titleFr.toLowerCase()
                ? m.titleOriginal
                : null))
        : null;
    final nowUtc = DateTime.now().toUtc();

    final added = await widget.storage.addToWatchlist(
      WatchlistItem(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        titleFr: titleFr,
        titleOriginal: titleOrig,
        titleEn: isSpecialQuery ? null : m?.titleEn,
        titleEs: isSpecialQuery ? null : m?.titleEs,
        posterUrl: m?.posterUrl,
        mediaType: isSpecialQuery ? MediaType.other : (m?.mediaType ?? MediaType.other),
        tvMazeId: m?.tvMazeId,
        seriesStatus: m?.seriesStatus,
        seasonCount: m?.seasonCount,
        nextSeasonInfo: m?.nextSeasonInfo,
        nextReleaseDate: m?.nextReleaseDate,
        languages: const [LanguageFilter.all],
        year: m?.year,
        found: _hasSearchedTorrents && _results.isNotEmpty,
        lastResultCount: _hasSearchedTorrents ? _results.length : 0,
        createdAt: nowUtc,
        lastCheckedAt: _hasSearchedTorrents ? nowUtc : null,
      ),
    );
    widget.onDataChanged();
    _showSnack(
      added
          ? l10n.t('saved_watchlist', {'title': titleFr})
          : l10n.t('already_watchlist', {'title': titleFr}),
    );
  }

  bool _matchesTagFilters(TorrentResult item) =>
      ReleaseParser.matchesTagFilters(item, _filters);

  List<TorrentResult> get _filteredAndSortedResults {
    final list = _results.where(_matchesTagFilters).toList();
    int compareDates(TorrentResult a, TorrentResult b, {required bool descending}) {
      final da = ReleaseParser.parsePublishedDate(a.publishedAt);
      final db = ReleaseParser.parsePublishedDate(b.publishedAt);
      if (da == null && db == null) return b.seeders.compareTo(a.seeders);
      if (da == null) return 1;
      if (db == null) return -1;
      final cmp = descending ? db.compareTo(da) : da.compareTo(db);
      return cmp != 0 ? cmp : b.seeders.compareTo(a.seeders);
    }

    list.sort((a, b) {
      return switch (_sortMode) {
        _SortMode.seeders => b.seeders.compareTo(a.seeders),
        _SortMode.dateDesc => compareDates(a, b, descending: true),
        _SortMode.dateAsc => compareDates(a, b, descending: false),
        _SortMode.quality =>
          ReleaseParser.qualityRank(b.quality).compareTo(ReleaseParser.qualityRank(a.quality)),
        _SortMode.sizeDesc => b.sizeBytes.compareTo(a.sizeBytes),
        _SortMode.sizeAsc =>
          (a.sizeBytes == 0 ? 1 << 60 : a.sizeBytes).compareTo(b.sizeBytes == 0 ? 1 << 60 : b.sizeBytes),
      };
    });
    return list;
  }

  static String _labelForLangCode(String code) {
    return switch (code.toUpperCase()) {
      'FR' => 'Français',
      'EN' => 'English',
      'ES' => 'Español',
      'MULTI' => 'MULTI',
      'DE' => 'Deutsch',
      'NL' => 'Nederlands',
      'IT' => 'Italiano',
      'PT' => 'Português',
      'JA' || 'JP' => '日本語',
      _ => code.toUpperCase(),
    };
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

  Future<void> _openSandbox(TorrentResult item) async {
    await showDialog<void>(
      context: context,
      builder: (_) => SandboxDialog(
        torrent: item,
        settings: widget.storage.settings,
        storage: widget.storage,
        onSentToSeedr: widget.onDataChanged,
        onSeedrTransferStarted: widget.onSeedrTransferStarted,
      ),
    );
  }

  Future<void> _sendToSeedr(TorrentResult item) async {
    final l10n = AppL10n.of(context);
    final seedr = SeedrService(storage: widget.storage);
    if (!seedr.isConnected) {
      _showSnack(l10n.t('connect_seedr_first'));
      widget.onOpenSeedr?.call();
      return;
    }

    final magnet = item.magnetUrl;
    final hasMagnet = magnet != null && magnet.isNotEmpty;
    final hasTorrentFile = item.torrentUrl != null || item.infoHash != null;
    if (!hasMagnet && !hasTorrentFile) {
      _showSnack(l10n.t('use_sandbox_for_seedr'));
      return;
    }

    final chosen = await SeedrPickerDialog.show(
      context,
      storage: widget.storage,
      torrentTitle: item.title,
      torrentSizeBytes: item.sizeBytes,
    );
    if (chosen == null || !mounted) return;

    try {
      _showSnack(l10n.t('sending_to_seedr', {'account': chosen.displayName}));
      String msg;
      if (hasMagnet) {
        msg = await seedr.addMagnet(magnet, account: chosen);
      } else {
        final res = await SandboxWorker.fetchAndSanitize(
          torrentUrl: item.torrentUrl,
          infoHash: item.infoHash,
          strictVideoOnly: false,
          blockArchives: false,
        );
        if (!res.report.safeToDownload || res.sanitizedBytes == null) {
          final reason = res.report.blockedReasons.isNotEmpty
              ? res.report.blockedReasons.first
              : l10n.t('sandbox_blocked');
          _showSnack(reason);
          return;
        }
        msg = await seedr.addTorrentBytes(
          res.sanitizedBytes!,
          item.title,
          account: chosen,
        );
      }
      await widget.storage.setActiveSeedrAccount(chosen.id);
      widget.onSeedrTransferStarted?.call(chosen.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(
              msg == SeedrService.queuedSentinel
                  ? l10n.t('seedr_queued_snack', {'account': chosen.displayName})
                  : l10n.t('sent_to_seedr', {'account': chosen.displayName, 'msg': msg}),
            ),
          ),
        );
    } catch (e) {
      _showSnack('$e');
    }
  }

  Future<void> _openNfo(TorrentResult item) async {
    await showDialog<void>(
      context: context,
      builder: (_) => NfoDialog(torrent: item),
    );
  }

  Future<void> _copyMagnet(String magnet) async {
    final l10n = AppL10n.of(context);
    await Clipboard.setData(ClipboardData(text: magnet));
    _showSnack(l10n.t('magnet_copied'));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final visibleResults = _filteredAndSortedResults;
    final canReset = _torrentQueryCtrl.text.isNotEmpty ||
        _selectedMedia != null ||
        _results.isNotEmpty;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth > 980
            ? (constraints.maxWidth - 980) / 2 + 16
            : 16.0;
        return ListView(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
          children: [
            if (_selectedMedia != null) ...[
              _buildSelectedMediaInfoCard(l10n, _selectedMedia!),
              const SizedBox(height: 12),
            ],

            // Dedicated Torrent Search Card
            Card(
              color: const Color(0xFF13203B),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: const BorderSide(
                  color: Color(0xFF38BDF8),
                  width: 1.2,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.travel_explore, color: Color(0xFF22C55E), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.t('torrent_section_title'),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                        if (canReset)
                          TextButton.icon(
                            onPressed: _resetAllToZero,
                            icon: const Icon(Icons.refresh, size: 17),
                            label: Text(l10n.t('new_search')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.t('torrent_section_subtitle'),
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('torrent_query_field'),
                      controller: _torrentQueryCtrl,
                      focusNode: _torrentQueryFocus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _performTorrentSearch(),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: l10n.t('torrent_query_label'),
                        hintText: l10n.t('torrent_query_hint'),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: _torrentQueryCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: l10n.t('clear_query'),
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setState(() => _torrentQueryCtrl.clear()),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: _searchingTorrents ? null : _performTorrentSearch,
                          icon: _searchingTorrents
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.search, size: 18),
                          label: Text(
                            _hasSearchedTorrents
                                ? l10n.t('rerun_torrent_search')
                                : l10n.t('launch_torrent_search'),
                          ),
                        ),
                        if (_selectedMedia != null || _torrentQueryCtrl.text.trim().isNotEmpty)
                          OutlinedButton.icon(
                            onPressed: _saveForLater,
                            icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                            label: Text(l10n.t('save_for_later')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // Quick filters card (NO language filter!)
            if (_results.isNotEmpty) ...[
              _buildCategorizedFiltersCard(l10n, visibleResults.length),
              const SizedBox(height: 12),
            ],

            if (_searchingTorrents)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(l10n.t('searching_torrents')),
                    ],
                  ),
                ),
              )
            else if (_hasSearchedTorrents && _results.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.movie_filter_outlined, size: 44, color: Color(0xFF94A3B8)),
                      const SizedBox(height: 10),
                      Text(
                        _selectedMedia == null
                            ? l10n.t('no_torrents_any')
                            : (_selectedMedia!.mediaType == MediaType.series
                                ? l10n.t('no_torrents_series')
                                : l10n.t('no_torrents_movie')),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.t('no_torrents_hint'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Color(0xFF94A3B8)),
                      ),
                      if (_indexerErrors.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _buildIndexerErrorsChip(l10n),
                      ],
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: _saveForLater,
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: Text(l10n.t('save_for_later')),
                          ),
                          OutlinedButton.icon(
                            onPressed: _resetAllToZero,
                            icon: const Icon(Icons.refresh),
                            label: Text(l10n.t('new_search')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else if (_results.isNotEmpty && visibleResults.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Icon(Icons.filter_alt_off_outlined, size: 40, color: Color(0xFF94A3B8)),
                      const SizedBox(height: 8),
                      Text(
                        '${l10n.t('no_filtered_results', {'count': '${_results.length}'})}'
                        '${_filters.excludeCam ? l10n.t('cam_excluded_note') : ''}.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          FilledButton.icon(
                            onPressed: _clearAllTagFilters,
                            icon: const Icon(Icons.restart_alt),
                            label: Text(l10n.t('show_all')),
                          ),
                          OutlinedButton.icon(
                            onPressed: _saveForLater,
                            icon: const Icon(Icons.bookmark_add_outlined),
                            label: Text(l10n.t('save_for_later')),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              )
            else if (visibleResults.isNotEmpty) ...[
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      Text(
                        l10n.t('results_summary', {
                          'visible': '${visibleResults.length}',
                          'total': '${_results.length}',
                          'indexers': _formatSourcesBreakdown(),
                        }),
                        style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 13),
                      ),
                      if (_indexerErrors.isNotEmpty) _buildIndexerErrorsChip(l10n),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      DropdownButton<_SortMode>(
                        value: _sortMode,
                        underline: const SizedBox.shrink(),
                        items: [
                          DropdownMenuItem(
                            value: _SortMode.seeders,
                            child: Text(l10n.t('sort_seeders')),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.dateDesc,
                            child: Text(l10n.t('sort_date_desc')),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.dateAsc,
                            child: Text(l10n.t('sort_date_asc')),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.quality,
                            child: Text(l10n.t('sort_quality')),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.sizeDesc,
                            child: Text(l10n.t('sort_size_desc')),
                          ),
                          DropdownMenuItem(
                            value: _SortMode.sizeAsc,
                            child: Text(l10n.t('sort_size_asc')),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _sortMode = v);
                        },
                      ),
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: _saveForLater,
                        icon: const Icon(Icons.bookmark_add_outlined, size: 18),
                        label: Text(l10n.t('later_short')),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...visibleResults.map((item) => _buildResultCard(l10n, item)),
            ],
          ],
        );
      },
    );
  }

  String _formatSourcesBreakdown() {
    final active = _countsByIndexer.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    if (active.isNotEmpty) {
      return active.map((e) => '${e.key} (${e.value})').join(', ');
    }
    return _queriedIndexers.join(', ');
  }

  Widget _buildIndexerErrorsChip(AppL10n l10n) {
    final tooltipText = _indexerErrors.entries.map((e) => '${e.key}: ${e.value}').join('\n');
    return Tooltip(
      message: tooltipText,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: () => _showSourceErrorsDialog(l10n),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFF451A03),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFFF59E0B)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.warning_amber_rounded, size: 13, color: Color(0xFFFDE68A)),
              const SizedBox(width: 4),
              Text(
                l10n.t('sources_errors_chip', {'count': '${_indexerErrors.length}'}),
                style: const TextStyle(
                  color: Color(0xFFFDE68A),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSourceErrorsDialog(AppL10n l10n) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111C33),
        title: Text(l10n.t('sources_errors_title')),
        content: SizedBox(
          width: 440,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: _indexerErrors.entries
                  .map(
                    (e) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.key,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          Text(
                            e.value,
                            style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close')),
          ),
        ],
      ),
    );
  }

  Widget _buildPoster(String? posterUrl, {double width = 62, double height = 92}) {
    if (posterUrl == null || posterUrl.isEmpty) {
      return Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFF172542),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF243559)),
        ),
        child: Icon(
          _mediaType == MediaType.series ? Icons.tv_outlined : Icons.movie_outlined,
          color: const Color(0xFF94A3B8),
          size: 30,
        ),
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Image.network(
        posterUrl,
        width: width,
        height: height,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: width,
          height: height,
          color: const Color(0xFF172542),
          child: const Icon(Icons.movie_outlined, color: Color(0xFF94A3B8), size: 30),
        ),
      ),
    );
  }

  Widget _flagPill(String langCode, String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CountryFlag(code: langCode, width: 17, height: 12),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildSeriesBadges(AppL10n l10n, MovieSuggestion s) {
    if (s.mediaType != MediaType.series) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 5,
        children: [
          if (s.seasonCount != null)
            _pill(
              '📺 ${s.seasonCount} ${s.seasonCount! > 1 ? l10n.t('season_plural') : l10n.t('season_singular')}',
              const Color(0xFF1E3A8A),
              const Color(0xFFBFDBFE),
            ),
          if (s.seriesStatus != null && s.seriesStatus!.isNotEmpty)
            _pill(
              s.seriesStatus!,
              s.seriesStatus == 'En cours'
                  ? const Color(0xFF14532D)
                  : const Color(0xFF334155),
              s.seriesStatus == 'En cours'
                  ? const Color(0xFF86EFAC)
                  : const Color(0xFFCBD5E1),
            ),
          if (s.nextSeasonInfo != null && s.nextSeasonInfo!.isNotEmpty)
            _pill(
              '📅 ${s.nextSeasonInfo}',
              const Color(0xFF78350F),
              const Color(0xFFFDE68A),
            ),
        ],
      ),
    );
  }

  /// Displays the selected Movie/Series info card with clickable localized title
  /// buttons that populate the editable Torrent Search box below.
  Widget _buildSelectedMediaInfoCard(AppL10n l10n, MovieSuggestion media) {
    final localizedChoices = <(String? flagCode, String title)>[
      ('FR', media.titleFr),
      if (media.titleEn != null &&
          media.titleEn!.trim().isNotEmpty &&
          media.titleEn!.toLowerCase() != media.titleFr.toLowerCase())
        ('EN', media.titleEn!.trim()),
      if (media.titleEs != null &&
          media.titleEs!.trim().isNotEmpty &&
          media.titleEs!.toLowerCase() != media.titleFr.toLowerCase() &&
          media.titleEs!.toLowerCase() != (media.titleEn ?? '').toLowerCase())
        ('ES', media.titleEs!.trim()),
      if (media.titleOriginal.trim().isNotEmpty &&
          media.titleOriginal.toLowerCase() != media.titleFr.toLowerCase() &&
          media.titleOriginal.toLowerCase() != (media.titleEn ?? '').toLowerCase() &&
          media.titleOriginal.toLowerCase() != (media.titleEs ?? '').toLowerCase())
        (null, media.titleOriginal.trim()),
    ];

    final maxSeasons = (media.seasonCount ?? 0).clamp(0, 10);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPoster(media.posterUrl, width: 74, height: 110),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${media.titleFr}${media.year != null ? ' (${media.year})' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.t('close'),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _selectedMedia = null),
                        icon: const Icon(Icons.close, size: 18),
                      ),
                    ],
                  ),
                  _buildSeriesBadges(l10n, media),
                  const SizedBox(height: 8),
                  Text(
                    l10n.t('click_title_to_fill'),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final (code, title) in localizedChoices)
                        ActionChip(
                          onPressed: () {
                            setState(() => _setTorrentQueryFromTitle(title, year: media.year));
                            _torrentQueryFocus.requestFocus();
                          },
                          avatar: code != null
                              ? CountryFlag(code: code, width: 17, height: 12)
                              : const Icon(Icons.title, size: 15),
                          label: Text(title, style: const TextStyle(fontSize: 12)),
                        ),
                      if (media.year != null)
                        ActionChip(
                          onPressed: () => _appendTokenToTorrentQuery('${media.year}'),
                          label: Text('+ ${media.year}', style: const TextStyle(fontSize: 12)),
                        ),
                    ],
                  ),
                  if (media.mediaType == MediaType.series) ...[
                    const SizedBox(height: 8),
                    Text(
                      l10n.t('append_season_hint'),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var s = 1; s <= (maxSeasons > 0 ? maxSeasons : 5); s++)
                          ActionChip(
                            onPressed: () =>
                                _appendTokenToTorrentQuery('S${s.toString().padLeft(2, '0')}'),
                            label: Text(
                              '+ S${s.toString().padLeft(2, '0')}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ActionChip(
                          onPressed: () => _appendTokenToTorrentQuery('Complete'),
                          label: Text(
                            '+ ${l10n.t('complete_series')}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Persistent quick filters organized cleanly by category (all visible directly).
  Widget _buildCategorizedFiltersCard(AppL10n l10n, int visibleCount) {
    Widget categoryRow(String title, List<Widget> chips) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 112,
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF94A3B8),
                ),
              ),
            ),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: chips,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  l10n.t('quick_filters', {'count': '$visibleCount'}),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                ),
                if (_hasAnyTagFilters)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: _clearAllTagFilters,
                    icon: const Icon(Icons.close, size: 15),
                    label: Text(l10n.t('show_all'), style: const TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            categoryRow(l10n.t('cat_availability'), [
              FilterChip(
                selected: _filters.onlyActiveSeeders,
                onSelected: (v) => _updateFilters(_filters.copyWith(onlyActiveSeeders: v)),
                label: Text(l10n.t('active_seeders'), style: const TextStyle(fontSize: 12)),
              ),
              FilterChip(
                selected: _filters.minTenSeeders,
                onSelected: (v) => _updateFilters(_filters.copyWith(minTenSeeders: v)),
                label: Text(l10n.t('min_10_seeders'), style: const TextStyle(fontSize: 12)),
              ),
            ]),
            categoryRow(l10n.t('cat_max_size'), [
              for (final gb in [1, 2, 5])
                FilterChip(
                  selected: _filters.maxSizeGb == gb,
                  onSelected: (v) => _updateFilters(
                    v ? _filters.copyWith(maxSizeGb: gb) : _filters.copyWith(clearMaxSize: true),
                  ),
                  label: Text('< $gb GB', style: const TextStyle(fontSize: 12)),
                ),
            ]),
            categoryRow(l10n.t('cat_resolution'), [
              for (final res in ['4K', '1080p', '720p', '480p / SD'])
                FilterChip(
                  selected: _filters.resolutions.contains(res),
                  onSelected: (v) => _updateFilters(
                    _filters.copyWith(
                      resolutions: _toggleInList(_filters.resolutions, res, v),
                    ),
                  ),
                  label: Text(res, style: const TextStyle(fontSize: 12)),
                ),
            ]),
            categoryRow(l10n.t('cat_source_codec'), [
              for (final fmt in [
                'HDTV',
                'DVDRip',
                'WEBRip',
                'HDRip',
                'H.264 / x264',
                'x265',
                'AV1',
              ])
                FilterChip(
                  selected: _filters.formats.contains(fmt),
                  onSelected: (v) => _updateFilters(
                    _filters.copyWith(
                      formats: _toggleInList(_filters.formats, fmt, v),
                    ),
                  ),
                  label: Text(fmt, style: const TextStyle(fontSize: 12)),
                ),
            ]),
            categoryRow(l10n.t('cat_version_lang'), [
              for (final ver in ['MULTI', 'FRENCH', 'VO', 'ENGLISH'])
                FilterChip(
                  selected: _filters.versions.contains(ver),
                  onSelected: (v) => _updateFilters(
                    _filters.copyWith(
                      versions: _toggleInList(_filters.versions, ver, v),
                    ),
                  ),
                  label: Text(ver, style: const TextStyle(fontSize: 12)),
                ),
            ]),
            categoryRow(l10n.t('cat_quality'), [
              FilterChip(
                selected: _filters.excludeCam,
                onSelected: (v) => _updateFilters(_filters.copyWith(excludeCam: v)),
                label: Text(l10n.t('exclude_cam'), style: const TextStyle(fontSize: 12)),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  void _openThumbnailPreview(AppL10n l10n, String title, String imageUrl) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF111C33),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 460),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.network(
              imageUrl,
              cacheWidth: 720,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const SizedBox(
                height: 160,
                child: Center(
                  child: Icon(Icons.broken_image_outlined, size: 48, color: Color(0xFF94A3B8)),
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.t('close')),
          ),
        ],
      ),
    );
  }

  static bool _isSafeImageUrl(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) return false;
    final h = uri.host.toLowerCase();
    return h != 'localhost' && !h.endsWith('.local');
  }

  Widget _buildResultCard(AppL10n l10n, TorrentResult item) {
    final isBlocked = item.preScanStatus == SafetyStatus.blocked;
    final is4k = item.quality.toLowerCase().contains('4k') || item.quality.contains('2160p');
    final formattedDate = ReleaseParser.formatPublishedDate(item.publishedAt);
    final rawThumb = item.thumbnailUrl ?? _resolvedThumbnails[item.id];
    final thumbUrl = _isSafeImageUrl(rawThumb) ? rawThumb : null;

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isBlocked ? const Color(0xFFEF4444) : const Color(0xFF243559),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (thumbUrl != null) ...[
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openThumbnailPreview(l10n, item.title, thumbUrl),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    thumbUrl,
                    width: 58,
                    height: 86,
                    cacheWidth: 180,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    item.title,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _pill(
                        item.quality,
                        is4k ? const Color(0xFF4C1D95) : const Color(0xFF0C4A6E),
                        is4k ? const Color(0xFFD8B4FE) : const Color(0xFF7DD3FC),
                      ),
                      // Display crisp vector country flags whenever languages are detected
                      ...item.detectedLanguages.map(
                        (l) => _flagPill(
                          l,
                          _labelForLangCode(l),
                          const Color(0xFF14532D),
                          const Color(0xFF86EFAC),
                        ),
                      ),
                      _pill(item.indexer, const Color(0xFF1E293B), const Color(0xFF94A3B8)),
                      if (isBlocked)
                        _pill(
                          l10n.t('suspicious_badge'),
                          const Color(0xFF7F1D1D),
                          const Color(0xFFFCA5A5),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      Text(
                        l10n.t('size_label', {'size': item.sizeHuman}),
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (item.seeders > 0)
                        Text(
                          l10n.t('seeders_label', {'n': '${item.seeders}'}),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF22C55E),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (item.leechers > 0)
                        Text(
                          l10n.t('leechers_label', {'n': '${item.leechers}'}),
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFFF59E0B),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      if (formattedDate != null)
                        Text(
                          '📅 $formattedDate',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Color(0xFF94A3B8),
                          ),
                        ),
                    ],
                  ),
                  if (item.preScanWarnings.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      item.preScanWarnings.join(' • '),
                      style: TextStyle(
                        fontSize: 12,
                        color: isBlocked ? const Color(0xFFFCA5A5) : const Color(0xFFFCD34D),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (item.magnetUrl != null ||
                          item.torrentUrl != null ||
                          item.infoHash != null)
                        FilledButton.icon(
                          onPressed: isBlocked ? null : () => _sendToSeedr(item),
                          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                          label: Text(l10n.t('send_to_seedr')),
                        ),
                      if (item.torrentUrl != null || item.infoHash != null)
                        OutlinedButton.icon(
                          onPressed: isBlocked ? null : () => _openSandbox(item),
                          icon: const Icon(Icons.folder_open_outlined, size: 18),
                          label: Text(l10n.t('torrent_content_btn')),
                        ),
                      OutlinedButton.icon(
                        onPressed: () => _openNfo(item),
                        icon: const Icon(Icons.description_outlined, size: 18),
                        label: Text(l10n.t('nfo_btn')),
                      ),
                      if (item.magnetUrl != null)
                        OutlinedButton.icon(
                          onPressed: () => _copyMagnet(item.magnetUrl!),
                          icon: const Icon(Icons.link, size: 18),
                          label: Text(l10n.t('copy_magnet')),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pill(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        label,
        style: TextStyle(color: fg, fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
