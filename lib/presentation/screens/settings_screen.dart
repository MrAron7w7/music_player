import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../core/constants/app_config.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/glass/glass_quality.dart';
import '../../core/theme/glass/glass_components.dart';
import '../../core/utils/notification_permissions.dart';
import '../../core/utils/helpers.dart';
import '../../data/repositories/music_repository.dart';
import '../../data/services/update_service.dart';
import '../../providers/cache_providers.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/music_providers.dart';
import '../../providers/navigation_providers.dart';
import '../../providers/player_providers.dart';
import '../../providers/settings_providers.dart';
import '../../providers/update_providers.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/update_dialog.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  String _themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'Sistema',
    ThemeMode.light => 'Claro',
    ThemeMode.dark => 'Oscuro',
  };

  Future<void> _selectTheme(BuildContext context, WidgetRef ref) async {
    final selected = await showModalBottomSheet<ThemeMode>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Apariencia'),
              ),
            ),
            for (final mode in ThemeMode.values)
              ListTile(
                leading: Icon(switch (mode) {
                  ThemeMode.system => Icons.brightness_auto_rounded,
                  ThemeMode.light => Icons.light_mode_rounded,
                  ThemeMode.dark => Icons.dark_mode_rounded,
                }),
                title: Text(_themeLabel(mode)),
                trailing: AppTheme.themeMode.value == mode
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, mode),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    AppTheme.themeMode.value = selected;
    await ref
        .read(localRepositoryProvider)
        .settings
        .put('themeMode', selected.name);
  }

  Future<void> _selectQuality(
    BuildContext context,
    WidgetRef ref,
    AudioQuality quality,
  ) async {
    final selected = await showModalBottomSheet<AudioQuality>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Calidad de audio')),
            for (final option in AudioQuality.values)
              ListTile(
                leading: Icon(
                  option == AudioQuality.high
                      ? Icons.high_quality_rounded
                      : Icons.graphic_eq_rounded,
                ),
                title: Text(switch (option) {
                  AudioQuality.high => 'Alta',
                  AudioQuality.medium => 'Media',
                  AudioQuality.low => 'Baja',
                }),
                subtitle: Text(switch (option) {
                  AudioQuality.high => 'Mayor calidad de sonido',
                  AudioQuality.medium => 'Equilibrio entre calidad y datos',
                  AudioQuality.low => 'Ahorra datos móviles',
                }),
                trailing: quality == option
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, option),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    ref.read(audioQualityProvider.notifier).state = selected;
    await ref
        .read(localRepositoryProvider)
        .settings
        .put('audioQuality', selected.name);
    ref.read(musicRepositoryProvider).quality = selected;
  }

  Future<void> _pickProfilePhoto(BuildContext context, WidgetRef ref) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 90,
      );
      if (picked == null) return;

      final support = await getApplicationSupportDirectory();
      final dir = Directory('${support.path}${Platform.pathSeparator}profile');
      await dir.create(recursive: true);
      final destination = File(
        '${dir.path}${Platform.pathSeparator}'
        'avatar_${DateTime.now().millisecondsSinceEpoch}.jpg',
      );
      await File(picked.path).copy(destination.path);

      final settings = ref.read(localRepositoryProvider).settings;
      final previous = settings.get(AppConstants.profilePhotoKey);
      await settings.put(AppConstants.profilePhotoKey, destination.path);
      if (previous is String && previous.isNotEmpty) {
        try {
          final old = File(previous);
          if (await old.exists()) await old.delete();
        } catch (_) {}
      }
      ref.read(profilePhotoProvider.notifier).state = destination.path;
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Foto de perfil actualizada')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cargar la imagen. Inténtalo de nuevo.'),
          ),
        );
      }
    }
  }

  Future<void> _removeProfilePhoto(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(localRepositoryProvider).settings;
    final previous = settings.get(AppConstants.profilePhotoKey);
    await settings.delete(AppConstants.profilePhotoKey);
    if (previous is String && previous.isNotEmpty) {
      try {
        final old = File(previous);
        if (await old.exists()) await old.delete();
      } catch (_) {}
    }
    ref.read(profilePhotoProvider.notifier).state = null;
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Foto de perfil eliminada')));
    }
  }

  Future<void> _notificationPermission(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final granted = await requestNotificationPermission();
    ref.invalidate(notificationPermissionProvider);
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    if (granted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Notificaciones activadas')),
      );
      return;
    }
    final status = await notificationPermissionStatus();
    if (status.isPermanentlyDenied || status.isRestricted) {
      final opened = await openAppSettings();
      if (!opened && context.mounted) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('No se pudieron abrir los ajustes del sistema.'),
          ),
        );
      }
    } else if (context.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Puedes activar las notificaciones más tarde.'),
        ),
      );
    }
  }

  Future<bool> _confirmClearCache(BuildContext context, String title) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text('Esta acción no se puede deshacer. ¿Deseas continuar?'),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext, false),
                  child: const Text('Cancelar'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext, true),
                  child: const Text('Borrar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    return confirmed == true;
  }

  Future<void> _clearSmartCache(BuildContext context, WidgetRef ref) async {
    if (!await _confirmClearCache(context, 'Borrar toda la caché')) return;
    await ref.read(appCacheProvider).clear();
    await ref.read(audioCacheProvider).clear();
    await DefaultCacheManager().emptyCache();
    clearAlbumColorCache();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    ref.invalidate(cacheUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Caché inteligente limpiada')));
  }

  Future<void> _clearAudioCache(BuildContext context, WidgetRef ref) async {
    if (!await _confirmClearCache(context, 'Borrar caché de audio')) return;
    await ref.read(audioCacheProvider).clear();
    ref.invalidate(cacheUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Caché de audio eliminada')));
  }

  Future<void> _clearCovers(BuildContext context, WidgetRef ref) async {
    if (!await _confirmClearCache(context, 'Borrar portadas en caché')) return;
    await DefaultCacheManager().emptyCache();
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    ref.invalidate(cacheUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Portadas en caché eliminadas')),
    );
  }

  Future<void> _clearMetadata(BuildContext context, WidgetRef ref) async {
    if (!await _confirmClearCache(context, 'Borrar metadatos en caché')) return;
    await ref.read(appCacheProvider).clear();
    clearAlbumColorCache();
    ref.invalidate(cacheUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Metadatos en caché eliminados')),
    );
  }

  Future<void> _selectCacheLimit(BuildContext context, WidgetRef ref) async {
    const options = <(String, int)>[
      ('250 MB', 250 * 1024 * 1024),
      ('500 MB', 500 * 1024 * 1024),
      ('1 GB', 1024 * 1024 * 1024),
      ('Ilimitado', 0),
    ];
    final current = ref.read(audioCacheLimitProvider);
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Límite de caché de audio')),
            for (final option in options)
              ListTile(
                title: Text(option.$1),
                trailing: current == option.$2
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, option.$2),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    ref.read(audioCacheLimitProvider.notifier).state = selected;
    await ref
        .read(localRepositoryProvider)
        .settings
        .put('audioCacheLimitBytes', selected);
    ref.read(audioCacheProvider).setLimitBytes(selected);
    await ref.read(audioCacheProvider).enforceLimit();
    ref.invalidate(cacheUsageProvider);
  }

  Future<void> _clearDownloads(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Borrar todas las descargas'),
        content: const Text(
          'Las canciones descargadas se eliminarán del dispositivo.',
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
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Descargas eliminadas')));
  }

  Future<void> _selectCrossfadeSeconds(
    BuildContext context,
    WidgetRef ref,
  ) async {
    const options = [1, 2, 3, 5, 8, 10, 12];
    final current = ref.read(crossfadeSecondsProvider);
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Duración del crossfade')),
            for (final seconds in options)
              ListTile(
                title: Text('$seconds segundos'),
                trailing: current == seconds
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, seconds),
              ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    ref.read(crossfadeSecondsProvider.notifier).state = selected;
    await ref
        .read(localRepositoryProvider)
        .settings
        .put('crossfadeSeconds', selected);
  }

  Future<void> _selectIdleStopMinutes(
    BuildContext context,
    WidgetRef ref,
  ) async {
    const options = [5, 10, 15, 30, 0];
    final settings = ref.read(localRepositoryProvider).settings;
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Detener tras pausar')),
            for (final minutes in options)
              ListTile(
                title: Text(minutes == 0 ? 'Nunca' : '$minutes minutos'),
                trailing:
                    settings.get('idleStopMinutes', defaultValue: 10) == minutes
                    ? const Icon(Icons.check_rounded)
                    : null,
                onTap: () => Navigator.pop(sheetContext, minutes),
              ),
          ],
        ),
      ),
    );
    if (selected != null) {
      ref.read(idleStopMinutesProvider.notifier).state = selected;
      await settings.put('idleStopMinutes', selected);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final quality = ref.watch(audioQualityProvider);
    final crossfadeEnabled = ref.watch(crossfadeEnabledProvider);
    final crossfadeSeconds = ref.watch(crossfadeSecondsProvider);
    final idleStopMinutes = ref.watch(idleStopMinutesProvider);
    final headsetAutoplay = ref.watch(headsetAutoplayProvider);
    final offlineMode = ref.watch(offlineModeProvider);
    final wifiOnly = ref.watch(wifiOnlyDownloadsProvider);
    final downloads = ref.watch(downloadsProvider).valueOrNull ?? const [];
    final downloadBytes = downloads.fold<int>(
      0,
      (total, entry) => total + entry.bytes,
    );
    final cacheLimit = ref.watch(audioCacheLimitProvider);
    // El escaneo de caché recorre audio, portadas y metadatos. Solo tiene
    // sentido cuando Ajustes está visible.
    final usage = ref.watch(selectedTabProvider) == 3
        ? ref.watch(cacheUsageProvider).valueOrNull
        : null;
    final profilePhoto = ref.watch(profilePhotoProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            18,
            18,
            18,
            AppConstants.floatingNavInset,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 18),
              child: Text(
                'Ajustes',
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -.6),
              ),
            ),
            _SettingsSection(
              title: 'PERFIL',
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: ProfileAvatar(
                    size: 48,
                    onTap: () => _pickProfilePhoto(context, ref),
                  ),
                  title: const Text('Foto de perfil'),
                  subtitle: Text(
                    profilePhoto == null
                        ? 'Toca para elegir una imagen de tu galería'
                        : 'Toca para cambiarla',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _pickProfilePhoto(context, ref),
                ),
                if (profilePhoto != null)
                  _SettingsTile(
                    icon: Icons.delete_outline_rounded,
                    title: 'Quitar foto de perfil',
                    subtitle: 'Volver al avatar predeterminado',
                    onTap: () => _removeProfilePhoto(context, ref),
                  ),
              ],
            ),
            _SettingsSection(
              title: 'APARIENCIA',
              children: [
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: AppTheme.themeMode,
                  builder: (context, mode, _) => _SettingsTile(
                    icon: Icons.palette_outlined,
                    title: 'Tema',
                    subtitle: _themeLabel(mode),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _selectTheme(context, ref),
                  ),
                ),
                _SettingsTile(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Tema dinámico',
                  subtitle: 'Adapta los colores a la portada en claro y oscuro',
                  trailing: Switch.adaptive(
                    value: ref.watch(dynamicThemeProvider),
                    onChanged: (enabled) async {
                      ref.read(dynamicThemeProvider.notifier).state = enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('dynamicTheme', enabled);
                    },
                  ),
                ),
                _SettingsTile(
                  icon: Icons.blur_on_rounded,
                  title: 'Activar Liquid Glass',
                  subtitle: ref.watch(glassEnabledProvider)
                      ? 'Cristal líquido con reflejos y refracción'
                      : 'Desactivado · superficies opacas',
                  trailing: Switch.adaptive(
                    value: ref.watch(glassEnabledProvider),
                    onChanged: (enabled) async {
                      ref.read(glassEnabledProvider.notifier).state = enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('glassEnabled', enabled);
                    },
                  ),
                ),
                if (ref.watch(glassEnabledProvider)) ...[
                  _SettingsTile(
                    icon: Icons.opacity_rounded,
                    title: 'Aspecto del cristal',
                    subtitle:
                        ref.watch(glassAppearanceProvider) ==
                            GlassAppearance.clear
                        ? 'Claro · transparencia ligera'
                        : 'Tintado · más contraste y legibilidad',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final current = ref.read(glassAppearanceProvider);
                      final selected =
                          await showModalBottomSheet<GlassAppearance>(
                            context: context,
                            builder: (sheetContext) => SafeArea(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const ListTile(
                                    title: Text('Aspecto Liquid Glass'),
                                  ),
                                  for (final option in GlassAppearance.values)
                                    ListTile(
                                      leading: Icon(
                                        current == option
                                            ? Icons.radio_button_checked_rounded
                                            : Icons.radio_button_off_rounded,
                                      ),
                                      title: Text(
                                        option == GlassAppearance.clear
                                            ? 'Claro'
                                            : 'Tintado',
                                      ),
                                      subtitle: Text(
                                        option == GlassAppearance.clear
                                            ? 'Más transparente, como Glass Clear'
                                            : 'Tinte adaptativo, parecido a Glass Regular',
                                      ),
                                      onTap: () =>
                                          Navigator.pop(sheetContext, option),
                                    ),
                                ],
                              ),
                            ),
                          );
                      if (selected == null) return;
                      ref.read(glassAppearanceProvider.notifier).state =
                          selected;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('glassAppearance', selected.name);
                    },
                  ),
                  _SettingsTile(
                    icon: Icons.tune_rounded,
                    title: 'Rendimiento del cristal',
                    subtitle: ref.watch(glassQualityProvider).label,
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () async {
                      final current = ref.read(glassQualityProvider);
                      final selected = await showModalBottomSheet<GlassQuality>(
                        context: context,
                        backgroundColor: Colors.transparent,
                        showDragHandle: false,
                        builder: (sheetContext) => SafeArea(
                          child: GlassSheet(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const ListTile(
                                  title: Text('Efectos de cristal'),
                                ),
                                for (final option in GlassQuality.values.where(
                                  (q) => q != GlassQuality.off,
                                ))
                                  ListTile(
                                    title: Text(option.label),
                                    subtitle: Text(option.description),
                                    trailing: current == option
                                        ? const Icon(Icons.check_rounded)
                                        : null,
                                    onTap: () =>
                                        Navigator.pop(sheetContext, option),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                      if (selected == null) return;
                      ref.read(glassQualityProvider.notifier).state = selected;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put(AppConstants.glassQualityKey, selected.name);
                    },
                  ),
                ],
              ],
            ),
            _SettingsSection(
              title: 'REPRODUCCIÓN',
              children: [
                _SettingsTile(
                  icon: Icons.graphic_eq_rounded,
                  title: 'Calidad de audio',
                  subtitle: switch (quality) {
                    AudioQuality.high => 'Alta',
                    AudioQuality.medium => 'Media',
                    AudioQuality.low => 'Baja',
                  },
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _selectQuality(context, ref, quality),
                ),
                _SettingsTile(
                  icon: Icons.auto_awesome_rounded,
                  title: 'Cola inteligente',
                  subtitle:
                      'Relacionadas, tus gustos y sin repetir la misma canción',
                  trailing: Switch.adaptive(
                    value: ref.watch(autoPlayRelatedProvider),
                    onChanged: (enabled) async {
                      ref.read(audioHandlerProvider).autoPlayRelated = enabled;
                      ref.read(autoPlayRelatedProvider.notifier).state =
                          enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('autoPlayRelated', enabled);
                    },
                  ),
                ),
                _SettingsTile(
                  icon: Icons.timer_off_outlined,
                  title: 'Detener al quedar en pausa',
                  subtitle: idleStopMinutes > 0
                      ? 'Después de $idleStopMinutes minutos'
                      : 'Nunca',
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _selectIdleStopMinutes(context, ref),
                ),
                _SettingsTile(
                  icon: Icons.download_for_offline_outlined,
                  title: 'Precarga de audio',
                  subtitle: 'Hasta 2 canciones por adelantado, solo con Wi-Fi',
                  trailing: Switch.adaptive(
                    value: ref.watch(prefetchAudioProvider),
                    onChanged: (enabled) async {
                      ref.read(prefetchAudioProvider.notifier).state = enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('prefetchAudio', enabled);
                    },
                  ),
                ),
                _SettingsTile(
                  icon: Icons.swap_horiz_rounded,
                  title: 'Crossfade',
                  subtitle: crossfadeEnabled
                      ? '$crossfadeSeconds s de transición suave'
                      : 'Desactivado',
                  trailing: Switch.adaptive(
                    value: crossfadeEnabled,
                    onChanged: (enabled) async {
                      ref.read(crossfadeEnabledProvider.notifier).state =
                          enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('crossfadeEnabled', enabled);
                    },
                  ),
                ),
                if (crossfadeEnabled)
                  _SettingsTile(
                    icon: Icons.timer_outlined,
                    title: 'Duración del crossfade',
                    subtitle: '$crossfadeSeconds segundos',
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _selectCrossfadeSeconds(context, ref),
                  ),
              ],
            ),
            _SettingsSection(
              title: 'DESCARGAS OFFLINE',
              children: [
                _SettingsTile(
                  icon: Icons.wifi_rounded,
                  title: 'Descargar solo con WiFi',
                  subtitle: 'Evita usar datos móviles al descargar',
                  trailing: Switch.adaptive(
                    value: wifiOnly,
                    onChanged: (enabled) async {
                      ref.read(wifiOnlyDownloadsProvider.notifier).state =
                          enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('wifiOnlyDownloads', enabled);
                    },
                  ),
                ),
                _SettingsTile(
                  icon: Icons.cloud_off_rounded,
                  title: 'Modo offline',
                  subtitle: offlineMode
                      ? 'Solo se reproducirá contenido descargado'
                      : 'Permitir streaming con conexión',
                  trailing: Switch.adaptive(
                    value: offlineMode,
                    onChanged: (enabled) async {
                      ref.read(offlineModeProvider.notifier).state = enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('offlineMode', enabled);
                    },
                  ),
                ),
                _SettingsTile(
                  icon: Icons.sd_storage_outlined,
                  title: 'Espacio usado por descargas',
                  subtitle:
                      '${downloads.length} canciones · ${formatBytes(downloadBytes)}',
                ),
                _SettingsTile(
                  icon: Icons.delete_outline_rounded,
                  title: 'Borrar todas las descargas',
                  subtitle: 'Liberar espacio sin afectar a la caché',
                  onTap: () => _clearDownloads(context, ref),
                ),
              ],
            ),
            _SettingsSection(
              title: 'CACHÉ AVANZADA',
              children: [
                _SettingsTile(
                  icon: Icons.storage_rounded,
                  title: 'Límite de caché de audio',
                  subtitle: cacheLimit == 0
                      ? 'Ilimitado'
                      : formatBytes(cacheLimit),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _selectCacheLimit(context, ref),
                ),
                _SettingsTile(
                  icon: Icons.data_usage_rounded,
                  title: 'Uso actual',
                  subtitle: usage == null
                      ? 'Calculando…'
                      : 'Audio ${formatBytes(usage.audioBytes)} · '
                            'Portadas ${formatBytes(usage.coverBytes)} · '
                            'Metadatos ${formatBytes(usage.metadataBytes)}',
                ),
                _SettingsTile(
                  icon: Icons.audio_file_outlined,
                  title: 'Borrar solo audio',
                  subtitle: usage == null
                      ? 'Archivos de reproducción reciente'
                      : '${formatBytes(usage.audioBytes)} en '
                            '${usage.audioFiles} archivos',
                  onTap: () => _clearAudioCache(context, ref),
                ),
                _SettingsTile(
                  icon: Icons.image_outlined,
                  title: 'Borrar solo portadas',
                  subtitle: usage == null
                      ? 'Imágenes de álbumes y playlists'
                      : formatBytes(usage.coverBytes),
                  onTap: () => _clearCovers(context, ref),
                ),
                _SettingsTile(
                  icon: Icons.description_outlined,
                  title: 'Borrar solo metadatos',
                  subtitle: usage == null
                      ? 'Búsquedas, letras y colores'
                      : '${formatBytes(usage.metadataBytes)} en '
                            '${usage.metadataEntries} entradas',
                  onTap: () => _clearMetadata(context, ref),
                ),
                _SettingsTile(
                  icon: Icons.cleaning_services_rounded,
                  title: 'Borrar toda la caché',
                  subtitle: 'No afecta a favoritos, playlists ni descargas',
                  onTap: () => _clearSmartCache(context, ref),
                ),
              ],
            ),
            // _SettingsSection(
            //   title: 'ESTADÍSTICAS',
            //   children: [
            //     _SettingsTile(
            //       icon: Icons.insights_rounded,
            //       title: 'Estadísticas de escucha',
            //       subtitle: 'Top canciones, artistas y minutos escuchados',
            //       trailing: const Icon(Icons.chevron_right_rounded),
            //       onTap: () => context.push('/stats'),
            //     ),
            //     _SettingsTile(
            //       icon: Icons.delete_outline_rounded,
            //       title: 'Borrar estadísticas',
            //       subtitle: 'Eliminar conteos y minutos escuchados',
            //       onTap: () => _clearStats(context, ref),
            //     ),
            //   ],
            // ),
            _SettingsSection(
              title: 'PERMISOS',
              children: [
                _SettingsTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Notificaciones',
                  subtitle: ref
                      .watch(notificationPermissionProvider)
                      .when(
                        data: (granted) => granted
                            ? 'Activadas · controles de reproducción'
                            : 'Desactivadas · toca para activarlas',
                        loading: () => 'Comprobando…',
                        error: (_, _) => 'Estado no disponible',
                      ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _notificationPermission(context, ref),
                ),
              ],
            ),
            // _SettingsSection(
            //   title: 'BIBLIOTECA',
            //   children: [
            //     _SettingsTile(
            //       icon: Icons.delete_sweep_outlined,
            //       title: 'Limpiar historial',
            //       subtitle: 'Eliminar canciones escuchadas recientemente',
            //       onTap: () => _clearHistory(context, ref),
            //     ),
            //     _SettingsTile(
            //       icon: Icons.manage_search_rounded,
            //       title: 'Limpiar historial de búsquedas',
            //       subtitle: 'Eliminar las búsquedas recientes guardadas',
            //       onTap: () => _clearSearchHistory(context, ref),
            //     ),
            //     _SettingsTile(
            //       icon: Icons.cleaning_services_outlined,
            //       title: 'Limpiar caché inteligente',
            //       subtitle:
            //           'Metadatos, letras, colores, portadas y audio reciente',
            //       onTap: () => _clearSmartCache(context, ref),
            //     ),
            //   ],
            // ),

            _SettingsSection(
              title: 'COMPORTAMIENTO',
              children: [
                _SettingsTile(
                  icon: Icons.headphones_rounded,
                  title: 'Reproducir al conectar auriculares',
                  subtitle: headsetAutoplay
                      ? 'Se reanuda al conectar auriculares o Bluetooth'
                      : 'Desactivado · pausa al desconectarlos',
                  trailing: Switch.adaptive(
                    value: headsetAutoplay,
                    onChanged: (enabled) async {
                      ref.read(headsetAutoplayProvider.notifier).state =
                          enabled;
                      await ref
                          .read(localRepositoryProvider)
                          .settings
                          .put('headsetAutoplay', enabled);
                    },
                  ),
                ),
              ],
            ),
            const _SettingsSection(
              title: 'ACTUALIZACIONES',
              children: [_UpdateCheckTile()],
            ),
            _SettingsSection(
              title: 'ACERCA DE',
              children: [
                const _SettingsTile(
                  icon: Icons.music_note_rounded,
                  title: AppConfig.appName,
                  subtitle: 'Versión ${AppConfig.displayVersion}',
                ),
              ],
            ),
            const SizedBox(height: 16),
            Center(
              child: Text(
                'Hecha para escuchar a tu manera',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateCheckTile extends ConsumerStatefulWidget {
  const _UpdateCheckTile();

  @override
  ConsumerState<_UpdateCheckTile> createState() => _UpdateCheckTileState();
}

class _UpdateCheckTileState extends ConsumerState<_UpdateCheckTile> {
  bool _checking = false;

  Future<void> _check() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final update = await ref.read(updateServiceProvider).checkForUpdate();
      if (!mounted) return;
      if (update == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Estás en la última versión (${AppConfig.displayVersion}).',
            ),
          ),
        );
        return;
      }
      await showUpdateDialog(context, update);
    } on UpdateException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo comprobar si hay actualizaciones.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _SettingsTile(
      icon: Icons.system_update_rounded,
      title: 'Buscar actualizaciones',
      subtitle: _checking
          ? 'Comprobando…'
          : 'Instalada ${AppConfig.displayVersion}',
      trailing: _checking
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right_rounded),
      onTap: _checking ? null : _check,
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 22),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 10),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
        Card(
          child: Column(
            children: [
              for (var index = 0; index < children.length; index++) ...[
                if (index > 0) const Divider(height: 1, indent: 58),
                children[index],
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle!),
    trailing: trailing,
    onTap: onTap,
  );
}
