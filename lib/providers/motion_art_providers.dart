import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/song_model.dart';
import 'player_providers.dart';
import '../data/services/online_motion_art_service.dart';

final onlineMotionArtServiceProvider = Provider(
  (ref) => OnlineMotionArtService(),
);
final onlineMotionArtProvider = FutureProvider.autoDispose
    .family<Uri?, SongModel>((ref, song) async {
      final service = ref.watch(onlineMotionArtServiceProvider);
      // La música obtiene prioridad de red y de decodificación.
      final delay = Completer<void>();
      final timer = Timer(const Duration(milliseconds: 1800), delay.complete);
      var disposed = false;
      ref.onDispose(() {
        disposed = true;
        timer.cancel();
        if (!delay.isCompleted) delay.complete();
      });
      await delay.future;
      if (disposed) return null;
      return service.find(song);
    });

// La sesión cambia cuando el reproductor intercambia los dos canales.
final audioSpectrumSessionProvider = StreamProvider.autoDispose
    .family<int?, String>((ref, songId) {
      return ref.watch(audioHandlerProvider).player.androidAudioSessionIdStream;
    });
