package com.smarttourguide.smart_tour_guide

import android.media.AudioAttributes
import android.media.MediaPlayer
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val sirenChannel = "com.smarttourguide/demo_siren"
    private var mediaPlayer: MediaPlayer? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, sirenChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startSiren" -> {
                        val ok = startDemoSiren()
                        result.success(ok)
                    }
                    "stopSiren" -> {
                        stopDemoSiren()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun startDemoSiren(): Boolean {
        return try {
            stopDemoSiren()
            val loader = FlutterInjector.instance().flutterLoader()
            val key = loader.getLookupKeyForAsset("assets/audio/demo_siren.wav")
            val afd = assets.openFd(key)
            val player = MediaPlayer()
            player.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            player.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            player.isLooping = true
            player.prepare()
            player.start()
            mediaPlayer = player
            true
        } catch (_: Exception) {
            stopDemoSiren()
            false
        }
    }

    private fun stopDemoSiren() {
        try {
            mediaPlayer?.let { p ->
                if (p.isPlaying) {
                    p.stop()
                }
                p.reset()
                p.release()
            }
        } catch (_: Exception) {
        } finally {
            mediaPlayer = null
        }
    }

    override fun onDestroy() {
        stopDemoSiren()
        super.onDestroy()
    }
}

