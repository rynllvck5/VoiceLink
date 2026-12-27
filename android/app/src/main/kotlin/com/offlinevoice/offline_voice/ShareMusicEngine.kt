package com.offlinevoice.offline_voice

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioPlaybackCaptureConfiguration
import android.media.AudioRecord
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.annotation.RequiresApi
import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter

/**
 * Captures the sound this phone plays from other apps (Android 10+) and adds
 * it to the microphone audio that WebRTC sends.
 *
 * Android only allows capture of audio marked as media, game or unknown.
 * VoiceLink's call audio uses the "communication" usage, so the other
 * phone's voice is never captured. Apps can block capture; those apps give
 * silence.
 */
object ShareMusicEngine {
    const val SAMPLE_RATE = 48000
    private const val READ_SAMPLES = 480 // 10 ms of mono 16-bit sound
    private const val MUSIC_VOLUME = 0.85f

    private val mixer = MusicMixer(SAMPLE_RATE)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var processing: AudioProcessingAdapter? = null
    private var preparedProcessing: AudioProcessingAdapter? = null
    private var projection: MediaProjection? = null
    private var record: AudioRecord? = null
    private var thread: Thread? = null
    private var appContext: Context? = null

    @Volatile
    private var running = false

    /** Called on the main thread with "started", "failed" or "stopped". */
    var stateListener: ((String) -> Unit)? = null

    val isRunning: Boolean get() = running

    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            // The user or the system stopped the projection.
            mainHandler.post {
                if (projection != null) {
                    stopCapture("stopped")
                }
            }
        }
    }

    /** Keep the WebRTC audio hook while the Android consent box is shown. */
    fun prepare(adapter: AudioProcessingAdapter) {
        preparedProcessing = adapter
    }

    fun clearPrepared() {
        preparedProcessing = null
    }

    fun notifyFailedToStart() {
        notify("failed")
    }

    @RequiresApi(Build.VERSION_CODES.Q)
    fun startCapture(context: Context, resultCode: Int, data: Intent): Boolean {
        if (running) {
            return true
        }
        val adapter = preparedProcessing ?: processing
        preparedProcessing = null
        if (adapter == null) {
            Log.w(TAG, "No audio processing hook prepared")
            notify("failed")
            return false
        }
        val manager = context.getSystemService(Context.MEDIA_PROJECTION_SERVICE)
            as MediaProjectionManager
        val mediaProjection = try {
            manager.getMediaProjection(resultCode, data)
        } catch (_: Exception) {
            null
        }
        if (mediaProjection == null) {
            Log.w(TAG, "MediaProjection is null")
            notify("failed")
            return false
        }
        try {
            mediaProjection.registerCallback(projectionCallback, mainHandler)
            val captureConfig = AudioPlaybackCaptureConfiguration.Builder(mediaProjection)
                .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
                .addMatchingUsage(AudioAttributes.USAGE_GAME)
                .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
                .build()
            val format = AudioFormat.Builder()
                .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                .setSampleRate(SAMPLE_RATE)
                .setChannelMask(AudioFormat.CHANNEL_IN_MONO)
                .build()
            val minBuffer = AudioRecord.getMinBufferSize(
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT,
            )
            // Keep the capture buffer small so the music waits as little as
            // possible before it is mixed into the call. At least two read
            // blocks of room stay so a short thread delay does not drop sound.
            val bufferBytes = maxOf(minBuffer, READ_SAMPLES * 2 * 2)
            val audioRecord = AudioRecord.Builder()
                .setAudioFormat(format)
                .setBufferSizeInBytes(bufferBytes)
                .setAudioPlaybackCaptureConfig(captureConfig)
                .build()
            if (audioRecord.state != AudioRecord.STATE_INITIALIZED) {
                audioRecord.release()
                throw IllegalStateException("Audio capture is not available.")
            }
            mixer.setActive(true)
            adapter.addProcessor(mixer)
            processing = adapter
            projection = mediaProjection
            record = audioRecord
            appContext = context.applicationContext
            audioRecord.startRecording()
            if (audioRecord.recordingState != AudioRecord.RECORDSTATE_RECORDING) {
                throw IllegalStateException("Audio capture did not start.")
            }
            running = true
            thread = Thread({ captureLoop(audioRecord) }, "ShareMusicCapture").also {
                it.start()
            }
            notify("started")
            return true
        } catch (error: Exception) {
            Log.w(TAG, "Capture start failed", error)
            cleanup()
            notify("failed")
            return false
        }
    }

    /** Stop sharing. [reason] is "stopped" for a normal stop. */
    fun stopCapture(reason: String = "stopped") {
        val wasRunning = running
        if (!wasRunning && projection == null && record == null) {
            clearPrepared()
            return
        }
        cleanup()
        if (wasRunning) {
            notify(reason)
        }
    }

    private fun cleanup() {
        running = false
        mixer.setActive(false)
        val adapter = processing
        processing = null
        preparedProcessing = null
        if (adapter != null) {
            try {
                adapter.removeProcessor(mixer)
            } catch (_: Exception) {
            }
        }
        val rec = record
        record = null
        try {
            rec?.stop()
        } catch (_: Exception) {
        }
        val captureThread = thread
        thread = null
        if (captureThread != null && captureThread !== Thread.currentThread()) {
            try {
                captureThread.join(300)
            } catch (_: InterruptedException) {
            }
        }
        try {
            rec?.release()
        } catch (_: Exception) {
        }
        val activeProjection = projection
        projection = null
        try {
            activeProjection?.unregisterCallback(projectionCallback)
        } catch (_: Exception) {
        }
        try {
            activeProjection?.stop()
        } catch (_: Exception) {
        }
        val context = appContext
        if (context != null) {
            try {
                context.stopService(Intent(context, ShareMusicService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    private fun captureLoop(audioRecord: AudioRecord) {
        try {
            android.os.Process.setThreadPriority(
                android.os.Process.THREAD_PRIORITY_URGENT_AUDIO,
            )
        } catch (_: Exception) {
        }
        val samples = ShortArray(READ_SAMPLES)
        while (running) {
            val read = try {
                audioRecord.read(samples, 0, samples.size)
            } catch (_: Exception) {
                -1
            }
            if (read > 0) {
                mixer.write(samples, read, MUSIC_VOLUME)
            } else if (read < 0) {
                Log.w(TAG, "Audio capture read error: $read")
                break
            }
        }
    }

    private fun notify(state: String) {
        stateListener?.invoke(state)
    }

    private const val TAG = "VoiceLinkShare"
}
