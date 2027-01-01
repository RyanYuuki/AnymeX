package com.ryan.anymex

import android.app.PictureInPictureParams
import android.content.Intent
import android.content.pm.ActivityInfo
import android.net.Uri
import android.provider.Settings
import android.util.Rational
import android.view.KeyEvent
import android.view.Surface
import android.view.KeyEvent.ACTION_DOWN
import android.view.KeyEvent.KEYCODE_VOLUME_DOWN
import android.view.KeyEvent.KEYCODE_VOLUME_UP
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import android.os.Build
import java.io.BufferedReader
import java.io.InputStreamReader
import android.app.PendingIntent
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.IntentFilter
import android.graphics.drawable.Icon
import java.io.File
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterFragmentActivity() {
    companion object {
        init {
            androidx.appcompat.app.AppCompatDelegate.setCompatVectorFromResourcesEnabled(true)
        }
    }

    private val CHANNEL = "app/architecture"
    private val VOLUME_CHANNEL = "com.ryan.anymex/volume"
    private val VOLUME_EVENTS = "com.ryan.anymex/volume_events"
    private val PIP_CHANNEL = "com.ryan.anymex/pip"
    private val APP_ICON_CHANNEL = "com.ryan.anymex/app_icon"
    private val appIconAliases = linkedMapOf(
        "default" to "MainActivity_Default",
        "default_violet" to "MainActivity_Default_Violet",
        "dark_slate" to "MainActivity_Dark_Slate",
        "dark_slate_violet" to "MainActivity_Dark_Slate_Violet",
        "light" to "MainActivity_Light",
        "light_violet" to "MainActivity_Light_Violet",
        "indigo" to "MainActivity_Indigo",
        "indigo_black" to "MainActivity_Indigo_Black",
        "crimson" to "MainActivity_Crimson",
        "crimson_black" to "MainActivity_Crimson_Black",
        "ocean" to "MainActivity_Ocean",
        "ocean_black" to "MainActivity_Ocean_Black",
        "emerald" to "MainActivity_Emerald",
        "emerald_black" to "MainActivity_Emerald_Black",
        "sunset" to "MainActivity_Sunset",
        "sunset_black" to "MainActivity_Sunset_Black",
        "sakura" to "MainActivity_Sakura",
        "sakura_white" to "MainActivity_Sakura_White",
        "sakura_violet" to "MainActivity_Sakura_Violet"
    )

    private fun aliasComponentName(suffix: String): android.content.ComponentName {
        val aliasPkg = this::class.java.`package`?.name ?: "com.ryan.anymex"
        return android.content.ComponentName(packageName, "$aliasPkg.$suffix")
    }
    private var volumeKeysEnabled = false
    private var volumeEventsSink: EventChannel.EventSink? = null
    private val THUMBNAIL_CHANNEL = "com.anymex.app/thumbnail"
    private val THUMBNAIL_TIMEOUT_MS = 8000L
    private val THUMBNAIL_MAX_AGE_MS = 24 * 60 * 60 * 1000L

    private val logcatExecutor = java.util.concurrent.Executors.newSingleThreadExecutor()

    private var pipAutoEnterEnabled = false

    private val ACTION_PLAY = "com.ryan.anymex.PIP_PLAY"
    private val ACTION_PAUSE = "com.ryan.anymex.PIP_PAUSE"
    private val ACTION_FORWARD = "com.ryan.anymex.PIP_FORWARD"
    private val ACTION_BACKWARD = "com.ryan.anymex.PIP_BACKWARD"
    private var isPlaying = true

    private val pipReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            val engine = flutterEngine ?: return
            val methodChannel = MethodChannel(engine.dartExecutor.binaryMessenger, PIP_CHANNEL)
            when (intent.action) {
                ACTION_PLAY -> {
                    isPlaying = true
                    methodChannel.invokeMethod("onPipPlay", null)
                    updatePipActions()
                }
                ACTION_PAUSE -> {
                    isPlaying = false
                    methodChannel.invokeMethod("onPipPause", null)
                    updatePipActions()
                }
                ACTION_FORWARD -> {
                    methodChannel.invokeMethod("onPipForward", null)
                }
                ACTION_BACKWARD -> {
                    methodChannel.invokeMethod("onPipBackward", null)
                }
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        disableFocusHighlightRecursively(window?.decorView)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCurrentArchitecture" -> result.success(getCurrentArchitecture())
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.ryan.anymex/crash_detector").setMethodCallHandler { call, result ->
            when (call.method) {
                "markBridgeLoadStart" -> {
                    CrashDetector.markBridgeLoadStart(applicationContext)
                    result.success(true)
                }
                "markBridgeLoadComplete" -> {
                    CrashDetector.markBridgeLoadComplete(applicationContext)
                    result.success(true)
                }
                "isBridgeBlocked" -> {
                    result.success(CrashDetector.isBridgeBlocked(applicationContext))
                }
                "setBridgeBlocked" -> {
                    val blocked = call.argument<Boolean>("blocked") ?: false
                    CrashDetector.setBridgeBlocked(applicationContext, blocked)
                    result.success(true)
                }
                "consumeCrashReport" -> {
                    result.success(CrashDetector.consumeCrashReport(applicationContext))
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.ryan.anymex/logcat").setMethodCallHandler { call, result ->
            val args = call.arguments as? Map<String, Any?> ?: emptyMap()
            when (call.method) {
                "getStatus" -> result.success(LogcatCollector.getStatus(applicationContext))
                "readLogcat", "clearLogcat", "getProcessExits" -> logcatExecutor.execute {
                    val payload: Any = try {
                        when (call.method) {
                            "readLogcat" -> LogcatCollector.readLogcat(applicationContext, args)
                            "clearLogcat" -> LogcatCollector.clearLogcat(applicationContext, args)
                            else -> LogcatCollector.getProcessExits(applicationContext)
                        }
                    } catch (t: Throwable) {
                        mapOf<String, Any>(
                            "success" to false,
                            "error" to (t.message ?: t.javaClass.simpleName)
                        )
                    }
                    runOnUiThread { result.success(payload) }
                }
                "openDeveloperOptions" -> result.success(LogcatCollector.openDeveloperOptions(applicationContext))
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, VOLUME_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "enable" -> { volumeKeysEnabled = true; result.success(null) }
                "disable" -> { volumeKeysEnabled = false; result.success(null) }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.ryan.anymex/utils").setMethodCallHandler { call, result ->
            when (call.method) {
                "exitApp" -> {
                    finish()
                    result.success(true)
                }
                "scanFile" -> {
                    val path = call.argument<String>("path")
                    if (path != null) {
                        try {
                            android.media.MediaScannerConnection.scanFile(applicationContext, arrayOf(path), null) { _, _ -> }
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("SCAN_FAILED", e.message, null)
                        }
                    } else {
                        result.error("INVALID_PATH", "Path cannot be null", null)
                    }
                }
                "saveImageToGallery" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name")
                    if (bytes != null && name != null) {
                        try {
                            val saved = saveImageToGallery(name, bytes)
                            if (saved) {
                                result.success(true)
                            } else {
                                result.error("SAVE_FAILED", "Failed to save image to gallery", null)
                            }
                        } catch (e: Exception) {
                            result.error("SAVE_FAILED", e.message, null)
                        }
                    } else {
                        result.error("INVALID_ARGS", "Bytes or name cannot be null", null)
                    }
                }
                "openOpenByDefaultSettings" -> {
                    try {
                        val packageUri = Uri.parse("package:$packageName")
                        val intent = Intent(Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS).apply { data = packageUri }
                        if (intent.resolveActivity(packageManager) != null) {
                            startActivity(intent)
                        } else {
                            startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply { data = packageUri })
                        }
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("OPEN_DEFAULT_SETTINGS_FAILED", e.message, null)
                    }
                }
                "setOrientationMode" -> {
                    val mode = call.argument<String>("mode") ?: "unspecified"
                    requestedOrientation = when (mode) {
                        "sensor_landscape" -> ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                        "full_sensor" -> ActivityInfo.SCREEN_ORIENTATION_FULL_SENSOR
                        "portrait" -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
                        "landscape_left" -> ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
                        "landscape_right" -> ActivityInfo.SCREEN_ORIENTATION_REVERSE_LANDSCAPE
                        "reverse_portrait" -> ActivityInfo.SCREEN_ORIENTATION_REVERSE_PORTRAIT
                        else -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
                    }
                    result.success(true)
                }
                "getDisplayOrientation" -> {
                    val rotation = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                        display?.rotation ?: Surface.ROTATION_0
                    } else {
                        @Suppress("DEPRECATION")
                        windowManager.defaultDisplay.rotation
                    }
                    val orientation = when (rotation) {
                        Surface.ROTATION_90 -> "landscape_left"
                        Surface.ROTATION_270 -> "landscape_right"
                        Surface.ROTATION_180 -> "reverse_portrait"
                        else -> "portrait"
                    }
                    result.success(orientation)
                }
                "openWithMime" -> {
                    val url = call.argument<String>("url")
                    val mimeType = call.argument<String>("mimeType")
                    if (url != null && mimeType != null) {
                        try {
                            val intent = Intent(Intent.ACTION_VIEW).apply {
                                setDataAndType(Uri.parse(url), mimeType)
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                val headers = call.argument<Map<String, String>>("headers")
                                if (headers != null) {
                                    val bundle = android.os.Bundle()
                                    headers.forEach { (k, v) -> bundle.putString(k, v) }
                                    putExtra("headers", bundle)
                                }
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("OPEN_FAILED", e.message, null)
                        }
                    } else {
                        result.error("INVALID_ARGUMENT", "URL and MIME type required", null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, PIP_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "isPipAvailable" -> {
                    result.success(Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                }
                "isPipActive" -> {
                    val active = Build.VERSION.SDK_INT >= Build.VERSION_CODES.N && isInPictureInPictureMode
                    result.success(active)
                }
                "enterPip" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        try {
                            val w = call.argument<Int>("width") ?: 16
                            val h = call.argument<Int>("height") ?: 9
                            val params = PictureInPictureParams.Builder()
                                .setAspectRatio(Rational(w, h))
                                .build()
                            enterPictureInPictureMode(params)
                            updatePipActions()
                            result.success(true)
                        } catch (e: Exception) {
                            result.error("PIP_ERROR", e.message, null)
                        }
                    } else {
                        result.success(false)
                    }
                }
                "setAutoEnter" -> {
                    pipAutoEnterEnabled = call.argument<Boolean>("enabled") ?: false
                    result.success(null)
                }
                "updatePlaybackState" -> {
                    val playing = call.argument<Boolean>("playing") ?: true
                    isPlaying = playing
                    updatePipActions()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        cleanupOldThumbnails()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, THUMBNAIL_CHANNEL).setMethodCallHandler { call, result ->
            if (call.method == "getVideoThumbnail") {
                val videoPath = call.argument<String>("videoPath")
                if (videoPath == null) {
                    result.error("INVALID_ARGUMENT", "videoPath is null", null)
                    return@setMethodCallHandler
                }
                extractThumbnail(videoPath, result)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_ICON_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getSupported" -> result.success(true)
                "getCurrentIcon" -> {
                    try {
                        val pm = packageManager
                        val current = appIconAliases.entries.firstOrNull { (_, aliasSuffix) ->
                            val state = pm.getComponentEnabledSetting(
                                aliasComponentName(aliasSuffix)
                            )
                            state == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                        }?.key ?: "default"
                        result.success(current)
                    } catch (e: Exception) {
                        result.success("default")
                    }
                }
                "setIcon" -> {
                    val iconId = call.argument<String>("iconId") ?: "default"
                    val targetSuffix = appIconAliases[iconId]
                    if (targetSuffix == null) {
                        result.error("INVALID_ICON", "Unknown app icon id: $iconId", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val pm = packageManager
                        val targetComponent = aliasComponentName(targetSuffix)
                        val currentState = pm.getComponentEnabledSetting(targetComponent)
                        if (currentState == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        // Disable all other aliases first without killing the app.
                        appIconAliases.forEach { (id, aliasSuffix) ->
                            if (id != iconId) {
                                pm.setComponentEnabledSetting(
                                    aliasComponentName(aliasSuffix),
                                    android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                    android.content.pm.PackageManager.DONT_KILL_APP
                                )
                            }
                        }
                        // Enable selected alias with flags = 0 so the launcher refreshes it cleanly.
                        pm.setComponentEnabledSetting(
                            targetComponent,
                            android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                            0
                        )
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("SET_ICON_FAILED", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, VOLUME_EVENTS).setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    volumeEventsSink = events
                }
                override fun onCancel(arguments: Any?) {
                    volumeEventsSink = null
                }
            }
        )
    }

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        androidx.appcompat.app.AppCompatDelegate.setCompatVectorFromResourcesEnabled(true)
        super.onCreate(savedInstanceState)
        CrashDetector.installUncaughtExceptionHandler(applicationContext)
        window?.decorView?.post {
            disableFocusHighlightRecursively(window?.decorView)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(pipReceiver, IntentFilter().apply {
                addAction(ACTION_PLAY)
                addAction(ACTION_PAUSE)
                addAction(ACTION_FORWARD)
                addAction(ACTION_BACKWARD)
            }, Context.RECEIVER_EXPORTED)
        } else {
            registerReceiver(pipReceiver, IntentFilter().apply {
                addAction(ACTION_PLAY)
                addAction(ACTION_PAUSE)
                addAction(ACTION_FORWARD)
                addAction(ACTION_BACKWARD)
            })
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            disableFocusHighlightRecursively(window?.decorView)
        }
    }

    private fun disableFocusHighlightRecursively(view: android.view.View?) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O || view == null) return
        view.defaultFocusHighlightEnabled = false
        if (view is android.view.ViewGroup) {
            for (i in 0 until view.childCount) {
                disableFocusHighlightRecursively(view.getChildAt(i))
            }
        }
    }

    override fun onDestroy() {
        logcatExecutor.shutdownNow()
        super.onDestroy()
        try {
            unregisterReceiver(pipReceiver)
        } catch (_: Exception) {}
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (pipAutoEnterEnabled && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            try {
                enterPictureInPictureMode(
                    PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()
                )
                updatePipActions()
            } catch (_: Exception) {}
        }
    }

    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: android.content.res.Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        val engine = flutterEngine
        if (engine != null) {
            val methodChannel = MethodChannel(engine.dartExecutor.binaryMessenger, PIP_CHANNEL)
            methodChannel.invokeMethod("onPipModeChanged", isInPictureInPictureMode)
        }
        if (isInPictureInPictureMode) {
            updatePipActions()
        }
    }

    private fun updatePipActions() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val actions = ArrayList<RemoteAction>()

            val backwardIntent = PendingIntent.getBroadcast(
                this, 1, Intent(ACTION_BACKWARD).apply { setPackage(packageName) }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val backwardAction = RemoteAction(
                Icon.createWithResource(this, android.R.drawable.ic_media_rew),
                "Rewind", "Rewind", backwardIntent
            )
            actions.add(backwardAction)

            if (isPlaying) {
                val pauseIntent = PendingIntent.getBroadcast(
                    this, 2, Intent(ACTION_PAUSE).apply { setPackage(packageName) }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val pauseAction = RemoteAction(
                    Icon.createWithResource(this, android.R.drawable.ic_media_pause),
                    "Pause", "Pause", pauseIntent
                )
                actions.add(pauseAction)
            } else {
                val playIntent = PendingIntent.getBroadcast(
                    this, 3, Intent(ACTION_PLAY).apply { setPackage(packageName) }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
                val playAction = RemoteAction(
                    Icon.createWithResource(this, android.R.drawable.ic_media_play),
                    "Play", "Play", playIntent
                )
                actions.add(playAction)
            }

            val forwardIntent = PendingIntent.getBroadcast(
                this, 4, Intent(ACTION_FORWARD).apply { setPackage(packageName) }, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            val forwardAction = RemoteAction(
                Icon.createWithResource(this, android.R.drawable.ic_media_ff),
                "Forward", "Forward", forwardIntent
            )
            actions.add(forwardAction)

            val params = PictureInPictureParams.Builder()
                .setActions(actions)
                .setAspectRatio(Rational(16, 9))
                .build()
            setPictureInPictureParams(params)
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (volumeKeysEnabled && (event.keyCode == KEYCODE_VOLUME_UP || event.keyCode == KEYCODE_VOLUME_DOWN)) {
            if (event.action == ACTION_DOWN) {
                volumeEventsSink?.success(if (event.keyCode == KEYCODE_VOLUME_UP) "up" else "down")
            }
            return true
        }
        return super.dispatchKeyEvent(event)
    }

    private fun getCurrentArchitecture(): String {
        return try {
            val abi = Build.SUPPORTED_ABIS?.firstOrNull()
            when {
                abi == null -> getSystemProperty("ro.product.cpu.abi") ?: "unknown"
                abi.contains("arm64") || abi.contains("v8a") -> "arm64"
                abi.contains("arm") || abi.contains("v7a") -> "arm32"
                abi.contains("x86_64") -> "x86_64"
                abi.contains("x86") -> "x86"
                else -> abi
            }
        } catch (e: Exception) {
            e.printStackTrace()
            "unknown"
        }
    }

    private fun getSystemProperty(property: String): String? {
        return try {
            val process = Runtime.getRuntime().exec("getprop $property")
            val result = BufferedReader(InputStreamReader(process.inputStream)).readLine()
            process.waitFor()
            result
        } catch (e: Exception) {
            null
        }
    }

    private fun extractThumbnail(videoPath: String, result: MethodChannel.Result) {
        val alreadyResponded = AtomicBoolean(false)

        val worker = Thread {
            val retriever = android.media.MediaMetadataRetriever()
            try {
                retriever.setDataSource(videoPath)
                val durationStr = retriever.extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)
                val durationMs = durationStr?.toLongOrNull() ?: 0L

                val targetTimeUs = when {
                    durationMs > 60_000L -> minOf(30_000_000L, (durationMs * 1000 * 0.10).toLong())
                    durationMs > 10_000L -> minOf(5_000_000L, (durationMs * 1000 * 0.10).toLong())
                    durationMs > 0L -> (durationMs * 1000 * 0.10).toLong()
                    else -> 1_000_000L
                }

                val bitmap = retriever.getFrameAtTime(targetTimeUs, android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(10_000_000L, android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(1_000_000L, android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(0, android.media.MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                    ?: retriever.getFrameAtTime(-1)
                    ?: retriever.frameAtTime

                if (bitmap != null) {
                    val tempFile = File(cacheDir, "thumb_${System.currentTimeMillis()}_${UUID.randomUUID()}.jpg")
                    val fos = FileOutputStream(tempFile)
                    bitmap.compress(android.graphics.Bitmap.CompressFormat.JPEG, 85, fos)
                    fos.close()

                    if (alreadyResponded.compareAndSet(false, true)) {
                        runOnUiThread { result.success(tempFile.absolutePath) }
                    }
                } else {
                    if (alreadyResponded.compareAndSet(false, true)) {
                        runOnUiThread {
                            result.error("EXTRACTION_FAILED", "Failed to retrieve frame from video", null)
                        }
                    }
                }
            } catch (e: Exception) {
                if (alreadyResponded.compareAndSet(false, true)) {
                    runOnUiThread {
                        result.error("ERROR", e.localizedMessage ?: "Unknown error", null)
                    }
                }
            } finally {
                try {
                    retriever.release()
                } catch (_: Exception) {}
            }
        }
        worker.isDaemon = true
        worker.start()

        android.os.Handler(mainLooper).postDelayed({
            if (alreadyResponded.compareAndSet(false, true)) {
                result.error("TIMEOUT", "Thumbnail extraction timed out", null)
            }
        }, THUMBNAIL_TIMEOUT_MS)
    }

    private fun cleanupOldThumbnails() {
        Thread {
            try {
                val now = System.currentTimeMillis()
                cacheDir.listFiles { file ->
                    file.name.startsWith("thumb_") && file.name.endsWith(".jpg")
                }?.forEach { file ->
                    if (now - file.lastModified() > THUMBNAIL_MAX_AGE_MS) {
                        file.delete()
                    }
                }
            } catch (_: Exception) {}
        }.start()
    }

    private fun saveImageToGallery(name: String, bytes: ByteArray): Boolean {
        val resolver = contentResolver
        val contentValues = android.content.ContentValues().apply {
            put(android.provider.MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(android.provider.MediaStore.MediaColumns.MIME_TYPE, "image/jpeg")
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(android.provider.MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/AnymeX")
                put(android.provider.MediaStore.MediaColumns.IS_PENDING, 1)
            }
        }
        val imageUri = resolver.insert(
            android.provider.MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
            contentValues
        ) ?: return false
        return try {
            resolver.openOutputStream(imageUri)?.use { outputStream ->
                outputStream.write(bytes)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                contentValues.clear()
                contentValues.put(android.provider.MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(imageUri, contentValues, null, null)
            }
            true
        } catch (e: Exception) {
            resolver.delete(imageUri, null, null)
            throw e
        }
    }
}