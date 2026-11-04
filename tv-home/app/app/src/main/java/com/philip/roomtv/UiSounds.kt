package com.philip.roomtv

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import android.os.SystemClock
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin

/**
 * Muted interface sounds, made in code so there are no sound files: a faint low tap when focus moves and a
 * slightly fuller one on OK, like a fingertip on wood. No bright tones. Switched off from Settings › Sound.
 */
class UiSounds {
    private val rate = 44100
    private val tick = track(tone(listOf(420.0 to 1.0, 840.0 to .12), 0.035, decay = 160.0, level = .035))
    private val tap = track(tone(listOf(300.0 to 1.0, 600.0 to .15), 0.070, decay = 75.0, level = .07))
    private val back = track(tone(listOf(240.0 to 1.0, 480.0 to .10), 0.070, decay = 80.0, level = .055))
    private var lastTick = 0L

    /** Focus moved. Held arrows repeat fast, so ticks are spaced out to stay a gentle patter. */
    fun tick() {
        val now = SystemClock.uptimeMillis()
        if (now - lastTick < 90) return
        lastTick = now
        play(tick)
    }

    fun tap() = play(tap)
    fun back() = play(back)

    fun release() = listOf(tick, tap, back).forEach { runCatching { it?.release() } }

    private fun play(t: AudioTrack?) {
        t ?: return
        runCatching { t.stop(); t.reloadStaticData(); t.play() }
    }

    /** A few low sine partials with a gentle 4 ms rise (so there's no click) and an exponential fade, as 16-bit mono PCM. */
    private fun tone(partials: List<Pair<Double, Double>>, seconds: Double, decay: Double, level: Double): ShortArray {
        val n = (rate * seconds).toInt()
        val sum = partials.sumOf { it.second }
        return ShortArray(n) { i ->
            val t = i.toDouble() / rate
            val attack = if (t >= 0.004) 1.0 else (1 - kotlin.math.cos(PI * t / 0.004)) / 2
            val env = attack * exp(-decay * t)
            val v = partials.sumOf { (f, a) -> a * sin(2 * PI * f * t) } / sum
            (v * env * level * Short.MAX_VALUE).toInt().toShort()
        }
    }

    private fun track(pcm: ShortArray): AudioTrack? = runCatching {
        AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder().setEncoding(AudioFormat.ENCODING_PCM_16BIT).setSampleRate(rate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO).build()
            )
            .setBufferSizeInBytes(pcm.size * 2)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
            .also { it.write(pcm, 0, pcm.size) }
    }.getOrNull()
}
