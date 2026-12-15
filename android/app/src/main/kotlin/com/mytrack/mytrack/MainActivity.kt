package com.mytrack.mytrack

import android.app.NotificationManager
import android.app.PendingIntent
import com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver
import android.content.Intent
import android.media.AudioManager
import android.media.ToneGenerator
import android.os.Build
import android.os.Bundle
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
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
        // the reminder is open; plus whether Android lets us use full-screen notifications at all (API 34+ asks).
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/lock").setMethodCallHandler { call, result ->
            when (call.method) {
                "showWhenLocked" -> {
                    overLock(call.arguments as Boolean)
                    result.success(null)
                }
                "canFullScreen" -> result.success(
                    Build.VERSION.SDK_INT < 34 || getSystemService(NotificationManager::class.java).canUseFullScreenIntent(),
                )
                else -> result.notImplemented()
            }
        }
        // lib/core/system.dart syncRange: which notification ids still have their alarm. flutter_local_notifications'
        // own list outlives a force stop, which wipes the alarms (and their PendingIntents).
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/alarms").setMethodCallHandler { call, result ->
            if (call.method != "armed") return@setMethodCallHandler result.notImplemented()
            val probe = Intent(this, ScheduledNotificationReceiver::class.java)
            val flags = PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            result.success((call.arguments as List<*>).filterIsInstance<Int>().filter { PendingIntent.getBroadcast(this, it, probe, flags) != null })
        }
        // Desk Breaks countdown beeps (lib/core/system.dart beep), on the media volume, and the reminder's buzz.
        MethodChannel(engine.dartExecutor.binaryMessenger, "mytrack/sound").setMethodCallHandler { call, result ->
            when (call.method) {
                "beep" -> tones.startTone(ToneGenerator.TONE_PROP_BEEP, call.arguments as Int)
                "buzz" -> buzz()
                else -> return@setMethodCallHandler result.notImplemented()
            }
            result.success(null)
        }
    }

    // A break reminder's full-screen intent (flutter_local_notifications' SELECT_NOTIFICATION with a mytrack://break
    // payload, no button) must be over the lock screen from the first frame: waiting for Flutter to draw the reminder
    // and ask leaves it behind the keyguard. The Reminder screen turns it off again when it closes.
    override fun onCreate(savedInstanceState: Bundle?) {
        wakeForBreak(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        wakeForBreak(intent)
        super.onNewIntent(intent)
    }

    private fun wakeForBreak(i: Intent?) {
        if (i?.action == "SELECT_NOTIFICATION" && i.getStringExtra("payload")?.startsWith("mytrack://break") == true) {
            overLock(true)
        }
    }

    /** Two short pulses. Alarm usage (API 33+), like the reminder's notification, so silent mode doesn't swallow it. */
    private fun buzz() {
        val v = if (Build.VERSION.SDK_INT >= 31) getSystemService(VibratorManager::class.java).defaultVibrator
        else @Suppress("DEPRECATION") getSystemService(Vibrator::class.java)
        val timings = longArrayOf(0, 90, 110, 90)
        if (!v.hasVibrator()) return
        if (Build.VERSION.SDK_INT < 26) {
            @Suppress("DEPRECATION") v.vibrate(timings, -1)
            return
        }
        val pulses = VibrationEffect.createWaveform(timings, -1)
        if (Build.VERSION.SDK_INT >= 33) v.vibrate(pulses, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        else v.vibrate(pulses)
    }

    private fun overLock(on: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(on)
            setTurnScreenOn(on)
        }
    }

    override fun onDestroy() {
        tones.release()
        super.onDestroy()
    }
}
