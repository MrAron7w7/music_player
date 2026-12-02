import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/theme/glass/glass_surface.dart';
import '../../core/utils/extensions.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/settings_providers.dart';

String _countLabel(int count, String singular, String plural) =>
    count == 1 ? '1 $singular' : '$count $plural';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final favorites = ref.watch(favoritesProvider);
    final playlists = ref.watch(playlistsProvider);
    final history = ref.watch(historyProvider);
    final downloads = ref.watch(downloadsProvider).valueOrNull ?? const [];
    final offline = ref.watch(offlineModeProvider);
    final downloadedIds = downloads.map((entry) => entry.song.id).toSet();
    final visibleFavorites = offline
        ? favorites.where((song) => downloadedIds.contains(song.id)).toList()
        : favorites;
    final visibleHistory = offline
        ? history.where((song) => downloadedIds.contains(song.id)).toList()
        : history;
    final playlistSongCount = playlists.fold<int>(
      0,
      (total, playlist) => total + playlist.songs.length,
    );
    final downloadDuration = downloads.fold<Duration>(
      Duration.zero,
      (total, entry) => total + (entry.song.duration ?? Duration.zero),
    );
    final favoriteDuration = visibleFavorites.fold<Duration>(
      Duration.zero,
      (total, song) => total + (song.duration ?? Duration.zero),
    );
    final historyDuration = visibleHistory.fold<Duration>(
      Duration.zero,
      (total, song) => total + (song.duration ?? Duration.zero),
    );

    final favoriteCover = visibleFavorites.firstOrNull?.artworkUrl;
    final playlistCover =
        playlists.firstOrNull?.coverUrl ??
        playlists.firstOrNull?.songs.firstOrNull?.artworkUrl;
    final historyCover = visibleHistory.firstOrNull?.artworkUrl;
    final downloadCover = downloads.firstOrNull?.song.artworkUrl;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Tu biblioteca',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -.8,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Estadísticas',
            onPressed: () => context.push('/stats'),
            icon: const Icon(Icons.insights_rounded),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          if (offline)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: GlassSurface(
                  radius: 18,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.cloud_off_rounded,
                          size: 20,
                          color: colors.onTertiaryContainer,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Modo offline: solo se muestran canciones descargadas.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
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
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: MediaQuery.sizeOf(context).width >= 720 ? 3 : 2,
                crossAxisSpacing: 13,
                mainAxisSpacing: 13,
                childAspectRatio: .88,
              ),
              delegate: SliverChildListDelegate([
                _LibrarySectionCard(
                  title: 'Favoritos',
                  subtitle: offline
                      ? 'Tus favoritos disponibles sin conexión'
                      : 'Las canciones que más te gustan',
                  countLabel: _countLabel(
                    visibleFavorites.length,
                    'canción',
                    'canciones',
                  ),
                  detailLabel: favoriteDuration.hoursMinutes,
                  icon: Icons.favorite_rounded,
                  coverUrl: favoriteCover,
                  onTap: () => context.push('/library/favorites'),
                ),
                _LibrarySectionCard(
                  title: 'Playlists',
                  subtitle: 'Colecciones hechas a tu medida',
                  countLabel: _countLabel(
                    playlists.length,
                    'playlist',
                    'playlists',
                  ),
                  detailLabel: _countLabel(
                    playlistSongCount,
                    'canción',
                    'canciones',
                  ),
                  icon: Icons.queue_music_rounded,
                  coverUrl: playlistCover,
                  onTap: () => context.push('/library/playlists'),
                ),
                _LibrarySectionCard(
                  title: 'Historial',
                  subtitle: offline
                      ? 'Lo que has escuchado sin conexión'
                      : 'Vuelve a lo que estabas escuchando',
                  countLabel: _countLabel(
                    visibleHistory.length,
                    'canción',
                    'canciones',
                  ),
                  detailLabel: historyDuration.hoursMinutes,
                  icon: Icons.history_rounded,
                  coverUrl: historyCover,
                  onTap: () => context.push('/library/history'),
                ),
                _LibrarySectionCard(
                  title: 'Descargas',
                  subtitle: downloads.isEmpty
                      ? 'Guarda música para escucharla sin conexión'
                      : 'Tu música disponible en cualquier lugar',
                  countLabel: _countLabel(
                    downloads.length,
                    'canción',
                    'canciones',
                  ),
                  detailLabel: downloads.isEmpty
                      ? 'Sin conexión'
                      : downloadDuration.hoursMinutes,
                  icon: Icons.download_done_rounded,
                  coverUrl: downloadCover,
                  onTap: () => context.push('/downloads'),
                ),
              ]),
            ),
          ),
          const SliverToBoxAdapter(
            child: SizedBox(height: AppConstants.floatingNavInset),
          ),
        ],
      ),
    );
  }
}

class _LibrarySectionCard extends StatelessWidget {
  const _LibrarySectionCard({
    required this.title,
    required this.subtitle,
    required this.countLabel,
    required this.detailLabel,
    required this.icon,
    required this.onTap,
    this.coverUrl,
  });

  final String title;
  final String subtitle;
  final String countLabel;
  final String detailLabel;
  final IconData icon;
  final String? coverUrl;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 7,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (coverUrl != null)
                    CachedNetworkImage(
                      imageUrl: coverUrl!,
                      fit: BoxFit.cover,
                      memCacheWidth: 440,
                      memCacheHeight: 440,
                      fadeInDuration: const Duration(milliseconds: 180),
                      errorWidget: (context, url, error) =>
                          _ArtworkPlaceholder(icon: icon),
                    )
                  else
                    _ArtworkPlaceholder(icon: icon),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x18000000), Color(0x58000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 11,
                    left: 11,
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .35),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .2),
                        ),
                      ),
                      child: Icon(icon, color: Colors.white, size: 19),
                    ),
                  ),
                  Positioned(
                    top: 11,
                    right: 11,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: .42),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        countLabel,
                        maxLines: 1,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 10, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.2,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$detailLabel · $subtitle',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 10,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtworkPlaceholder extends StatelessWidget {
  const _ArtworkPlaceholder({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: 58,
          color: colors.onPrimaryContainer.withValues(alpha: .65),
        ),
      ),
    );
  }
}
