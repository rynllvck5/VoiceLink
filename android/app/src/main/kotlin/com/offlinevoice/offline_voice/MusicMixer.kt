package com.offlinevoice.offline_voice

import com.cloudwebrtc.webrtc.audio.AudioProcessingAdapter
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.sqrt

/**
 * Adds the sound captured from other apps (music, videos, games) to the
 * microphone audio that WebRTC sends.
 *
 * WebRTC calls [process] for each 10 ms microphone frame after its echo
 * canceller and gain control, so the music is not changed by them. WebRTC
 * keeps these samples as 16-bit values in Float (range -32768 to 32767).
 * The music is lowered by about 12 dB while the host speaks (ducking).
 */
class MusicMixer(
    private val sourceRate: Int = ShareMusicEngine.SAMPLE_RATE,
) : AudioProcessingAdapter.ExternalAudioFrameProcessing {
    private val lock = Any()
    private val ring = FloatArray(sourceRate * 2)
    private var head = 0
    private var size = 0
    private val frame = FloatArray(sourceRate / 100)
    @Volatile
    private var active = false
    private var voice = 0f

    /** Turn mixing on or off and empty the music buffer. */
    fun setActive(on: Boolean) {
        synchronized(lock) {
            active = on
            head = 0
            size = 0
            voice = 0f
        }
    }

    /** Add [count] mono 16-bit samples at [sourceRate] to the music buffer. */
    fun write(samples: ShortArray, count: Int, volume: Float) {
        synchronized(lock) {
            if (!active) {
                return
            }
            var i = 0
            while (i < count) {
                val value = samples[i] * volume
                if (size < ring.size) {
                    ring[(head + size) % ring.size] = value
                    size++
                } else {
                    ring[head] = value
                    head = (head + 1) % ring.size
                }
                i++
            }
        }
    }

    override fun initialize(sampleRateHz: Int, numChannels: Int) {
        // The frame size and rate are read from each frame in process().
    }

    override fun reset(newRate: Int) {
        synchronized(lock) { voice = 0f }
    }

    override fun process(numBands: Int, numFrames: Int, buffer: ByteBuffer) {
        if (!active || numFrames <= 0) {
            return
        }
        val floats = buffer.order(ByteOrder.nativeOrder()).asFloatBuffer()
        val count = minOf(numFrames, floats.capacity())
        if (count <= 0) {
            return
        }

        // Microphone level, after WebRTC echo cancelling and gain control.
        var sum = 0.0
        for (i in 0 until count) {
            val v = floats.get(i)
            sum += v * v
        }
        val speaking = sqrt(sum / count) > VOICE_THRESHOLD

        synchronized(lock) {
            // Fast attack and slow release, so the music does not jump.
            val target = if (speaking) 1f else 0f
            val rate = if (target > voice) ATTACK else RELEASE
            voice += (target - voice) * rate
            val musicGain = 1f - voice * (1f - DUCK_GAIN)

            // Take 10 ms of captured sound from the ring buffer.
            val need = sourceRate / 100
            val avail = minOf(size, need)
            for (i in 0 until avail) {
                frame[i] = ring[(head + i) % ring.size]
            }
            for (i in avail until need) {
                frame[i] = 0f
            }
            head = (head + avail) % ring.size
            size -= avail

            if (count == need) {
                for (i in 0 until count) {
                    floats.put(i, clamp(floats.get(i) + frame[i] * musicGain))
                }
            } else {
                // WebRTC uses another sample rate: linear interpolation.
                val step = need.toFloat() / count
                for (i in 0 until count) {
                    val pos = i * step
                    val index = pos.toInt().coerceAtMost(need - 1)
                    val next = (index + 1).coerceAtMost(need - 1)
                    val frac = pos - index
                    val music = frame[index] + (frame[next] - frame[index]) * frac
                    floats.put(i, clamp(floats.get(i) + music * musicGain))
                }
            }
        }
    }

    private fun clamp(value: Float): Float = when {
        value > MAX_SAMPLE -> MAX_SAMPLE
        value < MIN_SAMPLE -> MIN_SAMPLE
        else -> value
    }

    companion object {
        /** Music is multiplied by this while the host speaks (about -12 dB). */
        private const val DUCK_GAIN = 0.25f

        /** Microphone level (RMS, 16-bit range) that counts as speech. */
        private const val VOICE_THRESHOLD = 500f
        private const val ATTACK = 0.25f
        private const val RELEASE = 0.04f
        private const val MIN_SAMPLE = -32768f
        private const val MAX_SAMPLE = 32767f
    }
}
