package com.mytrack.mytrack

import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val tones by lazy { ToneGenerator(AudioManager.STREAM_MUSIC, 90) }

    // In-app updates (lib/core/update.dart): which APK fits this phone, where to save it, and handing it to the installer.
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/update").setMethodCallHandler { call, result ->
            when (call.method) {
                "abis" -> result.success(Build.SUPPORTED_ABIS.toList()) // most preferred first
                "updatesDir" -> result.success(File(cacheDir, "updates").apply { mkdirs() }.path)
                "install" -> {
                    val uri = FileProvider.getUriForFile(this, "$packageName.updates", File(call.argument<String>("path")!!))
                    startActivity(
                        Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK),
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        // Desk Breaks reminder (lib/core/system.dart showOverLock): show over the lock screen and wake it, only while
        // the reminder is open. Full-screen notifications launch us this way.
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/lock").setMethodCallHandler { call, result ->
            if (call.method != "showWhenLocked") return@setMethodCallHandler result.notImplemented()
            val on = call.arguments as Boolean
            if (Build.VERSION.SDK_INT >= 27) {
                setShowWhenLocked(on)
                setTurnScreenOn(on)
            }
            result.success(null)
        }
        // Desk Breaks countdown beeps (lib/core/system.dart beep), on the media volume.
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/sound").setMethodCallHandler { call, result ->
            if (call.method != "beep") return@setMethodCallHandler result.notImplemented()
            tones.startTone(ToneGenerator.TONE_PROP_BEEP, call.arguments as Int)
            result.success(null)
        }
    }

    override fun onDestroy() {
        tones.release()
        super.onDestroy()
    }
}
