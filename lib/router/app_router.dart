import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/models/home_models.dart';
import '../presentation/navigation/main_scaffold.dart';
import '../presentation/screens/advanced_cache_screen.dart';
import '../presentation/screens/album_detail_screen.dart';
import '../presentation/screens/artist_screen.dart';
import '../presentation/screens/charts_screen.dart';
import '../presentation/screens/downloads_screen.dart';
import '../presentation/screens/genre_screen.dart';
import '../presentation/screens/library_backup_screen.dart';
import '../presentation/screens/library_collection_screen.dart';
import '../presentation/screens/mix_detail_screen.dart';
import '../presentation/screens/now_playing_screen.dart';
import '../presentation/screens/playlist_detail_screen.dart';
import '../presentation/screens/playlists_screen.dart';
import '../presentation/screens/public_playlist_screen.dart';
import '../presentation/screens/see_all_screen.dart';
import '../presentation/screens/stats_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Transición suave "fade-through" para cambios de pestaña.
CustomTransitionPage<void> _fadeThrough(
  BuildContext context,
  GoRouterState state,
  Widget child,
) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 300),
  reverseTransitionDuration: const Duration(milliseconds: 250),
  transitionsBuilder: (context, animation, secondaryAnimation, child) =>
      FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeOutCubic),
        child: child,
      ),
);

/// Transición "slide-up" suave para pantallas de detalle.
CustomTransitionPage<void> _slideUp(
  BuildContext context,
  GoRouterState state,
  Widget child,
) => CustomTransitionPage<void>(
  key: state.pageKey,
  child: child,
  transitionDuration: const Duration(milliseconds: 400),
  reverseTransitionDuration: const Duration(milliseconds: 300),
  transitionsBuilder: (context, animation, secondaryAnimation, child) {
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.18),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeOutCubic)).animate(animation),
        child: child,
      ),
    );
  },
);

final appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  routes: [
    GoRoute(path: '/', builder: (c, s) => const MainScaffold()),
    GoRoute(
      path: '/settings/cache',
      pageBuilder: (context, state) =>
          _slideUp(context, state, const AdvancedCacheScreen()),
    ),
    GoRoute(
      path: '/settings/backup',
      pageBuilder: (context, state) =>
          _slideUp(context, state, const LibraryBackupScreen()),
    ),
    GoRoute(
      path: '/now-playing',
      pageBuilder: (context, state) =>
          _slideUp(context, state, const NowPlayingScreen()),
    ),
    GoRoute(
      path: '/library/favorites',
      pageBuilder: (context, state) => _fadeThrough(
        context,
        state,
        const LibraryCollectionScreen(collection: LibraryCollection.favorites),
      ),
    ),
    GoRoute(
      path: '/library/history',
      pageBuilder: (context, state) => _fadeThrough(
        context,
        state,
        const LibraryCollectionScreen(collection: LibraryCollection.history),
      ),
    ),
    GoRoute(
      path: '/library/playlists',
      pageBuilder: (context, state) =>
          _fadeThrough(context, state, const PlaylistsScreen()),
    ),
    GoRoute(
      path: '/downloads',
      pageBuilder: (context, state) =>
          _fadeThrough(context, state, const DownloadsScreen()),
    ),
    GoRoute(
      path: '/album/:id',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        AlbumDetailScreen(albumId: state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/playlist/:id',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        PlaylistDetailScreen(playlistId: state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/stats',
      pageBuilder: (context, state) =>
          _slideUp(context, state, const StatsScreen()),
    ),
    GoRoute(
      path: '/artist/:id',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        ArtistScreen(
          artistId: state.pathParameters['id']!,
          fromSearch: state.uri.queryParameters['fromSearch'] == '1',
        ),
      ),
    ),
    GoRoute(
      path: '/public-playlist/:id',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        PublicPlaylistScreen(playlistId: state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/genre/:params',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        GenreScreen(
          params: Uri.decodeComponent(state.pathParameters['params']!),
          title: state.extra is String ? state.extra! as String : 'Género',
        ),
      ),
    ),
    GoRoute(
      path: '/charts',
      pageBuilder: (context, state) =>
          _slideUp(context, state, const ChartsScreen()),
    ),
    GoRoute(
      path: '/mix/:id',
      pageBuilder: (context, state) => _slideUp(
        context,
        state,
        MixDetailScreen(mixId: state.pathParameters['id']!),
      ),
    ),
    GoRoute(
      path: '/see-all/:section',
      pageBuilder: (context, state) {
        final section =
            SeeAllSectionX.parse(state.pathParameters['section']) ??
            SeeAllSection.forYou;
        return _fadeThrough(context, state, SeeAllScreen(section: section));
      },
    ),
  ],
);
