# Rules from flutter_webrtc README (android/proguard-rules.pro in the plugin repository).
# Line 7 of the upstream file is a broken comment; fixed here with a leading '#'.

-keep class com.cloudwebrtc.webrtc.** { *; }
-keep class org.webrtc.** { *; }
-keep class org.jni_zero.** { *; }

# org.jni_zero.JniZero references the code-generated org.jni_zero.JniZeroJni,
# which libwebrtc.aar does not ship (natives are registered from the .so
# instead).
# Nothing in WebRTC calls the one method that would touch it,
# JniZero.setJniClassLoader, so the dangling reference is unreachable.
-dontwarn org.jni_zero.JniZeroJni

# Keep VoiceLink's native Share Music classes and their WebRTC audio hook.
-keep class com.offlinevoice.offline_voice.** { *; }
