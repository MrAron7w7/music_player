import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/song_model.dart';

/// Busca portadas animadas en las páginas públicas de Apple Music.
/// Solo utiliza resultados cuyo artista y álbum (o canción) coinciden.
class OnlineMotionArtService {
  final _cache = <String, ({Uri? uri, DateTime time})>{};
  final _pending = <String, Future<Uri?>>{};

  String _normalize(String value) => value.toLowerCase().replaceAll(
    RegExp(r'[^\p{L}\p{N}]+', unicode: true),
    '',
  );

  Future<Uri?> find(SongModel song) {
    if (song.artists.isEmpty) return Future.value(null);
    final key = '${song.artists.first}|${song.album ?? song.title}';
    final cached = _cache[key];
    if (cached != null &&
        DateTime.now().difference(cached.time) < const Duration(hours: 6)) {
      return Future.value(cached.uri);
    }
    return _pending.putIfAbsent(key, () async {
      Uri? result;
      try {
        result = await _lookup(song);
      } catch (_) {
        // La portada estática sigue disponible si la consulta falla.
      } finally {
        if (_cache.length >= 100) _cache.remove(_cache.keys.first);
        _cache[key] = (uri: result, time: DateTime.now());
        _pending.remove(key);
      }
      return result;
    });
  }

  Future<Uri?> _lookup(SongModel song) async {
    final album = song.album?.trim();
    final hasAlbum = album != null && album.isNotEmpty;
    final search = Uri.https('itunes.apple.com', '/search', {
      'term': '${song.artists.first} ${hasAlbum ? album : song.title}',
      'entity': hasAlbum ? 'album' : 'song',
      'limit': '12',
    });
    final client = http.Client();
    try {
      final response = await client
          .get(search)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode != 200) return null;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final results = body['results'];
      if (results is! List) return null;
      for (final item in results.whereType<Map>()) {
        if (_normalize('${item['artistName'] ?? ''}') !=
            _normalize(song.artists.first)) {
          continue;
        }
        if (_normalize(
              '${item[hasAlbum ? 'collectionName' : 'trackName'] ?? ''}',
            ) !=
            _normalize(hasAlbum ? album : song.title)) {
          continue;
        }
        final page = Uri.tryParse('${item['collectionViewUrl'] ?? ''}');
        if (page == null ||
            page.scheme != 'https' ||
            page.host != 'music.apple.com') {
          continue;
        }
        final html = await client
            .get(page)
            .timeout(const Duration(seconds: 10));
        if (html.statusCode != 200) return null;
        return motionUrlFromPage(html.body);
      }
      return null;
    } finally {
      client.close();
    }
  }

  static Uri? motionUrlFromPage(String html) {
    final match =
        RegExp(r'"motionDetailSquare"\s*:\s*\{').firstMatch(html) ??
        RegExp(r'"motionDetailTall"\s*:\s*\{').firstMatch(html);
    if (match == null) return null;
    // El campo video sigue al objeto previewFrame en la página pública.
    final end = (match.end + 3000).clamp(0, html.length);
    final segment = html.substring(match.end, end);
    final video = RegExp(r'"video"\s*:\s*"(https://[^"]+)"')
        .firstMatch(segment);
    if (video == null) return null;
    final uri = Uri.tryParse(video.group(1)!.replaceAll(r'\/', '/'));
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.host.endsWith('.itunes.apple.com')) {
      return null;
    }
    return uri;
  }
}
