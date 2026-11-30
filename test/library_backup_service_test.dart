import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:music_app/data/models/home_models.dart';
import 'package:music_app/data/models/playlist_model.dart';
import 'package:music_app/data/models/song_model.dart';
import 'package:music_app/data/repositories/followed_artists_repository.dart';
import 'package:music_app/data/repositories/local_repository.dart';
import 'package:music_app/data/services/download_service.dart';
import 'package:music_app/data/services/library_backup_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory workspace;
  late Directory downloadDirectory;
  late Box favorites;
  late Box playlists;
  late Box history;
  late Box settings;
  late Box followedBox;
  late Box downloadsBox;
  late DownloadService downloadsService;

  setUp(() async {
    workspace = await Directory.systemTemp.createTemp('library_backup_test_');
    Hive.init(workspace.path);
    favorites = await Hive.openBox('favorites');
    playlists = await Hive.openBox('playlists');
    history = await Hive.openBox('history');
    settings = await Hive.openBox('settings');
    followedBox = await Hive.openBox('followed');
    downloadsBox = await Hive.openBox('downloads');
    downloadDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}downloads',
    );
    downloadsService = DownloadService(
      directory: downloadDirectory,
      box: downloadsBox,
      resolveStream: (_, _) async => null,
      wifiOnly: () => false,
    );
  });

  tearDown(() async {
    await downloadsService.dispose();
    await Hive.close();
    if (await workspace.exists()) await workspace.delete(recursive: true);
  });

  test(
    'exports and restores all library records and exact downloaded bytes',
    () async {
      const song = SongModel(
        id: 'abcdefghijk',
        title: 'Song for backup',
        artists: ['Test Artist'],
        thumbnailUrl: 'https://example.com/cover.jpg',
      );
      final playlist = PlaylistModel(
        id: 'playlist-1',
        name: 'Road trip',
        songs: [song],
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );
      final followedArtist = FollowedArtist(
        id: 'artist-1',
        name: 'Test Artist',
        followedAt: DateTime.utc(2026),
      );
      final audioBytes = List<int>.generate(48 * 1024, (index) => index % 251);
      await downloadDirectory.create(recursive: true);
      await File(
        '${downloadDirectory.path}${Platform.pathSeparator}${song.id}.mp3',
      ).writeAsBytes(audioBytes);
      favorites.put(song.id, song.toJson());
      playlists.put(playlist.id, playlist.toJson());
      history.put(song.id, song.toJson());
      followedBox.put(followedArtist.id, followedArtist.toJson());
      downloadsBox.put(
        song.id,
        DownloadEntry(
          song: song,
          bytes: audioBytes.length,
          expectedBytes: audioBytes.length,
          createdAt: DateTime.utc(2026),
          extension: 'mp3',
        ).toJson(),
      );
      await downloadsService.init();

      final exportService = LibraryBackupService(
        local: LocalRepository(favorites, playlists, history, settings),
        followedArtists: FollowedArtistsRepository(followedBox),
        downloadsService: downloadsService,
        temporaryDirectory: workspace,
      );
      final archiveFile = await exportService.exportBackup();
      final prepared = await exportService.prepareImport(archiveFile);

      expect(prepared.summary.favorites, 1);
      expect(prepared.summary.playlists, 1);
      expect(prepared.summary.history, 1);
      expect(prepared.summary.followedArtists, 1);
      expect(prepared.summary.downloads, 1);
      expect(prepared.summary.downloadBytes, audioBytes.length);

      final targetDirectory = Directory(
        '${workspace.path}${Platform.pathSeparator}restored_downloads',
      );
      final targetFavorites = await Hive.openBox('restored_favorites');
      final targetPlaylists = await Hive.openBox('restored_playlists');
      final targetHistory = await Hive.openBox('restored_history');
      final targetSettings = await Hive.openBox('restored_settings');
      final targetFollowed = await Hive.openBox('restored_followed');
      final targetDownloads = await Hive.openBox('restored_downloads_box');
      final targetDownloadService = DownloadService(
        directory: targetDirectory,
        box: targetDownloads,
        resolveStream: (_, _) async => null,
        wifiOnly: () => false,
      );
      final targetService = LibraryBackupService(
        local: LocalRepository(
          targetFavorites,
          targetPlaylists,
          targetHistory,
          targetSettings,
        ),
        followedArtists: FollowedArtistsRepository(targetFollowed),
        downloadsService: targetDownloadService,
        temporaryDirectory: workspace,
      );
      try {
        await targetService.restore(prepared);
        expect(
          LocalRepository(
            targetFavorites,
            targetPlaylists,
            targetHistory,
            targetSettings,
          ).getFavorites().single.id,
          song.id,
        );
        expect(
          LocalRepository(
            targetFavorites,
            targetPlaylists,
            targetHistory,
            targetSettings,
          ).getPlaylists().single.songs.single.id,
          song.id,
        );
        expect(
          LocalRepository(
            targetFavorites,
            targetPlaylists,
            targetHistory,
            targetSettings,
          ).getHistory().single.id,
          song.id,
        );
        expect(
          FollowedArtistsRepository(targetFollowed).list().single.id,
          followedArtist.id,
        );
        final restoredFile = targetDownloadService.fileFor(song.id);
        expect(restoredFile, isNotNull);
        expect(await restoredFile!.readAsBytes(), audioBytes);
        expect(targetDownloadService.entries.single.song.title, song.title);
      } finally {
        await prepared.dispose();
        await targetDownloadService.dispose();
        await targetFavorites.close();
        await targetPlaylists.close();
        await targetHistory.close();
        await targetSettings.close();
        await targetFollowed.close();
        await targetDownloads.close();
      }
    },
  );
}
