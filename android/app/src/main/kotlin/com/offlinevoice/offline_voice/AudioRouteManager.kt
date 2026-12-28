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
 * Chooses where the call sound plays:
 * - loudspeaker: the built-in loudspeaker.
 * - phone: the built-in earpiece (private output).
 * - headset: a connected wired, USB or Bluetooth headset or speaker.
 *
 * Android 12+ uses setCommunicationDevice with a device from
 * getAvailableCommunicationDevices. Older Android uses the speakerphone,
 * Bluetooth SCO and wired-headset flags. A Bluetooth speaker that is
 * connected only for music (A2DP) is shown as a headset too. The manager
 * starts Bluetooth call audio (SCO) and falls back to the loudspeaker when
 * the device cannot take calls. A device callback and (on Android 12+) the
 * system communication-device listener keep the mode in sync with the real
 * route.
 */
class AudioRouteManager(
    context: Context,
    private val onStateChanged: (mode: String, headsetAvailable: Boolean, notice: String?) -> Unit = { _, _, _ -> },
) {
    private val audioManager =
        context.applicationContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val mainHandler = Handler(Looper.getMainLooper())

    private var started = false

    /** Mode the user asked for. */
    private var requestedMode = MODE_LOUDSPEAKER

    /** Mode that is active or was last confirmed by Android. */
    private var mode = MODE_LOUDSPEAKER
    private var headsetAvailable = false
    private var lastReportedMode: String? = null
    private var lastReportedHeadset: Boolean? = null
    private var communicationListener: Any? = null
    private var focusRequest: AudioFocusRequest? = null
    private var legacyFocusRequested = false

    /** True while Android is connecting Bluetooth call audio (SCO). */
    private var awaitingSco = false
    private var scoRetryRunnable: Runnable? = null
    private var scoFallbackRunnable: Runnable? = null

    private val deviceCallback = object : AudioDeviceCallback() {
        override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>) {
            if (started) {
                handleDeviceChange()
            }
        }

        override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>) {
            if (started) {
                handleDeviceChange()
            }
        }
    }

    /** Current mode and headset state for the Dart side. */
    fun stateMap(): Map<String, Any> = mapOf(
        "mode" to mode,
        "headsetAvailable" to headsetAvailable,
    )

    /** Start call audio in [requestedMode]. Loudspeaker is the fallback. */
    fun start(requestedMode: String) {
        if (started) {
            select(requestedMode)
            return
        }
        started = true
        headsetAvailable = detectHeadset()
        this.requestedMode = sanitize(requestedMode)
        mode = this.requestedMode
        try {
            audioManager.registerAudioDeviceCallback(deviceCallback, mainHandler)
        } catch (_: Exception) {
        }
        registerCommunicationListener()
        requestFocus()
        try {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
        } catch (_: Exception) {
        }
        applyRoute()
        reportState(force = true)
    }

    /** Switch to [requestedMode] when that output is available. */
    fun select(requestedMode: String) {
        if (!started) {
            this.requestedMode = requestedMode
            mode = requestedMode
            return
        }
        cancelScoTimers()
        awaitingSco = false
        headsetAvailable = detectHeadset()
        val next = sanitize(requestedMode)
        if (next != MODE_HEADSET) {
            stopBluetoothSco()
        }
        this.requestedMode = next
        applyRoute()
        reportState(force = true)
    }

    /** End call audio and release focus and routing. */
    fun stop() {
        if (!started) {
            return
        }
        started = false
        cancelScoTimers()
        awaitingSco = false
        lastReportedMode = null
        lastReportedHeadset = null
        try {
            audioManager.unregisterAudioDeviceCallback(deviceCallback)
        } catch (_: Exception) {
        }
        unregisterCommunicationListener()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Exception) {
            }
        }
        stopBluetoothSco()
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
        mode = MODE_LOUDSPEAKER
        requestedMode = MODE_LOUDSPEAKER
        headsetAvailable = false
    }

    private fun sanitize(wanted: String): String {
        return when (wanted) {
            MODE_PHONE -> if (hasEarpiece()) MODE_PHONE else MODE_LOUDSPEAKER
            MODE_HEADSET -> if (headsetAvailable) MODE_HEADSET else MODE_LOUDSPEAKER
            else -> MODE_LOUDSPEAKER
        }
    }

    private fun hasEarpiece(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val devices = availableCommunicationDevices()
            if (devices.isNotEmpty()) {
                return devices.any { it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE }
            }
        }
        return connectedOutputs().any { it.type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE }
    }

    /** A headset was added or removed during the call. */
    private fun handleDeviceChange() {
        val available = detectHeadset()
        headsetAvailable = available
        if (!available &&
            (requestedMode == MODE_HEADSET || mode == MODE_HEADSET || awaitingSco)
        ) {
            // The selected headset went away: use the loudspeaker.
            cancelScoTimers()
            awaitingSco = false
            stopBluetoothSco()
            requestedMode = MODE_LOUDSPEAKER
            mode = MODE_LOUDSPEAKER
            applyRoute()
        } else if (available && requestedMode == MODE_HEADSET && awaitingSco) {
            // SCO may be connected now. Check it soon.
            checkScoConnection()
        } else if (available && requestedMode == MODE_HEADSET) {
            // A headset is connected: use it.
            applyRoute()
        }
        reportState()
    }

    /** Android changed the real communication device (Android 12+). */
    private fun onCommunicationDeviceChanged(device: AudioDeviceInfo?) {
        if (!started || device == null) {
            return
        }
        val actual = modeForDeviceType(device.type) ?: return
        if (awaitingSco && actual == MODE_HEADSET) {
            awaitingSco = false
            cancelScoTimers()
        }
        mode = actual
        // Keep the requested mode in line with the route Android picked.
        requestedMode = actual
        headsetAvailable = detectHeadset()
        reportState()
    }

    private fun applyRoute() {
        if (!started) {
            return
        }
        cancelScoTimers()
        awaitingSco = false
        try {
            if (audioManager.mode != AudioManager.MODE_IN_COMMUNICATION) {
                audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
            }
        } catch (_: Exception) {
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val target = pickCommunicationDevice(availableCommunicationDevices())
            if (target != null) {
                val accepted = try {
                    audioManager.setCommunicationDevice(target)
                } catch (_: Exception) {
                    false
                }
                if (accepted) {
                    val actual = modeForDeviceType(target.type)
                    if (actual != null) {
                        mode = actual
                        if (actual != requestedMode) {
                            requestedMode = actual
                        }
                    }
                    return
                }
            }
            if (requestedMode == MODE_HEADSET && hasBluetoothOutput()) {
                // Bluetooth is connected for music only, or SCO is not ready.
                // Ask Android for Bluetooth call audio, then wait for it.
                beginScoRoute()
                return
            }
        }
        applyLegacyRoute()
    }

    private fun pickCommunicationDevice(devices: List<AudioDeviceInfo>): AudioDeviceInfo? {
        fun find(vararg types: Int): AudioDeviceInfo? {
            for (type in types) {
                for (device in devices) {
                    if (device.type == type) {
                        return device
                    }
                }
            }
            return null
        }

        when (requestedMode) {
            MODE_PHONE -> {
                return find(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
                    ?: find(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
            }
            MODE_HEADSET -> return findHeadsetDevice(devices)
            else -> return find(AudioDeviceInfo.TYPE_BUILTIN_SPEAKER)
                ?: find(AudioDeviceInfo.TYPE_BUILTIN_EARPIECE)
        }
    }

    private fun findHeadsetDevice(devices: List<AudioDeviceInfo>): AudioDeviceInfo? {
        val types = intArrayOf(
            AudioDeviceInfo.TYPE_BLUETOOTH_SCO,
            AudioDeviceInfo.TYPE_BLE_HEADSET,
            AudioDeviceInfo.TYPE_BLE_SPEAKER,
            AudioDeviceInfo.TYPE_WIRED_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
            AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_USB_DEVICE,
            AudioDeviceInfo.TYPE_USB_ACCESSORY,
        )
        for (type in types) {
            for (device in devices) {
                if (device.type == type) {
                    return device
                }
            }
        }
        return null
    }

    /** Android 7 to 11: speakerphone, Bluetooth SCO and wired flags. */
    @Suppress("DEPRECATION")
    private fun applyLegacyRoute() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            try {
                audioManager.clearCommunicationDevice()
            } catch (_: Exception) {
            }
        }
        val devices = connectedOutputs()
        val hasBluetooth = devices.any { isBluetoothType(it.type) }
        val hasWired = devices.any { isWiredType(it.type) }
        try {
            when (requestedMode) {
                MODE_PHONE -> {
                    stopBluetoothSco()
                    audioManager.isSpeakerphoneOn = false
                    mode = MODE_PHONE
                }
                MODE_HEADSET -> {
                    if (hasBluetooth) {
                        audioManager.isSpeakerphoneOn = false
                        audioManager.startBluetoothSco()
                        audioManager.isBluetoothScoOn = true
                        mode = MODE_HEADSET
                    } else if (hasWired) {
                        stopBluetoothSco()
                        audioManager.isSpeakerphoneOn = false
                        mode = MODE_HEADSET
                    } else {
                        requestedMode = MODE_LOUDSPEAKER
                        stopBluetoothSco()
                        audioManager.isSpeakerphoneOn = true
                        mode = MODE_LOUDSPEAKER
                    }
                }
                else -> {
                    stopBluetoothSco()
                    audioManager.isSpeakerphoneOn = true
                    mode = MODE_LOUDSPEAKER
                }
            }
        } catch (_: Exception) {
        }
    }

    /**
     * Android 12+: start Bluetooth call audio for a speaker that is connected
     * for music only (A2DP). If SCO does not connect, go back to loudspeaker.
     */
    private fun beginScoRoute() {
        cancelScoTimers()
        awaitingSco = true
        try {
            audioManager.clearCommunicationDevice()
        } catch (_: Exception) {
        }
        try {
            @Suppress("DEPRECATION")
            audioManager.isSpeakerphoneOn = false
            audioManager.startBluetoothSco()
            @Suppress("DEPRECATION")
            audioManager.isBluetoothScoOn = true
        } catch (_: Exception) {
        }
        mode = MODE_HEADSET
        requestedMode = MODE_HEADSET
        reportState(force = true)
        scheduleScoCheck(SCO_FIRST_CHECK_MS)
        val fallback = Runnable {
            if (!started || !awaitingSco) {
                return@Runnable
            }
            awaitingSco = false
            cancelScoRetry()
            stopBluetoothSco()
            requestedMode = MODE_LOUDSPEAKER
            mode = MODE_LOUDSPEAKER
            applyRoute()
            reportState(force = true, notice = SCO_FALLBACK_NOTICE)
        }
        scoFallbackRunnable = fallback
        mainHandler.postDelayed(fallback, SCO_TIMEOUT_MS)
    }

    private fun checkScoConnection() {
        if (!started || !awaitingSco) {
            return
        }
        val target = findHeadsetDevice(availableCommunicationDevices())
        if (target != null) {
            val accepted = try {
                audioManager.setCommunicationDevice(target)
            } catch (_: Exception) {
                false
            }
            if (accepted) {
                awaitingSco = false
                cancelScoTimers()
                mode = MODE_HEADSET
                requestedMode = MODE_HEADSET
                reportState(force = true)
                return
            }
        }
        scheduleScoCheck(SCO_RETRY_MS)
    }

    private fun scheduleScoCheck(delayMs: Long) {
        cancelScoRetry()
        val runnable = Runnable {
            scoRetryRunnable = null
            checkScoConnection()
        }
        scoRetryRunnable = runnable
        mainHandler.postDelayed(runnable, delayMs)
    }

    private fun cancelScoRetry() {
        scoRetryRunnable?.let { mainHandler.removeCallbacks(it) }
        scoRetryRunnable = null
    }

    private fun cancelScoTimers() {
        cancelScoRetry()
        scoFallbackRunnable?.let { mainHandler.removeCallbacks(it) }
        scoFallbackRunnable = null
    }

    @Suppress("DEPRECATION")
    private fun stopBluetoothSco() {
        try {
            audioManager.stopBluetoothSco()
            audioManager.isBluetoothScoOn = false
        } catch (_: Exception) {
        }
    }

    private fun detectHeadset(): Boolean {
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                if (availableCommunicationDevices().any { isHeadsetType(it.type) }) {
                    return true
                }
            }
            return connectedOutputs().any {
                isHeadsetType(it.type) || isBluetoothType(it.type)
            }
        } catch (_: Exception) {
            return false
        }
    }

    private fun availableCommunicationDevices(): List<AudioDeviceInfo> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return emptyList()
        }
        return try {
            audioManager.availableCommunicationDevices
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun connectedOutputs(): List<AudioDeviceInfo> {
        return try {
            audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS).toList()
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun hasBluetoothOutput(): Boolean {
        return connectedOutputs().any { isBluetoothType(it.type) }
    }

    private fun isHeadsetType(type: Int): Boolean {
        return isWiredType(type) ||
            type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
            type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
            type == AudioDeviceInfo.TYPE_BLE_SPEAKER
    }

    private fun isWiredType(type: Int): Boolean {
        return type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
            type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
            type == AudioDeviceInfo.TYPE_USB_HEADSET ||
            type == AudioDeviceInfo.TYPE_USB_DEVICE ||
            type == AudioDeviceInfo.TYPE_USB_ACCESSORY
    }

    private fun isBluetoothType(type: Int): Boolean {
        return type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
            type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
            type == AudioDeviceInfo.TYPE_BLE_HEADSET ||
            type == AudioDeviceInfo.TYPE_BLE_SPEAKER
    }

    private fun modeForDeviceType(type: Int): String? {
        return when {
            type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER -> MODE_LOUDSPEAKER
            type == AudioDeviceInfo.TYPE_BUILTIN_EARPIECE -> MODE_PHONE
            isHeadsetType(type) -> MODE_HEADSET
            else -> null
        }
    }

    private fun registerCommunicationListener() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return
        }
        try {
            val listener = AudioManager.OnCommunicationDeviceChangedListener { device ->
                onCommunicationDeviceChanged(device)
            }
            audioManager.addOnCommunicationDeviceChangedListener(
                { command -> mainHandler.post(command) },
                listener,
            )
            communicationListener = listener
        } catch (_: Exception) {
        }
    }

    private fun unregisterCommunicationListener() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return
        }
        val listener =
            communicationListener as? AudioManager.OnCommunicationDeviceChangedListener
        communicationListener = null
        if (listener == null) {
            return
        }
        try {
            audioManager.removeOnCommunicationDeviceChangedListener(listener)
        } catch (_: Exception) {
        }
    }

    /** Send the mode to Dart only when it changed, or when there is a notice. */
    private fun reportState(force: Boolean = false, notice: String? = null) {
        if (!force &&
            notice == null &&
            mode == lastReportedMode &&
            headsetAvailable == lastReportedHeadset
        ) {
            return
        }
        val reportMode = mode
        val reportHeadset = headsetAvailable
        lastReportedMode = reportMode
        lastReportedHeadset = reportHeadset
        mainHandler.post { onStateChanged(reportMode, reportHeadset, notice) }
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

    companion object {
        const val MODE_LOUDSPEAKER = "loudspeaker"
        const val MODE_PHONE = "phone"
        const val MODE_HEADSET = "headset"

        private const val SCO_FIRST_CHECK_MS = 250L
        private const val SCO_RETRY_MS = 400L
        private const val SCO_TIMEOUT_MS = 3000L
        private const val SCO_FALLBACK_NOTICE =
            "The Bluetooth device cannot play audio from the call. " +
                "Using the loudspeaker."
    }
}
