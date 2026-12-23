import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/services/online_motion_art_service.dart';

void main() {
  test('extrae el video de una portada animada pública', () {
    const page =
        '"motionDetailSquare":{"previewFrame":{"url":"https://example.com/image"},"video":"https://mvod.itunes.apple.com/asset/loop.m3u8"}';
    expect(
      OnlineMotionArtService.motionUrlFromPage(page)?.host,
      'mvod.itunes.apple.com',
    );
  });

  test('ignora páginas sin portada animada y hosts desconocidos', () {
    expect(OnlineMotionArtService.motionUrlFromPage('<html></html>'), isNull);
    expect(
      OnlineMotionArtService.motionUrlFromPage(
        '"motionDetailSquare":{"video":"https://example.com/loop.m3u8"}',
      ),
      isNull,
    );
  });
}
