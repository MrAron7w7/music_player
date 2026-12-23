import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/glass/glass_components.dart';
import '../../core/utils/extensions.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/player_providers.dart';
import '../../providers/settings_providers.dart';
import '../widgets/album_art.dart';

String _countLabel(int count, String singular, String plural) =>
    count == 1 ? '1 $singular' : '$count $plural';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final side = width >= 840
        ? (width - 720) / 2
        : width >= 600
        ? 24.0
        : 16.0;
    final favorites = ref.watch(favoritesProvider);
    final playlists = ref.watch(playlistsProvider);
    final history = ref.watch(historyProvider);
    final downloads = ref.watch(downloadsProvider).valueOrNull ?? const [];
    final offline = ref.watch(offlineModeProvider);
    final dynamicTheme = ref.watch(dynamicThemeProvider);
    final albumColor = dynamicTheme
        ? ref.watch(albumArtColorProvider.select((state) => state.valueOrNull))
        : null;
    final accent = albumColor ?? colors.primary;
    final headerAccent = theme.brightness == Brightness.dark
        ? Color.lerp(accent, Colors.white, .34)!
        : Color.lerp(accent, Colors.black, .18)!;

    final downloadedIds = downloads.map((entry) => entry.song.id).toSet();
    final visibleFavorites = offline
        ? favorites.where((song) => downloadedIds.contains(song.id)).toList()
        : favorites;
    final visibleHistory = offline
        ? history.where((song) => downloadedIds.contains(song.id)).toList()
        : history;
    final offlineFavorites =
        offline && visibleFavorites.isEmpty && favorites.isNotEmpty;
    final offlineHistory =
        offline && visibleHistory.isEmpty && history.isNotEmpty;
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
    final favoriteCovers = visibleFavorites
        .skip(1)
        .take(2)
        .map((song) => song.artworkUrl)
        .whereType<String>()
        .toList(growable: false);
    final playlistCover =
        playlists.firstOrNull?.coverUrl ??
        playlists.firstOrNull?.songs.firstOrNull?.artworkUrl;
    final historyCover = visibleHistory.firstOrNull?.artworkUrl;
    final downloadCover = downloads.firstOrNull?.song.artworkUrl;
    final summary =
        '${_countLabel(visibleFavorites.length, 'favorito', 'favoritos')}  ·  '
        '${_countLabel(playlists.length, 'playlist', 'playlists')}  ·  '
        '${_countLabel(downloads.length, 'descarga', 'descargas')}';

    return Scaffold(
      body: AmbientBackground(
        color: accent,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverList.list(
              children: [
                _LibraryHeader(
                  side: side,
                  accent: headerAccent,
                  summary: summary,
                  onStats: () => context.push('/stats'),
                ),
                if (offline) _OfflineNote(side: side),
                _FavoritesHero(
                  side: side,
                  accent: accent,
                  countLabel: _countLabel(
                    visibleFavorites.length,
                    'canción',
                    'canciones',
                  ),
                  durationLabel: favoriteDuration.hoursMinutes,
                  coverUrl: favoriteCover,
                  covers: favoriteCovers,
                  hasItems: visibleFavorites.isNotEmpty,
                  emptyTitle: offlineFavorites
                      ? 'Sin favoritos\ndescargados.'
                      : 'Tu primer\nfavorito.',
                  emptyMeta: offlineFavorites
                      ? 'Descárgalos para verlos aquí'
                      : 'Toca para empezar',
                  onTap: () => context.push('/library/favorites'),
                ),
                _CollectionsHeader(side: side),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: side),
                  child: SizedBox(
                    height: 300,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 11,
                          child: _PlaylistFeatureCard(
                            accent: accent,
                            coverUrl: playlistCover,
                            playlistCount: playlists.length,
                            songCount: playlistSongCount,
                            onTap: () => context.push('/library/playlists'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 10,
                          child: Column(
                            children: [
                              Expanded(
                                child: _CompactCollectionCard(
                                  title: 'Historial',
                                  countLabel: _countLabel(
                                    visibleHistory.length,
                                    'canción',
                                    'canciones',
                                  ),
                                  detailLabel: visibleHistory.isEmpty
                                      ? (offlineHistory
                                            ? 'Sin historial descargado'
                                            : 'Aún no hay reproducciones')
                                      : '${historyDuration.hoursMinutes} de música',
                                  icon: Icons.history_rounded,
                                  coverUrl: historyCover,
                                  tint: colors.tertiary,
                                  onTap: () => context.push('/library/history'),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Expanded(
                                child: _CompactCollectionCard(
                                  title: 'Descargas',
                                  countLabel: _countLabel(
                                    downloads.length,
                                    'canción',
                                    'canciones',
                                  ),
                                  detailLabel: downloads.isEmpty
                                      ? 'Escucha sin conexión'
                                      : '${downloadDuration.hoursMinutes} sin conexión',
                                  icon: Icons.download_done_rounded,
                                  coverUrl: downloadCover,
                                  tint: colors.primary,
                                  onTap: () => context.push('/downloads'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SizedBox(height: 150),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LibraryHeader extends StatelessWidget {
  const _LibraryHeader({
    required this.side,
    required this.accent,
    required this.summary,
    required this.onStats,
  });

  final double side;
  final Color accent;
  final String summary;
  final VoidCallback onStats;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(side + 6, 14, side, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 18),
          Row(
            children: [
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Tu música,\n'),
                    TextSpan(
                      text: 'curada por ti.',
                      style: TextStyle(color: accent),
                    ),
                  ],
                ),
                style: theme.textTheme.headlineLarge?.copyWith(
                  fontSize: 34,
                  height: 1.03,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.5,
                ),
              ),
              const Spacer(),
              _HeaderAction(
                icon: Icons.insights_rounded,
                tooltip: 'Estadísticas',
                onTap: onStats,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeaderAction extends StatelessWidget {
  const _HeaderAction({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: colors.surfaceContainerHighest.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          borderRadius: BorderRadius.circular(15),
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: .35),
              ),
            ),
            child: Icon(icon, size: 20, color: colors.onSurfaceVariant),
          ),
        ),
      ),
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote({required this.side});

  final double side;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 14, side, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.tertiaryContainer.withValues(alpha: .55),
          borderRadius: BorderRadius.circular(17),
          border: Border.all(color: colors.tertiary.withValues(alpha: .16)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
    );
  }
}

class _FavoritesHero extends StatelessWidget {
  const _FavoritesHero({
    required this.side,
    required this.accent,
    required this.countLabel,
    required this.durationLabel,
    required this.coverUrl,
    required this.covers,
    required this.hasItems,
    required this.emptyTitle,
    required this.emptyMeta,
    required this.onTap,
  });

  final double side;
  final Color accent;
  final String countLabel;
  final String durationLabel;
  final String? coverUrl;
  final List<String> covers;
  final bool hasItems;
  final String emptyTitle;
  final String emptyMeta;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(side, 22, side, 0),
      child: SizedBox(
        height: 238,
        child: Material(
          color: theme.colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            splashColor: Colors.white.withValues(alpha: .06),
            highlightColor: Colors.white.withValues(alpha: .03),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (coverUrl != null)
                  CachedNetworkImage(
                    imageUrl: coverUrl!,
                    fit: BoxFit.cover,
                    memCacheWidth: 900,
                    memCacheHeight: 640,
                    filterQuality: FilterQuality.low,
                    fadeInDuration: const Duration(milliseconds: 180),
                    errorWidget: (context, url, error) =>
                        _ArtworkGradient(accent: accent),
                  )
                else
                  _ArtworkGradient(accent: accent),
                if (!hasItems)
                  Positioned(
                    right: 20,
                    top: 32,
                    child: Icon(
                      Icons.favorite_rounded,
                      size: 132,
                      color: Colors.white.withValues(alpha: .13),
                    ),
                  ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.black.withValues(alpha: .74),
                        Colors.black.withValues(alpha: .30),
                        Colors.black.withValues(alpha: .10),
                      ],
                      stops: const [0, .58, 1],
                    ),
                  ),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: .55),
                        Colors.transparent,
                      ],
                      stops: const [0, .78],
                    ),
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 58, 8, 20),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.favorite_rounded,
                                  size: 12,
                                  color: Colors.white.withValues(alpha: .72),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'FAVORITOS',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: Colors.white.withValues(alpha: .74),
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 1.8,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                hasItems ? 'Lo que más\namas.' : emptyTitle,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  color: Colors.white,
                                  fontSize: 25,
                                  height: 1.06,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -.8,
                                ),
                              ),
                            ),
                            const SizedBox(height: 11),
                            Text(
                              hasItems
                                  ? '$countLabel · $durationLabel'
                                  : emptyMeta,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: Colors.white.withValues(alpha: .72),
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (covers.isNotEmpty)
                      SizedBox(
                        width: 140,
                        child: Align(
                          alignment: const Alignment(0, -.28),
                          child: _CoverStack(covers: covers),
                        ),
                      )
                    else
                      const SizedBox(width: 22),
                  ],
                ),
                Positioned(
                  right: 18,
                  bottom: 14,
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .14),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: .26),
                      ),
                    ),
                    child: const Icon(
                      Icons.arrow_forward_rounded,
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CoverStack extends StatelessWidget {
  const _CoverStack({required this.covers});

  final List<String> covers;

  @override
  Widget build(BuildContext context) {
    final first = covers.isNotEmpty ? covers[0] : null;
    final second = covers.length > 1 ? covers[1] : null;
    return SizedBox(
      width: 132,
      height: 148,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (second != null)
            Positioned(
              left: 0,
              top: 32,
              child: Transform.rotate(
                angle: -.11,
                child: _Sleeve(url: second, size: 98),
              ),
            ),
          Positioned(
            right: 0,
            top: 8,
            child: Transform.rotate(
              angle: .075,
              child: _Sleeve(url: first, size: 112),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sleeve extends StatelessWidget {
  const _Sleeve({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 3,
      height: size + 3,
      padding: const EdgeInsets.all(1.5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: .34)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .38),
            blurRadius: 22,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: AlbumArt(url: url, size: size, radius: 18),
    );
  }
}

class _CollectionsHeader extends StatelessWidget {
  const _CollectionsHeader({required this.side});

  final double side;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.fromLTRB(side + 6, 30, side, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            'Colecciones',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: -.5,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              height: 1,
              margin: const EdgeInsets.only(bottom: 6),
              color: colors.outlineVariant.withValues(alpha: .38),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaylistFeatureCard extends StatelessWidget {
  const _PlaylistFeatureCard({
    required this.accent,
    required this.coverUrl,
    required this.playlistCount,
    required this.songCount,
    required this.onTap,
  });

  final Color accent;
  final String? coverUrl;
  final int playlistCount;
  final int songCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = _countLabel(songCount, 'canción', 'canciones');
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(26),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.white.withValues(alpha: .05),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (coverUrl != null)
              CachedNetworkImage(
                imageUrl: coverUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 620,
                memCacheHeight: 900,
                filterQuality: FilterQuality.low,
                fadeInDuration: const Duration(milliseconds: 180),
                errorWidget: (context, url, error) => _ArtworkGradient(
                  accent: accent,
                  icon: Icons.queue_music_rounded,
                  iconSize: 74,
                ),
              )
            else
              _ArtworkGradient(
                accent: accent,
                icon: Icons.queue_music_rounded,
                iconSize: 74,
              ),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x12000000),
                    Color(0x08000000),
                    Color(0xE6000000),
                  ],
                  stops: [0, .34, 1],
                ),
              ),
            ),
            Positioned(
              top: 13,
              right: 13,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .42),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: .15),
                  ),
                ),
                child: Text(
                  _countLabel(playlistCount, 'playlist', 'playlists'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 18,
              right: 16,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PLAYLISTS',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white.withValues(alpha: .70),
                      fontSize: 9,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.7,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tus mezclas',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: Colors.white,
                      fontSize: 21,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.5,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    meta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white.withValues(alpha: .68),
                      fontSize: 10.5,
                      fontWeight: FontWeight.w500,
                    ),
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

class _CompactCollectionCard extends StatelessWidget {
  const _CompactCollectionCard({
    required this.title,
    required this.countLabel,
    required this.detailLabel,
    required this.icon,
    required this.coverUrl,
    required this.tint,
    required this.onTap,
  });

  final String title;
  final String countLabel;
  final String detailLabel;
  final IconData icon;
  final String? coverUrl;
  final Color tint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasCover = coverUrl != null;

    // Sin portada se mantiene el estilo anterior; con portada, texto blanco.
    final titleColor = hasCover ? Colors.white : null;
    final countColor = hasCover
        ? Colors.white.withValues(alpha: .80)
        : colors.onSurfaceVariant;
    final detailColor = hasCover
        ? Colors.white.withValues(alpha: .62)
        : colors.onSurfaceVariant.withValues(alpha: .72);

    Widget fallback() => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [tint.withValues(alpha: .12), tint.withValues(alpha: .02)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -7,
            bottom: -12,
            child: Icon(icon, size: 86, color: tint.withValues(alpha: .06)),
          ),
        ],
      ),
    );

    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Fondo: portada completa o gradiente de respaldo.
            if (hasCover)
              CachedNetworkImage(
                imageUrl: coverUrl!,
                fit: BoxFit.cover,
                memCacheWidth: 600,
                memCacheHeight: 600,
                filterQuality: FilterQuality.low,
                fadeInDuration: const Duration(milliseconds: 180),
                errorWidget: (context, url, error) => fallback(),
              )
            else
              fallback(),

            // Gradiente inferior para que se lean las letras.
            if (hasCover)
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withValues(alpha: .05),
                      Colors.black.withValues(alpha: .20),
                      Colors.black.withValues(alpha: .86),
                    ],
                    stops: const [0, .38, 1],
                  ),
                ),
              ),

            // Borde sutil encima de todo.
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: hasCover
                      ? Colors.white.withValues(alpha: .10)
                      : colors.outlineVariant.withValues(alpha: .28),
                ),
              ),
            ),

            // Icono pequeño arriba a la derecha (identifica la colección).
            if (hasCover)
              Positioned(
                top: 10,
                right: 10,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .38),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: .16),
                    ),
                  ),
                  child: Icon(icon, size: 15, color: Colors.white),
                ),
              ),

            // Textos abajo.
            Positioned(
              left: 14,
              right: 12,
              bottom: 12,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!hasCover) ...[
                    Icon(icon, size: 22, color: tint),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: titleColor,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.3,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    countLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: countColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    detailLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: detailColor,
                      fontSize: 9.5,
                    ),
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

class _ArtworkGradient extends StatelessWidget {
  const _ArtworkGradient({
    required this.accent,
    this.icon = Icons.favorite_rounded,
    this.iconSize = 120,
  });

  final Color accent;
  final IconData icon;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final dark = Color.lerp(accent, Colors.black, .48)!;
    final darker = Color.lerp(accent, Colors.black, .78)!;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [dark, darker],
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: iconSize,
          color: Colors.white.withValues(alpha: .18),
        ),
      ),
    );
  }
}
