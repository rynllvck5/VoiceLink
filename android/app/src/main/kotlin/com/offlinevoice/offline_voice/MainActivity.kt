package com.offlinevoice.offline_voice

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.util.Log
import com.cloudwebrtc.webrtc.FlutterWebRTCPlugin
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var audioRoute: AudioRouteManager? = null
    private var routeChannel: MethodChannel? = null
    private var shareChannel: MethodChannel? = null
    private var pendingShareResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ShareMusicEngine.stateListener = { state -> onShareMusicState(state) }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        disableWebRtcAudioRouting()
        val route = AudioRouteManager(applicationContext) { mode, headsetAvailable, notice ->
            val payload = mutableMapOf<String, Any?>(
                "mode" to mode,
                "headsetAvailable" to headsetAvailable,
            )
            if (notice != null) {
                payload["notice"] = notice
            }
            routeChannel?.invokeMethod("routeChanged", payload)
        }
        audioRoute = route
        val channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.offlinevoice.app/audio_route",
        )
        routeChannel = channel
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val mode = call.argument<String>("mode") ?: "loudspeaker"
                    route.start(mode)
                    result.success(route.stateMap())
                }
                "select" -> {
                    val mode = call.argument<String>("mode") ?: "loudspeaker"
                    route.select(mode)
                    result.success(route.stateMap())
                }
                "stop" -> {
                    route.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        val share = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.offlinevoice.app/share_music",
        )
        shareChannel = share
        share.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> handleShareMusicStart(flutterEngine, result)
                "deviceId" -> {
                    val androidId = Settings.Secure.getString(
                        applicationContext.contentResolver,
                        Settings.Secure.ANDROID_ID,
                    )
                    result.success(androidId)
                }
                "stop" -> {
                    ShareMusicEngine.stopCapture("stopped")
                    pendingShareResult?.error(
                        "failed",
                        "Share Music was stopped.",
                        null,
                    )
                    pendingShareResult = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    /** Start Share Music: ask for the Android consent, then start capture. */
    private fun handleShareMusicStart(
        flutterEngine: FlutterEngine,
        result: MethodChannel.Result,
    ) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error(
                "unsupported",
                "Share Music needs Android 10 or newer.",
                null,
            )
            return
        }
        if (ShareMusicEngine.isRunning) {
            result.success(null)
            return
        }
        if (pendingShareResult != null) {
            Log.w(TAG, "Share Music start is already pending")
            result.error("busy", "Share Music is starting.", null)
            return
        }
        val registered = try {
            flutterEngine.plugins.get(FlutterWebRTCPlugin::class.java)
                as? FlutterWebRTCPlugin
        } catch (error: Throwable) {
            Log.w(TAG, "Registry error: ${error.javaClass.name}: ${error.message}")
            null
        }
        val shared = FlutterWebRTCPlugin.sharedSingleton
        val plugin = registered ?: shared
        val controller = try {
            plugin?.audioProcessingController
        } catch (error: Throwable) {
            Log.w(TAG, "Controller error: ${error.javaClass.name}: ${error.message}")
            null
        }
        val adapter = controller?.capturePostProcessing
        if (adapter == null) {
            val factory = try {
                plugin?.peerConnectionFactory != null
            } catch (error: Throwable) {
                Log.w(TAG, "Factory error: ${error.javaClass.name}: ${error.message}")
                false
            }
            Log.w(
                TAG,
                "Audio hook not available: registered=${registered != null} " +
                    "shared=${shared != null} controller=${controller != null} " +
                    "factory=$factory",
            )
            result.error("failed", "Audio is not ready.", null)
            return
        }
        ShareMusicEngine.prepare(adapter)
        pendingShareResult = result
        val manager = getSystemService(
            Context.MEDIA_PROJECTION_SERVICE,
        ) as MediaProjectionManager
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            manager.createScreenCaptureIntent(
                MediaProjectionConfig.createConfigForDefaultDisplay(),
            )
        } else {
            manager.createScreenCaptureIntent()
        }
        try {
            startActivityForResult(intent, REQUEST_SHARE_MUSIC)
        } catch (error: Exception) {
            Log.w(TAG, "Could not open the consent dialog", error)
            pendingShareResult = null
            ShareMusicEngine.clearPrepared()
            result.error("failed", "Could not open the permission dialog.", null)
        }
    }

    private fun onShareMusicState(state: String) {
        val pending = pendingShareResult
        when (state) {
            "started" -> {
                pendingShareResult = null
                pending?.success(null)
            }
            "failed" -> {
                pendingShareResult = null
                pending?.error(
                    "failed",
                    "Could not start Share Music.",
                    null,
                )
            }
            else -> shareChannel?.invokeMethod("stateChanged", state)
        }
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?,
    ) {
        if (requestCode == REQUEST_SHARE_MUSIC) {
            Log.i(TAG, "Consent result: $resultCode")
            if (resultCode != Activity.RESULT_OK || data == null) {
                pendingShareResult?.error(
                    "denied",
                    "Share Music was not allowed.",
                    null,
                )
                pendingShareResult = null
                ShareMusicEngine.clearPrepared()
                return
            }
            // Keep pendingShareResult: the service answers it once capture runs.
            try {
                val service = Intent(this, ShareMusicService::class.java)
                    .putExtra(ShareMusicService.EXTRA_RESULT_CODE, resultCode)
                    .putExtra(ShareMusicService.EXTRA_DATA, data)
                startForegroundService(service)
            } catch (error: Exception) {
                Log.w(TAG, "Could not start the capture service", error)
                pendingShareResult?.error(
                    "failed",
                    "Could not start Share Music.",
                    null,
                )
                pendingShareResult = null
                ShareMusicEngine.clearPrepared()
            }
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        if (ShareMusicEngine.isRunning) {
            ShareMusicEngine.stopCapture("stopped")
        }
        ShareMusicEngine.stateListener = null
        shareChannel = null
        pendingShareResult = null
        audioRoute?.stop()
        audioRoute = null
        routeChannel?.setMethodCallHandler(null)
        routeChannel = null
        super.onDestroy()
    }

    /**
     * Turn off flutter_webrtc's own audio switcher, so it does not
     * override the route set by [AudioRouteManager].
     */
    private fun disableWebRtcAudioRouting() {
        try {
            val cls = Class.forName("com.cloudwebrtc.webrtc.audio.AudioSwitchManager")
            cls.getMethod(
                "setAudioSessionManagementEnabled",
                Boolean::class.javaPrimitiveType,
            ).invoke(null, false)
            val instanceField = cls.getDeclaredField("instance")
            instanceField.isAccessible = true
            val instance = instanceField.get(null)
            if (instance != null) {
                try {
                    cls.getMethod("stop").invoke(instance)
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
    }

    companion object {
        private const val REQUEST_SHARE_MUSIC = 41237
        private const val TAG = "VoiceLinkShare"
    }
}
