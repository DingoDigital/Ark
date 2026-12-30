package com.dingo.ark

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread

/** Takes in a shared backup and saves files where Luca says (lib/native.dart). */
class MainActivity : FlutterFragmentActivity() {
    private var line: MethodChannel? = null
    private var incoming: Uri? = null
    private var toSave: ByteArray? = null
    private var saving: MethodChannel.Result? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        // The screen's fastest picture rate, at the size it has now.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val now = display?.mode
            val best = display?.supportedModes?.filter { it.physicalWidth == now?.physicalWidth && it.physicalHeight == now.physicalHeight }?.maxByOrNull { it.refreshRate }
            if (best != null) window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
        }
    }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        // Opened again from the recent apps: that share was dealt with then.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) incoming = fileIn(intent)
        line = MethodChannel(engine.dartExecutor.binaryMessenger, "ark").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> take(result)
                    "save" -> save(call.argument("name")!!, call.argument("bytes")!!, result)
                    // A locked Ark doesn't show in the recent apps either, nor in screenshots.
                    "private" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }
                    "recording" -> {
                        val service = Intent(this, RecordingService::class.java)
                        if (call.arguments != true) stopService(service) else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) startForegroundService(service)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val file = fileIn(intent) ?: return
        incoming = file
        line?.invokeMethod("incoming", null)
    }

    @Suppress("DEPRECATION")
    private fun fileIn(i: Intent): Uri? = when (i.action) {
        Intent.ACTION_SEND -> i.getParcelableExtra(Intent.EXTRA_STREAM)
        Intent.ACTION_VIEW -> i.data
        else -> null
    }?.takeIf { it.scheme == "content" }

    private fun take(result: MethodChannel.Result) {
        val file = incoming ?: return result.success(null)
        incoming = null
        thread {
            try {
                val bytes = contentResolver.openInputStream(file)!!.use { it.readBytes() }
                runOnUiThread { result.success(bytes) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("read", "The shared file couldn't be read.", null) }
            }
        }
    }

    private fun save(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        saving?.success(false)
        toSave = bytes
        saving = result
        val ask = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, name)
        try {
            @Suppress("DEPRECATION") startActivityForResult(ask, SAVE)
        } catch (e: Throwable) {
            saving = null
            toSave = null
            result.error("save", "This phone has no place to save files.", null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(code: Int, answer: Int, data: Intent?) {
        @Suppress("DEPRECATION") super.onActivityResult(code, answer, data)
        if (code != SAVE) return
        val result = saving ?: return
        val bytes = toSave
        saving = null
        toSave = null
        val to = data?.data
        if (answer != Activity.RESULT_OK || to == null || bytes == null) return result.success(false)
        thread {
            try {
                contentResolver.openOutputStream(to, "wt")!!.use { it.write(bytes) }
                runOnUiThread { result.success(true) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("save", "The file couldn't be written.", null) }
            }
        }
    }

    private companion object { const val SAVE = 7301 }
}

/** Only there while a recording is made: without it Android mutes the microphone once the screen is off. */
class RecordingService : Service() {
    override fun onBind(intent: Intent?): IBinder? = null

    @androidx.annotation.RequiresApi(Build.VERSION_CODES.O)
    override fun onStartCommand(intent: Intent?, flags: Int, id: Int): Int {
        getSystemService(NotificationManager::class.java).createNotificationChannel(NotificationChannel("recording", "Recording", NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, packageManager.getLaunchIntentForPackage(packageName), PendingIntent.FLAG_IMMUTABLE)
        val note = Notification.Builder(this, "recording").setSmallIcon(android.R.drawable.ic_btn_speak_now).setContentTitle("Ark is recording").setContentIntent(open).setOngoing(true).build()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) startForeground(1, note, ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE) else startForeground(1, note)
        return START_NOT_STICKY
    }
}
