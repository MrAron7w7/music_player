import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// El espectro nativo se captura solo mientras este widget está visible.
class AudioSpectrum extends StatefulWidget {
  const AudioSpectrum({super.key, required this.sessionId});
  final int sessionId;

  @override
  State<AudioSpectrum> createState() => _AudioSpectrumState();
}

class _AudioSpectrumState extends State<AudioSpectrum>
    with WidgetsBindingObserver {
  static const _methods = MethodChannel('simple_music/visualizer');
  static const _events = EventChannel('simple_music/spectrum');
  static Future<void> _operations = Future<void>.value();
  static void _enqueue(Future<void> Function() operation) {
    _operations = _operations
        .then((_) => operation())
        .catchError((Object _) {});
  }

  final _bands = ValueNotifier<List<double>>(List.filled(24, 0));
  StreamSubscription<dynamic>? _subscription;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (Platform.isAndroid) _enqueue(_start);
  }

  Future<void> _start() async {
    if (_running || !mounted) return;
    _running = true;
    _subscription = _events.receiveBroadcastStream().listen((dynamic event) {
      if (event is List && mounted && _running) {
        _bands.value = event.whereType<num>().map((v) => v.toDouble()).toList();
      }
    }, onError: (Object _) {});
    try {
      final ok = await _methods.invokeMethod<bool>('start', widget.sessionId);
      if (ok != true) await _stop();
    } on PlatformException {
      await _stop();
    }
  }

  Future<void> _stop() async {
    if (!_running) return;
    _running = false;
    final subscription = _subscription;
    _subscription = null;
    try {
      await _methods.invokeMethod<void>('stop');
      await subscription?.cancel();
    } on PlatformException {
      await subscription?.cancel();
    }
  }

  @override
  void didUpdateWidget(covariant AudioSpectrum oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Platform.isAndroid && oldWidget.sessionId != widget.sessionId) {
      _enqueue(_stop);
      _enqueue(_start);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isAndroid) return;
    if (state == AppLifecycleState.resumed) {
      _enqueue(_start);
    } else {
      _enqueue(_stop);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _enqueue(_stop);
    _bands.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _SpectrumPainter(_bands)),
    ),
  );
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter(this.bands) : super(repaint: bands);
  final ValueNotifier<List<double>> bands;

  @override
  void paint(Canvas canvas, Size size) {
    final values = bands.value;
    if (values.isEmpty || size.isEmpty) return;
    final width = size.width / values.length;
    final paint = Paint()..color = Colors.white.withValues(alpha: .8);
    for (var i = 0; i < values.length; i++) {
      final height = math.max(2.0, size.height * values[i].clamp(0.0, 1.0));
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            i * width + 1,
            size.height - height,
            math.max(1, width - 2),
            height,
          ),
          const Radius.circular(4),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpectrumPainter oldDelegate) =>
      oldDelegate.bands != bands;
}
