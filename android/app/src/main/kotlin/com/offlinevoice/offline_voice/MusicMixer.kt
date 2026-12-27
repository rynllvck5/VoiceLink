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
 *
 * While the host speaks, the music is lowered by about 12 dB (ducking).
 * The speech test compares the microphone level with a background level.
 * The background level follows steady sound, such as the music that leaks
 * from this phone's speaker into the microphone, so loud music alone does
 * not lower the music. Short pauses in speech hold the music down for a
 * moment, so the level does not jump between words.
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
    private var floor = 0f
    private var micSmooth = 0f
    private var aboveCount = 0
    private var holdFrames = 0

    /** Turn mixing on or off and empty the music buffer. */
    fun setActive(on: Boolean) {
        synchronized(lock) {
            active = on
            head = 0
            size = 0
            resetVoice()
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
            // Keep the music close to live: if more than MAX_BUFFERED_MS waits,
            // drop the oldest part instead of playing it late.
            val maxBuffered = sourceRate * MAX_BUFFERED_MS / 1000
            if (size > maxBuffered) {
                head = (head + (size - maxBuffered)) % ring.size
                size = maxBuffered
            }
        }
    }

    override fun initialize(sampleRateHz: Int, numChannels: Int) {
        // The frame size and rate are read from each frame in process().
    }

    override fun reset(newRate: Int) {
        synchronized(lock) { resetVoice() }
    }

    private fun resetVoice() {
        voice = 0f
        floor = 0f
        micSmooth = 0f
        aboveCount = 0
        holdFrames = 0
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
        val micLevel = sqrt(sum / count).toFloat()

        synchronized(lock) {
            // Smooth the level a little so one short peak does not count.
            micSmooth += (micLevel - micSmooth) * MIC_SMOOTH

            // Speech must be clearly above the background (about +3.5 dB).
            val speaking = micSmooth > maxOf(SPEECH_MIN, floor * FLOOR_FACTOR)
            if (speaking) {
                aboveCount++
            } else {
                aboveCount = 0
            }

            // Track the background: drop fast, rise slowly while it is quiet.
            // A loud steady sound for STEADY_FRAMES is background too, such as
            // music from the speaker, so the music is not lowered by itself.
            if (micSmooth < floor) {
                floor += (micSmooth - floor) * FLOOR_FALL
            } else if (!speaking) {
                floor += (micSmooth - floor) * FLOOR_RISE
            } else if (aboveCount >= STEADY_FRAMES) {
                floor += (micSmooth - floor) * FLOOR_STEADY
            }

            if (speaking) {
                holdFrames = HOLD_FRAMES
            } else if (holdFrames > 0) {
                holdFrames--
            }
            val target = if (holdFrames > 0) 1f else 0f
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
        /** Most captured music that may wait before it is mixed (40 ms). */
        private const val MAX_BUFFERED_MS = 40

        /** Music is multiplied by this while the host speaks (about -12 dB). */
        private const val DUCK_GAIN = 0.25f

        /** Lowest microphone level (RMS, 16-bit range) that counts as speech. */
        private const val SPEECH_MIN = 500f

        /** Speech must be this many times above the background level. */
        private const val FLOOR_FACTOR = 1.5f

        /** Microphone level smoothing for each 10 ms frame. */
        private const val MIC_SMOOTH = 0.3f

        /** Background level drops fast and rises slowly. */
        private const val FLOOR_FALL = 0.05f
        private const val FLOOR_RISE = 0.004f

        /** A loud steady sound for 0.8 s is background, so follow it quickly. */
        private const val FLOOR_STEADY = 0.2f
        private const val STEADY_FRAMES = 80

        /** Keep the music down for 350 ms after speech stops. */
        private const val HOLD_FRAMES = 35

        /** Fast ducking when speech starts, slower return when it stops. */
        private const val ATTACK = 0.35f
        private const val RELEASE = 0.06f

        private const val MIN_SAMPLE = -32768f
        private const val MAX_SAMPLE = 32767f
    }
}
