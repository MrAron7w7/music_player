import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';
import 'package:path/path.dart' as p;

import '../models/home_models.dart';
import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../repositories/followed_artists_repository.dart';
import '../repositories/local_repository.dart';
import 'download_service.dart';

class LibraryBackupException implements Exception {
  const LibraryBackupException(this.message);
  final String message;
  @override
  String toString() => message;
}

class LibraryBackupSummary {
  const LibraryBackupSummary({
    required this.favorites,
    required this.playlists,
    required this.history,
    required this.followedArtists,
    required this.downloads,
    required this.downloadBytes,
  });

  final int favorites;
  final int playlists;
  final int history;
  final int followedArtists;
  final int downloads;
  final int downloadBytes;
}

class PreparedLibraryBackup {
  PreparedLibraryBackup({
    required this.workspace,
    required this.summary,
    required this.favorites,
    required this.playlists,
    required this.history,
    required this.followedArtists,
    required this.downloads,
    required this.audioPaths,
  });

  final Directory workspace;
  final LibraryBackupSummary summary;
  final List<SongModel> favorites;
  final List<PlaylistModel> playlists;
  final List<SongModel> history;
  final List<FollowedArtist> followedArtists;
  final List<DownloadEntry> downloads;
  final Map<String, String> audioPaths;

  Future<void> dispose() async {
    try {
      if (await workspace.exists()) await workspace.delete(recursive: true);
    } catch (_) {}
  }
}

/// Versioned library backup. Audio bytes are streamed into and out of a ZIP,
/// so a large offline library is never assembled into one giant memory buffer.
class LibraryBackupService {
  LibraryBackupService({
    required this.local,
    required this.followedArtists,
    required this.downloadsService,
    required this.temporaryDirectory,
  });

  static const _format = 'simple_music_library_backup';
  static const _version = 1;
  static const _maxArchiveBytes = 10 * 1024 * 1024 * 1024;
  static const _maxManifestBytes = 64 * 1024 * 1024;
  static final _safeSongId = RegExp(r'^[A-Za-z0-9_-]{6,64}$');
  static const _extensions = {'audio', 'm4a', 'webm', 'mp3', 'ogg'};

  final LocalRepository local;
  final FollowedArtistsRepository followedArtists;
  final DownloadService downloadsService;
  final Directory temporaryDirectory;

  Future<File> exportBackup({
    void Function(int done, int total)? onProgress,
  }) async {
    if (downloadsService.progress.isNotEmpty) {
      throw const LibraryBackupException(
        'Espera a que terminen las descargas antes de crear la copia.',
      );
    }

    final entries = downloadsService.entries;
    final records = <Map<String, dynamic>>[];
    final audioFiles = <({DownloadEntry entry, File file, String path})>[];
    var totalBytes = 0;
    for (var i = 0; i < entries.length; i++) {
      final entry = entries[i];
      if (!_safeSongId.hasMatch(entry.song.id) ||
          !_extensions.contains(entry.extension)) {
        throw LibraryBackupException(
          'La descarga “${entry.song.title}” tiene datos no válidos. Corrígela antes de exportar.',
        );
      }
      final file = downloadsService.fileFor(entry.song.id);
      if (file == null) {
        throw LibraryBackupException(
          'Falta el archivo de “${entry.song.title}”. Vuelve a descargarla antes de exportar para no crear una copia incompleta.',
        );
      }
      final length = await file.length();
      if (length < DownloadService.minValidBytes ||
          length > DownloadService.maxFileBytes ||
          length != entry.bytes ||
          (entry.expectedBytes != null && length != entry.expectedBytes)) {
        throw LibraryBackupException(
          'El archivo de “${entry.song.title}” está incompleto o dañado. Vuelve a descargarla antes de exportar.',
        );
      }
      totalBytes += length;
      if (totalBytes > _maxArchiveBytes) {
        throw const LibraryBackupException(
          'Las descargas superan el máximo de 10 GB para una copia.',
        );
      }
      final relativePath = 'audio/${i.toString().padLeft(6, '0')}.bin';
      final digest = await sha256.bind(file.openRead()).first;
      records.add({
        ...entry.toJson(),
        'backupPath': relativePath,
        'sha256': digest.toString(),
      });
      audioFiles.add((entry: entry, file: file, path: relativePath));
    }

    final manifest = <String, dynamic>{
      'format': _format,
      'version': _version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'favorites': local.getFavorites().map((song) => song.toJson()).toList(),
      'playlists': local
          .getPlaylists()
          .map((playlist) => playlist.toJson())
          .toList(),
      'history': local.getHistory().map((song) => song.toJson()).toList(),
      'followedArtists': followedArtists
          .list()
          .map((artist) => artist.toJson())
          .toList(),
      'downloads': records,
    };
    final manifestBytes = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
    if (manifestBytes.length > _maxManifestBytes) {
      throw const LibraryBackupException(
        'La biblioteca tiene demasiados metadatos para un solo respaldo.',
      );
    }

    await temporaryDirectory.create(recursive: true);
    await _removeExpiredExports();
    final stamp = DateTime.now().toUtc().toIso8601String().replaceAll(':', '-');
    final output = File(
      p.join(temporaryDirectory.path, 'simple_music_backup_$stamp.zip'),
    );
    final encoder = ZipFileEncoder();
    var done = 0;
    final total = audioFiles.length + 1;
    try {
      encoder.create(output.path, level: ZipFileEncoder.store);
      encoder.addArchiveFile(
        ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
      );
      done++;
      onProgress?.call(done, total);
      for (final item in audioFiles) {
        await encoder.addFile(item.file, item.path, ZipFileEncoder.store);
        done++;
        onProgress?.call(done, total);
      }
      await encoder.close();
      final zipLength = await output.length();
      if (zipLength == 0 || zipLength > _maxArchiveBytes) {
        throw const LibraryBackupException(
          'El respaldo supera el tamaño máximo permitido de 10 GB.',
        );
      }
      return output;
    } catch (_) {
      try {
        await encoder.close();
      } catch (_) {}
      try {
        if (await output.exists()) await output.delete();
      } catch (_) {}
      rethrow;
    }
  }

