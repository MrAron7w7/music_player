import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/helpers.dart';
import '../../providers/cache_providers.dart';
import '../../providers/library_providers.dart';
import '../../providers/player_providers.dart';
import '../../providers/settings_providers.dart';

class AdvancedCacheScreen extends ConsumerWidget {
  const AdvancedCacheScreen({super.key});

  Future<bool> _confirm(
    BuildContext context,
    String title,
    String details,
  ) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: Text('$details\n\nEsta acción no se puede deshacer.'),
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
      ) ==
      true;

  Future<void> _clear(BuildContext context, WidgetRef ref, String kind) async {
    final descriptions = <String, (String, String)>{
      'audio': (
        'Borrar caché de audio',
        'Se eliminarán archivos temporales de reproducción. Las descargas guardadas no se tocarán.',
      ),
      'covers': (
        'Borrar portadas',
        'Se volverán a cargar las imágenes de álbumes y playlists cuando las abras.',
      ),
      'metadata': (
        'Borrar metadatos',
        'Se eliminarán búsquedas, letras y colores guardados. Favoritos y playlists se conservan.',
      ),
      'all': (
        'Borrar toda la caché',
        'Se eliminarán audio temporal, portadas y metadatos. Las descargas, favoritos y playlists se conservan.',
      ),
    };
    final (title, details) = descriptions[kind]!;
    if (!await _confirm(context, title, details)) return;
    if (kind == 'audio' || kind == 'all') {
      await ref.read(audioCacheProvider).clear();
    }
    if (kind == 'covers' || kind == 'all') {
      await DefaultCacheManager().emptyCache();
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    }
    if (kind == 'metadata' || kind == 'all') {
      await ref.read(appCacheProvider).clear();
      clearAlbumColorCache();
    }
    ref.invalidate(cacheUsageProvider);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$title completado')));
  }

  Future<void> _selectLimit(BuildContext context, WidgetRef ref) async {
    const options = <(String, int)>[
      ('250 MB', 250 * 1024 * 1024),
      ('500 MB', 500 * 1024 * 1024),
      ('1 GB', 1024 * 1024 * 1024),
      ('Ilimitado', 0),
    ];
    final current = ref.read(audioCacheLimitProvider);
    final selected = await showModalBottomSheet<int>(
      context: context,
      builder: (ctx) => SafeArea(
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
                onTap: () => Navigator.pop(ctx, option.$2),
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

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(cacheUsageProvider).valueOrNull;
    final limit = ref.watch(audioCacheLimitProvider);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Caché avanzada')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Espacio utilizado',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    usage == null
                        ? 'Calculando…'
                        : formatBytes(usage.totalBytes),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (usage != null) ...[
                    const SizedBox(height: 12),
                    _UsageLine(
                      label: 'Audio temporal',
                      value: formatBytes(usage.audioBytes),
                    ),
                    _UsageLine(
                      label: 'Portadas',
                      value: formatBytes(usage.coverBytes),
                    ),
                    _UsageLine(
                      label: 'Metadatos',
                      value: formatBytes(usage.metadataBytes),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          _CacheActionTile(
            icon: Icons.storage_rounded,
            title: 'Límite de caché de audio',
            subtitle: limit == 0 ? 'Ilimitado' : formatBytes(limit),
            onTap: () => _selectLimit(context, ref),
          ),
          _CacheActionTile(
            icon: Icons.audio_file_outlined,
            title: 'Borrar audio temporal',
            subtitle: usage == null
                ? 'Archivos de reproducción reciente'
                : '${formatBytes(usage.audioBytes)} · ${usage.audioFiles} archivos',
            onTap: () => _clear(context, ref, 'audio'),
          ),
          _CacheActionTile(
            icon: Icons.image_outlined,
            title: 'Borrar portadas guardadas',
            subtitle: usage == null
                ? 'Imágenes de álbumes y playlists'
                : formatBytes(usage.coverBytes),
            onTap: () => _clear(context, ref, 'covers'),
          ),
          _CacheActionTile(
            icon: Icons.description_outlined,
            title: 'Borrar metadatos temporales',
            subtitle: usage == null
                ? 'Búsquedas, letras y colores'
                : '${formatBytes(usage.metadataBytes)} · ${usage.metadataEntries} entradas',
            onTap: () => _clear(context, ref, 'metadata'),
          ),
          const SizedBox(height: 10),
          Card(
            color: theme.colorScheme.surfaceContainerHigh,
            child: _CacheActionTile(
              icon: Icons.delete_sweep_outlined,
              title: 'Borrar toda la caché',
              subtitle: 'Las descargas personales se conservan',
              onTap: () => _clear(context, ref, 'all'),
            ),
          ),
        ],
      ),
    );
  }
}

class _UsageLine extends StatelessWidget {
  const _UsageLine({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          value,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    ),
  );
}

class _CacheActionTile extends StatelessWidget {
  const _CacheActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon, color: Theme.of(context).colorScheme.onSurfaceVariant),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.chevron_right_rounded),
    onTap: onTap,
  );
}
