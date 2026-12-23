package com.example.music_app

import android.content.Intent
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.media.audiofx.Visualizer
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
import kotlin.math.sqrt
import java.io.File
import java.io.FileOutputStream

class MainActivity : AudioServiceActivity() {
    private var visualizer: Visualizer? = null
    private var spectrumSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private fun stopVisualizer() {
        try {
            visualizer?.enabled = false
            visualizer?.release()
        } catch (_: Exception) {
        }
        visualizer = null
    }

    private fun startVisualizer(sessionId: Int): Boolean {
        stopVisualizer()
        if (sessionId <= 0) return false
        return try {
            val effect = Visualizer(sessionId)
            visualizer = effect
            effect.captureSize = 256.coerceIn(
                Visualizer.getCaptureSizeRange()[0],
                Visualizer.getCaptureSizeRange()[1]
            )
            effect.setDataCaptureListener(object : Visualizer.OnDataCaptureListener {
                override fun onWaveFormDataCapture(v: Visualizer?, data: ByteArray?, rate: Int) {}
                override fun onFftDataCapture(v: Visualizer?, data: ByteArray?, rate: Int) {
                    if (data == null || data.size < 4) return
                    val bins = data.size / 2
                    val bands = (0 until 24).map { band ->
                        val start = (1 + (bins - 1) * (band / 24.0) * (band / 24.0)).toInt()
                        val end = (1 + (bins - 1) * ((band + 1) / 24.0) * ((band + 1) / 24.0)).toInt().coerceAtLeast(start + 1).coerceAtMost(bins)
                        var peak = 0.0
                        for (i in start until end) {
                            val re = data[2 * i].toDouble()
                            val im = data[2 * i + 1].toDouble()
                            peak = maxOf(peak, sqrt(re * re + im * im))
                        }
                        (peak / 128.0).coerceIn(0.0, 1.0)
                    }
                    mainHandler.post { if (visualizer === v) spectrumSink?.success(bands) }
                }
            }, minOf(15000, Visualizer.getMaxCaptureRate()), false, true)
            effect.enabled = true
            true
        } catch (_: Exception) {
            stopVisualizer()
            false
        }
    }
    private var channel: MethodChannel? = null
    private var dartReady = false
    private var pendingAction: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "simple_music/visualizer").setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> result.success(startVisualizer(call.arguments as? Int ?: 0))
                "stop" -> {
                    stopVisualizer()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        EventChannel(messenger, "simple_music/spectrum").setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) { spectrumSink = events }
            override fun onCancel(arguments: Any?) { spectrumSink = null; stopVisualizer() }
        })
        dartReady = false
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "simple_music/widget"
        )
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "ready" -> {
                    dartReady = true
                    pendingAction?.let { action ->
                        pendingAction = null
                        channel?.invokeMethod("onAction", action)
                    }
                    result.success(null)
                }
                "update" -> {
                    updateWidget(call.arguments as? Map<*, *>)
                    result.success(null)
                }
                "clear" -> {
                    clearWidget()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleWidgetIntent(intent)
    }

    override fun onDestroy() {
        stopVisualizer()
        super.onDestroy()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleWidgetIntent(intent)
    }

    private fun handleWidgetIntent(intent: Intent?) {
        val received = intent ?: return
        val action = received.getStringExtra(MusicWidgetProvider.EXTRA_ACTION) ?: return
        received.removeExtra(MusicWidgetProvider.EXTRA_ACTION)
        if (dartReady) {
            channel?.invokeMethod("onAction", action)
        } else {
            pendingAction = action
        }
    }

    private fun updateWidget(arguments: Map<*, *>?) {
        if (arguments == null) return
        val prefs = getSharedPreferences(MusicWidgetProvider.PREFS, MODE_PRIVATE)
        val editor = prefs.edit()
        editor.putString("title", arguments["title"] as? String ?: "Simple Music")
        editor.putString("artist", arguments["artist"] as? String ?: "")
        editor.putBoolean("playing", arguments["playing"] as? Boolean ?: false)

        val artwork = arguments["artwork"] as? ByteArray
        if (arguments.containsKey("artwork")) {
            if (artwork != null && artwork.isNotEmpty()) {
                try {
                    val file = File(filesDir, "widget_artwork.img")
                    FileOutputStream(file).use { it.write(artwork) }
                    editor.putString("artwork_path", file.absolutePath)
                } catch (_: Exception) {
                    editor.remove("artwork_path")
                }
            } else {
                editor.remove("artwork_path")
                try {
                    File(filesDir, "widget_artwork.img").delete()
                } catch (_: Exception) {
                }
            }
        }
        editor.apply()
        MusicWidgetProvider.updateAll(applicationContext)
    }

    private fun clearWidget() {
        val prefs = getSharedPreferences(MusicWidgetProvider.PREFS, MODE_PRIVATE)
        prefs.edit().clear().apply()
        try {
            File(filesDir, "widget_artwork.img").delete()
        } catch (_: Exception) {
        }
        MusicWidgetProvider.updateAll(applicationContext)
    }
}
