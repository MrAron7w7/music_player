import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';
import 'package:ytmusicapi_dart/ytmusicapi_dart.dart';

import 'app.dart';
import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/followed_artists_repository.dart';
import 'data/repositories/local_repository.dart';
import 'data/repositories/music_repository.dart';
import 'data/services/app_cache.dart';
import 'data/services/audio_cache_service.dart';
import 'data/services/audio_handler.dart';
import 'data/services/download_service.dart';
import 'data/services/listening_stats_service.dart';
import 'data/services/yt_service.dart';
import 'providers/cache_providers.dart';
import 'providers/downloads_providers.dart';
import 'providers/followed_artists_providers.dart';
import 'providers/library_providers.dart';
import 'providers/music_providers.dart';
import 'providers/player_providers.dart';

late final YtService ytService;
late final MusicRepository musicRepository;
late final LocalRepository localRepository;
late final FollowedArtistsRepository followedArtistsRepository;
late final DownloadService downloadService;
late final ListeningStatsService statsService;
late final MusicAudioHandler audioHandler;
late final AppCache appCache;
late final AudioCacheService audioCache;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LiquidGlassWidgets.initialize(warmUpMode: GlassWarmUpMode.auto);
  // Edge-to-edge unificado: la barra de navegación del sistema mantiene un
  // estilo coherente en toda la app (sin saltos entre pantallas).
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  await Hive.initFlutter();
  final boxes = await Future.wait([
    Hive.openBox(AppConstants.favoritesBox),
    Hive.openBox(AppConstants.playlistsBox),
    Hive.openBox(AppConstants.historyBox),
    Hive.openBox(AppConstants.settingsBox),
    Hive.openBox(AppConstants.downloadsBox),
    Hive.openBox(AppConstants.statsBox),
    Hive.openBox(AppConstants.followedArtistsBox),
  ]);
  final cacheBox = await Hive.openBox(AppConstants.cacheBox);
  appCache = AppCache(cacheBox);
  localRepository = LocalRepository(boxes[0], boxes[1], boxes[2], boxes[3]);
  followedArtistsRepository = FollowedArtistsRepository(boxes[6]);
  final temporaryDirectory = await getTemporaryDirectory();
  audioCache = AudioCacheService(
    Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}melody_audio',
    ),
  );
  final storedLimit = localRepository.settings.get(
    AppConstants.cacheLimitKey,
    defaultValue: AudioCacheService.defaultMaxBytes,
  );
  if (storedLimit is int) audioCache.setLimitBytes(storedLimit);
  // audioCache.init(), downloadService.init(), statsService.init() y
  // restoreSession() se ejecutan tras el primer frame para no bloquear la UI.

  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());
  final api = await YTMusic.create();
  ytService = YtService(api, cache: appCache);
  musicRepository = MusicRepository(
    ytService,
    YoutubeExplode(),
    audioCache: audioCache,
  );

  final supportDirectory = await getApplicationSupportDirectory();
  downloadService = DownloadService(
    directory: Directory(
      '${supportDirectory.path}${Platform.pathSeparator}downloads',
    ),
    box: boxes[4],
    resolveStream: (id, quality) async {
      for (final fallback in MusicRepository.fallbackChain(quality)) {
        final uri = await musicRepository.getAudioStreamUrl(
          id,
          quality: fallback,
          requireWatchPage: true,
        );
        if (uri != null) return uri;
      }
      return null;
    },
    wifiOnly: () =>
        localRepository.settings.get(
          AppConstants.wifiOnlyDownloadsKey,
          defaultValue: false,
        ) ==
        true,
  );

  statsService = ListeningStatsService(boxes[5]);

  AppTheme.themeMode.value = switch (localRepository.settings.get(
    'themeMode',
    defaultValue: 'system',
  )) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  musicRepository.quality = switch (localRepository.settings.get(
    'audioQuality',
  )) {
    'low' => AudioQuality.low,
    'medium' => AudioQuality.medium,
    _ => AudioQuality.high,
  };
  audioHandler = await AudioService.init(
    builder: () => MusicAudioHandler(
      musicRepository,
      settings: localRepository.settings,
      session: session,
      downloads: downloadService,
      stats: statsService,
      history: boxes[2],
      favorites: boxes[0],
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.music_app.audio',
      androidNotificationChannelName: 'Reproducción',
      androidNotificationChannelDescription:
          'Controles de reproducción de Simple Music',
      androidNotificationIcon: 'drawable/ic_stat_music',
      notificationColor: Color(0xFF2563EB),
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      androidNotificationClickStartsActivity: true,
      androidShowNotificationBadge: false,
      // La notificación carga la portada de la canción actual bajo demanda.
      // Precargar toda la cola descargaba decenas de imágenes al iniciar.
      preloadArtwork: false,
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    ),
  );
  audioHandler.autoPlayRelated = localRepository.settings.get(
    'autoPlayRelated',
    defaultValue: true,
  ) as bool;

  runApp(
    LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      theme: const GlassThemeData.ios26(),
      child: ProviderScope(
        overrides: [
          ytServiceProvider.overrideWithValue(ytService),
          musicRepositoryProvider.overrideWithValue(musicRepository),
          localRepositoryProvider.overrideWithValue(localRepository),
          followedArtistsRepositoryProvider.overrideWithValue(
            followedArtistsRepository,
          ),
          audioHandlerProvider.overrideWithValue(audioHandler),
          appCacheProvider.overrideWithValue(appCache),
          audioCacheProvider.overrideWithValue(audioCache),
          downloadServiceProvider.overrideWithValue(downloadService),
          statsServiceProvider.overrideWithValue(statsService),
        ],
        child: const MusicApp(),
      ),
    ),
  );

  // Inicialización pesada detrás del primer frame: la UI ya es visible y
  // estas operaciones (escaneo de disco, existeSync por descarga, lectura de
  // stats y restauración de sesión) no retrasan el arranque en frío.
  unawaited(_initializeAfterFirstFrame());
}

/// Inicialización pesada que no debe bloquear el primer frame.
///
/// Se ejecuta tras mostrar la UI. Las guardas existentes en cada servicio
/// evita carreras si el usuario interactúa antes de que termine (p. ej.
/// `restoreSession` no inicia una sesión si ya hay cola cargada).
Future<void> _initializeAfterFirstFrame() async {
  // Permitir que el primer frame se dibuje antes de iniciar trabajo pesado.
  await Future<void>.delayed(Duration.zero);
  await audioCache.init();
  await downloadService.init();
  await statsService.init();
  await audioHandler.restoreSession();
}
