import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// El fondo estático permanece visible hasta que el clip esté listo.
class SongCanvasBackground extends StatefulWidget {
  const SongCanvasBackground({
    super.key,
    required this.url,
    required this.playing,
  });

  final Uri url;
  final bool playing;

  @override
  State<SongCanvasBackground> createState() => _SongCanvasBackgroundState();
}

class _SongCanvasBackgroundState extends State<SongCanvasBackground>
    with WidgetsBindingObserver {
  late final VideoPlayerController _controller;
  bool _ready = false;
  bool _active = true;
  bool _reduceMotion = false;
  bool? _requestedPlaying;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _active =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _controller = VideoPlayerController.networkUrl(
      widget.url,
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: true,
        preventsDisplaySleepDuringVideoPlayback: false,
      ),
    );
    _controller.addListener(_onVideoChange);
    unawaited(_initialize());
  }

  void _onVideoChange() {
    if (mounted && _ready && _controller.value.hasError) {
      setState(() => _ready = false);
    }
  }

  Future<void> _initialize() async {
    try {
      await _controller.initialize();
      if (!mounted) return;
      await _controller.setVolume(0);
      await _controller.setLooping(true);
      if (!mounted) return;
      setState(() => _ready = true);
      _syncPlayback();
    } catch (_) {
      // Si el formato no es compatible, se conserva la portada.
    }
  }

  void _syncPlayback() {
    if (!_ready) return;
    final shouldPlay = widget.playing && _active && !_reduceMotion;
    if (_requestedPlaying == shouldPlay) return;
    _requestedPlaying = shouldPlay;
    unawaited(() async {
      try {
        if (shouldPlay) {
          await _controller.play();
        } else {
          await _controller.pause();
        }
      } catch (_) {
        if (mounted) setState(() => _ready = false);
      }
    }());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _syncPlayback();
  }

  @override
  void didUpdateWidget(covariant SongCanvasBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPlayback();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    _syncPlayback();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onVideoChange);
    unawaited(_controller.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_ready || _reduceMotion) return const SizedBox.shrink();
    final size = _controller.value.size;
    if (size.isEmpty || _controller.value.hasError) {
      return const SizedBox.shrink();
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: VideoPlayer(_controller),
            ),
          ),
        ),
      ),
    );
  }
}
