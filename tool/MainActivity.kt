package com.dingo.ark

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.IBinder
import android.os.ParcelFileDescriptor
import android.os.PowerManager
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.PrintManager
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import android.view.Display
import android.view.Surface
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Calendar
import kotlin.concurrent.thread
import org.json.JSONArray
import org.json.JSONObject

/** Takes in shared files, and saves or shares files as Luca says (lib/native.dart). */
class MainActivity : FlutterFragmentActivity() {
    private var line: MethodChannel? = null
    private val incoming = ArrayDeque<Uri>()
    private var picking: MethodChannel.Result? = null
    private var sharing: MethodChannel.Result? = null
    private var toSave: ByteArray? = null
    private var fileToSave: File? = null
    private var taking: MethodChannel.Result? = null
    private var photo: File? = null
    private var saving: MethodChannel.Result? = null
    private var allowing: MethodChannel.Result? = null
    private var reminded = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        ContextCompat.registerReceiver(this, installed, IntentFilter(INSTALLED), ContextCompat.RECEIVER_NOT_EXPORTED)
        ContextCompat.registerReceiver(this, chosen, IntentFilter(CHOSEN), ContextCompat.RECEIVER_NOT_EXPORTED)
        // What was shared earlier has long been read.
        shared().listFiles()?.forEach { if (System.currentTimeMillis() - it.lastModified() > 3600000) it.delete() }
        askForRate()
    }

    // Some phones forget what was asked while the app is away.
    override fun onResume() {
        super.onResume()
        askForRate()
    }

    private var fast = true
    private var surface: SurfaceView? = null

    /** The screen's fastest picture rate at the size it has now, or 60. The window's wish isn't enough: a screen that
     * changes its own rate goes by what the surface that's drawn on asks for. */
    private fun askForRate() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return
        val now = display?.mode ?: return
        val modes = display?.supportedModes?.filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight } ?: return
        val mode = (if (fast) modes.maxByOrNull { it.refreshRate } else modes.minByOrNull { kotlin.math.abs(it.refreshRate - 60f) }) ?: return
        val want = window.attributes
        if (want.preferredDisplayModeId != mode.modeId) window.attributes = want.apply { preferredDisplayModeId = mode.modeId; preferredRefreshRate = mode.refreshRate }
        if (Build.VERSION.SDK_INT >= 35) window.setFrameRatePowerSavingsBalanced(!fast)
        if (surface?.isAttachedToWindow != true) surface = drawnOn(window.decorView)?.also {
            it.holder.addCallback(object : SurfaceHolder.Callback {
                override fun surfaceCreated(h: SurfaceHolder) = askForRate()
                override fun surfaceChanged(h: SurfaceHolder, format: Int, width: Int, height: Int) = askForRate()
                override fun surfaceDestroyed(h: SurfaceHolder) {}
            })
        }
        val view = surface ?: return
        if (Build.VERSION.SDK_INT >= 35) view.requestedFrameRate = if (fast) View.REQUESTED_FRAME_RATE_CATEGORY_HIGH else View.REQUESTED_FRAME_RATE_CATEGORY_NORMAL
        val on = view.holder.surface
        if (!on.isValid) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) on.setFrameRate(mode.refreshRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT, Surface.CHANGE_FRAME_RATE_ALWAYS)
            else on.setFrameRate(mode.refreshRate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT)
        } catch (e: RuntimeException) {
            // The surface went away in between; its next one asks again.
        }
    }

    private fun drawnOn(v: View): SurfaceView? = v as? SurfaceView ?: (v as? ViewGroup)?.let { g -> (0 until g.childCount).firstNotNullOfOrNull { drawnOn(g.getChildAt(it)) } }

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        // Only once something is drawn is there a surface to ask for.
        engine.renderer.addIsDisplayingFlutterUiListener(object : FlutterUiDisplayListener {
            override fun onFlutterUiDisplayed() = askForRate()
            override fun onFlutterUiNoLongerDisplayed() {}
        })
        // Opened again from the recent apps: that share was dealt with then.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY == 0) {
            incoming.addAll(filesIn(intent))
            asked = askedIn(intent)
            reminded = intent.hasExtra(Reminders.TAPPED)
        }
        line = MethodChannel(engine.dartExecutor.binaryMessenger, "ark").also {
            it.setMethodCallHandler { call, result ->
                when (call.method) {
                    "take" -> take(result)
                    "asked" -> { result.success(asked); asked = null }
                    "away" -> { moveTaskToBack(true); result.success(null) }
                    "pick" -> pick(result)
                    "photo" -> photo(call.arguments == true, result)
                    "print" -> print(call.argument("name")!!, call.argument("bytes")!!, result)
                    "share" -> share(call.argument("name")!!, call.argument("bytes")!!, result)
                    "save" -> save(call.argument("name")!!, call.argument("bytes"), call.argument<String>("path")?.let { File(it) }, result)
                    // A locked Ark doesn't show in the recent apps either, nor in screenshots.
                    "private" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE) else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(null)
                    }
                    "fast" -> {
                        fast = call.arguments == true
                        askForRate()
                        result.success(null)
                    }
                    "rate" -> result.success(mapOf("now" to (shown()?.refreshRate?.toDouble() ?: 0.0), "best" to (shown()?.supportedModes?.maxOfOrNull { it.refreshRate }?.toDouble() ?: 0.0), "saver" to getSystemService(PowerManager::class.java).isPowerSaveMode))
                    "awake" -> {
                        if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        result.success(null)
                    }
                    "zone" -> result.success(java.util.TimeZone.getDefault().id)
                    "install" -> install(File(call.arguments as String), result)
                    "may notify" -> mayNotify(result)
                    "remind" -> { Reminders.set(this, call.arguments as List<*>); result.success(null) }
                    "was reminded" -> { result.success(reminded); reminded = false }
                    "forget installs" -> { forget(); result.success(null) }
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

    private fun shown(): Display? = @Suppress("DEPRECATION") windowManager.defaultDisplay

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.hasExtra(Reminders.TAPPED)) line?.invokeMethod("reminded", null)
        val files = filesIn(intent)
        askedIn(intent)?.let { asked = it }
        if (files.isEmpty() && asked == null) return
        incoming.addAll(files)
        line?.invokeMethod("incoming", null)
    }

    private var asked: Map<String, Any?>? = null

    /** What isn't a file: words or a link that were shared, and what was chosen where the icon is held (res/xml/shortcuts.xml). */
    private fun askedIn(i: Intent): Map<String, Any?>? {
        if (i.action?.startsWith("com.dingo.ark.DO_") == true) return mapOf("what" to i.action!!.removePrefix("com.dingo.ark.DO_").lowercase())
        if (i.action != Intent.ACTION_SEND && i.action != Intent.ACTION_SEND_MULTIPLE) return null
        val pictures = i.type?.startsWith("image/") == true
        val text = i.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.take(200000)
        if (!pictures && (text == null || i.hasExtra(Intent.EXTRA_STREAM))) return null
        return mapOf("what" to if (pictures) "pictures" else "share", "title" to i.getStringExtra(Intent.EXTRA_SUBJECT)?.take(1000), "text" to text)
    }

    @Suppress("DEPRECATION")
    private fun filesIn(i: Intent): List<Uri> = when (i.action) {
        Intent.ACTION_SEND -> listOf(i.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))
        Intent.ACTION_SEND_MULTIPLE -> i.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
        Intent.ACTION_VIEW -> listOf(i.data)
        else -> emptyList()
    }.filterNotNull().filter { it.scheme == "content" }

    private fun take(result: MethodChannel.Result) {
        read(incoming.removeFirstOrNull() ?: return result.success(null), result)
    }

    /** A file's own name and what's in it. Nothing is copied to the phone's storage on the way. */
    private fun read(file: Uri, result: MethodChannel.Result) {
        thread {
            try {
                var name = ""
                var size = 0L
                contentResolver.query(file, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use {
                    if (it.moveToFirst()) {
                        name = it.getString(0) ?: ""
                        size = if (it.isNull(1)) 0 else it.getLong(1)
                    }
                }
                if (size > 200000000) return@thread runOnUiThread { result.error("big", "That file is over 200 MB, which is too big for now.", null) }
                val bytes = contentResolver.openInputStream(file)!!.use { it.readBytes() }
                runOnUiThread { result.success(mapOf("name" to name.ifEmpty { "File" }, "bytes" to bytes)) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("read", "That file couldn't be read. Try it again.", null) }
            }
        }
    }

    private fun pick(result: MethodChannel.Result) {
        picking?.success(null)
        picking = result
        try {
            @Suppress("DEPRECATION") startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), PICK)
        } catch (e: Throwable) {
            picking = null
            result.error("pick", "This phone has no list of files to choose from.", null)
        }
    }

    /** A picture out of the phone's photos, or a new one from its camera app. That one is only in Ark's own cache, and
     * gone from there as soon as it's read. */
    private fun photo(camera: Boolean, result: MethodChannel.Result) {
        taking?.success(null)
        taking = result
        // Ark reads QR codes with the camera, so Android wants its leave for this as well.
        if (camera && checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) return requestPermissions(arrayOf(Manifest.permission.CAMERA), PHOTO)
        takePhoto(camera)
    }

    @Suppress("DEPRECATION")
    private fun takePhoto(camera: Boolean) {
        val result = taking ?: return
        try {
            if (camera) {
                val file = File(shared(), "photo-${System.currentTimeMillis()}.jpg")
                val at = FileProvider.getUriForFile(this, "$packageName.shared", file)
                val ask = Intent(MediaStore.ACTION_IMAGE_CAPTURE).putExtra(MediaStore.EXTRA_OUTPUT, at).addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                ask.clipData = ClipData.newRawUri("photo", at)
                photo = file
                startActivityForResult(ask, PHOTO)
            } else if (Build.VERSION.SDK_INT >= 33) startActivityForResult(Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*"), PHOTO)
            else startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*"), PHOTO)
        } catch (e: Throwable) {
            taking = null
            photo = null
            result.error("photo", if (camera) "This phone has no camera app that Ark can use." else "This phone has no list of photos to choose from.", null)
        }
    }

    override fun onRequestPermissionsResult(code: Int, asked: Array<out String>, answers: IntArray) {
        super.onRequestPermissionsResult(code, asked, answers)
        if (code == NOTIFY) {
            allowing?.success(answers.firstOrNull() == PackageManager.PERMISSION_GRANTED)
            allowing = null
            return
        }
        if (code != PHOTO) return
        if (answers.firstOrNull() == PackageManager.PERMISSION_GRANTED) return takePhoto(true)
        taking?.error("photo", "Ark may not use the camera. Allow it in the phone's settings, Apps, Ark, Permissions.", null)
        taking = null
    }

    /** Asks once; after a no Android doesn't ask again, and the answer is no at once. */
    private fun mayNotify(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < 33 || checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            return result.success(getSystemService(NotificationManager::class.java).let { Build.VERSION.SDK_INT < 24 || it.areNotificationsEnabled() })
        }
        allowing?.success(false)
        allowing = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFY)
    }

    private fun tookPhoto(answer: Int, data: Intent?) {
        val result = taking ?: return
        val file = photo
        taking = null
        photo = null
        if (file == null) return data?.data.let { if (answer != Activity.RESULT_OK || it == null) result.success(null) else read(it, result) }
        thread {
            try {
                val bytes = if (answer == Activity.RESULT_OK && file.length() > 0) file.readBytes() else null
                runOnUiThread { result.success(bytes?.let { mapOf("name" to "photo.jpg", "bytes" to it) }) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("photo", "That photo couldn't be read. Try it again.", null) }
            } finally {
                file.delete()
            }
        }
    }

    /** Android's own print window, for a PDF. */
    private fun print(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        try {
            getSystemService(PrintManager::class.java).print(name, object : PrintDocumentAdapter() {
                override fun onLayout(old: PrintAttributes?, new: PrintAttributes, stop: CancellationSignal?, back: LayoutResultCallback, extras: Bundle?) {
                    if (stop?.isCanceled == true) back.onLayoutCancelled()
                    else back.onLayoutFinished(PrintDocumentInfo.Builder("$name.pdf").setContentType(PrintDocumentInfo.CONTENT_TYPE_DOCUMENT).build(), old != new)
                }

                override fun onWrite(pages: Array<out PageRange>, to: ParcelFileDescriptor, stop: CancellationSignal?, back: WriteResultCallback) {
                    thread {
                        try {
                            ParcelFileDescriptor.AutoCloseOutputStream(to).use { it.write(bytes) }
                            runOnUiThread { back.onWriteFinished(arrayOf(PageRange.ALL_PAGES)) }
                        } catch (e: Throwable) {
                            runOnUiThread { back.onWriteFailed(null) }
                        }
                    }
                }
            }, null)
            result.success(true)
        } catch (e: Throwable) {
            result.error("print", "This phone can't print. Save the PDF instead.", null)
        }
    }

    private fun kindOf(name: String) = when (name.substringAfterLast('.').lowercase()) {
        "pdf" -> "application/pdf"
        "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        "html" -> "text/html"
        "txt" -> "text/plain"
        "zip" -> "application/zip"
        "m4a", "mp4" -> "audio/mp4"
        "mp3" -> "audio/mpeg"
        "aac", "wav", "ogg", "flac" -> "audio/" + name.substringAfterLast('.').lowercase()
        "opus" -> "audio/ogg"
        else -> "application/octet-stream"
    }

    private fun shared() = File(cacheDir, "shared").apply { mkdirs() }

    /** The share menu with a file. Answers true once an app was chosen: what that app does with it can't be known. */
    private fun share(name: String, bytes: ByteArray, result: MethodChannel.Result) {
        sharing?.success(false)
        sharing = result
        thread {
            try {
                shared().listFiles()?.forEach { it.delete() }
                val file = File(shared(), name).apply { writeBytes(bytes) }
                val at = FileProvider.getUriForFile(this, "$packageName.shared", file)
                val send = Intent(Intent.ACTION_SEND).setType(kindOf(name)).putExtra(Intent.EXTRA_STREAM, at).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                send.clipData = ClipData.newRawUri(name, at)
                val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
                val told = PendingIntent.getBroadcast(this, 0, Intent(CHOSEN).setPackage(packageName), flags)
                val menu = Intent.createChooser(send, null, told.intentSender).putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(componentName))
                @Suppress("DEPRECATION") runOnUiThread { startActivityForResult(menu, SHARE) }
            } catch (e: Throwable) {
                runOnUiThread {
                    sharing = null
                    result.error("share", "The file couldn't be shared. Save it instead.", null)
                }
            }
        }
    }

    private val chosen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, news: Intent) {
            sharing?.success(true)
            sharing = null
        }
    }

    /** [bytes], or what's in [file], where that's too much to hold at once. */
    private fun save(name: String, bytes: ByteArray?, file: File?, result: MethodChannel.Result) {
        saving?.success(false)
        toSave = bytes
        fileToSave = file
        saving = result
        val ask = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType(kindOf(name)).putExtra(Intent.EXTRA_TITLE, name)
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
        if (code == PICK) {
            val result = picking ?: return
            picking = null
            val file = data?.data
            return if (answer != Activity.RESULT_OK || file == null) result.success(null) else read(file, result)
        }
        if (code == SHARE) {
            // Closed: which app was chosen can be told a moment later.
            val result = sharing ?: return
            window.decorView.postDelayed({
                if (sharing === result) {
                    sharing = null
                    result.success(false)
                }
            }, 1000)
            return
        }
        if (code == PHOTO) return tookPhoto(answer, data)
        if (code != SAVE) return
        val result = saving
        if (result == null) {
            // The phone closed Ark meanwhile: nothing's left to write, and the
            // empty file it made in advance would look like a backup.
            data?.data?.let { left ->
                try {
                    val size = contentResolver.openFileDescriptor(left, "r")?.use { it.statSize } ?: -1L
                    if (answer == Activity.RESULT_OK && size == 0L) DocumentsContract.deleteDocument(contentResolver, left)
                } catch (e: Throwable) {
                }
            }
            return
        }
        val bytes = toSave
        val file = fileToSave
        saving = null
        toSave = null
        fileToSave = null
        val to = data?.data
        if (answer != Activity.RESULT_OK || to == null || bytes == null && file == null) return result.success(false)
        thread {
            try {
                contentResolver.openOutputStream(to, "wt")!!.use { out -> if (bytes != null) out.write(bytes) else file!!.inputStream().use { it.copyTo(out) } }
                runOnUiThread { result.success(true) }
            } catch (e: Throwable) {
                runOnUiThread { result.error("save", "The file couldn't be written.", null) }
            }
        }
    }

    /** Hands a newer Ark to Android, which asks before it changes anything. Answers "allow" when Ark first has to be
     * let install apps: the setting for it is then open. */
    private fun install(file: File, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
            try {
                startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName")))
                return result.success("allow")
            } catch (e: RuntimeException) {
                return result.error("install", "This phone doesn't let Ark install its own update.", null)
            }
        }
        thread {
            var open = -1
            try {
                wrong(file)?.let { how -> return@thread runOnUiThread { result.success(how) } }
                forget()
                val installer = packageManager.packageInstaller
                val about = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply { setAppPackageName(packageName); setSize(file.length()) }
                val id = installer.createSession(about)
                open = id
                installer.openSession(id).use { s ->
                    s.openWrite("ark", 0, file.length()).use { to -> file.inputStream().use { it.copyTo(to) }; s.fsync(to) }
                    val flags = PendingIntent.FLAG_UPDATE_CURRENT or (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) PendingIntent.FLAG_MUTABLE else 0)
                    s.commit(PendingIntent.getBroadcast(this, id, Intent(INSTALLED).setPackage(packageName), flags).intentSender)
                }
                runOnUiThread { result.success("asked") }
            } catch (e: Exception) {
                if (open >= 0) try { packageManager.packageInstaller.abandonSession(open) } catch (_: Exception) {}
                runOnUiThread { result.error("install", "Android couldn't take in the update.", null) }
            }
        }
    }

    /** Android keeps its own copy of an update until it's put in or given up. */
    private fun forget() {
        val installer = packageManager.packageInstaller
        for (s in installer.mySessions) try { installer.abandonSession(s.sessionId) } catch (_: Exception) {}
    }

    /** What speaks against this file: it has to be Ark, newer, and signed with the same key. Android looks again itself. */
    @Suppress("DEPRECATION")
    private fun wrong(file: File): String? {
        val signed = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else 0
        val it = packageManager.getPackageArchiveInfo(file.path, signed) ?: return "other"
        val me = packageManager.getPackageInfo(packageName, signed)
        if (it.packageName != packageName) return "other"
        if (Build.VERSION.SDK_INT < 28) return if (it.versionCode <= me.versionCode) "other" else null
        if (it.longVersionCode <= me.longVersionCode) return "other"
        val new = it.signingInfo?.apkContentsSigners?.toSet() ?: return null
        val now = me.signingInfo?.apkContentsSigners?.toSet() ?: return null
        return if (new.isNotEmpty() && new != now) "key" else null
    }

    private val installed = object : BroadcastReceiver() {
        @Suppress("DEPRECATION")
        override fun onReceive(context: Context, news: Intent) {
            when (news.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
                PackageInstaller.STATUS_PENDING_USER_ACTION -> news.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)?.let { startActivity(it) }
                PackageInstaller.STATUS_SUCCESS -> {}
                PackageInstaller.STATUS_FAILURE_ABORTED -> line?.invokeMethod("install", "stopped")
                PackageInstaller.STATUS_FAILURE_CONFLICT, PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> line?.invokeMethod("install", "key")
                PackageInstaller.STATUS_FAILURE_STORAGE -> line?.invokeMethod("install", "room")
                else -> line?.invokeMethod("install", "failed")
            }
        }
    }

    override fun onDestroy() {
        unregisterReceiver(installed)
        unregisterReceiver(chosen)
        super.onDestroy()
    }

    private companion object {
        const val INSTALLED = "com.dingo.ark.INSTALLED"
        const val CHOSEN = "com.dingo.ark.CHOSEN"
        const val SAVE = 7301
        const val PICK = 7302
        const val SHARE = 7303
        const val PHOTO = 7304
        const val NOTIFY = 7305
    }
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

