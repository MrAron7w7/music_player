import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/utils/helpers.dart';
import '../../data/services/library_backup_service.dart';
import '../../providers/downloads_providers.dart';
import '../../providers/followed_artists_providers.dart';
import '../../providers/library_providers.dart';

class LibraryBackupScreen extends ConsumerStatefulWidget {
  const LibraryBackupScreen({super.key});

  @override
  ConsumerState<LibraryBackupScreen> createState() =>
      _LibraryBackupScreenState();
}

class _LibraryBackupScreenState extends ConsumerState<LibraryBackupScreen> {
  bool _busy = false;
  double? _progress;
  String? _status;

  LibraryBackupService _service(Directory temp) => LibraryBackupService(
    local: ref.read(localRepositoryProvider),
    followedArtists: ref.read(followedArtistsRepositoryProvider),
    downloadsService: ref.read(downloadServiceProvider),
    temporaryDirectory: temp,
  );

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _progress = 0;
      _status = 'Preparando los datos de la biblioteca…';
    });
    try {
      final temp = await getTemporaryDirectory();
      final file = await _service(temp).exportBackup(
        onProgress: (done, total) {
          if (!mounted) return;
          setState(() {
            _progress = total == 0 ? 1.0 : done / total;
            _status = 'Empaquetando archivos de audio ($done de $total)…';
          });
        },
      );
      if (!mounted) return;
      setState(() => _status = 'La copia está lista para guardar o compartir.');
      final result = await SharePlus.instance.share(
        ShareParams(
          title: 'Copia de seguridad de Simple Music',
          files: [XFile(file.path, mimeType: 'application/zip')],
        ),
      );
      if (result.status == ShareResultStatus.dismissed) {
        _showMessage(
          'La copia se preparó, pero no se seleccionó dónde guardarla.',
        );
      } else {
        _showMessage(
          'Copia preparada correctamente. Confirma el guardado en la aplicación elegida.',
        );
      }
    } catch (error) {
      _showMessage(
        error is LibraryBackupException
            ? error.message
            : 'No se pudo crear el respaldo: $error',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirmImport(LibraryBackupSummary summary) async {
    final size = formatBytes(summary.downloadBytes);
    return await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Combinar respaldo'),
            content: Text(
              'Se añadirán ${summary.favorites} me gusta, ${summary.playlists} playlists, '
              '${summary.history} elementos del historial, ${summary.followedArtists} artistas seguidos '
              'y ${summary.downloads} descargas ($size de audio).\n\n'
              'Se combinarán con la biblioteca actual. Los datos actuales que no estén en el respaldo se conservarán.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Importar'),
              ),
            ],
          ),
        ) ==
        true;
  }

  Future<void> _import() async {
    if (_busy) return;
    File? pickedCopy;
    PreparedLibraryBackup? prepared;
    setState(() {
      _busy = true;
      _progress = null;
      _status = 'Selecciona un archivo de respaldo…';
    });
    try {
      final selected = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (selected.isEmpty) return;
      final picked = selected.first;
      final length = await picked.length();
      if (length != null && length > 10 * 1024 * 1024 * 1024) {
        throw const LibraryBackupException(
          'El respaldo supera el límite de 10 GB.',
        );
      }
      File source;
      if (picked.path != null) {
        source = File(picked.path!);
      } else {
        final temp = await getTemporaryDirectory();
        pickedCopy = File(
          p.join(
            temp.path,
            'library_import_${DateTime.now().microsecondsSinceEpoch}.zip',
          ),
        );
        final sink = pickedCopy.openWrite();
        var copiedBytes = 0;
        try {
          await for (final chunk in picked.readAsByteStream()) {
            copiedBytes += chunk.length;
            if (copiedBytes > 10 * 1024 * 1024 * 1024) {
              throw const LibraryBackupException(
                'El respaldo supera el límite de 10 GB.',
              );
            }
            sink.add(chunk);
          }
          await sink.flush();
        } finally {
          await sink.close();
        }
        source = pickedCopy;
      }

      if (!mounted) return;
      setState(
        () => _status = 'Verificando la copia y todos sus archivos de audio…',
      );
      prepared = await _service(await getTemporaryDirectory())
          .prepareImport(source);
      if (!await _confirmImport(prepared.summary)) return;
      if (!mounted) return;
      setState(() => _status = 'Restaurando biblioteca y descargas…');
      await _service(await getTemporaryDirectory()).restore(prepared);
      ref.invalidate(favoriteIdsProvider);
      ref.invalidate(favoritesProvider);
      ref.invalidate(playlistsProvider);
      ref.invalidate(historyChangesProvider);
      ref.invalidate(historyProvider);
      ref.read(followedArtistsProvider.notifier).refresh();
      _showMessage('Biblioteca y audios restaurados correctamente.');
    } catch (error) {
      _showMessage(
        error is LibraryBackupException
            ? error.message
            : 'No se pudo importar el respaldo: $error',
      );
    } finally {
      await prepared?.dispose();
      try {
        if (pickedCopy != null && await pickedCopy.exists()) {
          await pickedCopy.delete();
        }
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Copia de seguridad')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.library_music_rounded,
                    size: 32,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Toda tu biblioteca, en un archivo',
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Guarda me gusta, playlists, historial, artistas seguidos y las canciones descargadas con sus archivos de audio. Al importar, se verifica la integridad de cada canción antes de cambiar la biblioteca.',
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Al exportar se abrirá el menú del sistema para elegir dónde guardar o compartir el archivo.',
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: _busy ? null : _export,
            icon: const Icon(Icons.ios_share_rounded),
            label: const Text('Exportar y guardar copia'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _busy ? null : _import,
            icon: const Icon(Icons.restore_rounded),
            label: const Text('Importar copia'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
          ),
          if (_busy || _status != null) ...[
            const SizedBox(height: 18),
            if (_progress != null) LinearProgressIndicator(value: _progress),
            if (_status != null) ...[
              const SizedBox(height: 8),
              Text(
                _status!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ],
      ),
    );
  }
}
