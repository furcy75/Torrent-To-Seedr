import 'package:flutter/material.dart';
import 'package:safetorrent/l10n/app_l10n.dart';
import 'package:safetorrent/models/movie_suggestion.dart';
import 'package:safetorrent/models/torrent_result.dart';
import 'package:safetorrent/models/watchlist_item.dart';
import 'package:safetorrent/services/allocine_service.dart';
import 'package:safetorrent/services/local_storage.dart';
import 'package:safetorrent/ui/widgets/country_flag.dart';

/// Dedicated view for looking up Movie / TV Series metadata (AlloCiné, TVMaze,
/// Wikidata, IMDb), viewing posters, localized titles & season dates, saving
/// to the Watchlist, and sending any chosen title/season directly to Torrent Search.
class MediaInfoScreen extends StatefulWidget {
  const MediaInfoScreen({
    super.key,
    required this.storage,
    required this.onSearchTorrentQuery,
    required this.onDataChanged,
  });

  final LocalStorageService storage;
  final void Function(String query, MovieSuggestion media) onSearchTorrentQuery;
  final VoidCallback onDataChanged;

  @override
  State<MediaInfoScreen> createState() => _MediaInfoScreenState();
}

class _MediaInfoScreenState extends State<MediaInfoScreen> {
  final _allocineService = AllocineService();
  final _infoCtrl = TextEditingController();
  final _infoFocus = FocusNode();

  MediaType _mediaType = MediaType.movie;
  bool _loadingInfo = false;
  bool _hasLookedUpInfo = false;
  List<MovieSuggestion> _suggestions = [];
  MovieSuggestion? _selectedMedia;
  int _infoSeq = 0;