  Future<PreparedLibraryBackup> prepareImport(File archiveFile) async {
    final archiveLength = await archiveFile.length();
    if (archiveLength < 32 || archiveLength > _maxArchiveBytes) {
      throw const LibraryBackupException(
        'El archivo de respaldo está vacío o supera 10 GB.',
      );
    }
    final workspace = await Directory.systemTemp.createTemp(
      'simple_music_restore_',
    );
    try {
      final extracted = Directory(p.join(workspace.path, 'contents'));
      await extractFileToDisk(
        archiveFile.path,
        extracted.path,
        verify: true,
        throwOnError: true,
        maxSize: _maxArchiveBytes,
      );
      final manifestFile = File(p.join(extracted.path, 'manifest.json'));
      if (!await manifestFile.exists() ||
          await manifestFile.length() > _maxManifestBytes) {
        throw const LibraryBackupException(
          'El respaldo no contiene un manifiesto válido.',
        );
      }
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map) {
        throw const LibraryBackupException(
          'El formato del respaldo no es válido.',
        );
      }
      final manifest = Map<String, dynamic>.from(decoded);
      if (manifest['format'] != _format || manifest['version'] != _version) {
        throw const LibraryBackupException(
          'Este respaldo tiene un formato o versión no compatible.',
        );
      }

      final favorites = _parseSongs(manifest['favorites'], 'favoritos');
      final history = _parseSongs(manifest['history'], 'historial');
      final playlists = _parsePlaylists(manifest['playlists']);
      final artists = _parseArtists(manifest['followedArtists']);
      final rawDownloads = _array(manifest['downloads'], 'descargas');
      final restoredDownloads = <DownloadEntry>[];
      final audioPaths = <String, String>{};
      var bytes = 0;
      for (final raw in rawDownloads) {
        if (raw is! Map) {
          throw const LibraryBackupException(
            'Una descarga del respaldo no es válida.',
          );
        }
        final data = Map<String, dynamic>.from(raw);
        final relative = data.remove('backupPath');
        final expectedHash = data.remove('sha256');
        final rawExtension = data['extension'];
        if (data['song'] is! Map || data['bytes'] is! num) {
          throw const LibraryBackupException(
            'Una descarga no contiene metadatos válidos.',
          );
        }
        final entry = DownloadEntry.fromJson(data);
        if (!_safeSongId.hasMatch(entry.song.id) ||
            entry.song.title.trim().isEmpty ||
            !_extensions.contains(rawExtension) ||
            relative is! String ||
            !RegExp(r'^audio/[0-9]{6}\.bin$').hasMatch(relative) ||
            expectedHash is! String ||
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedHash)) {
          throw const LibraryBackupException(
            'Una descarga del respaldo tiene datos de archivo no válidos.',
          );
        }
        if (audioPaths.containsKey(entry.song.id)) {
          throw const LibraryBackupException(
            'El respaldo contiene descargas duplicadas.',
          );
        }
        final audioFile = File(p.join(extracted.path, relative));
        if (!await audioFile.exists()) {
          throw LibraryBackupException(
            'Falta el audio de “${entry.song.title}” en el respaldo.',
          );
        }
        final length = await audioFile.length();
        if (length < DownloadService.minValidBytes ||
            length > DownloadService.maxFileBytes ||
            length != entry.bytes ||
            (entry.expectedBytes != null && length != entry.expectedBytes)) {
          throw LibraryBackupException(
            'El audio de “${entry.song.title}” está incompleto.',
          );
        }
        final actualHash = await sha256.bind(audioFile.openRead()).first;
        if (actualHash.toString() != expectedHash) {
          throw LibraryBackupException(
            'El audio de “${entry.song.title}” no superó la verificación de integridad.',
          );
        }
        restoredDownloads.add(entry);
        audioPaths[entry.song.id] = audioFile.path;
        bytes += length;
      }
      final summary = LibraryBackupSummary(
        favorites: favorites.length,
        playlists: playlists.length,
        history: history.length,
        followedArtists: artists.length,
        downloads: restoredDownloads.length,
        downloadBytes: bytes,
      );
      return PreparedLibraryBackup(
        workspace: workspace,
        summary: summary,
        favorites: favorites,
        playlists: playlists,
        history: history,
        followedArtists: artists,
        downloads: restoredDownloads,
        audioPaths: audioPaths,
      );
    } catch (error) {
      try {
        await workspace.delete(recursive: true);
      } catch (_) {}
      if (error is LibraryBackupException) rethrow;
      throw LibraryBackupException('No se pudo validar el respaldo: $error');
    }
  }

  Future<void> restore(PreparedLibraryBackup prepared) async {
    if (downloadsService.progress.isNotEmpty) {
      throw const LibraryBackupException(
        'Espera a que terminen las descargas antes de importar el respaldo.',
      );
    }
    final boxes = <Box>[
      local.favorites,
      local.playlists,
      local.history,
      downloadsService.box,
      followedArtists.box,
    ];
    final snapshots = <Box, Map<dynamic, dynamic>>{
      for (final box in boxes) box: Map<dynamic, dynamic>.from(box.toMap()),
    };
    final rollback = Directory(p.join(prepared.workspace.path, 'rollback'));
    await rollback.create(recursive: true);
    final savedFiles = <String, String>{};
    final touchedFiles = <String>{};

    Future<void> saveExisting(File file) async {
      if (!await file.exists() || savedFiles.containsKey(file.path)) return;
      final safeIndex = savedFiles.length.toString().padLeft(6, '0');
      final copy = File(p.join(rollback.path, '$safeIndex.old'));
      await file.copy(copy.path);
      savedFiles[file.path] = copy.path;
    }

    try {
      await downloadsService.directory.create(recursive: true);
      for (final entry in prepared.downloads) {
        final id = entry.song.id;
        if (!_safeSongId.hasMatch(id)) {
          throw const LibraryBackupException(
            'El respaldo contiene un ID de audio no válido.',
          );
        }
        for (final extension in _extensions) {
          final possibleOld = File(
            p.join(downloadsService.directory.path, '$id.$extension'),
          );
          await saveExisting(possibleOld);
          if (await possibleOld.exists()) await possibleOld.delete();
          touchedFiles.add(possibleOld.path);
        }
        final source = File(prepared.audioPaths[id]!);
        final target = File(
          p.join(downloadsService.directory.path, '$id.${entry.extension}'),
        );
        final part = File('${target.path}.restore.part');
        await source.copy(part.path);
        await part.rename(target.path);
        touchedFiles.add(target.path);
      }

      final favoriteMap = <dynamic, dynamic>{
        for (final song in prepared.favorites) song.id: song.toJson(),
      };
      final playlistMap = <dynamic, dynamic>{
        for (final playlist in prepared.playlists)
          playlist.id: playlist.toJson(),
      };
      final historyMap = <dynamic, dynamic>{
        for (final song in prepared.history) song.id: song.toJson(),
      };
      final downloadMap = <dynamic, dynamic>{
        for (final entry in prepared.downloads) entry.song.id: entry.toJson(),
      };
      final artistMap = <dynamic, dynamic>{
        for (final artist in prepared.followedArtists)
          artist.id: artist.toJson(),
      };
      await _mergeBox(local.favorites, favoriteMap);
      await _mergeBox(local.playlists, playlistMap);
      await _mergeBox(local.history, historyMap);
      await _mergeBox(downloadsService.box, downloadMap);
      await _mergeBox(followedArtists.box, artistMap);
      await downloadsService.reloadFromStorage();
    } catch (error) {
      for (final path in touchedFiles) {
        try {
          final current = File(path);
          if (await current.exists()) await current.delete();
          final partial = File('$path.restore.part');
          if (await partial.exists()) await partial.delete();
          final oldPath = savedFiles[path];
          if (oldPath != null && await File(oldPath).exists()) {
            await File(oldPath).copy(path);
          }
        } catch (_) {}
      }
      for (final entry in snapshots.entries) {
        try {
          await entry.key.clear();
          await entry.key.putAll(entry.value);
        } catch (_) {}
      }
      try {
        await downloadsService.reloadFromStorage();
      } catch (_) {}
      if (error is LibraryBackupException) rethrow;
      throw LibraryBackupException(
        'No se pudo restaurar la biblioteca. No se aplicaron cambios: $error',
      );
    }
  }

  Future<void> _mergeBox(Box box, Map<dynamic, dynamic> incoming) async {
    if (incoming.isEmpty) return;
    await box.putAll(incoming);
  }

  List<dynamic> _array(dynamic value, String name) {
    if (value is! List) {
      throw LibraryBackupException('La sección $name no es válida.');
    }
    return value;
  }

  List<SongModel> _parseSongs(dynamic value, String name) =>
      _array(value, name).map((raw) {
        if (raw is! Map) {
          throw LibraryBackupException('Hay una canción no válida en $name.');
        }
        final data = Map<String, dynamic>.from(raw);
        final song = SongModel.fromJson(data);
        if (song.id.isEmpty || song.title.trim().isEmpty) {
          throw LibraryBackupException(
            'Hay una canción sin identificador o título en $name.',
          );
        }
        return song;
      }).toList();

  List<PlaylistModel> _parsePlaylists(dynamic value) =>
      _array(value, 'playlists').map((raw) {
        if (raw is! Map) {
          throw const LibraryBackupException('Hay una playlist no válida.');
        }
        final data = Map<String, dynamic>.from(raw);
        if (data['songs'] is! List ||
            (data['songs'] as List).any((song) => song is! Map)) {
          throw const LibraryBackupException(
            'Una playlist contiene una lista de canciones no válida.',
          );
        }
        final playlist = PlaylistModel.fromJson(data);
        if (playlist.id.isEmpty ||
            playlist.id == 'null' ||
            playlist.name.trim().isEmpty) {
          throw const LibraryBackupException(
            'Hay una playlist sin identificador o nombre.',
          );
        }
        for (final song in playlist.songs) {
          if (song.id.isEmpty || song.title.trim().isEmpty) {
            throw const LibraryBackupException(
              'Una playlist contiene una canción no válida.',
            );
          }
        }
        return playlist;
      }).toList();

  List<FollowedArtist> _parseArtists(dynamic value) =>
      _array(value, 'artistas seguidos').map((raw) {
        if (raw is! Map) {
          throw const LibraryBackupException(
            'Hay un artista seguido no válido.',
          );
        }
        final artist = FollowedArtist.fromJson(Map<String, dynamic>.from(raw));
        if (artist.id.isEmpty ||
            artist.id == 'null' ||
            artist.name.trim().isEmpty) {
          throw const LibraryBackupException(
            'Hay un artista seguido sin identificador o nombre.',
          );
        }
        return artist;
      }).toList();

  Future<void> _removeExpiredExports() async {
    try {
      final cutoff = DateTime.now().subtract(const Duration(days: 7));
      await for (final entity in temporaryDirectory.list()) {
        if (entity is File &&
            p.basename(entity.path).startsWith('simple_music_backup_')) {
          if ((await entity.lastModified()).isBefore(cutoff)) {
            await entity.delete();
          }
        }
      }
    } catch (_) {}
  }
}
