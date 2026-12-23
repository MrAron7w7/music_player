import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/glass/glass_components.dart';
import '../../core/utils/extensions.dart';
import '../../core/utils/notification_permissions.dart';
import '../../core/utils/search_sort.dart' show sortCollectionSongs;
import '../../data/models/playlist_model.dart';
import '../../data/models/song_model.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/music_providers.dart';
import '../../providers/navigation_providers.dart';
import '../../providers/player_providers.dart';
import '../../providers/settings_providers.dart';
import '../widgets/collection_visuals.dart';
import '../widgets/search_bar_widget.dart';
import '../widgets/song_tile.dart';

enum LibraryCollection { favorites, history }

class LibraryCollectionScreen extends ConsumerStatefulWidget {
  const LibraryCollectionScreen({super.key, required this.collection});

  final LibraryCollection collection;

  @override
  ConsumerState<LibraryCollectionScreen> createState() =>
      _LibraryCollectionScreenState();
}

class _LibraryCollectionScreenState
    extends ConsumerState<LibraryCollectionScreen> {
  final Set<String> _selected = <String>{};
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _selecting = false;
  bool _downloading = false;
  String _searchQuery = '';

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  String get _title => switch (widget.collection) {
    LibraryCollection.favorites => 'Me gusta',
    LibraryCollection.history => 'Historial',
  };

  String get _topBarSubtitle => switch (widget.collection) {
    LibraryCollection.favorites => 'Biblioteca personal',
    LibraryCollection.history => 'Reproducciones recientes',
  };

  String get _sectionTitle => switch (widget.collection) {
    LibraryCollection.favorites => 'Tus favoritos',
    LibraryCollection.history => 'Reproducidas recientemente',
  };

  String get _heroEyebrow => switch (widget.collection) {
    LibraryCollection.favorites => 'Tus favoritos',
    LibraryCollection.history => 'Tu historial',
  };

  String get _heroTitle => switch (widget.collection) {
    LibraryCollection.favorites => 'Las que\namas.',
    LibraryCollection.history => 'Tu recorrido\nmusical.',
  };

  String get _heroSubtitle => switch (widget.collection) {
    LibraryCollection.favorites => 'Cada canción que guardaste con el corazón.',
    LibraryCollection.history => 'De lo más reciente a lo más antiguo.',
  };

  IconData get _icon => switch (widget.collection) {
    LibraryCollection.favorites => Icons.favorite_rounded,
    LibraryCollection.history => Icons.history_rounded,
  };

  Color get _accent => switch (widget.collection) {
    LibraryCollection.favorites => const Color(0xFFE84393),
    LibraryCollection.history => const Color(0xFFF08A3C),
  };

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

  void _clearSelection() {
    setState(() {
      _selected.clear();
      _selecting = false;
    });
  }

  void _toggleSelection(SongModel song) {
    setState(() {
      _selecting = true;
      if (_selected.contains(song.id)) {
        _selected.remove(song.id);
      } else {
        _selected.add(song.id);
      }
      if (_selected.isEmpty) _selecting = false;
    });
  }

  void _toggleSelectAll(List<SongModel> songs, {required bool allSelected}) {
    setState(() {
      if (allSelected) {
        _selected.clear();
        _selecting = false;
      } else {
        _selected
          ..clear()
          ..addAll(songs.map((song) => song.id));
        _selecting = true;
      }
    });
  }

  void _goToTab(int index) {
    ref.read(selectedTabProvider.notifier).state = index;
    context.go('/');
  }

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

  Future<void> _addSelectedToPlaylist(List<SongModel> selectedSongs) async {
    final lists = ref.read(playlistsProvider);
    if (lists.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Crea una playlist primero.')),
      );
      return;
    }
    final target = await showModalBottomSheet<PlaylistModel>(
      context: context,
      useSafeArea: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Añadir a playlist')),
            ...lists.map(
              (playlist) => ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: Text(playlist.name),
                subtitle: Text('${playlist.songs.length} canciones'),
                onTap: () => Navigator.pop(sheetContext, playlist),
              ),
            ),
          ],
        ),
      ),
    );
    if (target == null) return;
    final ids = selectedSongs.map((song) => song.id).toSet();
    final merged = [
      ...target.songs.where((song) => !ids.contains(song.id)),
      ...selectedSongs,
    ];
    await ref
        .read(localRepositoryProvider)
        .updatePlaylist(target, songs: merged);
    ref.invalidate(playlistsProvider);
    if (mounted) {
      _clearSelection();
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Añadidas a ${target.name}')));
    }
  }

  Future<void> _downloadSelected(List<SongModel> selectedSongs) async {
    if (selectedSongs.isEmpty || _downloading) return;
    setState(() => _downloading = true);
    try {
      final result = await ref
          .read(downloadServiceProvider)
          .downloadMany(
            selectedSongs,
            quality: ref.read(musicRepositoryProvider).quality,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '${result.completed} descargadas · ${result.failed} fallidas',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  Future<void> _deleteSelected(List<SongModel> selectedSongs) async {
    final ids = selectedSongs.map((song) => song.id).toSet();
    final repository = ref.read(localRepositoryProvider);
    if (widget.collection == LibraryCollection.favorites) {
      await repository.removeFavorites(ids);
      ref.invalidate(favoritesProvider);
    } else {
      await repository.removeHistory(ids);
      ref.invalidate(historyProvider);
    }
    if (mounted) _clearSelection();
  }

  Future<void> _clearHistory() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Vaciar historial'),
        content: const Text(
          'Se eliminarán todas las canciones del historial. Tus favoritos y playlists no cambiarán.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Vaciar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(localRepositoryProvider).clearHistory();
    ref.invalidate(historyProvider);
  }

  /// Ordena una copia de las canciones según el criterio elegido por el
  /// usuario, sin modificar el orden de inserción original de la colección.
  List<SongModel> _sortSongs(List<SongModel> songs, String order) {
    return sortCollectionSongs(songs, order);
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

  void _showSortOrderSheet() {
    final sortKey = widget.collection == LibraryCollection.favorites
        ? 'favorites'
        : 'history';
    final current = ref.read(sortOrderProvider(sortKey));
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
      final repository = ref.read(localRepositoryProvider);
      final key = sortKey == 'favorites'
          ? AppConstants.sortFavoritesKey
          : AppConstants.sortHistoryKey;
      repository.settings.put(key, selected);
      ref.read(sortOrderProvider(sortKey).notifier).state = selected;
    });
  }

  @override
  Widget build(BuildContext context) {
    final favorites = ref.watch(favoritesProvider);
    final history = ref.watch(historyProvider);
    final source = widget.collection == LibraryCollection.favorites
        ? favorites
        : history;
    final downloads = ref.watch(downloadsProvider).valueOrNull ?? const [];
    final offline = ref.watch(offlineModeProvider);
    final downloadedIds = downloads.map((entry) => entry.song.id).toSet();
    final offlineSongs = offline
        ? source.where((song) => downloadedIds.contains(song.id)).toList()
        : source;
    final searchQuery = _searchQuery.trim();
    final filteredSongs = searchQuery.isEmpty
        ? offlineSongs
        : offlineSongs.where((song) {
            final q = searchQuery.toLowerCase();
            return song.title.toLowerCase().contains(q) ||
                song.artists.join(' ').toLowerCase().contains(q);
          }).toList();
    final sortKey = widget.collection == LibraryCollection.favorites
        ? 'favorites'
        : 'history';
    final sortOrder = ref.watch(sortOrderProvider(sortKey));
    final sortedSongs = _sortSongs(filteredSongs, sortOrder);
    final collectionSongs = _sortSongs(offlineSongs, sortOrder);
    final selectedSongs = sortedSongs
        .where((song) => _selected.contains(song.id))
        .toList();
    final totalDuration = offlineSongs.fold<Duration>(
      Duration.zero,
      (total, song) => total + (song.duration ?? Duration.zero),
    );
    final downloadedCount = offlineSongs
        .where((song) => downloadedIds.contains(song.id))
        .length;
    final covers = offlineSongs
        .take(3)
        .map((song) => song.artworkUrl)
        .toList(growable: false);
    final colors = Theme.of(context).colorScheme;
    final hasCollection = offlineSongs.isNotEmpty;
    final offlineHidden = offline && source.isNotEmpty && !hasCollection;
    final allSelected =
        sortedSongs.isNotEmpty &&
        sortedSongs.every((song) => _selected.contains(song.id));

    final emptyTitle = offlineHidden
        ? widget.collection == LibraryCollection.favorites
              ? 'Sin favoritos\ndescargados'
              : 'Sin historial\ndescargado'
        : widget.collection == LibraryCollection.favorites
        ? 'Tu primer favorito\nte espera'
        : 'Tu recorrido\nempieza aquí';
    final emptyMessage = offlineHidden
        ? widget.collection == LibraryCollection.favorites
              ? 'Descarga tus favoritos o desactiva el modo offline para verlos todos.'
              : 'Descarga parte de tu historial o desactiva el modo offline para verlo completo.'
        : widget.collection == LibraryCollection.favorites
        ? 'Guarda canciones con el corazón para tenerlas siempre a mano.'
        : 'Las canciones que reproduzcas aparecerán aquí, listas para volver.';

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
                child: _topBar(
                  context,
                  canSelect: sortedSongs.isNotEmpty,
                  allSelected: allSelected,
                  songs: sortedSongs,
                ),
              ),
              if (!hasCollection)
                SliverToBoxAdapter(
                  child: CollectionEmptyState(
                    accent: _accent,
                    icon: offlineHidden ? Icons.cloud_off_rounded : _icon,
                    title: emptyTitle,
                    message: emptyMessage,
                    actionLabel: offlineHidden
                        ? 'Ver descargas'
                        : 'Explorar música',
                    onAction: offlineHidden
                        ? () => context.push('/downloads')
                        : () => _goToTab(1),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: CollectionHero(
                    accent: _accent,
                    eyebrow: _heroEyebrow,
                    title: _heroTitle,
                    subtitle: _heroSubtitle,
                    meta:
                        '${offlineSongs.length} ${offlineSongs.length == 1 ? 'canción' : 'canciones'} · ${totalDuration.hoursMinutes}',
                    detail: offline
                        ? 'Disponibles sin conexión'
                        : downloadedCount > 0
                        ? '$downloadedCount disponibles sin conexión'
                        : null,
                    covers: covers,
                    emptyIcon: _icon,
                    enabled: collectionSongs.isNotEmpty,
                    onPlay: () => _playAll(collectionSongs, shuffle: false),
                    onShuffle: () => _playAll(collectionSongs, shuffle: true),
                  ),
                ),
                if (offline)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: colors.tertiaryContainer.withValues(
                            alpha: .55,
                          ),
                          borderRadius: BorderRadius.circular(17),
                          border: Border.all(
                            color: colors.tertiary.withValues(alpha: .16),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.cloud_off_rounded,
                                size: 18,
                                color: colors.onTertiaryContainer,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Modo offline: solo se muestran canciones descargadas.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    height: 1.3,
                                    color: colors.onTertiaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: _searchRow(context, sortOrder: sortOrder),
                ),
                if (sortedSongs.isEmpty)
                  SliverToBoxAdapter(
                    child: CollectionEmptyState(
                      accent: _accent,
                      icon: Icons.search_off_rounded,
                      title: 'Sin coincidencias',
                      message:
                          'No encontramos “$searchQuery” en ${_title.toLowerCase()}.',
                      actionLabel: 'Limpiar búsqueda',
                      onAction: _clearSearch,
                    ),
                  )
                else ...[
                  SliverToBoxAdapter(
                    child: _sectionHeader(
                      context,
                      count: sortedSongs.length,
                      sortOrder: sortOrder,
                    ),
                  ),
                  SliverList.builder(
                    itemCount: sortedSongs.length,
                    itemBuilder: (context, index) {
                      final song = sortedSongs[index];
                      return SongTile(
                        song,
                        editorial: true,
                        playQueue: sortedSongs,
                        startIndex: index,
                        selectionMode: _selecting,
                        selected: _selected.contains(song.id),
                        onSelect: () => _toggleSelection(song),
                        onLongPress: _selecting
                            ? null
                            : () => _toggleSelection(song),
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
      bottomNavigationBar: _selecting
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: _SelectionBar(
                selectedCount: selectedSongs.length,
                downloading: _downloading,
                onPlaylist: selectedSongs.isEmpty
                    ? null
                    : () => _addSelectedToPlaylist(selectedSongs),
                onDownload: selectedSongs.isEmpty || _downloading
                    ? null
                    : () => _downloadSelected(selectedSongs),
                onDelete: selectedSongs.isEmpty
                    ? null
                    : () => _deleteSelected(selectedSongs),
                deleteLabel: widget.collection == LibraryCollection.favorites
                    ? 'Quitar de favoritos'
                    : 'Quitar del historial',
              ),
            )
          : null,
    );
  }

  Widget _topBar(
    BuildContext context, {
    required bool canSelect,
    required bool allSelected,
    required List<SongModel> songs,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Row(
        children: [
          CollectionActionButton(
            icon: _selecting ? Icons.close_rounded : Icons.arrow_back_rounded,
            tooltip: _selecting ? 'Cancelar selección' : 'Volver',
            onPressed: () {
              if (_selecting) {
                _clearSelection();
              } else {
                context.pop();
              }
            },
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _selecting ? '${_selected.length} seleccionadas' : _title,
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
                  _selecting
                      ? 'Toca una canción para quitarla'
                      : _topBarSubtitle,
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
          const SizedBox(width: 8),
          if (_selecting)
            CollectionActionButton(
              icon: Icons.select_all_rounded,
              tooltip: allSelected ? 'Quitar selección' : 'Seleccionar todo',
              active: allSelected,
              onPressed: () =>
                  _toggleSelectAll(songs, allSelected: allSelected),
            )
          else ...<Widget>[
            CollectionActionButton(
              icon: Icons.checklist_rounded,
              tooltip: 'Seleccionar canciones',
              onPressed: canSelect
                  ? () => setState(() => _selecting = true)
                  : null,
            ),
            if (widget.collection == LibraryCollection.history) ...[
              const SizedBox(width: 8),
              CollectionMenuButton(
                tooltip: 'Más opciones del historial',
                items: const [
                  PopupMenuItem(
                    value: 'clear',
                    child: Text('Vaciar historial'),
                  ),
                ],
                onSelected: (value) {
                  if (value == 'clear') _clearHistory();
                },
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _searchRow(BuildContext context, {required String sortOrder}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Row(
        children: [
          Expanded(
            child: SearchBarWidget(
              controller: _searchController,
              onChanged: _onSearchChanged,
              onSubmitted: _applySearch,
              hintText: 'Buscar en ${_title.toLowerCase()}',
            ),
          ),
          const SizedBox(width: 10),
          CollectionActionButton(
            icon: Icons.sort_rounded,
            tooltip: 'Ordenar · ${_sortLabel(sortOrder)}',
            active: sortOrder != 'default',
            onPressed: _showSortOrderSheet,
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(
    BuildContext context, {
    required int count,
    required String sortOrder,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
      child: Row(
        children: [
          Text(
            _searchQuery.isEmpty ? _sectionTitle : 'Resultados',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -.35,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              color: colors.outlineVariant.withValues(alpha: .32),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            '$count · ${_shortSortLabel(sortOrder)}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.selectedCount,
    required this.downloading,
    required this.onPlaylist,
    required this.onDownload,
    required this.onDelete,
    required this.deleteLabel,
  });

  final int selectedCount;
  final bool downloading;
  final VoidCallback? onPlaylist;
  final VoidCallback? onDownload;
  final VoidCallback? onDelete;
  final String deleteLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: .35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .16),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: _SelectionAction(
              icon: Icons.playlist_add_rounded,
              label: 'Playlist',
              onPressed: onPlaylist,
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: _SelectionAction(
              icon: downloading
                  ? Icons.hourglass_top_rounded
                  : Icons.download_rounded,
              label: 'Descargar',
              onPressed: onDownload,
            ),
          ),
          const SizedBox(width: 2),
          IconButton.filledTonal(
            tooltip: deleteLabel,
            onPressed: onDelete,
            style: IconButton.styleFrom(
              foregroundColor: colors.error,
              backgroundColor: colors.errorContainer.withValues(alpha: .45),
              minimumSize: const Size(44, 44),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(17),
              ),
            ),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 21),
          ),
        ],
      ),
    );
  }
}

class _SelectionAction extends StatelessWidget {
  const _SelectionAction({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(17)),
      ),
      icon: Icon(icon, size: 18),
      label: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}