  @override
  void dispose() {
    _infoCtrl.dispose();
    _infoFocus.dispose();
    super.dispose();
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

  void _reset() {
    _infoSeq++;
    setState(() {
      _infoCtrl.clear();
      _loadingInfo = false;
      _hasLookedUpInfo = false;
      _suggestions = [];
      _selectedMedia = null;
    });
    _infoFocus.requestFocus();
  }

  Future<void> _lookupMediaInfo() async {
    final l10n = AppL10n.of(context);
    final query = _infoCtrl.text.trim();
    if (query.isEmpty) {
      _showSnack(
        _mediaType == MediaType.series
            ? l10n.t('enter_series_first')
            : l10n.t('enter_movie_first'),
      );
      _infoFocus.requestFocus();
      return;
    }
    FocusScope.of(context).unfocus();

    final seq = ++_infoSeq;
    setState(() {
      _loadingInfo = true;
      _hasLookedUpInfo = true;
      _suggestions = [];
      _selectedMedia = null;
    });

    try {
      final hits = await _allocineService.resolveTitles(query, mediaType: _mediaType);
      if (!mounted || seq != _infoSeq) return;
      setState(() {
        _loadingInfo = false;
        _suggestions = hits;
      });
    } catch (_) {
      if (mounted && seq == _infoSeq) {
        setState(() => _loadingInfo = false);
      }
    }
  }

  Future<void> _saveToWatchlist(MovieSuggestion media) async {
    final l10n = AppL10n.of(context);
    final exists = widget.storage.watchlist.any(
      (w) =>
          w.titleFr.toLowerCase() == media.titleFr.toLowerCase() &&
          w.mediaType == media.mediaType,
    );
    if (exists) {
      _showSnack(l10n.t('already_watchlist', {'title': media.titleFr}));
      return;
    }
    await widget.storage.addToWatchlist(
      WatchlistItem(
        id: '${DateTime.now().microsecondsSinceEpoch}',
        titleFr: media.titleFr,
        titleOriginal: media.titleOriginal,
        titleEn: media.titleEn,
        titleEs: media.titleEs,
        posterUrl: media.posterUrl,
        mediaType: media.mediaType,
        tvMazeId: media.tvMazeId,
        seriesStatus: media.seriesStatus,
        seasonCount: media.seasonCount,
        nextSeasonInfo: media.nextSeasonInfo,
        nextReleaseDate: media.nextReleaseDate,
        year: media.year,
        languages: const [LanguageFilter.all],
        createdAt: DateTime.now().toUtc(),
      ),
    );
    widget.onDataChanged();
    _showSnack(l10n.t('saved_watchlist', {'title': media.titleFr}));
  }

  void _sendTitleToSearch(MovieSuggestion media, String title, {String? suffix}) {
    final clean = title.trim();
    var query = (media.year != null && media.mediaType == MediaType.movie && suffix == null)
        ? '$clean ${media.year}'
        : clean;
    if (suffix != null && suffix.isNotEmpty) {
      query = '$query $suffix';
    }
    widget.onSearchTorrentQuery(query, media);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppL10n.of(context);
    final isSeries = _mediaType == MediaType.series;
    final canReset = _infoCtrl.text.isNotEmpty || _selectedMedia != null || _hasLookedUpInfo;

    return LayoutBuilder(
      builder: (context, constraints) {
        final hPad = constraints.maxWidth > 980
            ? (constraints.maxWidth - 980) / 2 + 16
            : 16.0;
        return ListView(
          padding: EdgeInsets.symmetric(horizontal: hPad, vertical: 16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.movie_filter_outlined, color: Color(0xFF38BDF8), size: 22),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.t('info_section_title'),
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5),
                          ),
                        ),
                        if (canReset)
                          TextButton.icon(
                            onPressed: _reset,
                            icon: const Icon(Icons.refresh, size: 17),
                            label: Text(l10n.t('new_search')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.t('info_section_subtitle'),
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          selected: _mediaType == MediaType.movie,
                          onSelected: (_) => setState(() => _mediaType = MediaType.movie),
                          avatar: const Icon(Icons.movie_outlined, size: 17),
                          label: Text(l10n.t('movies')),
                        ),
                        ChoiceChip(
                          selected: _mediaType == MediaType.series,
                          onSelected: (_) => setState(() => _mediaType = MediaType.series),
                          avatar: const Icon(Icons.tv_outlined, size: 17),
                          label: Text(l10n.t('tv_series')),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('info_lookup_field'),
                      controller: _infoCtrl,
                      focusNode: _infoFocus,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _lookupMediaInfo(),
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        labelText: isSeries ? l10n.t('series_name') : l10n.t('movie_name'),
                        hintText: isSeries ? l10n.t('series_hint') : l10n.t('movie_hint'),
                        prefixIcon: Icon(isSeries ? Icons.tv_outlined : Icons.movie_outlined),
                        suffixIcon: _infoCtrl.text.isNotEmpty
                            ? IconButton(
                                tooltip: l10n.t('clear_query'),
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () => setState(() => _infoCtrl.clear()),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: FilledButton.icon(
                        onPressed: _loadingInfo ? null : _lookupMediaInfo,
                        icon: _loadingInfo
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.manage_search),
                        label: Text(
                          isSeries ? l10n.t('identify_series') : l10n.t('identify_movie'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_selectedMedia != null) ...[
              const SizedBox(height: 14),
              _buildSelectedMediaCard(l10n, _selectedMedia!),
            ] else if (_loadingInfo) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const CircularProgressIndicator(),
                      const SizedBox(height: 12),
                      Text(
                        isSeries ? l10n.t('loading_series_db') : l10n.t('loading_movie_db'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (_hasLookedUpInfo && _suggestions.isEmpty) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    l10n.t('no_match_found'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Color(0xFF94A3B8)),
                  ),
                ),
              ),
            ] else if (_suggestions.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                isSeries ? l10n.t('step2_series_prompt') : l10n.t('step2_movie_prompt'),
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
              ),
              const SizedBox(height: 8),
              ..._suggestions.map((s) => _buildSuggestionCard(l10n, s)),
            ],
          ],
        );
      },
    );
  }

  Widget _buildPoster(String? url, {double width = 64, double height = 96}) {
    final uri = url != null ? Uri.tryParse(url) : null;
    if (uri != null && uri.scheme == 'https' && uri.host.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url!,
          width: width,
          height: height,
          cacheWidth: 200,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _posterFallback(width, height),
        ),
      );
    }
    return _posterFallback(width, height);
  }

  Widget _posterFallback(double width, double height) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: const Color(0xFF1E293B),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.movie_creation_outlined, color: Color(0xFF64748B)),
    );
  }

  Widget _flagPill(String flagCode, String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CountryFlag(code: flagCode, width: 16, height: 11),
          const SizedBox(width: 6),
          Flexible(
            child: SelectableText(
              text,
              style: TextStyle(fontSize: 11.5, color: fg, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(text, style: TextStyle(fontSize: 11.5, color: fg, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildSeriesBadges(AppL10n l10n, MovieSuggestion m) {
    if (m.mediaType != MediaType.series) return const SizedBox.shrink();
    final badges = <Widget>[];
    if (m.seasonCount != null && m.seasonCount! > 0) {
      badges.add(
        _pill(
          '📺 ${m.seasonCount} ${m.seasonCount == 1 ? l10n.t('season_singular') : l10n.t('season_plural')}',
          const Color(0xFF1E3A5F),
          const Color(0xFF7DD3FC),
        ),
      );
    }
    if (m.seriesStatus != null && m.seriesStatus!.isNotEmpty) {
      badges.add(_pill(m.seriesStatus!, const Color(0xFF1E293B), const Color(0xFFCBD5E1)));
    }
    if (m.nextSeasonInfo != null && m.nextSeasonInfo!.isNotEmpty) {
      badges.add(
        _pill('🗓️ ${m.nextSeasonInfo}', const Color(0xFF422006), const Color(0xFFFCD34D)),
      );
    }
    if (badges.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(spacing: 6, runSpacing: 5, children: badges),
    );
  }

  Widget _buildSuggestionCard(AppL10n l10n, MovieSuggestion s) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPoster(s.posterUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          '${s.titleFr}${s.year != null ? ' (${s.year})' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                        ),
                      ),
                      Text(
                        s.source,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _flagPill('FR', 'FR : ${s.titleFr}', const Color(0xFF172542), const Color(0xFFE2E8F0)),
                      if (s.titleEn != null && s.titleEn!.isNotEmpty)
                        _flagPill('EN', 'EN : ${s.titleEn}', const Color(0xFF172542), const Color(0xFF7DD3FC)),
                      if (s.titleEs != null && s.titleEs!.isNotEmpty)
                        _flagPill('ES', 'ES : ${s.titleEs}', const Color(0xFF172542), const Color(0xFFFCD34D)),
                      if (s.titleOriginal.toLowerCase() != s.titleFr.toLowerCase() &&
                          s.titleOriginal.toLowerCase() != (s.titleEn ?? '').toLowerCase() &&
                          s.titleOriginal.toLowerCase() != (s.titleEs ?? '').toLowerCase())
                        _pill('VO : ${s.titleOriginal}', const Color(0xFF172542), const Color(0xFFD8B4FE)),
                    ],
                  ),
                  _buildSeriesBadges(l10n, s),
                  if (s.synopsis != null && s.synopsis!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      s.synopsis!,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: () => setState(() => _selectedMedia = s),
                        icon: const Icon(Icons.search, size: 17),
                        label: Text(l10n.t('pick_this_title')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => _saveToWatchlist(s),
                        icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                        label: Text(l10n.t('save_for_later')),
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

  Widget _buildSelectedMediaCard(AppL10n l10n, MovieSuggestion media) {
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
            _buildPoster(media.posterUrl, width: 78, height: 116),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: SelectableText(
                          '${media.titleFr}${media.year != null ? ' (${media.year})' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _selectedMedia = null),
                        child: Text(
                          media.mediaType == MediaType.series
                              ? l10n.t('change_series')
                              : l10n.t('change_movie'),
                        ),
                      ),
                    ],
                  ),
                  _buildSeriesBadges(l10n, media),
                  if (media.synopsis != null && media.synopsis!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      media.synopsis!,
                      style: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text(
                    l10n.t('click_title_to_fill'),
                    style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: localizedChoices.map((choice) {
                      return FilledButton.tonalIcon(
                        onPressed: () => _sendTitleToSearch(media, choice.$2),
                        icon: choice.$1 != null
                            ? CountryFlag(code: choice.$1!, width: 18, height: 12)
                            : const Icon(Icons.search, size: 15),
                        label: Text(choice.$2),
                      );
                    }).toList(),
                  ),
                  if (media.mediaType == MediaType.series && maxSeasons > 0) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.t('append_season_hint'),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var s = 1; s <= maxSeasons; s++)
                          ActionChip(
                            label: Text('S${s.toString().padLeft(2, '0')}'),
                            onPressed: () => _sendTitleToSearch(
                              media,
                              media.titleFr,
                              suffix: 'S${s.toString().padLeft(2, '0')}',
                            ),
                          ),
                        ActionChip(
                          label: Text(l10n.t('complete_series')),
                          onPressed: () => _sendTitleToSearch(
                            media,
                            media.titleFr,
                            suffix: 'Complete',
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => _saveToWatchlist(media),
                    icon: const Icon(Icons.bookmark_add_outlined, size: 17),
                    label: Text(l10n.t('save_for_later')),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