/** Right after an update is in, also when Ark isn't opened: the file it came from goes. */
class Replaced : BroadcastReceiver() {
    override fun onReceive(context: Context, news: Intent) {
        if (news.action == Intent.ACTION_MY_PACKAGE_REPLACED) File(context.filesDir, "update").deleteRecursively()
    }
}

/** The reminders that are still to come, as Ark set them. Only the next one waits with Android; it sets the one after.
 * Times are the clock's on the wall, so they stay right in another time zone. */
class Reminders : BroadcastReceiver() {
    override fun onReceive(context: Context, news: Intent) {
        // Set by Ark, or: the phone was started again, its clock was changed, or Ark was updated.
        if (news.action == null) show(context)
        next(context)
    }

    companion object {
        const val TAPPED = "reminded"
        private const val ID = 2
        private fun kept(c: Context) = c.getSharedPreferences("reminders", Context.MODE_PRIVATE)
        private fun all(c: Context) = JSONArray(kept(c).getString("all", "[]")).let { a -> (0 until a.length()).map { a.getJSONObject(it) } }
        private fun time(o: JSONObject) = o.getJSONArray("when").let { w -> Calendar.getInstance().apply { clear(); set(w.getInt(0), w.getInt(1) - 1, w.getInt(2), w.getInt(3), w.getInt(4)) }.timeInMillis }
        private fun ring(c: Context) = PendingIntent.getBroadcast(c, 0, Intent(c, Reminders::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        fun set(c: Context, all: List<*>) {
            val a = JSONArray()
            all.forEach { a.put(JSONObject(it as Map<*, *>)) }
            kept(c).edit().putString("all", a.toString()).apply()
            // What was said already is read now, or old.
            c.getSystemService(NotificationManager::class.java).cancel(ID)
            next(c)
        }

        private fun next(c: Context) {
            val alarms = c.getSystemService(AlarmManager::class.java)
            val now = System.currentTimeMillis()
            val at = all(c).map { time(it) }.filter { it > now }.minOrNull()
            // To the minute isn't worth a permission of its own.
            if (at == null) alarms.cancel(ring(c)) else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, ring(c))
        }

        private fun show(c: Context) {
            val now = System.currentTimeMillis()
            val o = all(c).filter { time(it) <= now + 60000 }.maxByOrNull { time(it) } ?: return
            // Hours late, the phone was off: not in the middle of something else.
            if (now - time(o) > 3 * 3600000) return
            val notes = c.getSystemService(NotificationManager::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) notes.createNotificationChannel(NotificationChannel("reading", "Daily reading", NotificationManager.IMPORTANCE_DEFAULT))
            val open = PendingIntent.getActivity(c, 1, Intent(c, MainActivity::class.java).putExtra(TAPPED, true).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            @Suppress("DEPRECATION") val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) Notification.Builder(c, "reading") else Notification.Builder(c)
            notes.notify(ID, b.setSmallIcon(R.drawable.ic_notice).setContentTitle(o.getString("title")).setContentText(o.getString("text")).setStyle(Notification.BigTextStyle().bigText(o.getString("text"))).setContentIntent(open).setAutoCancel(true).build())
        }
    }
}
