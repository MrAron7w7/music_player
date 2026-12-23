import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/glass/glass_components.dart';
import '../../core/utils/extensions.dart';
import '../../core/utils/helpers.dart';
import '../../core/utils/notification_permissions.dart';
import '../../core/utils/search_sort.dart' show sortCollectionSongs;
import '../../data/models/song_model.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/navigation_providers.dart';
import '../../providers/player_providers.dart';
import '../../providers/search_providers.dart';
import '../../providers/settings_providers.dart';
import '../widgets/collection_visuals.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/song_tile.dart';

class DownloadsScreen extends ConsumerStatefulWidget {
  const DownloadsScreen({super.key});

  @override
  ConsumerState<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends ConsumerState<DownloadsScreen> {
  static const _accent = Color(0xFF0F9E96);

  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 160), () {
      if (!mounted) return;
      final next = value.trim();
      if (next == _searchQuery) return;
      setState(() => _searchQuery = next);
    });
  }

  void _applySearch(String value) {
    _searchDebounce?.cancel();
    final next = value.trim();
    if (next == _searchQuery) return;
    setState(() => _searchQuery = next);
  }

  void _clearSearch() {
    _searchDebounce?.cancel();
    _searchController.clear();
    if (_searchQuery.isEmpty) return;
    setState(() => _searchQuery = '');
  }

  void _goToTab(int index) {
    ref.read(selectedTabProvider.notifier).state = index;
    context.go('/');
  }

  String _sortLabel(String order) => switch (order) {
    'default' => 'Por defecto (recientes)',
    'title' => 'Título A-Z',
    'artist' => 'Artista',
    'duration' => 'Duración',
    _ => 'Por defecto (recientes)',
  };

  String _shortSortLabel(String order) => switch (order) {
    'default' => 'Recientes',
    'title' => 'A-Z',
    'artist' => 'Artista',
    'duration' => 'Duración',
    _ => 'Recientes',
  };

  Future<void> _playAll(List<SongModel> songs, {required bool shuffle}) async {
    if (songs.isEmpty) return;
    final index = shuffle ? math.Random().nextInt(songs.length) : 0;
    final playback = ref
        .read(audioHandlerProvider)
        .playSongs(songs, startIndex: index, shuffle: shuffle);
    if (mounted) context.push('/now-playing');
    unawaited(requestPlaybackNotificationPermission(context: context));
    await playback;
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Borrar todas las descargas'),
        content: const Text(
          'Se eliminarán los archivos descargados. Podrás volver a descargarlos cuando quieras.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Borrar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(downloadServiceProvider).deleteAll();
  }

  void _showSortSheet() {
    final current = ref.read(sortOrderProvider('downloads'));
    final colors = Theme.of(context).colorScheme;
    showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Row(
                  children: [
                    Icon(Icons.sort_rounded, size: 20, color: colors.primary),
                    const SizedBox(width: 10),
                    Text(
                      'Ordenar canciones',
                      style: Theme.of(sheetContext).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              ...const <String>['default', 'title', 'artist', 'duration'].map(
                (value) => ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  leading: Icon(
                    value == current
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: value == current
                        ? Theme.of(sheetContext).colorScheme.primary
                        : null,
                    size: 20,
                  ),
                  title: Text(_sortLabel(value)),
                  onTap: () => Navigator.pop(sheetContext, value),
                ),
              ),
            ],
          ),
        ),
      ),
    ).then((selected) {
      if (selected == null || !mounted) return;
      ref
          .read(localRepositoryProvider)
          .settings
          .put(AppConstants.sortDownloadsKey, selected);
      ref.read(sortOrderProvider('downloads').notifier).state = selected;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final downloads = ref.watch(downloadsProvider).valueOrNull ?? const [];
    final allSongs = downloads.map((entry) => entry.song).toList();
    final bytesById = {
      for (final entry in downloads) entry.song.id: entry.bytes,
    };
    final searchQuery = _searchQuery.trim();
    final rawSongs = searchQuery.isEmpty
        ? allSongs
        : ref
              .watch(localSearchServiceProvider)
              .searchInSongs(allSongs, searchQuery);
    final sortOrder = ref.watch(sortOrderProvider('downloads'));
    final sortedSongs = sortCollectionSongs(rawSongs, sortOrder);
    final allSortedSongs = sortCollectionSongs(allSongs, sortOrder);
    final totalDuration = allSongs.fold<Duration>(
      Duration.zero,
      (total, song) => total + (song.duration ?? Duration.zero),
    );
    final totalBytes = downloads.fold<int>(
      0,
      (total, entry) => total + entry.bytes,
    );
    final downloadService = ref.watch(downloadServiceProvider);
    final covers = allSongs
        .take(3)
        .map(
          (song) =>
              downloadService.localArtworkUri(song.id) ?? song.artworkUrl,
        )
        .toList(growable: false);
    final hasDownloads = allSongs.isNotEmpty;

    return Scaffold(
      body: AmbientBackground(
        color: _accent,
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(
                child: _topBar(context, canClear: hasDownloads),
              ),
              if (!hasDownloads)
                SliverToBoxAdapter(
                  child: CollectionEmptyState(
                    accent: _accent,
                    icon: Icons.download_done_rounded,
                    title: 'Tu música,\nsin conexión',
                    message: 'Descarga canciones, álbumes o playlists para escucharlas donde quieras.',
                    actionLabel: 'Explorar música',
                    onAction: () => _goToTab(1),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: CollectionHero(
                    accent: _accent,
                    eyebrow: 'Sin conexión',
                    title: 'Siempre\ncontigo.',
                    subtitle: 'Tu música, incluso sin internet.',
                    meta:
                        '${allSongs.length} ${allSongs.length == 1 ? 'canción' : 'canciones'} · ${totalDuration.hoursMinutes}',
                    detail: '${formatBytes(totalBytes)} en tu dispositivo',
                    covers: covers,
                    emptyIcon: Icons.download_done_rounded,
                    enabled: allSortedSongs.isNotEmpty,
                    onPlay: () => _playAll(allSortedSongs, shuffle: false),
                    onShuffle: () => _playAll(allSortedSongs, shuffle: true),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: SearchBarWidget(
                            controller: _searchController,
                            onChanged: _onSearchChanged,
                            onSubmitted: _applySearch,
                            hintText: 'Buscar descargas',
                          ),
                        ),
                        const SizedBox(width: 10),
                        CollectionActionButton(
                          icon: Icons.sort_rounded,
                          tooltip: 'Ordenar · ${_sortLabel(sortOrder)}',
                          active: sortOrder != 'default',
                          onPressed: _showSortSheet,
                        ),
                      ],
                    ),
                  ),
                ),
                if (sortedSongs.isEmpty)
                  SliverToBoxAdapter(
                    child: CollectionEmptyState(
                      accent: _accent,
                      icon: Icons.search_off_rounded,
                      title: 'Sin coincidencias',
                      message:
                          'No encontramos “$searchQuery” entre tus descargas.',
                      actionLabel: 'Limpiar búsqueda',
                      onAction: _clearSearch,
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
                      child: Row(
                        children: [
                          Text(
                            searchQuery.isEmpty
                                ? 'En tu dispositivo'
                                : 'Resultados',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.35,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Container(
                              height: 1,
                              color: colors.outlineVariant.withValues(
                                alpha: .32,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            '${sortedSongs.length} · ${_shortSortLabel(sortOrder)}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SliverList.builder(
                    itemCount: sortedSongs.length,
                    itemBuilder: (context, index) {
                      final song = sortedSongs[index];
                      final bytes = bytesById[song.id];
                      return SongTile(
                        song,
                        editorial: true,
                        subtitle: bytes == null
                            ? null
                            : '${artistsText(song.artists)} · ${formatBytes(bytes)}',
                        playQueue: sortedSongs,
                        startIndex: index,
                      );
                    },
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 28)),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, {required bool canClear}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          CollectionActionButton(
            icon: Icons.arrow_back_rounded,
            tooltip: 'Volver',
            onPressed: () => context.pop(),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Descargas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -.55,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  'Música sin conexión',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          if (canClear) ...[
            const SizedBox(width: 8),
            CollectionMenuButton(
              tooltip: 'Más opciones de descargas',
              items: const [
                PopupMenuItem(
                  value: 'clear',
                  child: Text('Borrar todas las descargas'),
                ),
              ],
              onSelected: (value) {
                if (value == 'clear') _clearAll();
              },
            ),
          ],
        ],
      ),
    );
  }
}
