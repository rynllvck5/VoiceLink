package com.offlinevoice.offline_voice

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper

/**
 * Controls where the call audio plays on Android:
 * - Speaker on: the loudspeaker.
 * - Speaker off: a connected Bluetooth headset, a wired headset,
 *   or the earpiece (same as a normal phone call).
 *
 * The audio route is applied again when an audio device connects or
 * disconnects during the call.
 */
class AudioRouteManager(context: Context) {
    private val audioManager =
        context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var started = false
    private var speakerOn = false
    private var focusRequest: AudioFocusRequest? = null
    private var legacyFocusRequested = false

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) {
            if (started) {
                applyRoute()
            }
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) {
            if (started) {
                applyRoute()
            }
        }
    }

    /** Start call audio: communication mode, audio focus and the first route. */
    fun start(useSpeaker: Boolean) {
        speakerOn = useSpeaker
        if (started) {
            applyRoute()
            return
        }
        started = true
        try {
            audioManager.registerAudioDeviceCallback(deviceCallback, mainHandler)
        } catch (_: Exception) {
        }
        requestFocus()
        try {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
        } catch (_: Exception) {
        }
        applyRoute()
    }

    /** Switch between the loudspeaker and the earpiece/headset. */
    fun setSpeakerOn(on: Boolean) {
        speakerOn = on
        if (started) {
            applyRoute()
        }
    }

    /** End call audio and release focus and routing. */
    fun stop() {
        if (!started) {
            return
        }
        started = false
        try {
            audioManager.unregisterAudioDeviceCallback(deviceCallback)
        } catch (_: Exception) {
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Exception) {
            }
        }
        try {
            audioManager.stopBluetoothSco()
        } catch (_: Exception) {
        }
        try {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = false
        } catch (_: Exception) {
        }
        try {
            audioManager.mode = AudioManager.MODE_NORMAL
        } catch (_: Exception) {
        }
        abandonFocus()
    }

    private fun applyRoute() {
        if (!started) {
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            applyCommunicationDeviceRoute()
        } else {
            applyLegacyRoute()
        }
    }

    private fun applyCommunicationDeviceRoute() {
        val devices = try {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        } catch (_: Exception) {
            emptyArray()
        }
        val target = pickDevice(devices)
        if (target != null) {
            try {
                if (audioManager.setCommunicationDevice(target)) {
                    return
                }
            } catch (_: Exception) {
            }
        }
        applyLegacyRoute()
    }

    private fun pickDevice(devices: Array<AudioDeviceInfo>): AudioDeviceInfo? {
        fun find(vararg types: Int): AudioDeviceInfo? =
            devices.firstOrNull { it.type in types }

        if (speakerOn) {
            return find(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
        }
        // Speaker off: Bluetooth first, then wired, then the earpiece.
        val bluetooth = find(
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER,
        )
        if (bluetooth != null) {
            return bluetooth
        }
        val wired = find(
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
        )
        if (wired != null) {
            return wired
        }
        return find(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
    }

    @Suppress("DEPRECATION")
    private fun applyLegacyRoute() {
        val devices = try {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
        } catch (_: Exception) {
            emptyArray()
        }
        val bluetoothConnected = devices.any {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO
        }
        try {
            if (speakerOn) {
                audioManager.stopBluetoothSco()
                audioManager.isBluetoothScoOn = false
                audioManager.isSpeakerphoneOn = true
            } else if (bluetoothConnected) {
                audioManager.isSpeakerphoneOn = false
                audioManager.startBluetoothSco()
                audioManager.isBluetoothScoOn = true
            } else {
                audioManager.stopBluetoothSco()
                audioManager.isBluetoothScoOn = false
                audioManager.isSpeakerphoneOn = false
            }
        } catch (_: Exception) {
        }
    }

    private fun requestFocus() {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val attributes = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
                val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(attributes)
                    .setAcceptsDelayedFocusGain(false)
                    .setWillPauseWhenDucked(false)
                    .build()
                focusRequest = request
                audioManager.requestAudioFocus(request)
            } else {
                @Suppress("DEPRECATION")
                val result = audioManager.requestAudioFocus(
                    null,
                    AudioManager.STREAM_VOICE_CALL,
                    AudioManager.AUDIOFOCUS_GAIN,
                )
                legacyFocusRequested =
                    result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonFocus() {
        try {
            val request = focusRequest
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && request != null) {
                audioManager.abandonAudioFocusRequest(request)
            } else if (legacyFocusRequested) {
                @Suppress("DEPRECATION")
                audioManager.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
        focusRequest = null
        legacyFocusRequested = false
    }
}
