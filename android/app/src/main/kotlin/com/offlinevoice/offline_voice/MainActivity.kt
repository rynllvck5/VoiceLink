package com.offlinevoice.offline_voice

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var audioRoute: AudioRouteManager? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        disableWebRtcAudioRouting()
        val route = AudioRouteManager(applicationContext)
        audioRoute = route
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.offlinevoice.app/audio_route",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val speakerOn = call.argument<Boolean>("speakerOn") ?: false
                    route.start(speakerOn)
                    result.success(null)
                }
                "setSpeakerOn" -> {
                    val speakerOn = call.argument<Boolean>("speakerOn") ?: false
                    route.setSpeakerOn(speakerOn)
                    result.success(null)
                }
                "stop" -> {
                    route.stop()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onDestroy() {
        audioRoute?.stop()
        audioRoute = null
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
}
